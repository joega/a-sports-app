#pragma once

#include "../HttpTransport.h"
#include <QFile>
#include <QQueue>
#include <QTcpServer>
#include <QTcpSocket>
#include <QTimer>

class LocalServer : public QTcpServer
{
    Q_OBJECT
    Q_PROPERTY(QStringList paths READ paths NOTIFY pathsChanged)

public:
    explicit LocalServer(QObject *parent) : QTcpServer(parent)
    {
        if (!listen(QHostAddress::LocalHost))
            qFatal("Cannot start loopback test server");
        connect(this, &QTcpServer::newConnection, this, [this] {
            while (hasPendingConnections()) {
                auto *socket = nextPendingConnection();
                connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
                connect(socket, &QTcpSocket::readyRead, socket, [this, socket] {
                    if (!socket->canReadLine())
                        return;
                    disconnect(socket, &QTcpSocket::readyRead, socket, nullptr);
                    received.append(QString::fromLatin1(socket->readLine().split(' ').at(1)));
                    emit pathsChanged();
                    serve(socket);
                });
            }
        });
    }

    QStringList paths() const { return received; }

    Q_INVOKABLE QString fixture(const QString &name) const
    {
        QFile file(":/tests/fixtures/" + name + ".json");
        if (!file.open(QIODevice::ReadOnly))
            qFatal("Missing score fixture");
        return QString::fromUtf8(file.readAll());
    }

    Q_INVOKABLE bool allowed(const QVariantMap &route) const
    {
        return HttpTransport::allowedScoreboard(route);
    }

    Q_INVOKABLE void reset()
    {
        received.clear();
        responses.clear();
        hockeyResponses.clear();
        emit pathsChanged();
    }

    Q_INVOKABLE void enqueue(const QString &mode, const QString &body)
    {
        responses.enqueue({mode, body.toUtf8()});
    }

    Q_INVOKABLE void enqueueHockey(const QString &body)
    {
        hockeyResponses.enqueue({"ok", body.toUtf8()});
    }

signals:
    void pathsChanged();

private:
    void serve(QTcpSocket *socket)
    {
        auto &queue = received.last().startsWith("/v1/score/") ? hockeyResponses : responses;
        if (queue.isEmpty())
            return;
        const auto [mode, body] = queue.dequeue();
        if (mode == "stall")
            return;
        if (mode == "trickle") {
            socket->write("HTTP/1.1 200 OK\r\nContent-Length: 1000\r\n\r\n");
            auto *timer = new QTimer(socket);
            connect(timer, &QTimer::timeout, socket, [socket] { socket->write(" "); });
            timer->start(20);
            return;
        }
        if (mode == "oversize") {
            socket->write("HTTP/1.1 200 OK\r\nContent-Length: 2097153\r\n\r\n");
            return;
        }
        if (mode == "redirect") {
            socket->write("HTTP/1.1 302 Found\r\nLocation: /unexpected\r\n\r\n");
        } else if (mode == "chunked" || mode == "chunked-limit") {
            socket->write("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n");
            // Reach 2 MiB in ordinary HTTP chunks, then cross the decoded
            // body limit in a separate chunk without a Content-Length.
            const QByteArray chunk = "4000\r\n" + QByteArray(16384, 'x') + "\r\n";
            for (int i = 0; i < 128; ++i)
                socket->write(chunk);
            if (mode == "chunked")
                socket->write("1\r\nx\r\n");
            socket->write("0\r\n\r\n");
        } else if (mode == "429" || mode == "503") {
            socket->write("HTTP/1.1 " + mode.toLatin1() + " Pause\r\nRetry-After: " + body + "\r\n\r\n");
        } else {
            const QByteArray payload = mode == "limit" ? QByteArray(2097152, 'x') : body;
            socket->write("HTTP/1.1 200 OK\r\nContent-Length: " + QByteArray::number(payload.size())
                          + "\r\n\r\n" + payload);
        }
        socket->disconnectFromHost();
    }

    QStringList received;
    QQueue<QPair<QString, QByteArray>> hockeyResponses;
    QQueue<QPair<QString, QByteArray>> responses;
};

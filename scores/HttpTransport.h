#pragma once

#include <QHash>
#include <QTimer>
#include <QJSValue>
#include <QNetworkAccessManager>
#include <QVariantMap>

class HttpTransport : public QObject
{
    Q_OBJECT

public:
    // The loopback constructor cannot send a request to a remote host.
    explicit HttpTransport(quint16 port, QJSEngine *parent, int deadlineMs = 10000);
    explicit HttpTransport(QJSEngine *parent);
    static bool allowedScoreboard(const QVariantMap &route);
    Q_INVOKABLE bool cancelPending(int id);
    Q_INVOKABLE void request(const QVariantMap &route, QJSValue complete);

private:
    QJSEngine *const engine;
    QNetworkAccessManager network;
    const quint16 port;
    const int deadlineMs;
    bool production = false;
    QHash<int, QTimer *> pending;
};

void registerScoreTransport();

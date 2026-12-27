#include "panelchannel.h"
#include "teammark.h"
#include <QBuffer>
#include <QFile>
#include <QImageReader>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalSocket>
#include <QRegularExpression>
#include <sys/stat.h>
#include <unistd.h>

PanelChannel::PanelChannel(const QString &path, QObject *parent)
    : QObject(parent), lock(path + ".lock") {
    // Only remove stale sockets under our own runtime directory and lock.
    if (!lock.tryLock())
        return;
    struct stat existing {};
    if (::lstat(QFile::encodeName(path).constData(), &existing) == 0) {
        if (!S_ISSOCK(existing.st_mode) || existing.st_uid != ::getuid())
            return;
        QLocalServer::removeServer(path);
    }
    server.setSocketOptions(QLocalServer::UserAccessOption);
    if (!server.listen(path))
        return;
    connect(&server, &QLocalServer::newConnection, this, [this] {
        while (auto *client = server.nextPendingConnection()) {
            if (clients.size() >= 8) {
                client->abort();
                client->deleteLater();
                continue;
            }
            clients.insert(client);
            client->setReadBufferSize(4096);
            connect(client, &QLocalSocket::disconnected, this, [this, client] {
                clients.remove(client);
                unsubscribe(client);
                client->deleteLater();
                emit clientsChanged();
            });
            connect(client, &QLocalSocket::readyRead, this, [this, client] { receive(client); });
            send(client, cache.value("bar"));
            emit clientsChanged();
            receive(client);
        }
    });
}

void PanelChannel::unsubscribe(QLocalSocket *client) {
    panels.remove(client);
    if (!expanded()) {
        const auto bar = cache.value("bar");
        cache.clear();
        if (connected() && !bar.isEmpty())
            cache.insert("bar", bar);
    }
}

void PanelChannel::receive(QLocalSocket *client) {
    while (client->canReadLine()) {
        const auto line = client->readLine();
        const auto obj = QJsonDocument::fromJson(line).object();
        const auto name = obj.value("action").toString();
        if (line.size() > 1024 || name.isEmpty() || name.size() > 32) {
            client->abort();
            return;
        }
        if (name == "open" && !panels.contains(client)) {
            panels.insert(client);
            const auto initial = cache;
            for (auto it = initial.cbegin(); it != initial.cend(); ++it)
                if (it.key() != "bar")
                    send(client, it.value());
            emit clientsChanged();
        } else if (name == "close") {
            unsubscribe(client);
            emit clientsChanged();
        } else if (panels.contains(client)) {
            // Only the corresponding panel’s QML allowlist handles
            // these. Never forward them as desktop commands or helper RPC.
            emit action(name, obj.toVariantMap());
        }
    }
    if (client->bytesAvailable() > 1024)
        client->abort();
}

void PanelChannel::send(QLocalSocket *client, const QByteArray &data) {
    if (client->bytesToWrite() > 512 * 1024)
        client->abort();
    else if (!data.isEmpty())
        client->write(data);
}

void PanelChannel::publish(const QString &section, const QVariantMap &fields) {
    if (!connected() || (section != "bar" && !expanded()))
        return;
    const auto data = QJsonDocument(QJsonObject{{section, QJsonObject::fromVariantMap(fields)}})
                          .toJson(QJsonDocument::Compact) + '\n';
    if (data.size() > 256 * 1024 || cache.value(section) == data)
        return;
    cache.insert(section, data);
    const auto peers = section == "bar" ? clients : panels;
    for (auto *client : peers)
        send(client, data);
}

static QString thumbnail(const QString &path, int edge) {
    QImageReader reader(path);
    if (!reader.size().isValid())
        return {};
    reader.setScaledSize(reader.size().scaled(edge, edge, Qt::KeepAspectRatio));
    const auto image = reader.read();
    QBuffer buffer;
    buffer.open(QIODevice::WriteOnly);
    if (image.isNull() || !image.save(&buffer, "PNG"))
        return {};
    return QString::fromLatin1(buffer.data().toBase64());
}

QString PanelChannel::logo(const QString &art) const {
    static const QRegularExpression safe("^[a-zA-Z0-9_-]+\\.(png|webp|svg)$");
    if (!safe.match(art).hasMatch())
        return {};
    return thumbnail(art.endsWith(".webp") ? ":/previews/" + art.chopped(5) + ".png"
                                           : ":/assets/stations/" + art, 144);
}

QString PanelChannel::badge(QString team) const {
    const auto key = markName(team.replace(':', '-'));
    if (key.isEmpty())
        return {};
    const auto ext = key == "bos" || key == "nyy" ? ".svg" : "";
    return thumbnail(":/assets/teams/" + key + ext, 48);
}

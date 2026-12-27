#pragma once

#include <QLocalServer>
#include <QLockFile>
#include <QSet>
#include <QVariantMap>

// Optional local companion to the Linux media session. A closed widget
// receives only its own bar state. No polling or media URLs.
class PanelChannel final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool connected READ connected NOTIFY clientsChanged)
    Q_PROPERTY(bool expanded READ expanded NOTIFY clientsChanged)
  public:
    explicit PanelChannel(const QString &path, QObject *parent = nullptr);
    bool connected() const { return !clients.isEmpty(); }
    bool expanded() const { return !panels.isEmpty(); }
    Q_INVOKABLE void publish(const QString &section, const QVariantMap &fields);
    Q_INVOKABLE QString badge(QString team) const;
    Q_INVOKABLE QString logo(const QString &art) const;
  signals:
    void clientsChanged();
    void action(const QString &name, const QVariantMap &args);
  private:
    void receive(QLocalSocket *client);
    void send(QLocalSocket *client, const QByteArray &data);
    QLockFile lock;
    QSet<QLocalSocket *> clients, panels;
    QMap<QString, QByteArray> cache;
    QLocalServer server; // Destroy sockets before their subscriber sets.
    void unsubscribe(QLocalSocket *client);
};

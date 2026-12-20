#pragma once

#include <QDeadlineTimer>
#include <QList>
#include <QObject>
#include <QSet>
#include <QTimer>

class QSystemTrayIcon;

struct GameAlert {
    QString title, body, gameId, day, type;
    qint64 queuedAt = 0;
    bool banner = false;
};

class AlertQueue {
  public:
    void enqueue(GameAlert alert, qint64 now);
    void prune(qint64 now);
    QList<GameAlert> pending;
};

class AlertDelivery final : public QObject {
    Q_OBJECT
  public:
    AlertDelivery(QSystemTrayIcon *tray, QObject *parent);
    void send(const GameAlert &alert);
    void clear();
  signals:
    void openGame(const QString &gameId, const QString &day);
    void fallback(const QString &gameId, const QString &day, const QString &message);
  private slots:
    void invoked(uint id, const QString &key);
    void closed(uint id, uint reason);
  private:
    void drain();
    void showTrayMessage(const GameAlert &alert);
    QSystemTrayIcon *tray;
    QTimer timer;
    AlertQueue queue;
    struct Target {
        uint id;
        QString key, gameId, day;
        QDeadlineTimer expires;
    };
    QList<Target> targets;
    bool native = false;
    QString sending, owner;
    uint earlyClick = 0;
    QSet<uint> closedEarly;
    quint64 generation = 0;
};

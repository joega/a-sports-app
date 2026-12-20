#pragma once
#include <QObject>
#include <QStringList>

class TestDesktop : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available MEMBER available NOTIFY availableChanged)
  public:
    bool available = true;
    QStringList alerts;
    QString station, state;
    double volume = 0;
    Q_INVOKABLE void setPlayback(const QString &name, const QString &transport, double level) {
        station = name;
        state = transport;
        volume = level;
    }
    Q_INVOKABLE void setTimeline(int, int) {}
    Q_INVOKABLE void sendAlert(const QString &title, const QString &body, const QString &gameId,
                               const QString &day, const QString &type, bool banner = false) {
        Q_UNUSED(title)
        if (banner) {
            emit fallback(gameId, day, body);
            return;
        }
        alerts << body;
        gameIds << gameId;
        days << day;
        types << type;
    }
    QStringList gameIds, days, types;
    Q_INVOKABLE void clearAlerts() {}
  signals:
    void openGame(const QString &gameId, const QString &day);
    void fallback(const QString &gameId, const QString &day, const QString &message);
    void availableChanged();
    void command(const QString &action);
    void volumeRequested(double volume);
    void seekRequested(double seconds);
};

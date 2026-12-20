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
    Q_INVOKABLE void sendAlert(const QString &, const QString &body) { alerts << body; }
  signals:
    void availableChanged();
    void command(const QString &action);
    void volumeRequested(double volume);
    void seekRequested(double seconds);
};

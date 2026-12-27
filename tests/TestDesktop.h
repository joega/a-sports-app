#pragma once
#include <QObject>
#include <QStringList>
#include <QVariantMap>

class TestPanel : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool connected MEMBER connected NOTIFY clientsChanged)
    Q_PROPERTY(bool expanded MEMBER expanded NOTIFY clientsChanged)
  public:
    bool connected = false, expanded = false;
    QVariantMap cache;
    Q_INVOKABLE void publish(const QString &key, const QVariantMap &value) { cache[key] = value; }
    Q_INVOKABLE QString badge(const QString &id) { return id; }
  signals:
    void clientsChanged();
    void action(const QString &name, const QVariantMap &args = {});
};

class TestDesktop : public QObject {
    Q_OBJECT
    Q_PROPERTY(QObject *scoresPanel MEMBER scoresPanel CONSTANT)
    Q_PROPERTY(bool available MEMBER available NOTIFY availableChanged)
  public:
    QObject *scoresPanel = nullptr;
    bool available = true;
    QStringList alerts;
    QString station, state;
    QVariantList stations;
    QStringList following;
    Q_INVOKABLE void setStations(const QVariantList &rows) { stations = rows; }
    Q_INVOKABLE void setFollowing(const QStringList &lines) { following = lines; }
    QString diagnosticPath, diagnosticReport;
    Q_INVOKABLE QString previewDiagnostics(bool ready, const QString &, bool, const QVariantMap &) {
        return ready ? "Test report\nAudio helper: Connected\n" : "Test report\nAudio helper: Disconnected\n";
    }
    Q_INVOKABLE bool saveDiagnostics(const QString &path, const QString &preview) {
        diagnosticPath = path;
        diagnosticReport = preview;
        return true;
    }
    Q_INVOKABLE void choosePath(const QString &, const QString &) {}

    double volume = 0, playbackRate = 1;
    QString sourceKey;
    Q_INVOKABLE void setPlayback(const QString &name, const QString &transport, double level,
                                 const QString &key, double rate, bool = true) {
        station = name;
        state = transport;
        volume = level;
        sourceKey = key;
        playbackRate = rate;
    }
    int positionMs = 0, durationMs = 0;
    Q_INVOKABLE void setTimeline(int position, int duration) {
        positionMs = position;
        durationMs = duration;
    }
    Q_INVOKABLE void sendAlert(const QString &title, const QString &body, const QString &gameId,
                               const QString &day, const QString &type, bool banner = false,
                               bool listen = false, bool record = false) {
        Q_UNUSED(title)
        if (banner) {
            emit fallback(gameId, day, body, type);
            return;
        }
        alerts << body;
        gameIds << gameId;
        days << day;
        types << type;
        listenOffered = listen;
        recordOffered = record;
    }
    bool listenOffered = false, recordOffered = false;
    QStringList gameIds, days, types;
    Q_INVOKABLE void clearAlerts() {}
  signals:
    void pathChosen(const QString &purpose, const QString &path);
    void pathError(const QString &reason);
    void openGame(const QString &gameId, const QString &day);
    void reminderAction(const QString &gameId, const QString &day, const QString &action);
    void fallback(const QString &gameId, const QString &day, const QString &message, const QString &type = {});
    void availableChanged();
    void command(const QString &action);
    void stationRequested(const QString &id);
    void volumeRequested(double volume);
    void seekRequested(double seconds);
};

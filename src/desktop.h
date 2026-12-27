#pragma once

#include "mediakeys.h"
#include <QElapsedTimer>
#include <QMenu>
#include <QPointer>
#include <QSystemTrayIcon>

// Owned by the live application. Every surface sends commands back to the
// same session, which publishes acknowledged playback and filtered alerts.
class Desktop final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    Q_PROPERTY(QObject *scoresPanel MEMBER scoresPanel CONSTANT)
    Q_PROPERTY(QObject *radioPanel MEMBER radioPanel CONSTANT)
  public:
    QObject *scoresPanel = nullptr;
    QObject *radioPanel = nullptr;
    explicit Desktop(QObject *parent = nullptr);
    static bool activateExisting(const QString &directory);
    bool listenForActivation(const QString &directory);
    bool available() const { return tray.isVisible(); }
    Q_INVOKABLE void setStations(const QVariantList &stations);
    Q_INVOKABLE void setFollowing(const QStringList &lines);
    Q_INVOKABLE void setPlayback(const QString &stationName, const QString &state, double volume,
                                 const QString &sourceKey = {}, double rate = 1., bool controlsAllowed = true);
    void mediaCommand(const QString &action, bool system);
    Q_INVOKABLE void setTimeline(int positionMs, int durationMs);
    Q_INVOKABLE void sendAlert(const QString &title, const QString &body, const QString &gameId,
                               const QString &day, const QString &type, bool banner = false,
                               bool listen = false, bool record = false);
    Q_INVOKABLE void clearAlerts();
    Q_INVOKABLE void choosePath(const QString &purpose, const QString &initialPath);
    Q_INVOKABLE QString previewDiagnostics(bool ready, const QString &playback, bool saved,
                                           const QVariantMap &library);
    Q_INVOKABLE bool saveDiagnostics(const QString &path, const QString &preview) const;
    Q_INVOKABLE bool reveal(const QString &absoluteFilePath);
  signals:
    void openGame(const QString &gameId, const QString &day);
    void reminderAction(const QString &gameId, const QString &day, const QString &action);
    void fallback(const QString &gameId, const QString &day, const QString &message, const QString &type);
    void pathChosen(const QString &purpose, const QString &path);
    void pathError(const QString &reason);
    void availableChanged();
    void command(const QString &action);
    void stationRequested(const QString &id);
    void volumeRequested(double volume);
    void seekRequested(double seconds);
    void playbackChanged(const QString &station, const QString &status, double volume, bool newSource, double rate);
    // An empty title releases the system session. The source ID stays private.
    void nativePlaybackChanged(const QString &title, bool saved, double rate, bool newSource);
    void timelineChanged(int positionMs, int durationMs);
  private:
    bool eventFilter(QObject *target, QEvent *event) override;
    void refreshAvailability();
    void openControls();
    QMenu menu;
    QMenu *stations;
    QMenu *following;
    QMenu *volumeMenu;
    QAction *mute;
    QList<QAction *> stationActions;
    QStringList scoreLines;
    bool transportAllowed = true;
    QPointer<QObject> chooser;
    QSystemTrayIcon tray;
    class AlertDelivery *delivery;
    QAction *toggle;
    QAction *stop;
    QString diagnosticPreview;
    QElapsedTimer mediaClock;
    MediaKeyPair mediaKeys;
    bool nativeActive = false;
    QString currentStation;
    QString currentStatus;
    QString currentSource;
    double currentRate = 1.;
    double currentVolume = -1;
};

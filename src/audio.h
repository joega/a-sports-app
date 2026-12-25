#pragma once
#include <QJsonArray>
#include <QJsonObject>
#include <QProcess>
#include <QQueue>
#include <QTimer>
#include <QVariantList>

class QWindow;

// A single child process owns the decoder and device. All state exposed to
// the screen is acknowledged by that child, including pause and seek.
class Audio final : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool nullOutput READ nullOutput CONSTANT)
    Q_PROPERTY(bool presenting READ presenting NOTIFY presentingChanged)
    Q_PROPERTY(bool ready READ ready NOTIFY readyChanged)
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)
    Q_PROPERTY(QString stationId READ stationId NOTIFY stateChanged)
    Q_PROPERTY(int retryAttempt READ retryAttempt NOTIFY stateChanged)
    Q_PROPERTY(int retryLimit READ retryLimit NOTIFY stateChanged)
    Q_PROPERTY(bool stationUnavailable READ stationUnavailable NOTIFY stateChanged)
    Q_PROPERTY(QString metadata READ metadata NOTIFY stateChanged)
    Q_PROPERTY(int rewindMinutes READ rewindMinutes NOTIFY stateChanged)
    Q_PROPERTY(QVariantMap library READ library NOTIFY libraryChanged)
    Q_PROPERTY(QString savedId READ savedId NOTIFY stateChanged)
    Q_PROPERTY(QString savedType READ savedType NOTIFY stateChanged)
    Q_PROPERTY(double speed READ speed NOTIFY stateChanged)
    Q_PROPERTY(int previewMs READ previewMs NOTIFY stateChanged)
    Q_PROPERTY(bool previewing READ previewing NOTIFY stateChanged)
    Q_PROPERTY(bool playing READ playing NOTIFY stateChanged)
    Q_PROPERTY(int positionMs READ positionMs NOTIFY timelineChanged)
    Q_PROPERTY(int durationMs READ durationMs NOTIFY timelineChanged)
    Q_PROPERTY(double volume READ volume NOTIFY volumeChanged)
    Q_PROPERTY(QVariantList peaks READ peaks NOTIFY peaksChanged)
    Q_PROPERTY(QString error READ error NOTIFY errorChanged)
    Q_PROPERTY(QVariantList outputDevices READ outputDevices NOTIFY outputChanged)
    Q_PROPERTY(QString outputId READ outputId NOTIFY outputChanged)
    Q_PROPERTY(QString pairingId READ pairingId NOTIFY outputChanged)
    Q_PROPERTY(bool outputPaired READ outputPaired NOTIFY outputChanged)
    Q_PROPERTY(bool syncing READ syncing NOTIFY stateChanged)
    Q_PROPERTY(bool outputBusy READ outputBusy NOTIFY outputChanged)
    Q_PROPERTY(QString outputError READ outputError NOTIFY outputChanged)
  public:
    explicit Audio(QString program, QStringList arguments = {}, int timeoutMs = 5000);
    ~Audio() override;
    static QString bundledPath();
    bool nullOutput() const { return child.arguments().contains("--null-output"); }
    void watchWindow(QWindow *window);
    bool presenting() const { return !background; }
    bool ready() const { return connected; }
    QString state() const { return transport; }
    QString stationId() const { return station; }
    int retryAttempt() const { return streamAttempt; }
    int retryLimit() const { return streamLimit; }
    bool stationUnavailable() const { return unavailable; }
    QString metadata() const { return title; }
    int rewindMinutes() const { return minutes; }
    QVariantMap library() const { return catalog; }
    QString savedId() const { return saved; }
    QString savedType() const { return kind; }
    double speed() const { return playbackRate; }
    int previewMs() const { return auditionMs; }
    bool previewing() const { return audition; }
    Q_INVOKABLE static QVariantMap gameWindow(qint64 startMs, int minutes, const QString &timezone);
    Q_INVOKABLE bool libraryCommand(const QString &action, const QVariantMap &fields);
    bool playing() const { return active; }
    int positionMs() const { return position; }
    int durationMs() const { return duration; }
    double volume() const { return level; }
    QVariantList peaks() const {
        if (waveform.isEmpty() && !peakSamples.isEmpty())
            waveform = peakSamples.toVariantList();
        return waveform;
    }
    QString error() const { return failure.isEmpty() ? streamError : failure; }
    QVariantList outputDevices() const { return devices; }
    QString outputId() const { return selectedOutput; }
    QString pairingId() const { return pairingOutput; }
    bool outputBusy() const { return switching || !reconnectId.isEmpty(); }
    bool outputPaired() const { return paired; }
    bool syncing() const { return waitingForDelay; }
    Q_INVOKABLE void setSyncDelay(const QString &id, int ms);
    Q_INVOKABLE void chooseOutput(const QString &id, int ms, bool stored);
    Q_INVOKABLE void reconnectOutput(const QString &id, int ms, bool stored);
    Q_INVOKABLE bool manageAirplay(const QString &id, bool forget, bool stored);
    QString outputError() const { return deviceError; }
    Q_INVOKABLE void refreshOutputs();
    Q_INVOKABLE void discoverCast();
    Q_INVOKABLE void discoverSonos();
    Q_INVOKABLE void discoverAirplay();
    Q_INVOKABLE void pairAirplay(const QString &id, const QString &pin);
    Q_INVOKABLE void selectOutput(const QString &id);
    Q_INVOKABLE void retry();
    Q_INVOKABLE void retryStream();
    Q_INVOKABLE void tune(const QString &id);
    Q_INVOKABLE void tuneCustom(const QString &id, const QString &url);
    Q_INVOKABLE bool checkStation(const QString &id, const QString &url = {});
    Q_INVOKABLE void cancelStationCheck();
    static constexpr int maxStreamBytes = 4096;
    Q_INVOKABLE static bool validStreamUrl(const QString &url);
    Q_INVOKABLE void setRewindMinutes(int value);
    Q_INVOKABLE void goLive() { enqueue({{"op", "live"}}); }
    Q_INVOKABLE void play() { enqueue({{"op", "play"}}); }
    Q_INVOKABLE void pause() { enqueue({{"op", "pause"}}); }
    Q_INVOKABLE void stop() { enqueue({{"op", "stop"}}); }
    Q_INVOKABLE void seek(int absoluteMs);
    Q_INVOKABLE void skip(int deltaMs);
    Q_INVOKABLE void setVolume(double value);
  signals:
    void stationChecked(const QString &id, const QString &status);
    void libraryChanged();
    void libraryResult(const QVariantMap &result);
    void presentingChanged();
    void readyChanged();
    void stateChanged();
    void timelineChanged();
    void volumeChanged();
    void peaksChanged();
    void errorChanged();
    void outputChanged();
    void airplayStorageFinished(const QString &id, bool forget, bool ok);

  private:
    bool eventFilter(QObject *target, QEvent *event) override;
    void updateExposure(QWindow *window);
    void launchCheck();
    void finishCheck(const QString &status);
    void startTune(const QString &id, const QString &url);
    void enqueue(QJsonObject command);
    void dispatch();
    void readFrames();
    void accept(const QJsonObject &frame);
    void acceptLibrary(const QJsonObject &frame);
    void requestOutputs(const QString &operation);
    void acceptOutput(const QJsonValue &value);
    void fail(const QString &message);
    void shutdown();

    QProcess child;
    QProcess probe;
    QTimer probeWatchdog;
    QString checkId;
    QByteArray checkRequest;
    QTimer watchdog;
    QQueue<QJsonObject> queue;
    QByteArray buffer;
    QVariantMap catalog;
    QString saved, kind;
    double playbackRate = 1;
    int auditionMs = 0;
    bool audition = false;
    bool recorder = false;
    int normalTimeout = 0;
    int nextId = 0;
    int pending = 0;
    QString pendingOp;
    int pendingSeekMs = 0;
    QVariantList devices;
    QString selectedOutput, deviceError, pairingOutput;
    bool answeringPairing = false;
    bool paired = false;
    bool waitingForDelay = false;
    QString reconnectId;
    int reconnectDelay = 0;
    bool reconnectStored = false;
    QString reconnectScan;
    bool switching = false;
    bool background = false, sentBackground = false;
    bool live = false;
    int generation = 0;
    int issuedGeneration = 0;
    QString requestedStation;
    QString transport = "idle";
    QString station;
    QString title;
    int minutes = 30;
    QString streamError;
    int streamAttempt = 0;
    int streamLimit = 0;
    bool unavailable = false;
    bool connected = false;
    bool active = false;
    int position = 0;
    int duration = 0;
    double level = 0.68;
    // Leave the validated frame in its original form until a visible
    // timeline needs it. Multiple QML reads share a single conversion.
    QJsonArray peakSamples;
    mutable QVariantList waveform;
    QString failure;
};

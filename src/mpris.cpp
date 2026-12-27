// Linux transport and state publication adapted from Yakker's
// tools/desktop/mpris_linux.go (d1449db, audio/licenses/yakker.txt).
#include "desktop.h"
#include "panelchannel.h"
#include <QDir>
#include <QStandardPaths>
#include <QDBusAbstractAdaptor>
#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QUuid>
#include <cmath>

namespace {
constexpr auto path = "/org/mpris/MediaPlayer2";
constexpr auto service = "org.mpris.MediaPlayer2.ASportsApp";

class MediaRoot final : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2")
    Q_PROPERTY(bool CanQuit READ yes CONSTANT)
    Q_PROPERTY(bool CanRaise READ yes CONSTANT)
    Q_PROPERTY(bool HasTrackList READ no CONSTANT)
    Q_PROPERTY(QString Identity READ identity CONSTANT)
    Q_PROPERTY(QString DesktopEntry READ desktopEntry CONSTANT)
    Q_PROPERTY(QStringList SupportedUriSchemes READ empty CONSTANT)
    Q_PROPERTY(QStringList SupportedMimeTypes READ empty CONSTANT)
  public:
    explicit MediaRoot(Desktop *owner) : QDBusAbstractAdaptor(owner), desktop(owner) {}
    bool yes() const { return true; }
    bool no() const { return false; }
    QString identity() const { return "A Sports App"; }
    QString desktopEntry() const { return "a-sports-app"; }
    QStringList empty() const { return {}; }
  public slots:
    void Raise() { emit desktop->command("show"); }
    void Quit() { emit desktop->command("quit"); }
  private:
    Desktop *desktop;
};

class MediaPlayer final : public QDBusAbstractAdaptor {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mpris.MediaPlayer2.Player")
    Q_PROPERTY(QString PlaybackStatus READ status)
    Q_PROPERTY(QVariantMap Metadata READ metadata)
    Q_PROPERTY(double Volume READ volume WRITE setVolume)
    Q_PROPERTY(qlonglong Position READ position)
    Q_PROPERTY(double Rate READ rate)
    Q_PROPERTY(double MinimumRate READ rate)
    Q_PROPERTY(double MaximumRate READ rate)
    Q_PROPERTY(bool CanPlay READ yes CONSTANT)
    Q_PROPERTY(bool CanPause READ canPause)
    Q_PROPERTY(bool CanGoNext READ yes CONSTANT)
    Q_PROPERTY(bool CanGoPrevious READ yes CONSTANT)
    Q_PROPERTY(bool CanControl READ yes CONSTANT)
    Q_PROPERTY(bool CanSeek READ canSeek)
  public:
    explicit MediaPlayer(Desktop *owner) : QDBusAbstractAdaptor(owner), desktop(owner) {
        connect(owner, &Desktop::playbackChanged, this, &MediaPlayer::update);
        connect(owner, &Desktop::timelineChanged, this, [this](int pos, int end) {
            const bool seekable = canSeek();
            cursor = qint64(pos) * 1000;
            duration = qint64(end) * 1000;
            if (seekable != canSeek())
                publish({{"CanSeek", canSeek()}});
            if (seekPending) {
                seekPending = false;
                emit Seeked(cursor);
            }
        });
    }

    bool yes() const { return true; }
    bool canPause() const { return transport != "Stopped"; }
    bool canSeek() const { return canPause() && duration > 0; }
    QString status() const { return transport; }
    double volume() const { return gain; }
    double rate() const { return playbackRate; }
    qlonglong position() const { return cursor; }
    QVariantMap metadata() const {
        if (!canPause() || station.isEmpty())
            return {};
        // Live streams have no fixed length. Never publish a stream URL,
        // program title or score to the desktop or lock screen.
        return {{"mpris:trackid", QVariant::fromValue(track)}, {"xesam:title", station}};
    }
    void setVolume(double value) {
        if (std::isfinite(value))
            emit desktop->volumeRequested(qBound(0., value, 1.));
    }
  public slots:
    void PlayPause() { emit desktop->command("toggle"); }
    void Play() { emit desktop->command("play"); }
    void Pause() { emit desktop->command("pause"); }
    void Stop() { emit desktop->command("stop"); }
    void Next() { emit desktop->command("next"); }
    void Previous() { emit desktop->command("previous"); }
    void Seek(qlonglong offset) {
        if (canSeek()) {
            seekPending = true;
            emit desktop->seekRequested(qBound(-cursor, offset, duration - cursor) / 1e6);
        }
    }
    void SetPosition(const QDBusObjectPath &id, qlonglong target) {
        if (id == track && target >= 0 && target <= duration)
            Seek(target - cursor);
    }
  signals:
    void Seeked(qlonglong position);
  private:
    void update(const QString &name, const QString &state, double volume, bool newSource, double speed) {
        QVariantMap changes;
        const bool active = canPause();
        const bool seekable = canSeek();
        if (state != transport) {
            transport = state;
            changes.insert("PlaybackStatus", state);
        }
        if (active != canPause())
            changes.insert("CanPause", canPause());
        // Different recordings share a redacted title. Never accept a seek
        // intended for the previous recording or expose a library ID on D-Bus.
        if (newSource || name != station || active != canPause()) {
            station = name;
            track = QDBusObjectPath("/org/mpris/MediaPlayer2/track/t" +
                                    QUuid::createUuid().toString(QUuid::Id128));
            changes.insert("Metadata", metadata());
            seekPending = false;
        }
        if (speed != playbackRate) {
            playbackRate = speed;
            changes.insert("Rate", speed);
            changes.insert("MinimumRate", speed);
            changes.insert("MaximumRate", speed);
        }
        if (seekable != canSeek())
            changes.insert("CanSeek", canSeek());
        if (volume != gain) {
            gain = volume;
            changes.insert("Volume", gain);
        }
        if (!changes.isEmpty())
            publish(changes);
    }
    void publish(const QVariantMap &changes) {
        auto message = QDBusMessage::createSignal(path, "org.freedesktop.DBus.Properties",
                                                 "PropertiesChanged");
        message << QStringLiteral("org.mpris.MediaPlayer2.Player") << changes << QStringList{};
        QDBusConnection::sessionBus().send(message);
    }
    Desktop *desktop;
    QString station;
    QString transport = "Stopped";
    QDBusObjectPath track;
    double gain = 0.68;
    double playbackRate = 1.;
    qlonglong duration = 0, cursor = 0;
    bool seekPending = false;
};
} // namespace

void attachMediaControls(Desktop *desktop) {
    auto bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return;
    auto *root = new MediaRoot(desktop);
    auto *player = new MediaPlayer(desktop);
    const bool exported = bus.registerObject(path, desktop, QDBusConnection::ExportAdaptors);
    if (!exported || !bus.registerService(service)) {
        if (exported)
            bus.unregisterObject(path);
        delete player;
        delete root;
        return;
    }
    const auto runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (QDir::isAbsolutePath(runtime) && runtime == QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation)) {
        desktop->radioPanel = new PanelChannel(runtime + "/a-sports-radio-v1", desktop);
        desktop->scoresPanel = new PanelChannel(runtime + "/a-sports-scores-v1", desktop);
    }
    QObject::connect(desktop, &QObject::destroyed, [bus]() mutable {
        bus.unregisterService(service);
        bus.unregisterObject(path);
    });
}

#include "mpris.moc"

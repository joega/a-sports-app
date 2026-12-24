#include "desktop.h"
#include "alertdelivery.h"
#include <QApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QKeyEvent>
#include <QLocalServer>
#include <QLocalSocket>
#include <QStandardPaths>
#ifdef SPORTS_MPRIS
#include <QDBusConnection>
#include <QDBusServiceWatcher>
void attachMediaControls(Desktop *desktop);
#endif

#ifdef SPORTS_NATIVE_MEDIA
void attachNativeMedia(Desktop *desktop);
#endif

Desktop::Desktop(QObject *parent) : QObject(parent) {
    mediaClock.start();
#ifdef SPORTS_NATIVE_MEDIA
    attachNativeMedia(this);
#endif
    qApp->installEventFilter(this);
    tray.setIcon(QApplication::windowIcon());
    auto action = [this](const QString &label, const QString &name) {
        return menu.addAction(label, this, [this, name] { emit command(name); });
    };
    action(tr("Show A Sports App"), "show");
    action(tr("Hide window"), "hide");
    action(tr("Toggle ticker"), "ticker");
    action(tr("Pause or resume ticker"), "pauseTicker");
    menu.addSeparator();
    toggle = action(tr("Play"), "toggle");
    stop = action(tr("Stop"), "stop");
    action(tr("Previous station"), "previous");
    action(tr("Next station"), "next");
    menu.addSeparator();
    action(tr("Quit A Sports App"), "quit");
    tray.setContextMenu(&menu);
    connect(&tray, &QSystemTrayIcon::activated, this, [this](auto reason) {
        if (reason == QSystemTrayIcon::Trigger || reason == QSystemTrayIcon::DoubleClick)
            emit command("show");
    });
    delivery = new AlertDelivery(&tray, this);
    connect(delivery, &AlertDelivery::openGame, this, &Desktop::openGame);
    connect(delivery, &AlertDelivery::reminderAction, this, &Desktop::reminderAction);
    connect(delivery, &AlertDelivery::fallback, this, &Desktop::fallback);

    // Like Sportray, recheck availability after a Linux host restart and
    // application focus changes. Qt provides no tray availability signal.
#ifdef SPORTS_MPRIS
    auto *watcher = new QDBusServiceWatcher("org.kde.StatusNotifierWatcher",
        QDBusConnection::sessionBus(), QDBusServiceWatcher::WatchForOwnerChange, this);
    connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged,
            this, &Desktop::refreshAvailability, Qt::QueuedConnection);
    attachMediaControls(this);
#endif
    connect(qApp, &QGuiApplication::applicationStateChanged, this, &Desktop::refreshAvailability);
    setPlayback({}, "idle", 0.68);
    refreshAvailability();
}

void Desktop::refreshAvailability() {
    const bool supported = QSystemTrayIcon::isSystemTrayAvailable();
    if (supported != available()) {
        tray.setVisible(supported);
        emit availableChanged();
    }
}

void Desktop::setPlayback(const QString &station, const QString &state, double volume,
                          const QString &sourceKey, double rate, bool controlsAllowed) {
    const QString status = state == "paused" ? "Paused"
        : state == "idle" || state == "error" || state.isEmpty() ? "Stopped" : "Playing";
    const bool newSource = sourceKey != currentSource;
    const bool active = controlsAllowed && !station.isEmpty() && (state == "playing" || state == "paused");
    const bool nativeChanged = active != nativeActive || (active && (newSource || station != currentStation
        || status != currentStatus || rate != currentRate));
    if (!nativeChanged && !newSource && station == currentStation && currentStatus == status && currentVolume == volume && currentRate == rate)
        return;
    if (newSource || nativeActive != active)
        mediaKeys = {};
    nativeActive = active;
    currentSource = sourceKey;
    currentRate = rate;
    currentStation = station;
    currentStatus = status;
    currentVolume = volume;
    tray.setToolTip(status == "Stopped" || station.isEmpty() ? tr("A Sports App")
                                                             : tr("A Sports App · %1").arg(station));
    toggle->setText(status == "Playing" ? tr("Pause") : tr("Play"));
    stop->setEnabled(status != "Stopped");
    if (nativeChanged) {
        const bool saved = sourceKey.startsWith("recording/") || sourceKey.startsWith("clip/");
        const QString title = !active ? QString() : saved ? tr("Saved audio") : station;
        emit nativePlaybackChanged(title, saved, active && state == "playing" ? (saved ? rate : 1.) : 0., newSource);
    }
    emit playbackChanged(station, status, volume, newSource, rate);
}

void Desktop::setTimeline(int positionMs, int durationMs) {
    emit timelineChanged(positionMs, durationMs);
}

void Desktop::sendAlert(const QString &title, const QString &body, const QString &gameId,
                        const QString &day, const QString &type, bool banner, bool listen, bool record) {
    delivery->send({title, body, gameId, day, type, 0, banner, listen, record});
}

void Desktop::clearAlerts() {
    delivery->clear();
}

void Desktop::mediaCommand(const QString &action, bool system) {
    if ((!system || nativeActive) && mediaKeys.accept(action, system, mediaClock.elapsed()))
        emit command(action);
}

bool Desktop::eventFilter(QObject *, QEvent *event) {
    if (event->type() != QEvent::KeyPress)
        return false;
    auto *key = static_cast<QKeyEvent *>(event);
    QString action;
    switch (key->key()) {
    case Qt::Key_MediaTogglePlayPause: action = "toggle"; break;
    case Qt::Key_MediaPlay: action = "play"; break;
    case Qt::Key_MediaPause: action = "pause"; break;
    case Qt::Key_MediaStop: action = "stop"; break;
    case Qt::Key_MediaNext: action = "next"; break;
    case Qt::Key_MediaPrevious: action = "previous"; break;
    case Qt::Key_AudioRewind:
    case Qt::Key_AudioForward:
        emit seekRequested(key->key() == Qt::Key_AudioRewind ? -10 : 10);
        return true;
    default: return false;
    }
    if (!key->isAutoRepeat())
        mediaCommand(action, false);
    return true;
}

namespace {
QString activationName(const QString &directory) {
    const auto profile = QDir(directory).canonicalPath();
    if (directory.isEmpty() || profile.isEmpty())
        return {};
    const auto id = QCryptographicHash::hash(profile.toUtf8(), QCryptographicHash::Sha256);
    const auto name = "a-sports-app-" + QString::fromLatin1(id.toHex().left(32));
#ifdef Q_OS_WIN
    return name;
#else
    const auto runtime = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    return runtime.isEmpty() ? QString() : QDir(runtime).filePath(name);
#endif
}
} // namespace

// Only the profile lock owner may remove a stale socket. A connection has
// exactly one meaning, so other processes cannot inject playback commands.
bool Desktop::listenForActivation(const QString &directory) {
    const QString name = activationName(directory);
    if (name.isEmpty())
        return false;
    auto *server = new QLocalServer(this);
    server->setSocketOptions(QLocalServer::UserAccessOption);
    connect(server, &QLocalServer::newConnection, this, [this, server] {
        while (auto *peer = server->nextPendingConnection()) {
            emit command("show");
            connect(peer, &QLocalSocket::disconnected, peer, &QObject::deleteLater);
            peer->write("shown\n");
            peer->disconnectFromServer();
        }
    });
    if (server->listen(name))
        return true;
    return server->serverError() == QAbstractSocket::AddressInUseError &&
           QLocalServer::removeServer(name) && server->listen(name);
}

bool Desktop::activateExisting(const QString &directory) {
    const QString name = activationName(directory);
    if (name.isEmpty())
        return false;
    QLocalSocket socket;
    socket.setReadBufferSize(32);
    socket.connectToServer(name);
    return socket.waitForConnected(500) && socket.waitForReadyRead(2000)
        && socket.readLine() == "shown\n";
}

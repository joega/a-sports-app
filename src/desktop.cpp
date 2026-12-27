#include "desktop.h"
#include "alertdelivery.h"
#include <QApplication>
#include <QCryptographicHash>
#include <QCursor>
#include <QDir>
#include <QKeyEvent>
#include <QLocalServer>
#include <QLocalSocket>
#include <QProcess>
#include <QRegularExpression>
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
    menu.setObjectName("sportsTray");
    toggle = action(tr("Play"), "toggle");
    stop = action(tr("Stop"), "stop");
    stations = menu.addMenu(tr("Change station"));
    stations->setObjectName("stationMenu");
    stations->setEnabled(false);
    volumeMenu = menu.addMenu(tr("Volume"));
    mute = volumeMenu->addAction(tr("Mute"), this, [this] { emit command("mute"); });
    volumeMenu->addAction(tr("Louder"), this, [this] { emit command("louder"); });
    volumeMenu->addAction(tr("Quieter"), this, [this] { emit command("quieter"); });
    action(tr("Previous station"), "previous");
    action(tr("Next station"), "next");
    menu.addSeparator();
    following = menu.addMenu(tr("Following"));
    following->setObjectName("followingMenu");
    following->setEnabled(false);
    action(tr("Toggle ticker"), "ticker");
    action(tr("Pause or resume ticker"), "pauseTicker");
    menu.addSeparator();
    action(tr("Show A Sports App"), "show");
    action(tr("Hide window"), "hide");
    action(tr("Quit A Sports App"), "quit");
    tray.setContextMenu(&menu);
    connect(&tray, &QSystemTrayIcon::activated, this, [this](auto reason) {
        if (reason == QSystemTrayIcon::Trigger)
            openControls();
        else if (reason == QSystemTrayIcon::MiddleClick && transportAllowed)
            emit command("toggle");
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

void Desktop::openControls() {
#ifdef SPORTS_MPRIS
    // Delegate monitor selection to Omarchy. A disconnected widget must
    // never swallow the only route back to an otherwise hidden session.
    if (qEnvironmentVariableIsSet("OMARCHY_PATH")) {
        const auto connected = [](QObject *p) { return p && p->property("connected").toBool(); };
        const QString id = connected(radioPanel) ? "io.github.joega.asportsapp"
            : connected(scoresPanel) ? "io.github.joega.asportsappscores" : "";
        if (!id.isEmpty() && QProcess::startDetached("/usr/bin/omarchy-shell", {"shell", "toggle", id, "{}"}))
            return;
    }
#endif
#ifndef Q_OS_MACOS
    // Cocoa displays the assigned status menu itself on primary click.
    if (!menu.isVisible())
        menu.popup(QCursor::pos());
#endif
}

static QString menuLabel(QString text) {
    // QAction interprets '&' as a mnemonic and tabs as shortcut delimiters.
    static const QRegularExpression unsafe(QStringLiteral("[\\x00-\\x1f\\x7f-\\x9f\\x{202a}-\\x{202e}\\x{2066}-\\x{2069}]"));
    return text.left(120).replace(unsafe, " ").simplified().replace("&", "&&");
}

void Desktop::setStations(const QVariantList &rows) {
    stationActions.clear();
    // Own and retire submenus explicitly. QMenu::clear only removes actions.
    qDeleteAll(stations->findChildren<QMenu *>(QString(), Qt::FindDirectChildrenOnly));
    stations->clear();
    auto add = [this](QMenu *parent, const QVariantMap &row) {
        const auto id = row.value("id").toString();
        const auto label = menuLabel(row.value("name").toString());
        if (id.isEmpty() || label.isEmpty())
            return;
        auto *entry = parent->addAction(label);
        connect(entry, &QAction::triggered, this, [this, id, entry] {
            // Only the session can confirm a change, including a reselect.
            entry->setChecked(id == currentSource);
            if (transportAllowed)
                emit stationRequested(id);
        });
        entry->setData(id);
        entry->setCheckable(true);
        entry->setChecked(id == currentSource);
        stationActions.append(entry);
    };
    for (const auto &row : rows) {
        if (row.toMap().value("favorite").toBool() && stationActions.size() < 8)
            add(stations, row.toMap());
    }
    if (!stationActions.isEmpty())
        stations->addSeparator();
    QMap<QString, QMenu *> groups;
    for (const auto &entry : rows) {
        const auto row = entry.toMap();
        const auto name = menuLabel(row.value("name").toString()).toUpper();
        if (name.isEmpty())
            continue;
        const auto range = !name.front().isLetter() ? tr("0–9 and symbols")
            : name.front() < 'G' ? tr("A–F") : name.front() < 'M' ? tr("G–L")
            : name.front() < 'T' ? tr("M–S") : tr("T–Z");
        auto *&group = groups[range];
        if (!group)
            group = stations->addMenu(range);
        add(group, row);
    }
    stations->setEnabled(transportAllowed && !stationActions.isEmpty());
}

void Desktop::setFollowing(const QStringList &lines) {
    if (scoreLines == lines)
        return;
    scoreLines = lines;
    following->clear();
    for (const auto &line : lines)
        following->addAction(menuLabel(line))->setEnabled(false);
    following->setEnabled(!lines.isEmpty());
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
    if (!nativeChanged && !newSource && station == currentStation && currentStatus == status && currentVolume == volume && currentRate == rate && transportAllowed == controlsAllowed)
        return;
    if (newSource || nativeActive != active)
        mediaKeys = {};
    nativeActive = active;
    currentSource = sourceKey;
    currentRate = rate;
    currentStation = station;
    currentStatus = status;
    currentVolume = volume;
    transportAllowed = controlsAllowed;
    if (newSource)
        for (auto *entry : stationActions)
            entry->setChecked(entry->data().toString() == sourceKey);
    tray.setToolTip(status == "Stopped" || station.isEmpty() ? tr("A Sports App")
                                                             : tr("A Sports App · %1").arg(station));
    const auto verb = status == "Playing" ? tr("Pause") : tr("Play");
    toggle->setText(station.isEmpty() ? verb : tr("%1 · %2").arg(verb, menuLabel(station)));
    toggle->setEnabled(controlsAllowed);
    stop->setEnabled(controlsAllowed && status != "Stopped");
    stations->setEnabled(controlsAllowed && !stationActions.isEmpty());
    volumeMenu->setTitle(tr("Volume · %1%").arg(qRound(volume * 100)));
    mute->setText(volume > 0 ? tr("Mute") : tr("Unmute"));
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

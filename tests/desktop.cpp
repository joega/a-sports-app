#include "desktop.h"
#include "nowplaying.h"
#include "alertdelivery.h"
#include <QApplication>
#include <QDesktopServices>
#include <QtTest>
#ifdef SPORTS_TEST_MPRIS
#include "panelchannel.h"
#include <QLocalSocket>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDBusArgument>

class Notifications final : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.Notifications")
  public:
    QStringList bodies, keys;
    QList<QStringList> buttons;
    QString clickDuringNotify;
    bool cancel = false;
  public slots:
    uint Notify(QString, uint, QString, QString, QString body, QStringList actions, QVariantMap, int) {
        bodies.append(body);
        keys.append(actions.value(2));
        buttons.append(actions);
        if (!clickDuringNotify.isEmpty()) {
            const auto index = actions.indexOf(clickDuringNotify);
            if (index > 0)
                emit ActionInvoked(bodies.size(), actions.at(index - 1));
        }
        if (cancel) {
            emit cancelDelivery();
            return 0;
        }
        return bodies.size();
    }
  signals:
    void ActionInvoked(uint id, QString action);
    void NotificationClosed(uint id, uint reason);
    void cancelDelivery();
};

class FilePortal final : public QObject {
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.portal.FileChooser")
  public:
    QVariantMap options;
    QString method;
    QStringList uris;
    uint response = 0;
    bool legacyHandle = false;
  public slots:
    QDBusObjectPath OpenFile(QString, QString, const QVariantMap &opts) {
        return answer("OpenFile", opts);
    }
    QDBusObjectPath SaveFile(QString, QString, const QVariantMap &opts) {
        return answer("SaveFile", opts);
    }
  private:
    QDBusObjectPath answer(const QString &action, const QVariantMap &opts) {
        method = action;
        options = opts;
        auto bus = QDBusConnection::sessionBus();
        const auto sender = bus.baseService().mid(1).replace('.', '_');
        const QString path = "/org/freedesktop/portal/desktop/request/" + sender + "/"
            + (legacyHandle ? QString("legacy") : opts.value("handle_token").toString());
        auto signal = QDBusMessage::createSignal(path, "org.freedesktop.portal.Request", "Response");
        signal << response << QVariantMap{{"uris", uris}};
        if (legacyHandle)
            QTimer::singleShot(100, this, [bus, signal] { bus.send(signal); });
        else
            bus.send(signal); // Respond before returning the handle.
        return QDBusObjectPath(path);
    }
};
#endif

class UrlReceiver : public QObject {
    Q_OBJECT
  public:
    QUrl opened;
  public slots:
    void capture(const QUrl &url) { opened = url; }
};

class DesktopTests : public QObject {
    Q_OBJECT
  private slots:
    void trayControls() {
        Desktop desktop;
        QSignalSpy commands(&desktop, &Desktop::command);
        QSignalSpy selection(&desktop, &Desktop::stationRequested);
        QMenu *menu = nullptr;
        for (auto *widget : QApplication::topLevelWidgets())
            if (widget->objectName() == "sportsTray")
                menu = qobject_cast<QMenu *>(widget);
        QVERIFY(menu);
        auto *stations = menu->findChild<QMenu *>("stationMenu");
        auto *scores = menu->findChild<QMenu *>("followingMenu");
        QVERIFY(stations && scores);
        const QVariantMap station{{"id", "fixture"}, {"name", "Test & Sports\tCtrl+Q"}, {"favorite", true}};
        desktop.setStations({station});
        desktop.setPlayback("Test & Sports", "playing", .5, "fixture");
        auto *entry = stations->actions().first();
        QCOMPARE(entry->text(), "Test && Sports Ctrl+Q");
        QVERIFY(entry->isChecked());
        entry->trigger();
        QCOMPARE(selection.takeFirst().at(0).toString(), "fixture");
        menu->actions().first()->trigger();
        QCOMPARE(commands.takeFirst().at(0).toString(), "toggle");
        desktop.setPlayback("Test & Sports", "playing", .5, "fixture", 1, false);
        QVERIFY(!stations->isEnabled());
        QVERIFY(!menu->actions().first()->isEnabled());
        entry->trigger();
        QVERIFY(selection.isEmpty());
        desktop.setStations({});
        QVERIFY(stations->actions().isEmpty());
        desktop.setFollowing({"ABC 1 – 2 XYZ"});
        desktop.setFollowing({"Scores hidden"});
        QCOMPARE(scores->actions().size(), 1);
        QCOMPARE(scores->actions().first()->text(), "Scores hidden");
        QVERIFY(commands.isEmpty());
    }

    void privateDiagnostics() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        Desktop desktop;
        const auto path = dir.filePath("report.txt");
        QVERIFY(!desktop.saveDiagnostics(path, {}));
        const QString secret = "PRIVATE station 5-1 /home/private https://user:password@example.org";
        QVariantMap snapshot{{"revision", 4}, {"available", true}, {"loginEnabled", true},
            {"schedulerReadiness", secret}, {"sleepProtection", secret}, {"error", secret},
            {"settings", QVariantMap{{"folder", secret}, {"storageCapBytes", 100}}},
            {"metadata", QVariantMap{{"writable", true}, {"error", secret}}},
            {"recordings", QVariantList{secret}}, {"usedBytes", 105}};
        const auto preview = desktop.previewDiagnostics(true, secret, false, snapshot);
        QVERIFY(!preview.contains("PRIVATE"));
        QVERIFY(!preview.contains("/home"));
        QVERIFY(!preview.contains("password"));
        QVERIFY(preview.contains("Playback: Unknown"));
        QVERIFY(preview.contains("Scheduler: Unknown"));
        QVERIFY(preview.contains("Sleep protection: Unknown"));
        QVERIFY(preview.contains("Login service"));
        QVERIFY(preview.contains("Cap reached"));
        QVERIFY(preview.contains("Check backup"));
        QVERIFY(!desktop.saveDiagnostics(path, preview + secret));
        QVERIFY(!desktop.saveDiagnostics("relative.txt", preview));
        QVERIFY(!desktop.saveDiagnostics(dir.filePath("report.json"), preview));
        QVERIFY(!desktop.saveDiagnostics(path + QChar::Null + ".txt", preview));
        QVERIFY(desktop.saveDiagnostics(path, preview));
        const auto fresh = desktop.previewDiagnostics(false, "playing", false, snapshot);
        QVERIFY(fresh.contains("Disconnected"));
        QVERIFY(!fresh.contains("Playing"));
        QVERIFY(!desktop.saveDiagnostics(dir.filePath("stale.txt"), preview));
        QVERIFY(!desktop.saveDiagnostics(path, fresh));
        QFile file(path);
        QVERIFY(file.open(QIODevice::ReadOnly));
        QCOMPARE(file.readAll(), preview.toUtf8());
#ifdef Q_OS_UNIX
        QVERIFY(!(file.permissions() & (QFile::ReadGroup | QFile::WriteGroup | QFile::ReadOther | QFile::WriteOther)));
        const auto link = dir.filePath("alias.txt");
        QVERIFY(QFile::link(dir.filePath("missing.txt"), link));
        QVERIFY(!desktop.saveDiagnostics(link, fresh));
        QVERIFY(!QFile::exists(dir.filePath("missing.txt")));
#endif
    }
    void deliveryPolicy() {
        AlertQueue queue;
        auto &pending = queue.pending;
        auto add = [&](QString game, QString type, QString day = "20261219") {
            queue.enqueue({"Sports", "message", game, day, type}, 1000);
        };
        add("a", "pregame-reminder");
        add("a", "game-start");
        add("a", "score-change");
        add("a", "score-change");
        QCOMPARE(pending.size(), 2);
        QCOMPARE(pending.first().type, "game-start");
        add("a", "game-final");
        add("a", "score-change");
        add("a", "game-start", "20261220");
        QCOMPARE(pending.size(), 2);
        QCOMPARE(pending.first().type, "game-final");
        for (int i = 0; i < 20; ++i)
            add(QString::number(i), "score-change");
        QCOMPARE(pending.size(), 16);
        QCOMPARE(pending.first().gameId, "a");
        for (int i = 0; i < 15; ++i)
            add(QString::number(i), "game-final");
        add("b", "preview");
        QCOMPARE(pending.size(), 16);
        for (const auto &alert : pending)
            QCOMPARE(alert.type, "game-final");
        queue.prune(121000);
        QVERIFY(pending.isEmpty());
        add("b", "preview");
        queue.prune(999);
        QVERIFY(pending.isEmpty());
    }
    void reveal() {
        Desktop desktop;
        QSignalSpy errors(&desktop, &Desktop::pathError);
        desktop.choosePath("unknown", {});
        QCOMPARE(errors.size(), 1);
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        QFile audio(dir.filePath("Post game #2.opus"));
        QVERIFY(audio.open(QIODevice::WriteOnly));
        audio.close();
        UrlReceiver receiver;
        QDesktopServices::setUrlHandler("file", &receiver, "capture");
        const auto cleanup = qScopeGuard([] { QDesktopServices::unsetUrlHandler("file"); });
        QVERIFY(!desktop.reveal("relative.opus"));
        QVERIFY(!desktop.reveal(dir.path()));
        QVERIFY(!desktop.reveal(dir.filePath("missing.opus")));
        QVERIFY(receiver.opened.isEmpty());
        QVERIFY(desktop.reveal(audio.fileName()));
        QCOMPARE(receiver.opened, QUrl::fromLocalFile(dir.path()));
    }
    void activation() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        QVERIFY(!Desktop::activateExisting(dir.path()));
        Desktop desktop;
        QVERIFY(desktop.listenForActivation(dir.path()));
        QSignalSpy commands(&desktop, &Desktop::command);
        QProcess child;
        child.start(QCoreApplication::applicationFilePath(), {"--activate", dir.path()});
        QTRY_COMPARE(commands.size(), 1);
        QCOMPARE(commands.first().at(0).toString(), "show");
        QTRY_COMPARE(child.state(), QProcess::NotRunning);
        QCOMPARE(child.exitCode(), 0);
        QCOMPARE(commands.size(), 1);
    }
    void hotkeys() {
        WindowsMediaKeys keys;
        QList<int> acquired, released;
        auto update = [&](bool active) {
            keys.update(active, [&](int slot, unsigned key) {
                acquired << slot;
                return key != 0xb1; // Previous belongs to another application.
            }, [&](int slot) { released << slot; });
        };
        const auto id = WindowsMediaKeys::firstId;
        QVERIFY(!keys.hotkey(id, 0xb0));
        update(true);
        update(true);
        QCOMPARE(acquired.size(), 4);
        QCOMPARE(QByteArray(keys.hotkey(id, 0xb0)), "next");
        QVERIFY(!keys.hotkey(id + 1, 0xb1));
        QVERIFY(!keys.hotkey(id + 3, 0xb0));
        QVERIFY(!keys.hotkey(id - 1, 0xb0));
        QVERIFY(!keys.hotkey(id + 4, 0xb4));
        QCOMPARE(QByteArray(keys.hotkey(id + 2, 0xb2)), "stop");
        QCOMPARE(QByteArray(keys.hotkey(id + 3, 0xb3)), "toggle");
        update(false);
        update(false);
        QCOMPARE(released, QList<int>({id, id + 2, id + 3}));
        QVERIFY(!keys.hotkey(id, 0xb0));
        update(true);
        QCOMPARE(acquired.size(), 8);
        update(false);
        QCOMPARE(QByteArray(WindowsMediaKeys::appCommand(0x800c)), "previous");
        QCOMPARE(QByteArray(WindowsMediaKeys::appCommand(46)), "play");
        QCOMPARE(QByteArray(WindowsMediaKeys::appCommand(47)), "pause");
        for (unsigned command : {8, 9, 10, 15})
            QVERIFY(!WindowsMediaKeys::appCommand(command));
        MediaKeyPair pair;
        QVERIFY(pair.accept("toggle", true, 0));
        QVERIFY(!pair.accept("toggle", false, 99));
        QVERIFY(pair.accept("toggle", false, 100));
        QVERIFY(pair.accept("toggle", false, 101));
        QVERIFY(!pair.accept("toggle", true, 102));
        QVERIFY(pair.accept("next", true, 103));
        QVERIFY(pair.accept("previous", false, 104));
        QVERIFY(pair.accept("previous", true, 204));
    }
    void nowPlaying() {
        NowPlaying state;
        state.playback("Radio", false, 1., true, 0);
        QVERIFY(!state.timeline(400, 5000, 400));
        QCOMPARE(state.duration, 0);
        state.playback("Saved audio", true, 1.5, true, 500);
        QVERIFY(state.timeline(0, 10000, 500));
        QVERIFY(!state.timeline(1500, 10000, 1500));
        QVERIFY(state.timeline(6000, 10000, 1550)); // seek
        state.playback("Saved audio", true, 0., false, 1550);
        QCOMPARE(state.position, 6000);
        QVERIFY(!state.timeline(6000, 11000, 2000)); // growing recording
        QVERIFY(state.timeline(6000, 16000, 6550));
        QVERIFY(state.timeline(19000, 16000, 6600));
        QCOMPARE(state.position, 16000);
        state.playback("Saved audio", true, 1., true, 6700);
        QCOMPARE(state.duration, 0);
        QCOMPARE(state.position, 0);
        state.playback({}, true, 0., false, 6800);
        QVERIFY(!state.timeline(500, 1000, 7000));
        QVERIFY(!state.saved);
    }
    void nativeSession() {
        Desktop desktop;
        QSignalSpy changes(&desktop, &Desktop::nativePlaybackChanged);
        QSignalSpy commands(&desktop, &Desktop::command);
        desktop.mediaCommand("next", true);
        desktop.setPlayback("Test station", "connecting", .5, "test");
        QCOMPARE(changes.size(), 0);
        QCOMPARE(commands.size(), 0);
        desktop.setPlayback("Test station", "playing", .5, "test");
        QCOMPARE(changes.size(), 1);
        QCOMPARE(changes.last().at(0).toString(), "Test station");
        desktop.setPlayback("Test station", "playing", .8, "test");
        QCOMPARE(changes.size(), 1);
        desktop.mediaCommand("next", true);
        QCOMPARE(commands.size(), 1);
        desktop.setPlayback("Test station", "paused", .8, "test");
        QCOMPARE(changes.last().at(2).toDouble(), 0.);
        desktop.setPlayback("Private title", "playing", .8, "recording/private-id", 1.5);
        QCOMPARE(changes.last().at(0).toString(), "Saved audio");
        QVERIFY(changes.last().at(1).toBool());
        QCOMPARE(changes.last().at(2).toDouble(), 1.5);
        desktop.setPlayback("Private title", "playing", .8, "recording/private-id", 1.5, false);
        QVERIFY(changes.last().at(0).toString().isEmpty());
        desktop.mediaCommand("stop", true);
        QCOMPARE(commands.size(), 1);
        desktop.setPlayback("Private title", "playing", .8, "clip/another", 1.);
        QCOMPARE(changes.last().at(0).toString(), "Saved audio");
        desktop.setPlayback("Station", "error", .8);
        QVERIFY(changes.last().at(0).toString().isEmpty());
        desktop.setPlayback("Station", "idle", .8);
        QCOMPARE(changes.size(), 6);
    }
    void keys() {
        Desktop desktop;
        QWidget window;
        QSignalSpy commands(&desktop, &Desktop::command);
        QSignalSpy seek(&desktop, &Desktop::seekRequested);
        for (auto key : {Qt::Key_MediaTogglePlayPause, Qt::Key_MediaNext,
                         Qt::Key_AudioRewind, Qt::Key_A}) {
            QKeyEvent press(QEvent::KeyPress, key, Qt::NoModifier);
            QCoreApplication::sendEvent(&window, &press);
        }
        QCOMPARE(commands.size(), 2);
        QCOMPARE(commands.first().at(0).toString(), "toggle");
        QCOMPARE(commands.last().at(0).toString(), "next");
        QCOMPARE(seek.size(), 1);
        QCOMPARE(seek.first().at(0).toDouble(), -10.);
    }
    void queuedBanners() {
        Desktop desktop;
        QSignalSpy fallback(&desktop, &Desktop::fallback);
        desktop.sendAlert("Sports", "early", "a", "20261219", "score-change", true);
        desktop.sendAlert("Sports", "final", "b", "20261219", "game-final", true);
        QTRY_COMPARE(fallback.size(), 1);
        QCOMPARE(fallback.first(), QVariantList({"b", "20261219", "final", "game-final"}));
        desktop.clearAlerts();
        desktop.sendAlert("Sports", "new", "c", "20261220", "game-start", true);
        QTRY_COMPARE(fallback.size(), 2);
        QCOMPARE(fallback.last(), QVariantList({"c", "20261220", "new", "game-start"}));
    }
    void reminderBanner() {
        Desktop desktop;
        QSignalSpy fallback(&desktop, &Desktop::fallback);
        desktop.sendAlert("Sports", "soon", "a", "20261219", "pregame-reminder", true, true, true);
        QTRY_COMPARE(fallback.size(), 1);
        QCOMPARE(fallback.first(), QVariantList({"a", "20261219", "soon", "pregame-reminder"}));
    }
    void deliveryFallback() {
        Desktop desktop;
        QSignalSpy fallback(&desktop, &Desktop::fallback);
        desktop.sendAlert("Sports", "test", "a", "20261219", "preview");
        QTRY_COMPARE(fallback.size(), 1);
        QCOMPARE(fallback.first(), QVariantList({"a", "20261219", "test", "preview"}));
    }
#ifdef SPORTS_TEST_MPRIS
    void notifications() {
        auto bus = QDBusConnection::sessionBus();
        Notifications daemon;
        constexpr auto name = "org.freedesktop.Notifications";
        constexpr auto object = "/org/freedesktop/Notifications";
        QVERIFY(bus.registerService(name));
        QVERIFY(bus.registerObject(object, &daemon, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals));
        const auto cleanup = qScopeGuard([&] {
            bus.unregisterObject(object);
            bus.unregisterService(name);
        });
        Desktop desktop;
        QSignalSpy opened(&desktop, &Desktop::openGame);
        QSignalSpy fallback(&desktop, &Desktop::fallback);
        desktop.sendAlert("Sports", "old", "a", "20261219", "score-change");
        desktop.sendAlert("Sports", "<new>", "a", "20261219", "score-change");
        desktop.sendAlert("Sports", "final", "b", "20261218", "game-final");
        desktop.sendAlert("Sports", "third", "c", "20261219", "game-start");
        QTRY_COMPARE(daemon.bodies.size(), 3);
        QCOMPARE(daemon.bodies, QStringList({"final", "&lt;new&gt;", "third"}));
        QVERIFY(!daemon.keys.first().isEmpty());
        emit daemon.ActionInvoked(1, daemon.keys.at(1));
        emit daemon.ActionInvoked(2, daemon.keys.at(1));
        emit daemon.ActionInvoked(2, "default");
        emit daemon.NotificationClosed(3, 2);
        emit daemon.ActionInvoked(3, "default");
        emit daemon.ActionInvoked(1, "default");
        QTRY_COMPARE(opened.size(), 2);
        QCOMPARE(opened.first(), QVariantList({"a", "20261219"}));
        QCOMPARE(opened.last(), QVariantList({"b", "20261218"}));
        daemon.cancel = true;
        connect(&daemon, &Notifications::cancelDelivery, &desktop, &Desktop::clearAlerts);
        desktop.sendAlert("Sports", "in flight", "a", "20261219", "game-start");
        desktop.sendAlert("Sports", "protected", "b", "20261219", "score-change");
        QTRY_COMPARE(daemon.bodies.size(), 4);
        daemon.cancel = false;
        desktop.sendAlert("Sports", "fresh", "b", "20261219", "score-change");
        QTRY_COMPARE(daemon.bodies.size(), 5);
        QCOMPARE(daemon.bodies.last(), "fresh");
        QVERIFY(fallback.isEmpty());
    }
    void reminderButtons() {
        auto bus = QDBusConnection::sessionBus();
        Notifications daemon;
        constexpr auto name = "org.freedesktop.Notifications";
        constexpr auto object = "/org/freedesktop/Notifications";
        QVERIFY(bus.registerService(name));
        QVERIFY(bus.registerObject(object, &daemon, QDBusConnection::ExportAllSlots | QDBusConnection::ExportAllSignals));
        const auto cleanup = qScopeGuard([&] {
            bus.unregisterObject(object);
            bus.unregisterService(name);
        });

        Desktop desktop;
        QSignalSpy reminders(&desktop, &Desktop::reminderAction);
        QSignalSpy opened(&desktop, &Desktop::openGame);
        const auto remind = [&](const QString &game, bool listen, bool record) {
            desktop.sendAlert("Sports", "soon", game, "20261219", "pregame-reminder", false, listen, record);
        };
        daemon.clickDuringNotify = "Record";
        remind("first", true, true);
        QTRY_COMPARE(reminders.size(), 1);
        QCOMPARE(reminders.first(), QVariantList({"first", "20261219", "record"}));
        daemon.clickDuringNotify.clear();
        remind("second", true, false);
        remind("third", false, true);
        remind("fourth", false, false);
        remind("fifth", true, true);
        desktop.sendAlert("Sports", "score", "sixth", "20261219", "score-change", false, true, true);
        QTRY_COMPARE(daemon.buttons.size(), 6);
        const auto labels = [&](int index) {
            QStringList result;
            const auto &actions = daemon.buttons.at(index);
            for (int i = 1; i < actions.size(); i += 2)
                result << actions.at(i);
            return result;
        };
        QCOMPARE(labels(0), QStringList({"Open", "Listen", "Record", "Game details", "Game Day"}));
        QCOMPARE(labels(1), QStringList({"Open", "Listen", "Game details", "Game Day"}));
        QCOMPARE(labels(2), QStringList({"Open", "Record", "Game details", "Game Day"}));
        QCOMPARE(labels(3), QStringList({"Open", "Game details", "Game Day"}));
        QCOMPARE(labels(5), QStringList({"Open", "Open game"}));
        emit daemon.ActionInvoked(1, "default");
        emit daemon.ActionInvoked(2, "record");
        emit daemon.ActionInvoked(2, daemon.buttons.at(0).at(2));
        emit daemon.ActionInvoked(2, daemon.buttons.at(1).at(2));
        emit daemon.ActionInvoked(2, "default");
        emit daemon.ActionInvoked(3, daemon.buttons.at(2).at(4));
        emit daemon.ActionInvoked(4, "default");
        emit daemon.ActionInvoked(6, "default");
        QTRY_COMPARE(opened.size(), 1);
        QCOMPARE(opened.first(), QVariantList({"sixth", "20261219"}));
        QCOMPARE(reminders.size(), 4);
        QCOMPARE(reminders.at(1), QVariantList({"second", "20261219", "listen"}));
        QCOMPARE(reminders.at(2), QVariantList({"third", "20261219", "details"}));
        QCOMPARE(reminders.at(3), QVariantList({"fourth", "20261219", "open"}));

        desktop.clearAlerts();
        remind("fresh", false, false);
        QTRY_COMPARE(daemon.buttons.size(), 7);
        emit daemon.ActionInvoked(5, daemon.buttons.at(4).at(4));
        emit daemon.ActionInvoked(7, daemon.buttons.at(6).at(4));
        QTRY_COMPARE(reminders.size(), 5);
        QCOMPARE(reminders.last(), QVariantList({"fresh", "20261219", "gameDay"}));
    }
    void filePortal() {
        auto bus = QDBusConnection::sessionBus();
        Desktop desktop;
        QSignalSpy chosen(&desktop, &Desktop::pathChosen);
        QSignalSpy errors(&desktop, &Desktop::pathError);
        desktop.choosePath("folder", {});
        QTRY_COMPARE(errors.size(), 1);
        QVERIFY(errors.takeFirst().first().toString().contains("manually"));

        FilePortal portal;
        constexpr auto name = "org.freedesktop.portal.Desktop";
        constexpr auto object = "/org/freedesktop/portal/desktop";
        QVERIFY(bus.registerService(name));
        QVERIFY(bus.registerObject(object, &portal, QDBusConnection::ExportAllSlots));
        const auto cleanup = qScopeGuard([&] {
            bus.unregisterObject(object);
            bus.unregisterService(name);
        });
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        auto expect = [&](const QString &purpose, const QString &initial,
                          const QString &path, const QString &expected) {
            portal.uris = {QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded)};
            desktop.choosePath(purpose, initial);
            QTRY_VERIFY(!chosen.isEmpty() || !errors.isEmpty());
            QVERIFY(errors.isEmpty());
            QCOMPARE(chosen.takeFirst(), QVariantList({purpose, expected}));
        };
        expect("folder", dir.path(), dir.path(), dir.path());
        QCOMPARE(portal.method, "OpenFile");
        QVERIFY(portal.options.value("directory").toBool());
        QCOMPARE(portal.options.value("current_folder").toByteArray(), QFile::encodeName(dir.path()) + '\0');
        const auto file = dir.filePath("Post game #2");
        expect("export", file, file, file + ".opus");
        QCOMPARE(portal.method, "SaveFile");
        QCOMPARE(portal.options.value("current_name").toString(), "Post game #2.opus");
        QVERIFY(portal.options.contains("filters"));
        expect("diagnostics", dir.path(), file, file + ".txt");
        QCOMPARE(portal.method, "SaveFile");
        QCOMPARE(portal.options.value("current_name").toString(), "Sports diagnostics.txt");
        QVERIFY(portal.options.contains("filters"));
        expect("metadataExport", dir.path(), file, file + ".json");
        QCOMPARE(portal.method, "SaveFile");
        QCOMPARE(portal.options.value("current_name").toString(), "Recording metadata.json");
        QFile backup(file + ".json");
        QVERIFY(backup.open(QIODevice::WriteOnly));
        backup.close();
        expect("metadataOpen", dir.path(), backup.fileName(), backup.fileName());
        QCOMPARE(portal.method, "OpenFile");
        QFile partial(file + ".partial");
        QVERIFY(partial.open(QIODevice::WriteOnly));
        partial.close();
        portal.legacyHandle = true;
        expect("locate", dir.path(), partial.fileName(), partial.fileName());
        QCOMPARE(portal.method, "OpenFile");
        QVERIFY(portal.options.contains("filters"));
        portal.legacyHandle = false;
        portal.uris = {"file://elsewhere/export.opus"};
        desktop.choosePath("export", {});
        QTRY_COMPARE(errors.size(), 1);
        errors.clear();
        portal.response = 1;
        desktop.choosePath("locate", {});
        QTest::qWait(100);
        QVERIFY(chosen.isEmpty());
        QVERIFY(errors.isEmpty());
    }
    void radioPanel() {
        QTemporaryDir dir;
        const auto path = dir.filePath("radio");
        QFile unrelated(dir.filePath("regular"));
        QVERIFY(unrelated.open(QIODevice::WriteOnly));
        unrelated.close();
        PanelChannel occupied(unrelated.fileName());
        QVERIFY(QFileInfo(unrelated).isFile());
        PanelChannel panel(path);
        PanelChannel second(path);
        QSignalSpy commands(&panel, &PanelChannel::action);
        QLocalSocket client, other;
        client.connectToServer(path);
        QTRY_VERIFY(panel.connected());
        QVERIFY(!second.connected());
        QVERIFY(!panel.expanded());
        QVERIFY(panel.logo("../../private.png").isEmpty());
        QVERIFY(panel.badge("../../private").isEmpty());
        PanelChannel scores(dir.filePath("scores"));
        QLocalSocket reader;
        reader.connectToServer(dir.filePath("scores"));
        QTRY_VERIFY(scores.connected());
        scores.publish("bar", {{"hidden", true}});
        QTRY_VERIFY(reader.canReadLine());
        QVERIFY(reader.readLine().contains("hidden"));
        QVERIFY(!client.bytesAvailable());
        panel.publish("bar", {{"active", 1}});
        panel.publish("library", {{"private", true}});
        QTRY_VERIFY(client.canReadLine());
        QCOMPARE(client.readLine(), QByteArray("{\"bar\":{\"active\":1}}\n"));
        client.write("{\"action\":\"sleep\"}\n{\"action\":\"open\"}\n");
        QTRY_VERIFY(panel.expanded());
        QCOMPARE(commands.size(), 0);
        panel.publish("detail", {{"available", true}});
        QTRY_VERIFY(client.canReadLine());
        QVERIFY(client.readLine().contains("detail"));
        other.connectToServer(path);
        QTRY_VERIFY(other.canReadLine());
        QVERIFY(other.readLine().contains("bar"));
        client.write("{\"action\":\"sleep\",\"minutes\":15}\n{\"action\":\"close\"}\n");
        QTRY_VERIFY(!panel.expanded());
        QCOMPARE(commands.size(), 1);
        QCOMPARE(commands.first().at(1).toMap().value("minutes").toInt(), 15);
        other.write("{\"action\":\"open\"}\n");
        QTRY_VERIFY(panel.expanded());
        QCOMPARE(other.bytesAvailable(), 0);
        other.write(QByteArray(2048, 'x'));
        QTRY_VERIFY(!panel.expanded());
        client.abort();
        QTRY_VERIFY(!panel.connected());
    }
    void mediaControls() {
        Desktop desktop;
        QSignalSpy commands(&desktop, &Desktop::command);
        QSignalSpy seek(&desktop, &Desktop::seekRequested);
        QSignalSpy volume(&desktop, &Desktop::volumeRequested);
        QDBusInterface player("org.mpris.MediaPlayer2.ASportsApp", "/org/mpris/MediaPlayer2",
                              "org.mpris.MediaPlayer2.Player");
        QVERIFY2(player.isValid(), qPrintable(player.lastError().message()));
        desktop.setPlayback("Test radio", "playing", 0.5);
        desktop.setTimeline(20000, 45000);
        QCOMPARE(player.property("PlaybackStatus").toString(), "Playing");
        QCOMPARE(player.property("Position").toLongLong(), 20000000);
        QCOMPARE(player.property("CanSeek").toBool(), true);
        QVERIFY(QDBusReply<void>(player.call("Seek", qlonglong(-5000000))).isValid());
        QCOMPARE(seek.size(), 1);
        QCOMPARE(seek.first().at(0).toDouble(), -5.);
        QVERIFY(player.setProperty("Volume", .75));
        QCOMPARE(volume.size(), 1);
        QCOMPARE(volume.first().at(0).toDouble(), .75);
        QVERIFY(QDBusReply<void>(player.call("PlayPause")).isValid());
        QCOMPARE(commands.size(), 1);
        QCOMPARE(commands.first().at(0).toString(), "toggle");
        auto track = [&] {
            const auto metadata = qdbus_cast<QVariantMap>(player.property("Metadata"));
            return metadata["mpris:trackid"].value<QDBusObjectPath>();
        };
        desktop.setPlayback("Saved audio", "paused", .75, "recording/private-a", 1.25);
        const auto first = track();
        QVERIFY(!first.path().isEmpty() && !first.path().contains("private"));
        desktop.setPlayback("Saved audio", "paused", .75, "recording/private-a", 1.75);
        QCOMPARE(track().path(), first.path());
        QCOMPARE(player.property("Rate").toDouble(), 1.75);
        desktop.setPlayback("Saved audio", "paused", .75, "recording/private-b", 1.75);
        const auto second = track();
        QVERIFY(!second.path().isEmpty() && second.path() != first.path());
        seek.clear();
        for (auto id : {first, second}) {
            QVERIFY(QDBusReply<void>(player.call("SetPosition", QVariant::fromValue(id), qlonglong(1000000))).isValid());
            QCOMPARE(seek.size(), id == first ? 0 : 1);
        }
        desktop.setPlayback({}, "idle", .75);
        QCOMPARE(player.property("Rate").toDouble(), 1.);
        QCOMPARE(player.property("PlaybackStatus").toString(), "Stopped");
        QCOMPARE(player.property("CanSeek").toBool(), false);
    }
#endif
};

int main(int argc, char **argv) {
    if (argc == 3 && QByteArray(argv[1]) == "--activate") {
        QCoreApplication app(argc, argv);
        return Desktop::activateExisting(app.arguments().last()) ? 0 : 1;
    }
    QApplication app(argc, argv);
    DesktopTests tests;
    return QTest::qExec(&tests, argc, argv);
}

#include "desktop.moc"

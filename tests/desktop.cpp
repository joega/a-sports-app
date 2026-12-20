#include "desktop.h"
#include <QApplication>
#include <QDesktopServices>
#include <QtTest>
#ifdef SPORTS_TEST_MPRIS
#include <QDBusInterface>
#include <QDBusReply>
#include <QDBusArgument>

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
#ifdef SPORTS_TEST_MPRIS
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
        desktop.setPlayback({}, "idle", .75);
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

#include "desktop.h"
#include <QApplication>
#include <QtTest>
#ifdef SPORTS_TEST_MPRIS
#include <QDBusInterface>
#include <QDBusReply>
#endif

class DesktopTests : public QObject {
    Q_OBJECT
  private slots:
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

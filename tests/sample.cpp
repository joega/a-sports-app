#include "QuickItems.h"
#include "audio.h"
#include "backend.h"
#include "profile.h"
#include <QQuickStyle>
#include <QQuickWindow>
#include <QtTest>

class SampleTests : public QObject {
    Q_OBJECT
    QQuickWindow *window = nullptr;
    QStringList warnings;

    QQuickItem *item(const QString &name, QQuickItem *parent = nullptr) {
        return QuickItems::visible(parent ? parent : window->contentItem(), name);
    }

    void click(const QString &name) {
        QCoreApplication::processEvents();
        QuickItems::clickCenter(window, name);
    }
  private slots:
    void sampleSession() {
        QQuickStyle::setStyle("Basic");
        const auto helper = qEnvironmentVariable("SPORTS_TEST_HELPER");
        QVERIFY2(QFile::exists(helper), qPrintable(helper));
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const auto path = tmp.filePath("test " + QFileInfo(helper).fileName());
        {
            Profile profile(tmp.path());
            QVERIFY(profile.save({{"volume", 0.27}, {"favoriteTeams", QStringList{"bru"}}}));
            Audio audio(path, {"--null-output"});
            QQmlApplicationEngine engine;
            connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
                for (const auto &e : errors)
                    warnings << e.toString();
            });
            loadSportsWindow(engine, "radio",
                          {{"audioService", QVariant::fromValue(&audio)},
                           {"profile", QVariant::fromValue(&profile)}});
            QVERIFY(!engine.rootObjects().isEmpty());
            window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
            QVERIFY(window);
            window->resize(1120, 896);
            QVERIFY(QTest::qWaitForWindowExposed(window));
            auto *session = window->findChild<QObject *>("session");
            QVERIFY(session);
            QVERIFY(window->property("sampleMode").toBool());
            audio.retry();
            QTRY_VERIFY(!audio.error().isEmpty());
            QVERIFY(item("audioError") && item("retryAudio"));
            QVERIFY(!item("record"));
            QVERIFY(!session->property("playing").toBool());
            QVERIFY(QFile::copy(helper, path));
            click("retryAudio");
            QTRY_VERIFY_WITH_TIMEOUT(audio.ready(), 10000);
            QTRY_COMPARE(audio.volume(), 0.27);
            QVERIFY(audio.durationMs() > 60000);
            QVERIFY(item("waveform"));
            QCOMPARE(item("waveform")->property("peaks").toList().size(), audio.peaks().size());
            click("play");
            QTRY_VERIFY(audio.playing() && audio.positionMs() > 0);
            const int playingAt = audio.positionMs();
            click("outputButton");
            QTRY_VERIFY(item("outputDevice-silent") && !audio.outputBusy());
            click("refreshOutputs");
            QTRY_VERIFY(!audio.outputBusy());
            click("outputDevice-silent");
            QTRY_COMPARE(audio.outputId(), "silent");
            QTRY_VERIFY(audio.playing() && audio.positionMs() > playingAt);
            QVERIFY(audio.outputError().isEmpty());
            QCOMPARE(audio.volume(), 0.27);
            QTest::keyClick(window, Qt::Key_Escape);
            QTRY_VERIFY(!item("outputPicker") && item("outputButton")->hasActiveFocus());
            click("settings");
            click("backgroundSettings");
            click("treatment-blue-hour");
            click("closeBackground");
            QCOMPARE(profile.settings()["sceneTreatment"].toString(), "blue-hour");
            QVERIFY(audio.playing());
            click("station-wbz-fm");
            click("heart-wscr");
            QCOMPARE(profile.settings()["stationId"].toString(), "wbz-fm");
            QCOMPARE(profile.settings()["favoriteStations"].toStringList().size(), 3);
            QVERIFY(audio.playing());
            click("tab1");
            click("game-nhl-bru-tor");
            QCOMPARE(profile.settings()["gameId"].toString(), "nhl-bru-tor");
            click("compactButton");
            QTRY_VERIFY(window->property("compact").toBool());
            QCOMPARE(item("sceneBackdrop")->property("treatment").toString(), "blue-hour");
            QCOMPARE(window->findChild<QObject *>("session"), session);
            QVERIFY(audio.playing());
            click("play");
            QTRY_VERIFY(!audio.playing());
            const int pausedAt = audio.positionMs();
            click("outputButton");
            QTRY_VERIFY(item("outputDefault") && !audio.outputBusy());
            click("outputDefault");
            QTRY_VERIFY(audio.outputId().isEmpty());
            click("closeOutputs");
            QVERIFY(!audio.playing());
            QCOMPARE(audio.positionMs(), pausedAt);
            click("forward");
            QTRY_VERIFY(qAbs(audio.positionMs() - pausedAt - 30000) < 2);
            click("rewind");
            QTRY_VERIFY(qAbs(audio.positionMs() - pausedAt) < 3);
            click("mute");
            QTRY_COMPARE(audio.volume(), 0.);
            QTRY_COMPARE(profile.settings()["volume"].toDouble(), 0.);
            QCOMPARE(profile.settings()["unmuteVolume"].toDouble(), 0.27);
            click("stop");
            QTRY_COMPARE(audio.positionMs(), 0);
            click("restore");
            click("settings");
            click("option0");
            QVERIFY(profile.settings()["highContrast"].toBool());
            QTest::keyClick(window, Qt::Key_Escape);
            window->close();
            QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        }
        {
            Profile profile(tmp.path());
            Audio audio(path, {"--null-output"});
            QQmlApplicationEngine engine;
            loadSportsWindow(engine, "radio", {{"audioService", QVariant::fromValue(&audio)},
                                                {"profile", QVariant::fromValue(&profile)}});
            QVERIFY(!engine.rootObjects().isEmpty());
            window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
            QVERIFY(window && QTest::qWaitForWindowExposed(window));
            audio.retry();
            QTRY_VERIFY(audio.ready() && audio.volume() == 0.);
            QVERIFY(!audio.playing());
            click("mute");
            QTRY_COMPARE(audio.volume(), 0.27);
            window->close();
            QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        }
        Profile restored(tmp.path());
        QVERIFY(restored.isOpen());
        QCOMPARE(restored.settings()["sceneTreatment"].toString(), "blue-hour");
        QCOMPARE(restored.settings()["volume"].toDouble(), 0.27);
        QCOMPARE(restored.settings()["favoriteTeams"].toStringList(), QStringList{"bru"});
        QCOMPARE(restored.settings()["stationId"].toString(), "wbz-fm");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }
};

QTEST_MAIN(SampleTests)
#include "sample.moc"

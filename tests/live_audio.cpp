#include "QuickItems.h"
#include "TestDesktop.h"
#include "audio.h"
#include "backend.h"
#include "profile.h"
#include "migration.h"
#include "importservice.h"
#include "stations.h"
#include <QElapsedTimer>
#include <QJsonDocument>
#include <QProcess>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTcpServer>
#include <QTcpSocket>
#include <QtTest>
#include <algorithm>
#include <atomic>
#include <ctime>

class LiveAudioTests : public QObject {
    Q_OBJECT
    QQuickWindow *window = nullptr;
    QStringList warnings;

    QQuickItem *item(const QString &name, QQuickItem *parent = nullptr) {
        return QuickItems::visible(parent ? parent : window->contentItem(), name);
    }

    // An opt-in measurement row, never a wall-clock threshold in CI.
    void measureRuntime(Audio &audio, Profile &profile) {
        // Use the same exposure observation as the production window.
        audio.watchWindow(window);
        QTRY_VERIFY(audio.presenting());
        const int interval = qEnvironmentVariableIntValue("SPORTS_BENCHMARK_MS");
        QVERIFY(interval >= 1000);
        auto measure = [&](const char *phase) {
            QTest::qWait(400); // let the page transition settle
            std::atomic_int frames = 0;
            int updates = 0, ticks = 0, peaks = 0, firstHalf = 0;
            QEventLoop loop;
            connect(window, &QQuickWindow::frameSwapped, &loop, [&] { ++frames; }, Qt::DirectConnection);
            connect(&audio, &Audio::stateChanged, &loop, [&] { ++updates; });
            connect(&audio, &Audio::timelineChanged, &loop, [&] { ++ticks; });
            connect(&audio, &Audio::peaksChanged, &loop, [&] { ++peaks; });
            // Distinguish transition frames from sustained idle redraws.
            QTimer::singleShot(interval / 2, Qt::PreciseTimer, &loop, [&] { firstHalf = frames.load(); });
            QElapsedTimer wall;
            wall.start();
            const auto start = std::clock();
            QTimer::singleShot(interval, Qt::PreciseTimer, &loop, &QEventLoop::quit);
            loop.exec(); // no polling while measuring idle CPU
            if (qstrcmp(phase, "hidden") == 0) {
                QCOMPARE(frames.load(), 0);
                QCOMPARE(peaks, 0);
            }
            const double cpu = double(std::clock() - start) / CLOCKS_PER_SEC;
            const double seconds = wall.nsecsElapsed() / 1e9;
            QFile status("/proc/self/status");
            QVERIFY(status.open(QIODevice::ReadOnly));
            const auto lines = status.readAll().split('\n');
            int rss = 0;
            for (const auto &line : lines)
                if (line.startsWith("VmRSS:"))
                    rss = line.simplified().split(' ').value(1).toInt();
            QVERIFY(rss > 0);
            qInfo("runtime %s seconds=%.2f cpu=%.2f%% rss=%.1fMiB fds=%d frames=%d lateFrames=%d stateSignals=%d ticks=%d peaks=%d",
                  phase, seconds, cpu * 100 / seconds, rss / 1024.,
                  int(QDir("/proc/self/fd").entryList(QDir::AllEntries | QDir::NoDotAndDotDot).size()),
                  frames.load(), frames.load() - firstHalf, updates, ticks, peaks);
        };
        measure("idle");
        QTest::keyClick(window, Qt::Key_R);
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.durationMs() > 38000, 10000);
        QVERIFY(item("waveform"));
        measure("radio");
        QVERIFY(profile.save({{"background", "busy"}}));
        QVERIFY(!window->close());
        QVERIFY(!window->isVisible());
        const auto cursor = audio.positionMs();
        QTRY_VERIFY(!audio.presenting());
        measure("hidden");
        QVERIFY(audio.playing() && audio.positionMs() > cursor);
        window->show();
        QVERIFY(QTest::qWaitForWindowExposed(window));
        QTRY_VERIFY(audio.presenting());
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        measure("compact");
        // A fresh layout must not restart a playing station. The caller
        // also checks that the fixture received exactly one tune request.
        const auto *session = window->findChild<QObject *>("session");
        QVERIFY(session);
        const auto before = audio.positionMs();
        for (int cycle = 0; cycle < 8; ++cycle) {
            click("restore");
            QTRY_VERIFY(item("radioPlayer") && item("stationsList"));
            QVERIFY(audio.playing());
            click("compactButton");
            QTRY_VERIFY(item("compactPlayer"));
            QTRY_COMPARE(window->size(), QSize(480, 480));
            QCOMPARE(window->findChild<QObject *>("session"), session);
            QVERIFY(audio.playing());
        }
        QTRY_VERIFY(audio.positionMs() > before);
        window->resize(480, 320);
        QTRY_COMPARE(window->size(), QSize(480, 320));
        measure("mini");
        click("play");
        QTRY_COMPARE(audio.state(), "paused");
        const auto paused = audio.positionMs();
        measure("paused");
        QCOMPARE(audio.positionMs(), paused);
        click("stop");
        QTRY_COMPARE(audio.state(), "idle");
        measure("stopped");
    }

    void click(const QString &name) {
        QuickItems::clickCenter(window, name);
    }
    void fileAction(const QString &name) {
        if (!item(name)) {
            QTRY_VERIFY(item("fileActions") && item("fileActions")->isEnabled());
            item("fileActions")->forceActiveFocus(Qt::TabFocusReason);
            QTest::keyClick(window, Qt::Key_Return);
        }
        QTRY_VERIFY(item(name) && item(name)->isEnabled());
        item(name)->forceActiveFocus(Qt::TabFocusReason);
        click(name);
    }
    QString label(const QString &name) {
        auto *target = item(name);
        return target ? target->property("text").toString() : QString();
    }
    void capture(const QString &name) {
        const auto dir = qEnvironmentVariable("SPORTS_GAME_CAPTURES");
        if (!dir.isEmpty()) {
            QTest::qWait(500);
            QVERIFY(window->grabWindow().save(QDir(dir).filePath(name + ".png")));
        }
    }

    void libraryControls(Audio &audio, const QString &directory, const int &weei, const int &wbz,
                         QQmlApplicationEngine &engine, TestDesktop &desktop, Profile &profile) {
        engine.globalObject().setProperty("rootWindow", engine.newQObject(window));
        auto rows = [&](const QString &key) { return audio.library().value(key).toList(); };
        auto first = [&](const QString &key) { return rows(key).value(0).toMap(); };
        auto enter = [this](const QString &name, const QString &text) {
            auto *field = item(name);
            QVERIFY2(field && field->setProperty("text", text), qPrintable(name));
            QCoreApplication::processEvents();
        };
        QVERIFY(audio.library()["available"].toBool());
        click("settings");
        click("openDiagnostics");
        QTRY_VERIFY(label("diagnosticsPreview").contains("Connected"));
        click("refreshDiagnostics");
        enter("diagnosticsPath", directory + "/report.txt");
        click("saveDiagnostics");
        QCOMPARE(desktop.diagnosticReport, label("diagnosticsPreview"));
        QCOMPARE(desktop.diagnosticPath, directory + "/report.txt");
        QCOMPARE(label("diagnosticsFeedback"), "Report saved.");
        click("closeSports");
        click("playbackOptions");
        click("listeningRecorder");
        enter("DefaultRecording", "721");
        QVERIFY(item("applyDefaultRecording") && !item("applyDefaultRecording")->isEnabled());
        enter("DefaultRecording", "115");
        click("applyDefaultRecording");
        QTRY_COMPARE(profile.settings()["recordMinutes"].toInt(), 115);
        click("closeSports");
        click("play");
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.durationMs() > 38000, 10000);
        click("liveButton");
        QTRY_VERIFY(audio.positionMs() > 30000);
        QTest::keyClick(window, Qt::Key_C, Qt::ControlModifier | Qt::ShiftModifier);
        QTRY_VERIFY(item("clipRange"));
        const auto *liveClip = item("clipEditor");
        QVERIFY(liveClip);
        QCOMPARE(liveClip->property("toMs").toInt(), liveClip->property("duration").toInt());
        QCOMPARE(liveClip->property("toMs").toInt() - liveClip->property("fromMs").toInt(), 30000);
        click("previewClip");
        QTRY_VERIFY(audio.previewing());
        click("closeSports");
        QTRY_VERIFY(!audio.previewing());
        capture("radio-dvr");
        QTest::keyClick(window, Qt::Key_R, Qt::ControlModifier);
        QTRY_VERIFY(item("pairingStation1"));
        QCOMPARE(label("recordMinutes"), "115");
        click("pairingStation1");
        enter("recordTitle", "Boston postgame");
        capture("record");
        click("submitRecording");
        QTRY_VERIFY2_WITH_TIMEOUT(item("stopRecord"), qPrintable(label("recordWarning") + label("libraryStatus") + audio.error()), 8000);
        QTRY_COMPARE(wbz, 1);
        QCOMPARE(audio.stationId(), "weei-fm");
        QCOMPARE(first("recordings")["stationId"].toString(), "wbz-fm");
        QVERIFY(audio.playing());
        QVERIFY(audio.durationMs() >= 38000);
        QTRY_VERIFY(label("libraryStatus").contains("Recording"));
        click("extendRecord15");
        QTRY_COMPARE(first("recordings")["extensionMinutes"].toInt(), 15);
        click("extendRecord30");
        QTRY_COMPARE(first("recordings")["extensionMinutes"].toInt(), 45);
        click("libraryReliability");
        QTRY_VERIFY(item("libraryReliability") && !item("stopRecord"));
        capture("reliability");
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(item("libraryReliability") && item("libraryReliability")->hasActiveFocus());
        QCOMPARE(window->property("page").toInt(), 4);
        click("shows-active");
        QTRY_VERIFY(item("stopRecord"));
        capture("recording");
        click("shows-all");
        // Changing the ballpark and the radio backdrop must leave both
        // independent connections (listening and recording) untouched.
        const auto head = audio.positionMs();
        auto *scoreFeed = window->findChild<QObject *>("scoreSource");
        QVERIFY(scoreFeed);
        engine.globalObject().setProperty("scoreFeed", engine.newQObject(scoreFeed));
        const auto switchView = engine.evaluate(R"JS(
            const game = {id:"mlb:83", league:"mlb", providerGameId:"83", status:"live",
                venue:"Yankee Stadium", startTime:new Date().toISOString(),
                awayTeam:{id:"mlb:2"}, homeTeam:{id:"mlb:10"},
                awayScore:4, homeScore:3, periodLabel:"Top 7th"};
            function changeVenue(venue) {
                scoreFeed.applyFixture("mlb", [Object.assign({}, game, {venue})], Date.now(), "");
            }
            scoreFeed.applyFixture("mlb", [game], Date.now(), "");
            rootWindow.session.catalog.feature(game.id);
            rootWindow.navigate(0);
        )JS");
        QVERIFY2(!switchView.isError(), qPrintable(switchView.toString()));
        QTRY_COMPARE(window->property("displayedScene").toString(), "yankee");
        // The skylines exceed the eight-entry glass cache. Revisit every city
        // while both streams are active and verify the visible layer's sample.
        auto *deck = item("sceneBackdrop");
        QVERIFY(deck);
        auto *photos = static_cast<ScenePhotos *>(engine.imageProvider("scenes"));
        QVERIFY(photos);
        const QList<QPair<QString, QString>> sites{
            {"Exhibition Park, Boston, MA", "boston"}, {"Citi Field", "manhattan"},
            {"Wrigley Field", "chicago"}, {"Dodger Stadium", "los-angeles"},
            {"London Stadium", "london"}, {"Globe Life Field", "dallas"},
            {"Rogers Centre", "toronto"}, {"Truist Park", "atlanta"},
            {"Citizens Bank Park", "philadelphia"}, {"Exhibition Park, Montréal, QC", "montreal"},
            {"Comerica Park", "detroit"}, {"T-Mobile Park", "seattle"}, {"Target Field", "minneapolis"},
            {"Petco Park", "san-diego"}, {"Coors Field", "denver"}, {"PNC Park", "pittsburgh"},
            {"Nationwide Arena", "columbus"}, {"Progressive Field", "cleveland"}, {"Aviva Stadium", "dublin"},
            {"Nationals Park", "washington"}, {"Great American Ball Park", "cincinnati"},
            {"Oracle Park", "san-francisco"}, {"loanDepot park", "miami"}, {"Daikin Park", "houston"},
            {"Chase Field", "phoenix"}, {"Tropicana Field", "tampa"}, {"Delta Center", "salt-lake-city"},
            {"Oriole Park at Camden Yards", "baltimore"}, {"Spectrum Center", "charlotte"},
            {"Kauffman Stadium", "kansas-city"}, {"American Family Field", "milwaukee"},
            {"Busch Stadium", "st-louis"}, {"KeyBank Center", "buffalo"}, {"Lucas Oil Stadium", "indianapolis"},
            {"Bridgestone Arena", "nashville"}, {"T-Mobile Arena", "las-vegas"},
            {"Smoothie King Center", "new-orleans"}, {"EverBank Stadium", "jacksonville"},
            {"Golden 1 Center", "sacramento"}, {"Scotiabank Saddledome", "calgary"},
            {"Rogers Arena", "vancouver"}, {"Canadian Tire Centre", "ottawa"},
            {"FedExForum", "memphis"}, {"Canada Life Centre", "winnipeg"},
            {"Rogers Place", "edmonton"}, {"Frost Bank Center", "san-antonio"},
            {"Kia Center", "orlando"}, {"Moda Center", "portland"},
            {"Paycom Center", "oklahoma-city"}, {"Lenovo Center", "raleigh"}};
        QHash<QString, QImage> samples;
        // Extra rounds exercise the real player, recorder and scene cache in
        // one process. Keep the second pass rapid in the ordinary CI test.
        const int rounds = qMax(2, qEnvironmentVariableIntValue("SPORTS_DVR_SCENE_CYCLES"));
        QElapsedTimer elapsed;
        elapsed.start();
        for (int pass = 0; pass < rounds; ++pass) {
            for (const auto &[venue, city] : sites) {
                const auto change = engine.evaluate(QString("changeVenue('%1')").arg(venue));
                QVERIFY2(!change.isError(), qPrintable(change.toString()));
                QTRY_COMPARE(window->property("displayedScene").toString(), city);
                if (pass == 0 || rounds > 2)
                    QTRY_COMPARE(deck->property("blend").toDouble(), 0.);
                if (pass == 0) {
                    samples.insert(city, photos->sample(city + "/soft-dusk"));
                }
                const auto *layer = deck->property("displayedLayer").value<QObject *>();
                QVERIFY(layer);
                const auto sample = layer->property("sample").value<QImage>();
                QVERIFY(!sample.isNull());
                // A rapid reversal may reuse a visible layer even after its
                // provider cache entry was evicted.
                QCOMPARE(sample, samples.value(city));
            }
            if (pass == 0)
                QVERIFY(photos->sample("boston/soft-dusk").isNull());
            QVERIFY(audio.playing());
            QCOMPARE(audio.library()["activeCount"].toInt(), 1);
            if (rounds > 2) {
                QCOMPARE(weei, 1);
                QCOMPARE(wbz, 1);
                QStringList memory;
                QFile status("/proc/self/status");
                if (status.open(QIODevice::ReadOnly)) {
                    for (const auto &line : status.readAll().split('\n'))
                        if (line.startsWith("VmRSS:") || line.startsWith("VmHWM:"))
                            memory << QString::fromLatin1(line.simplified());
                }
                qInfo().noquote() << "DVR scene pass" << pass + 1 << "elapsed_ms" << elapsed.elapsed()
                                  << "played_ms" << audio.positionMs() << memory.join(' ');
            }
        }
        click("tab3");
        click("tab0");
        click("tab4");
        QTRY_COMPARE(window->property("displayedScene").toString(), "boston");
        QTRY_VERIFY(audio.positionMs() > head);
        QCOMPARE(audio.library()["activeCount"].toInt(), 1);
        QCOMPARE(weei, 1);
        QCOMPARE(wbz, 1);
        QVERIFY(!window->close());
        QTRY_VERIFY(item("keepRunning"));
        click("keepRunning");
        QVERIFY(profile.save({{"background", "busy"}}));
        QVERIFY(!window->close());
        QVERIFY(!window->isVisible());
        QTest::qWait(250);
        QCOMPARE(audio.library()["activeCount"].toInt(), 1);
        QVERIFY(audio.playing());
        window->show();
        QVERIFY(QTest::qWaitForWindowExposed(window));
        QVERIFY(profile.save({{"background", false}}));
        click("tab3");
        click("tab4");
        QTest::qWait(1800);
        click("stopRecord");
        click("cancelLibraryEdit");
        QCOMPARE(audio.library()["activeCount"].toInt(), 1);
        click("stopRecord");
        click("confirmLibraryEdit");
        QTRY_VERIFY_WITH_TIMEOUT(item("playSaved"), 10000);
        QCOMPARE(weei, 1);
        QCOMPARE(wbz, 1);
        QVERIFY(audio.playing());
        const auto id = first("recordings")["id"].toString();
        QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
        QTRY_VERIFY(item("searchLibrary")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_VERIFY(item("libraryList")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(audio.savedId(), id);
        QTRY_VERIFY(audio.playing());
        QCOMPARE(desktop.station, "Saved audio");
        audio.refreshOutputs();
        QTRY_VERIFY(!audio.outputBusy() && !audio.outputDevices().isEmpty());
        audio.selectOutput("silent");
        QTRY_COMPARE(audio.outputId(), "silent");
        QTRY_VERIFY(audio.playing());
        QCOMPARE(audio.savedId(), id);
        QVERIFY(audio.outputError().isEmpty());
        click("savedSpeed-1.25");
        QTRY_COMPARE(audio.speed(), 1.25);
        QTest::keyClick(window, Qt::Key_P);
        QTRY_COMPARE(audio.state(), "paused");
        click("savedSpeed-1.75");
        QTRY_COMPARE(audio.speed(), 1.75);
        QTRY_COMPARE(desktop.playbackRate, 1.75);
        QCOMPARE(desktop.sourceKey, "recording/" + id);
        QCOMPARE(audio.state(), "paused");
        QTest::keyClick(window, Qt::Key_B, Qt::ControlModifier);
        QTRY_VERIFY(item("libraryEditTitle"));
        enter("libraryEditTitle", "Second inning");
        click("confirmLibraryEdit");
        QTRY_COMPARE(first("recordings")["bookmarks"].toList().size(), 1);
        QTRY_VERIFY(!item("libraryEditTitle"));
        click("addBookmark");
        QTRY_VERIFY(item("libraryEditTitle"));
        enter("libraryEditTitle", "  ");
        click("confirmLibraryEdit");
        QTRY_COMPARE(first("recordings")["bookmarks"].toList().size(), 2);
        const auto mark = first("recordings")["bookmarks"].toList().last().toMap();
        const int second = int(mark["position"].toDouble());
        QCOMPARE(mark["name"].toString(), QString("00:%1").arg(second, 2, 10, QChar('0')));
        capture("library");
        click("libraryBookmarks");
        QTRY_COMPARE(item("libraryList")->property("count").toInt(), 2);
        enter("searchLibrary", "inning");
        QTRY_COMPARE(label("bookmarkTitle"), "Second inning");
        QCOMPARE(item("libraryList")->property("count").toInt(), 1);
        capture("bookmarks");
        click("libraryRecordings");
        QCOMPARE(label("searchLibrary"), "");
        click("libraryBookmarks");
        QTRY_COMPARE(label("searchLibrary"), "inning");
        click("tab3");
        click("tab4");
        QTRY_COMPARE(label("searchLibrary"), "inning");
        QTRY_COMPARE(label("bookmarkTitle"), "Second inning");
        click("showBookmarkRecording");
        QTRY_VERIFY(item("addBookmark"));
        click("tab3");
        QCOMPARE(label("liveButton"), "Go live on WEEI");
        QCOMPARE(audio.savedId(), id);
        capture("saved-radio");
        const int pausedAt = audio.positionMs();
        click("compactButton");
        for (auto size : {QSize(480, 480), QSize(360, 240)}) {
            window->resize(size);
            QTRY_COMPARE(window->contentItem()->size(), QSizeF(size));
            QVERIFY(QQuickTest::qWaitForPolish(window));
            capture(size.width() == 480 ? "saved-tall" : "saved-min");
            QRectF previous;
            for (auto key : {"compactSpeed", "compactBookmark", "compactClip", "stop", "compactSleep"}) {
                auto *control = item(key);
                QVERIFY2(control && control->isEnabled(), key);
                const auto rect = control->mapRectToScene(control->boundingRect());
                QVERIFY2(QRectF(QPointF(), size).contains(rect), key);
                QVERIFY(previous.right() <= rect.left());
                previous = rect;
            }
        }
        deliverReminder(engine);
        QVERIFY(!QTest::currentTestFailed());
        QVERIFY(label("reminderStation").contains(first("recordings")["stationName"].toString()));
        QVERIFY(item("compactBookmark") && item("play"));
        capture("reminder-saved");
        click("dismissReminder");
        QCOMPARE(audio.positionMs(), pausedAt);
        click("compactSpeed");
        QTRY_COMPARE(audio.speed(), 2.0);
        QTRY_COMPARE(label("compactSpeed"), "2×");
        click("compactBookmark");
        QTRY_COMPARE(first("recordings")["bookmarks"].toList().size(), 3);
        QTRY_COMPARE(label("compactBookmark"), "Saved");
        click("compactStations");
        QTRY_VERIFY(item("addBookmark"));
        QCOMPARE(audio.savedId(), id);
        QCOMPARE(audio.state(), "paused");
        QCOMPARE(audio.positionMs(), pausedAt);
        click("compactButton");
        click("compactClip");
        QTRY_VERIFY(item("clipRange"));
        QCOMPARE(item("clipEditor")->property("cursorMs").toInt(), pausedAt);
        click("closeSports");
        click("tab4");
        QTest::keyClick(window, Qt::Key_C);
        QTRY_VERIFY(item("clipRange"));
        QCOMPARE(item("clipEditor")->property("cursorMs").toInt(), audio.positionMs());
        emit desktop.command("next");
        emit desktop.command("previous");
        QCOMPARE(window->property("notice").toString(), "Close the clip editor before switching stations.");
        QCOMPARE(audio.savedId(), id);
        QVERIFY(item("clipRange"));
        click("closeSports");
        const auto masked = engine.evaluate(R"JS(
            rootWindow.session.radio.toggleSpoilerMode();
            rootWindow.dvr.title(rootWindow.dvr.playingRow)
        )JS");
        QCOMPARE(masked.toString(), first("recordings")["stationName"].toString());
        QCOMPARE(desktop.station, "Saved audio");
        // The protected fields can reflow onto extra lines with native fonts.
        // Reveal the action in its scroll area before clicking its center.
        fileAction("renameSaved");
        QTRY_VERIFY(item("libraryEditTitle"));
        QCOMPARE(label("libraryEditTitle"), QString());
        click("closeSports");
        QVERIFY(!engine.evaluate("rootWindow.session.radio.toggleSpoilerMode()").isError());
        click("stop");
        QTRY_VERIFY(audio.savedId().isEmpty());
        click("makeClip");
        QTRY_VERIFY(item("clipRange"));
        const auto path = directory + "/Boston clip.opus";
        auto *editor = item("clipEditor");
        QVERIFY(editor);
        auto ms = [&](const char *name) { return editor->property(name).toInt(); };
        QVERIFY(ms("duration") > 1200);
        click("selectAllClip");
        click("clipZoom");
        QVERIFY(ms("spanMs") < ms("duration"));
        item("clipStart")->forceActiveFocus();
        QTest::keyClick(window, Qt::Key_Right);
        QCOMPARE(ms("fromMs"), 50);
        item("clipCursor")->forceActiveFocus();
        QTest::keyClick(window, Qt::Key_Right);
        QTest::keyClick(window, Qt::Key_I);
        QCOMPARE(ms("fromMs"), 100);
        QTest::keyClick(window, Qt::Key_Right, Qt::ShiftModifier);
        QTest::keyClick(window, Qt::Key_O);
        QCOMPARE(ms("toMs"), 1100);
        click("loopClip");
        QTRY_VERIFY(audio.previewing() && audio.previewMs() > 0);
        QTest::qWait(1150);
        QVERIFY(audio.previewing() && audio.previewMs() < 1000);
        QTest::keyClick(window, Qt::Key_P, Qt::ControlModifier);
        QTRY_VERIFY(!audio.previewing());
        click("previewEnd");
        QTRY_VERIFY(audio.previewing() && audio.previewMs() > 0);
        QTest::keyClick(window, Qt::Key_P);
        QTRY_VERIFY(!audio.previewing());
        click("previewStart");
        QTRY_VERIFY(audio.previewing());
        click("previewClip");
        QTRY_VERIFY(!audio.previewing());
        enter("clipTitle", "Fenway highlights");
        if (!qEnvironmentVariableIsEmpty("SPORTS_GAME_CAPTURES")) {
            enter("clipPath", "/shows/Fenway highlights.opus");
            capture("clip");
        }
        enter("clipPath", path);
        click("exportClip");
        QTRY_VERIFY_WITH_TIMEOUT(first("clips")["playable"].toBool(), 10000);
        QVERIFY(QFile::exists(path));
        QCOMPARE(first("clips")["sourceStart"].toDouble(), 0.1);
        QCOMPARE(first("clips")["durationSeconds"].toDouble(), 1.);
        QTRY_VERIFY(label("clipSource").contains("0:00.100"));
        click("playOriginal");
        QTRY_COMPARE(audio.savedId(), id);
        QTRY_VERIFY(item("makeClip") && item("stop"));
        QVERIFY(audio.positionMs() >= 100);
        click("stop");
        QTRY_VERIFY(audio.savedId().isEmpty());
        click("libraryClips");
        click("playSaved");
        QTRY_COMPARE(audio.savedType(), "clip");
        QTRY_VERIFY(audio.playing());
        QTest::keyClick(window, Qt::Key_P);
        QTRY_COMPARE(audio.state(), "paused");
        QTest::keyClick(window, Qt::Key_C);
        QTRY_VERIFY(item("clipRange"));
        editor = item("clipEditor");
        QVERIFY(editor && editor->property("trimming").toBool());
        QCOMPARE(ms("cursorMs"), audio.positionMs());
        QCOMPARE(ms("fromMs"), 0);
        QCOMPARE(ms("toMs"), 1000);
        item("clipStart")->forceActiveFocus();
        QTest::keyClick(window, Qt::Key_Right);
        const auto copy = directory + "/Short clip.opus";
        enter("clipPath", copy);
        click("exportClip");
        QTRY_COMPARE_WITH_TIMEOUT(rows("clips").size(), 2, 10000);
        QCOMPARE(first("clips")["sourceRecordingId"].toString(), id);
        QCOMPARE(first("clips")["sourceStart"].toDouble(), 0.15);
        QVERIFY(QFile::exists(path) && QFile::exists(copy));
        click("playOriginal");
        QTRY_COMPARE(audio.savedId(), id);
        QVERIFY(audio.positionMs() >= 150);
        click("stop");
        QTRY_VERIFY(audio.savedId().isEmpty());
        click("libraryClips");
        fileAction("deleteSaved");
        click("confirmLibraryEdit");
        QTRY_COMPARE(rows("clips").size(), 1);
        QVERIFY(!QFile::exists(copy) && QFile::exists(path));
        fileAction("renameSaved");
        enter("libraryEditTitle", "Game recap");
        click("confirmLibraryEdit");
        QTRY_COMPARE(first("clips")["title"].toString(), "Game recap");
        fileAction("deleteSaved");
        QVERIFY(QFile::exists(path));
        click("confirmLibraryEdit");
        QTRY_VERIFY(rows("clips").isEmpty());
        QVERIFY(!QFile::exists(path));
        click("libraryRecordings");
        const auto recording = first("recordings");
        const auto file = QDir(recording["folder"].toString()).filePath(recording["filename"].toString());
        QVERIFY(QFile::exists(file));
        fileAction("removeSaved");
        click("confirmLibraryEdit");
        QTRY_VERIFY(rows("recordings").isEmpty());
        QVERIFY(QFile::exists(file));
        click("newSchedule");
        click("scheduleWeekly");
        click("submitRecording");
        QTRY_VERIFY2(label("submitRecording").startsWith("Save"), qPrintable(label("recordWarning")));
        capture("schedule-review");
        click("submitRecording");
        QTRY_COMPARE(rows("schedules").size(), 1);
        const auto rule = first("schedules");
        QCOMPARE(rule["kind"].toString(), "weekly");
        QTRY_VERIFY(label("libraryStatus").contains("Next"));
        capture("upcoming");
        click("compactButton");
        click("compactSchedules");
        const auto compactRule = "compactItem-" + rule["id"].toString();
        QTRY_VERIFY(item(compactRule));
        capture("radio-schedules");
        click(compactRule);
        QTRY_VERIFY(item("recordStationList") && !window->property("compact").toBool());
        click("closeSports");
        // Force both limits on a second draft. Alternatives must never update
        // the existing booking, or commit the draft without another review.
        click("openRecorder");
        click("recorderStorage");
        const auto previousCap = label("storageCap");
        enter("storageCap", "1");
        click("storageSlots-1");
        click("saveStorage");
        QTRY_COMPARE(audio.library()["settings"].toMap()["concurrency"].toInt(), 1);
        QTRY_VERIFY(window->property("overlay").toString().isEmpty());
        QVERIFY(!engine.evaluate(R"JS(
            rootWindow.dvr.editSchedule(Object.assign({}, rootWindow.dvr.schedules[0],
                {id:"", postRollSeconds:60, label:"Second draft"}))
        )JS").isError());
        QTRY_VERIFY(item("scheduleLate"));
        click("submitRecording");
        QTRY_COMPARE(label("submitRecording"), "Save despite warning");
        QVERIFY(label("recordWarning").contains("Overlap"));
        QVERIFY(label("recordWarning").contains("Library cap"));
        QVERIFY(!label("recordWarning").contains(rule["label"].toString()));
        QTRY_VERIFY(item("reviewNoPadding"));
        item("reviewNoPadding")->forceActiveFocus(Qt::TabFocusReason);
        click("reviewNoPadding");
        QCOMPARE(label("scheduleLate"), "0");
        QCOMPARE(label("submitRecording"), "Review recording");
        click("submitRecording");
        QTRY_VERIFY(item("reviewShorter"));
        item("reviewShorter")->forceActiveFocus(Qt::TabFocusReason);
        click("reviewShorter");
        QCOMPARE(label("submitRecording"), "Review recording");
        QVERIFY(label("scheduleEnd") != rule["endTime"].toString());
        click("submitRecording");
        QTRY_COMPARE(label("submitRecording"), "Save despite warning");
        QVERIFY(label("recordWarning").contains("Overlap"));
        QVERIFY(!label("recordWarning").contains("Library cap"));
        click("closeSports");
        QCOMPARE(rows("schedules").size(), 1);
        QCOMPARE(first("schedules")["id"], rule["id"]);
        QCOMPARE(first("schedules")["endTime"], rule["endTime"]);
        click("librarySchedules");
        const auto remove = "removeSchedule-" + rule["id"].toString();
        QTRY_VERIFY(item(remove));
        click(remove);
        click(remove);
        QTRY_VERIFY(rows("schedules").isEmpty());
        click("openRecorder");
        click("recorderStorage");
        enter("storageCap", previousCap);
        capture("storage");
        click("storageSlots-2");
        click("saveStorage");
        QTRY_COMPARE(audio.library()["settings"].toMap()["concurrency"].toInt(), 2);

        // A changed game time invalidates the preflight, even with no edits.
        auto *source = window->findChild<QObject *>("scoreSource");
        QVERIFY(source);
        engine.globalObject().setProperty("feed", engine.newQObject(source));
        const auto script = engine.evaluate(R"JS(
            var game = {id:"mlb:321", league:"mlb", providerGameId:"321",
                awayTeam:{id:"mlb:2"}, homeTeam:{id:"mlb:10"}, status:"scheduled",
                startTime:new Date(Date.now()+7200000).toISOString(), venue:"Fenway Park"};
            function publishGame() { feed.applyFixture("mlb",[game],Date.now(),""); }
            publishGame();
            rootWindow.previewId = game.id;
            rootWindow.overlay = "Details";
        )JS");
        QVERIFY2(!script.isError(), qPrintable(script.toString()));
        QTRY_VERIFY(item("recordGame"));
        click("recordGame");
        QTRY_VERIFY(label("recordTitle").contains(" at "));
        QCOMPARE(label("scheduleLate"), "1800");
        click("submitRecording");
        QTRY_COMPARE(label("submitRecording"), "Save schedule");
        // An updated listing invalidates a reviewed draft without retuning.
        const auto playingStation = audio.stationId();
        QVERIFY(!engine.evaluate("game.radio = {home:['WBZ-FM']}; publishGame()").isError());
        QTRY_VERIFY(item("useListedStation"));
        QCOMPARE(label("submitRecording"), "Review recording");
        QVERIFY(label("recordBroadcastNotice").contains("changed"));
        click("useListedStation");
        QTRY_VERIFY(!item("useListedStation"));
        QCOMPARE(audio.stationId(), playingStation);
        QVERIFY(rows("schedules").isEmpty());
        click("submitRecording");
        QTRY_COMPARE(label("submitRecording"), "Save schedule");
        const auto update = engine.evaluate("game.startTime=new Date(Date.now()+10800000).toISOString(); publishGame()");
        QVERIFY(!update.isError());
        QTRY_VERIFY(item("gameTimeChange"));
        QCOMPARE(label("submitRecording"), "Review recording");
        QVERIFY(item("submitRecording") && !item("submitRecording")->isEnabled());
        QVERIFY(item("useNewGameTime"));
        capture("matchup");
        const auto oldTime = label("scheduleStart");
        click("useNewGameTime");
        QTRY_VERIFY(label("scheduleStart") != oldTime);
        QVERIFY(!item("gameTimeChange"));
        const auto updatedTime = label("scheduleStart");
        QVERIFY(!engine.evaluate("game.startTime = new Date(Date.now()+14400000).toISOString(); publishGame()").isError());
        QTRY_VERIFY(item("gameTimeChange"));
        click("keepGameTimes");
        QCOMPARE(label("scheduleStart"), updatedTime);
        QTRY_VERIFY(item("submitRecording") && item("submitRecording")->isEnabled());
        click("submitRecording");
        QTRY_COMPARE(label("submitRecording"), "Save schedule");
        QVERIFY(label("recordWindow").contains("MiB"));
        click("submitRecording");
        QTRY_COMPARE(rows("schedules").size(), 1);
        QCOMPARE(first("schedules")["kind"].toString(), "once");
        QTRY_VERIFY(!profile.settings()["protectedGames"].toStringList().isEmpty());
        const auto schedule = first("schedules");
        QCOMPARE(schedule["stationId"].toString(), "wbz-fm");
        const auto edit = "editSchedule-" + schedule["id"].toString();
        QTRY_VERIFY(item(edit));
        click(edit);
        QVERIFY(item("recordTitle"));
        QCOMPARE(label("recordTitle"), QString());
        enter("scheduleLate", "1200");
        click("submitRecording");
        QTRY_COMPARE(label("submitRecording"), "Save schedule");
        click("submitRecording");
        QTRY_COMPARE(first("schedules")["postRollSeconds"].toInt(), 1200);
        QCOMPARE(first("schedules")["label"], schedule["label"]);
        QVERIFY(profile.save({{"background", "busy"}}));
        QVERIFY(!window->close());
        QVERIFY(!window->isVisible());
        window->show();
        QVERIFY(QTest::qWaitForWindowExposed(window));
        QVERIFY(profile.save({{"background", false}}));
        QVERIFY(audio.ready());
    }

    void radioControls(Audio &audio, Profile &profile, QObject *session, const QString &base,
                       const int &original, const int &edited) {
        auto *store = window->property("stationStore").value<Stations *>();
        QVERIFY(store);
        auto *list = item("stationsList");
        QVERIFY(list);
        auto count = [&list] { return list->property("count").toInt(); };
        auto enter = [this](const QString &field, const QString &text) {
            auto *input = item(field);
            QVERIFY2(input && input->setProperty("text", text), qPrintable(field));
            QCoreApplication::processEvents();
        };
        auto favorites = [&] { return profile.settings()["favoriteStations"].toStringList(); };
        QCOMPARE(count(), 121);
        capture("directory");
        QTest::keyClick(window, Qt::Key_K, Qt::ControlModifier);
        QTRY_VERIFY(item("searchStations")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_P);
        QTest::keyClick(window, Qt::Key_M);
        QTest::keyClick(window, Qt::Key_R);
        QCOMPARE(label("searchStations"), "pmr");
        QCOMPARE(audio.volume(), 0.32);
        QCOMPARE(audio.state(), "idle");
        QTRY_VERIFY(item("stationWebsite"));
        enter("searchStations", "985thesportshub.com");
        QTRY_COMPARE(count(), 1);
        enter("searchStations", "England");
        QTRY_COMPARE(count(), 3);
        enter("searchStations", "  USA   Boston  wbUR ");
        QTRY_COMPARE(count(), 1);
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_VERIFY(list->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_F);
        QTRY_VERIFY(favorites().contains("wbur"));
        QTest::keyClick(window, Qt::Key_F);
        QTRY_VERIFY(!favorites().contains("wbur"));
        QTest::keyClick(window, Qt::Key_Up);
        QTRY_VERIFY(item("searchStations")->hasActiveFocus());
        enter("searchStations", {});
        click("filterSports");
        QCOMPARE(count(), 91);
        QVERIFY(list->setProperty("currentIndex", 32));
        QTRY_VERIFY(list->property("contentY").toReal() > 0);
        const auto offset = list->property("contentY").toReal();
        click("tab4");
        QTRY_VERIFY(!item("stationsList"));
        click("tab3");
        list = item("stationsList");
        QVERIFY(list);
        QCOMPARE(count(), 91);
        QTRY_COMPARE(list->property("currentIndex").toInt(), 32);
        QTRY_COMPARE(list->property("contentY").toReal(), offset);
        enter("searchStations", "no-such-station");
        QTRY_VERIFY(item("resetStationFilters"));
        capture("station-no-match");
        click("resetStationFilters");
        QTRY_COMPARE(count(), 121);
        QVERIFY(item("searchStations")->hasActiveFocus());
        QCOMPARE(audio.state(), "idle");
        click("filterNews");
        QCOMPARE(count(), 30);
        // WBUR follows WBZ-AM in the catalog. F moves it to the top and
        // a second F must still target WBUR after the list reorders.
        enter("searchStations", "Boston");
        QTRY_COMPARE(count(), 2);
        click("searchStations");
        QTest::keyClick(window, Qt::Key_E, Qt::ControlModifier);
        QTRY_VERIFY(window->property("compact").toBool());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(item("searchStations") && item("searchStations")->hasActiveFocus());
        QCOMPARE(label("searchStations"), "Boston");
        list = item("stationsList");
        QVERIFY(list);
        QCOMPARE(count(), 2);
        QTest::keyClick(window, Qt::Key_Down);
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_COMPARE(list->property("currentIndex").toInt(), 1);
        QTest::keyClick(window, Qt::Key_F);
        QTRY_VERIFY(favorites().contains("wbur"));
        QTRY_COMPARE(list->property("currentIndex").toInt(), 0);
        QTest::keyClick(window, Qt::Key_F);
        QTRY_VERIFY(!favorites().contains("wbur"));
        QTRY_COMPARE(list->property("currentIndex").toInt(), 1);
        enter("searchStations", "  wBuR  ");
        QTRY_COMPARE(count(), 1);
        click("heart-wbur");
        QVERIFY(favorites().contains("wbur"));
        click("filter");
        enter("searchStations", {});
        QCOMPARE(count(), 1);
        click("filterSports");
        QCOMPARE(count(), 2);
        click("filterNews");
        QCOMPARE(count(), 1);
        click("heart-wbur");
        QCOMPARE(count(), 0);
        QVERIFY(!favorites().contains("wbur"));
        enter("searchStations", {});
        click("filterCustom");
        QCOMPARE(count(), 0);
        click("addStation");
        enter("customName", "Community Radio");
        enter("customCity", "Portland");
        enter("customCountry", "US");
        enter("customUrl", "file:///not-a-stream");
        click("saveStation");
        QVERIFY(item("customUrl"));
        QVERIFY(!store->error().isEmpty());
        QVERIFY(item("customUrl")->hasActiveFocus());
        capture("station-error");
        QCOMPARE(count(), 0);
        enter("customUrl", base + "/weei");
        enter("customWebsite", "file:///wrong");
        click("saveStation");
        QVERIFY(item("customWebsite"));
        QVERIFY(store->error().contains("website"));
        QCOMPARE(count(), 0);
        enter("customWebsite", "https://local.example.org/guide?draft=morning#newsroom");
        click("saveStation");
        QTRY_COMPARE(count(), 1);
        const auto id = store->entries().last().toMap()["id"].toString();
        QVERIFY(id.startsWith("custom-"));
        QVERIFY(favorites().contains(id));
        QVERIFY(!store->entries().last().toMap().contains("url"));
        QCOMPARE(Stations(profile.directory()).url(id), base + "/weei");
        QCOMPARE(original + edited, 0);

        enter("searchStations", "United States");
        QCOMPARE(count(), 1);
        enter("searchStations", "GUIDE  community Portland");
        QCOMPARE(count(), 1);
        enter("searchStations", "local.example.org");
        QCOMPARE(count(), 1);
        enter("searchStations", "draft=morning");
        QCOMPARE(count(), 0);
        enter("searchStations", "newsroom");
        QCOMPARE(count(), 0);
        enter("searchStations", "/weei");
        QCOMPARE(count(), 0);
        click("filter");
        enter("searchStations", "portland");
        QCOMPARE(count(), 1);
        click("searchStations");
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(profile.settings()["stationId"].toString(), id);
        QTRY_COMPARE(window->property("displayedScene").toString(), "neutral");
        QCOMPARE(audio.state(), "idle");
        QCOMPARE(original + edited, 0);
        click("play");
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.durationMs() > 38000, 10000);
        QCOMPARE(audio.stationId(), id);
        QCOMPARE(original, 1);
        QCOMPARE(profile.settings()["stationId"].toString(), id);
        click("liveButton");
        QTRY_COMPARE(label("programTitle"), "Community Sports");
        capture("radio-live");
        // Metadata can reach the live edge while audio is still buffering.
        QTRY_VERIFY(audio.playing() && item("play") && item("play")->isEnabled());
        click("play");
        QTRY_COMPARE(audio.state(), "paused");
        click("rewind");
        QTRY_VERIFY(audio.durationMs() - audio.positionMs() >= 30000);
        QVERIFY(label("programTitle") != "Community Sports");
        const int cursor = audio.positionMs();
        click("playbackOptions");
        for (int minutes : {5, 15, 30}) {
            click("rewindMinutes" + QString::number(minutes));
            QTRY_COMPARE(audio.rewindMinutes(), minutes);
            QCOMPARE(profile.settings()["rewindMinutes"].toInt(), minutes);
            QCOMPARE(audio.positionMs(), cursor);
            QCOMPARE(audio.state(), "paused");
        }
        click("closeSports");
        click("liveButton");
        QTRY_VERIFY(audio.playing());
        click("playbackOptions");
        click("rewindMinutes0");
        QTRY_COMPARE(audio.rewindMinutes(), 0);
        click("closeSports");
        QTRY_VERIFY(audio.playing() && !item("waveform"));
        click("play");
        QTRY_VERIFY(audio.state() == "paused" && audio.durationMs() > 0 && item("waveform"));
        QPointer<QQuickItem> temporaryTrack = item("waveform");
        click("liveButton");
        QTRY_VERIFY(temporaryTrack.isNull());
        QTRY_VERIFY(audio.playing() && audio.durationMs() == 0);
        QCOMPARE(original, 1);

        click("edit-" + id);
        QCOMPARE(label("customName"), "Community Radio");
        QCOMPARE(label("customUrl"), base + "/weei");
        QCOMPARE(label("customCountry"), "US");
        QCOMPARE(label("customWebsite"), "https://local.example.org/guide?draft=morning#newsroom");
        enter("customName", "Portland Radio");
        enter("customCountry", "Canada");
        enter("customWebsite", "https://community.example.ca");
        enter("customUrl", base + "/wbz");
        click("saveStation");
        QCOMPARE(Stations(profile.directory()).url(id), base + "/wbz");
        enter("searchStations", "local.example.org");
        QCOMPARE(count(), 0);
        enter("searchStations", "CANADA community.example.ca");
        QCOMPARE(count(), 1);
        QCOMPARE(edited, 0); // Saving an edit leaves the existing stream alone.
        click("station-" + id);
        QTRY_VERIFY(audio.playing() && edited == 1);
        QCOMPARE(audio.stationId(), id);

        click("playbackOptions");
        click("sleep15");
        QCOMPARE(session->property("sleepDuration").toInt(), 15);
        QVERIFY(session->property("sleepUntil").toDouble() > QDateTime::currentMSecsSinceEpoch());
        click("sleep0");
        QCOMPARE(session->property("sleepUntil").toDouble(), 0.);
        click("sleep30");
        enter("CustomSleep", "241");
        QVERIFY(item("applyCustomSleep") && !item("applyCustomSleep")->isEnabled());
        enter("CustomSleep", "0");
        QVERIFY(item("applyCustomSleep") && !item("applyCustomSleep")->isEnabled());
        enter("CustomSleep", "37");
        click("applyCustomSleep");
        QCOMPARE(session->property("sleepDuration").toInt(), 37);
        if (!qEnvironmentVariableIsEmpty("SPORTS_GAME_CAPTURES"))
            QTRY_VERIFY(window->property("notice").toString().isEmpty());
        capture("listening");
        click("closeSports");
        QVERIFY(label("playbackOptions").startsWith("Sleep at"));
        // Advance only the deadline. The real timer must stop the same helper.
        QVERIFY(session->setProperty("sleepUntil", double(QDateTime::currentMSecsSinceEpoch() - 1)));
        QTRY_COMPARE(audio.state(), "idle");
        QCOMPARE(session->property("sleepDuration").toInt(), 0);
        QVERIFY(window->isVisible());
        click("play");
        QTRY_VERIFY(audio.playing() && edited == 2);
        click("edit-" + id);
        click("deleteStation");
        QCOMPARE(label("deleteStation"), "Confirm removal");
        QVERIFY(audio.playing());
        // Make the station file unwritable even when the test runs as root.
        const auto file = profile.directory() + "/stations.json";
        QVERIFY(QFile::rename(file, file + ".bak"));
        QVERIFY(QDir().mkdir(file));
        click("deleteStation");
        QVERIFY(!store->error().isEmpty());
        QCOMPARE(session->property("stationId").toString(), id);
        QVERIFY(favorites().contains(id));
        QVERIFY(audio.playing());
        QVERIFY(QDir().rmdir(file));
        QVERIFY(QFile::rename(file + ".bak", file));
        click("deleteStation");
        QTRY_COMPARE(audio.state(), "idle");
        QCOMPARE(count(), 0);
        QVERIFY(!favorites().contains(id));
        QCOMPARE(profile.settings()["stationId"].toString(), "weei-fm");
        QCOMPARE(Stations(profile.directory()).entries().size(), 121);
        QCOMPARE(original, 1);

        // A concurrent profile replacement must not leave a phantom favorite.
        const auto prefs = profile.directory() + "/profile.json";
        QVERIFY(QFile::rename(prefs, prefs + ".bak"));
        const auto oldFavorites = session->property("favorites").value<QJSValue>().toVariant().toStringList();
        QVERIFY(oldFavorites.contains("weei-fm"));
        QVERIFY(QMetaObject::invokeMethod(session, "toggleFavorite", Q_ARG(QVariant, QVariant("weei-fm"))));
        QVERIFY(!profile.error().isEmpty());
        QCOMPARE(session->property("favorites").value<QJSValue>().toVariant().toStringList(), oldFavorites);
        QVERIFY(QFile::rename(prefs + ".bak", prefs));
    }

    void gameNight(const QString &league, QQmlApplicationEngine &engine, Audio &audio,
                   Profile &profile, TestDesktop &desktop, const QPointer<QTcpSocket> &latest,
                   bool &outage, const int &requests) {
        const bool hockey = league == "nhl";
        const auto station = hockey ? "wbz-fm" : "weei-fm";
        auto *source = window->findChild<QObject *>("scoreSource");
        QVERIFY(source);
        engine.globalObject().setProperty("feed", engine.newQObject(source));
        engine.globalObject().setProperty("league", league);
        auto evaluate = [&](const QString &script) {
            const auto value = engine.evaluate(script);
            QVERIFY2(!value.isError(), qPrintable(value.toString()));
            QCoreApplication::processEvents();
        };
        evaluate(R"JS(
            var hockey = league === "nhl";
            var match = {id: league+":321", league, providerGameId:"321",
                awayTeam:{id:hockey?"nhl:6":"mlb:2"}, homeTeam:{id:hockey?"nhl:10":"mlb:10"},
                awayScore:hockey?3:4,homeScore:hockey?2:3,status:"live",
                startTime:new Date(Date.now()-3600000).toISOString(),
                venue:hockey?"TD Garden":"Fenway Park",broadcasts:["NESN"],
                radio:hockey ? {} : {away:["WEEI 93.7"], home:["WFAN"]},
                periodLabel:hockey?"3rd":"Bot 7th",clock:hockey?"08:42":"1 out"};
            function publish() {feed.applyFixture(league,[match],Date.now(),"");}
            publish();
            feed.applyFixture(hockey ? "mlb" : "nhl", [], Date.now(), "");
        )JS");
        click("tab0");
        QTRY_COMPARE(label("heroScore"), hockey ? "3 – 2" : "4 – 3");
        QVERIFY(!item("favoriteStations") && !item("playerStrip"));
        QVERIFY(!window->findChild<QQuickItem *>("playerStrip"));
        auto *scores = item("followingScores");
        QVERIFY(scores);
        const auto idleHeight = scores->height();
        capture(league + "-idle");
        QCOMPARE(label("listenGame"), "Listen");
        click("listenGame");
        if (!hockey) {
            QTRY_VERIFY(item("broadcast-weei-fm") && item("broadcast-wfan"));
            const auto hint = item("broadcast-weei-fm")->property("hint").toString();
            QVERIFY(hint.contains("Away") && hint.contains("Game listing") && hint.contains("New England"));
            capture("broadcast-choice");
            click("broadcast-weei-fm");
        }
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.durationMs() > 38000, 10000);
        QCOMPARE(audio.stationId(), station);
        QVERIFY(profile.settings()["gameStations"].toMap().isEmpty());
        QVERIFY(profile.settings()["teamStations"].toMap().isEmpty());
        QCOMPARE(requests, 1);
        // The fixture delivers a burst faster than real time. Reopen settings
        // at the live edge so existing delay protection doesn't mask this test.
        QCOMPARE(label("heroScore"), hockey ? "3 – 2" : "4 – 3");
        click("liveButton");
        QTRY_VERIFY(audio.playing() && audio.durationMs() - audio.positionMs() < 1000);
        click("listenGame");
        click(hockey ? "pairingStation1" : "pairingStation0");
        click("pairingTeam0");
        if (!hockey)
            click("pairingProtect"); // Delay should still re-arm protection.
        capture(league + "-choose");
        click("pairingListen");
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.durationMs() > 38000, 10000);
        QCOMPARE(audio.stationId(), station);
        QTRY_VERIFY(item("playerStrip") && scores->height() < idleHeight);
        QVERIFY(!item("recordingStatus"));
        QCOMPARE(profile.settings()["teamStations"].toMap()[hockey ? "nhl:6" : "mlb:2"].toString(), station);
        QCOMPARE(label("heroScore"), hockey ? "• – •" : "4 – 3");
        QCOMPARE(label("listenGame"), hockey ? "Listening on 98.5" : "Listening on WEEI");
        // Listening and recording the paired station open independent streams.
        const auto listener = latest;
        click("tab1");
        const auto listenRow = "listen-" + league + ":321";
        QTRY_VERIFY(item(listenRow));
        QVERIFY(item(listenRow)->property("hint").toString().contains("Open the current game in Radio"));
        capture(league + "-linked-scores");
        click(listenRow);
        QTRY_COMPARE(window->property("page").toInt(), 3);
        QCOMPARE(audio.stationId(), station);
        QVERIFY(audio.durationMs() > 38000);
        QCOMPARE(requests, 1);
        QTest::keyClick(window, Qt::Key_R, Qt::ControlModifier);
        QTRY_VERIFY(item("submitRecording"));
        click("submitRecording");
        QTRY_VERIFY_WITH_TIMEOUT(item("stopRecord") && requests == 2, 8000);
        const auto recorder = latest;
        QVERIFY(recorder && recorder != listener);
        auto recordings = [&] { return audio.library()["recordings"].toList(); };
        auto recording = [&] { return recordings().value(0).toMap(); };
        const auto id = recording()["id"].toString();
        QVERIFY(!id.isEmpty());
        auto checkRecording = [&] {
            QVERIFY(recorder && recorder->state() == QAbstractSocket::ConnectedState);
            QCOMPARE(audio.library()["activeCount"].toInt(), 1);
            QCOMPARE(recordings().size(), 1);
            QCOMPARE(recording()["id"].toString(), id);
            QCOMPARE(recording()["stationId"].toString(), station);
            QCOMPARE(recording()["status"].toString(), "recording");
        };
        checkRecording();
        click("outputButton");
        QTRY_VERIFY(item("outputDevice-silent") && !audio.outputBusy());
        QVERIFY(!item("discoverSonos") && !item("discoverCast") && !item("discoverAirplay"));
        click("outputDevice-silent");
        QTRY_COMPARE(audio.outputId(), "silent");
        QTRY_VERIFY(audio.playing());
        QVERIFY(audio.outputError().isEmpty());
        capture(league + "-output");
        click("closeOutputs");
        QCOMPARE(requests, 2);
        QCOMPARE(audio.stationId(), station);
        checkRecording();
        click("tab0");
        // The output can still be reopening as the score page appears.
        // Require playback to settle on the existing connection, without a retune.
        QTRY_VERIFY(audio.playing());
        QVERIFY(listener && listener->state() == QAbstractSocket::ConnectedState);
        QCOMPARE(requests, 2);
        checkRecording();
        evaluate("match.homeScore++; publish()");
        QCOMPARE(label("heroScore"), hockey ? "• – •" : "4 – 4");
        if (!hockey) {
            // Holding the live feed should also protect a linked game, even
            // while the recorder continues to receive the original stream.
            click("outputButton");
            QTRY_VERIFY(!audio.outputBusy() && item("outputSettings"));
            click("outputSettings");
            click("delayPlusSecond");
            QTRY_VERIFY(audio.syncing());
            QCOMPARE(label("heroScore"), "• – •");
            checkRecording();
            click("resetDelay");
            QTRY_VERIFY(!audio.syncing() && audio.playing());
            click("closeOutputs");
            QCOMPARE(label("heroScore"), "• – •");
            QCOMPARE(requests, 2);
        }
        click("liveButton");
        QTRY_VERIFY(audio.playing() && audio.durationMs() - audio.positionMs() < 1000);
        click("play");
        QTRY_COMPARE(audio.state(), "paused");
        const int cursor = audio.positionMs();
        QCOMPARE(label("heroScore"), "• – •");
        QVERIFY(!profile.settings()["protectedGames"].toStringList().isEmpty());
        evaluate("match.awayScore++; match.clock='00:01'; publish()");
        QCOMPARE(label("heroScore"), "• – •");
        QVERIFY(label("heroDetail").contains("protected"));
        QVERIFY(!item("watchGame"));
        click("rewind");
        QTRY_VERIFY(qAbs(audio.positionMs() - (cursor - 30000)) < 2);
        const auto pairing = hockey ? "BOS vs TOR" : "BOS vs NYY";
        QCOMPARE(label("playerContext"), QString("Paused  ·  ") + pairing);
        capture(league + "-protected");
        click("tab1");
        QCOMPARE(label("playerContext"), QString("Paused  ·  ") + pairing);
        capture(league + "-scores");
        click("tab3");
        QVERIFY(label("pairedMatchup").contains("Score protected"));
        capture(league + "-radio");
        engine.globalObject().setProperty("night", engine.newQObject(window));
        evaluate("night.session.catalog.moveDay(1); feed.applyFixture(league, [], Date.now())");
        QVERIFY(engine.evaluate("!!feed.dateKey").toBool());
        QVERIFY(label("pairedMatchup").contains("Score protected"));
        evaluate("match.clock='00:00'; feed.applyFixture(league,[match],Date.now(),'',true)");
        QVERIFY(label("pairedMatchup").contains("Score protected"));
        click("pairedMatchup");
        QTRY_VERIFY(item("dayScore"));
        QCOMPARE(label("dayScore"), "• – •");
        click("closeSports");
        QVERIFY(engine.evaluate("!feed.dateKey").toBool());
        QCOMPARE(label("heroScore"), "• – •");
        QCOMPARE(audio.state(), "paused");
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        QVERIFY(!item("compactScore") && item("compactStations"));
        QVERIFY(!item("compactStatus") && item("recordingStatus"));
        capture(league + "-compact");
        QVERIFY(item("compactGameDay"));
        click("compactGameDay");
        QTRY_VERIFY(item("dayScore"));
        QCOMPARE(audio.state(), "paused");
        click("closeSports");
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 480));

        const int pausedAt = audio.positionMs();
        click("outputButton");
        QTRY_VERIFY(item("outputDefault") && !audio.outputBusy());
        capture(league + "-output-compact");
        click("outputDefault");
        QTRY_VERIFY(audio.outputId().isEmpty() && !audio.outputBusy());
        click("closeOutputs");
        QCOMPARE(audio.state(), "paused");
        QCOMPARE(audio.positionMs(), pausedAt);
        QVERIFY(!item("compactScore") && item("compactStations"));
        QCOMPARE(requests, 2);
        checkRecording();

        // A hidden compact player should keep buffering and recording without
        // moving the paused cursor or revealing a score update on restore.
        const auto partial = QDir(recording()["folder"].toString()).filePath(recording()["filename"].toString());
        QTRY_VERIFY(QFileInfo(partial).size() > 0);
        QVERIFY(profile.save({{"background", "busy"}}));
        QVERIFY(!window->close());
        QVERIFY(!window->isVisible());
        const auto hiddenBytes = QFileInfo(partial).size();
        const auto hiddenEdge = audio.durationMs();
        evaluate("match.awayScore++; publish()");
        QTRY_VERIFY(QFileInfo(partial).size() > hiddenBytes && audio.durationMs() > hiddenEdge);
        QVERIFY(!window->isVisible());
        QCOMPARE(desktop.sourceKey, station);
        QCOMPARE(desktop.state, "paused");
        QCOMPARE(desktop.positionMs, pausedAt);
        emit desktop.command("show");
        QVERIFY(QTest::qWaitForWindowExposed(window));
        QCOMPARE(window->size(), QSize(480, 480));
        QVERIFY(!item("compactScore") && item("compactStations"));
        QCOMPARE(audio.positionMs(), pausedAt);
        QCOMPARE(requests, 2);
        checkRecording();
        QVERIFY(profile.save({{"background", false}}));

        // Interrupt scores and listening while the recorder keeps its connection.
        QVERIFY(listener);
        const auto bytesBeforeOutage = QFileInfo(partial).size();
        const int beforeRetry = requests;
        const int beforeOutage = audio.durationMs();
        outage = true;
        listener->abort();
        evaluate("feed.applyFixture(league,[],Date.now(),'unavailable')");
        QTRY_VERIFY_WITH_TIMEOUT(requests > beforeRetry, 5000);
        QVERIFY(!item("compactScore") && item("compactStations"));
        QVERIFY(qAbs(audio.positionMs() - (cursor - 30000)) < 2);
        checkRecording();
        outage = false;
        // The reconnect sends 400 kB of 80 kbps audio as fast as the decoder
        // allows. Wait for the whole burst before testing a moving live edge.
        QTRY_VERIFY_WITH_TIMEOUT(latest != recorder && audio.durationMs() >= beforeOutage + 40000, 10000);
        checkRecording();
        QTRY_VERIFY(QFileInfo(partial).size() > bytesBeforeOutage);
        // Returning to the live edge does not imply that the broadcast has caught up.
        evaluate("match.status='final'; publish()");
        QVERIFY(!item("compactStatus") && !item("compactProtection"));
        click("liveButton");
        QTRY_VERIFY(audio.playing() && audio.durationMs() - audio.positionMs() < 1000);
        QVERIFY(!item("compactScore") && item("compactStations"));
        click("restore");
        QTRY_COMPARE(window->size(), QSize(1120, 896));
        click("tab1");
        QCOMPARE(label("score-" + league + ":321"), "• – •");
        QCOMPARE(label("status-" + league + ":321"), "Protected");
        click("tab0");
        click("hideScore");
        QCOMPARE(label("heroScore"), hockey ? "5 – 3" : "6 – 4");
        QVERIFY(profile.settings()["protectedGames"].toStringList().isEmpty());
        click("tab1");
        QCOMPARE(label("status-" + league + ":321"), "Final");
        click("tab0");
        // Pair again at the same station without discarding the rewind ring.
        const int before = requests;
        click("listenGame");
        click("pairingListen");
        QVERIFY(audio.durationMs() > 70000);
        QCOMPARE(requests, before);
        QCOMPARE(label("heroScore"), "• – •");
        click("hideScore");
        click("waveform");
        QTRY_COMPARE(label("heroScore"), "• – •");
        click("tab3");
        click(hockey ? "station-weei-fm" : "station-wbz-fm");
        QTRY_VERIFY(audio.playing() && audio.stationId() != station);
        checkRecording();
        QVERIFY(!item("pairedMatchup"));
        click("tab0");
        QCOMPARE(label("listenGame"), "Listen");
        QCOMPARE(label("heroScore"), "• – •");
        click("hideScore");
        click("play");
        QTRY_COMPARE(audio.state(), "paused");
        QCOMPARE(label("heroScore"), hockey ? "5 – 3" : "6 – 4");
        click("stop");
        QTRY_COMPARE(audio.state(), "idle");
        QVERIFY(window->property("notice").toString().isEmpty());
        QTRY_VERIFY(!latest);
        const auto bytesAfterSwitch = QFileInfo(partial).size();
        QTRY_VERIFY(QFileInfo(partial).size() > bytesAfterSwitch);
        checkRecording();
        QTRY_VERIFY(item("playerStrip") && item("recordingStatus"));
        QVERIFY(label("recordingStatus").contains(hockey ? "98.5" : "WEEI"));
        capture(league + "-recording-only");
        click("recordingStatus");
        QTRY_COMPARE(window->property("page").toInt(), 4);
        click("stopRecord");
        click("confirmLibraryEdit");
        QTRY_VERIFY_WITH_TIMEOUT(item("playSaved") && !recorder, 10000);
        QCOMPARE(audio.library()["activeCount"].toInt(), 0);
        QTRY_VERIFY(!item("playerStrip"));
        QCOMPARE(recordings().size(), 1);
        const auto saved = recording();
        QCOMPARE(saved["id"].toString(), id);
        QCOMPARE(saved["stationId"].toString(), station);
        QCOMPARE(saved["reason"].toString(), "stopped by user via Library");
        QVERIFY(saved["durationSeconds"].toDouble() > 0);
        QVERIFY(saved["playable"].toBool());
        QVERIFY(!QFile::exists(partial));
        click("playSaved");
        QTRY_VERIFY(audio.playing() && audio.savedId() == id && audio.positionMs() > 0);
        QVERIFY(item("playerStrip"));
        QCOMPARE(desktop.sourceKey, "recording/" + id);
        // The recording belongs to the paired station. Go live should return
        // to the other station selected before opening the library.
        click("tab3");
        QCOMPARE(label("liveButton"), hockey ? "Go live on WEEI" : "Go live on 98.5");
        click("liveButton");
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.savedId().isEmpty() && audio.durationMs() > 38000, 10000);
        QCOMPARE(audio.stationId(), hockey ? "weei-fm" : "wbz-fm");
        QCOMPARE(desktop.sourceKey, audio.stationId());
        QCOMPARE(requests, before);
        QCOMPARE(recording()["id"].toString(), id);
        QCOMPARE(audio.library()["activeCount"].toInt(), 0);
        click("stop");
        QTRY_COMPARE(audio.state(), "idle");
        click("tab4");
        QTRY_VERIFY(!item("playerStrip"));
    }

  private slots:
    void initTestCase() { QQuickStyle::setStyle("Basic"); }

    // recorder_recovery.py owns the temporary library and drives this slot
    // after two real recorder restarts, a paused seek and a missing file.
    void recoveredShow() {
        const auto folder = qEnvironmentVariable("SPORTS_RECOVERY_FIXTURE");
        if (folder.isEmpty())
            QSKIP("Run via the recorder_recovery test");
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}}));
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", folder});
        QQmlApplicationEngine engine;
        warnings.clear();
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "library",
                         {{"liveMode", true}, {"scorePolling", false},
                          {"desktopService", QVariant::fromValue(&desktop)},
                          {"audioService", QVariant::fromValue(&audio)},
                          {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        audio.retry();
        QTRY_COMPARE_WITH_TIMEOUT(label("playShow"), "Resume show", 10000);
        const auto rows = audio.library()["recordings"].toList();
        QCOMPARE(rows.size(), 3);
        const auto last = rows.first().toMap();
        QCOMPARE(last["showPart"].toInt(), 3);
        QVERIFY(last["showResumePosition"].toDouble() >= 1);
        QCOMPARE(item("libraryList")->property("count").toInt(), 1);
        QVERIFY2(label("showPosition").startsWith("Part 3"), qPrintable(label("showPosition")));
        QVERIFY(label("plannedShow") != label("paddedCapture"));
        QVERIFY(!label("actualCapture").isEmpty());
        QVERIFY(!item("playSaved"));
        capture("recovered-show");
        click("prevPart");
        QTRY_VERIFY(item("locateSaved") && !item("playSaved"));
        QVERIFY(item("nextPart") && item("prevPart"));
        QVERIFY(label("actualCapture").endsWith("end unknown"));
        QCOMPARE(audio.state(), "idle");
        window->resize(760, 560);
        capture("missing-part");
        // A clipped item can still exist in the Qt Quick tree. Check
        // activation separately from the resulting asynchronous audio state.
        const auto clickShow = [&] {
            QVERIFY(QQuickTest::qWaitForPolish(window));
            auto *key = item("playShow");
            QVERIFY(key);
            QSignalSpy clicked(key, SIGNAL(clicked()));
            click("playShow");
            QCOMPARE(clicked.size(), 1);
        };
        QVERIFY(item("playShow"));
        item("playShow")->forceActiveFocus(Qt::TabFocusReason);
        clickShow();
        QTRY_COMPARE(audio.savedId(), last["id"].toString());
        QVERIFY(audio.positionMs() >= 999);
        QTRY_COMPARE(label("playShow"), "Pause show");
        // The new part resets the scroll offset. Restore the full viewport
        // now that the bottom player also occupies part of the window.
        window->resize(1120, 896);
        QTRY_COMPARE(window->size(), QSize(1120, 896));
        clickShow();
        QTRY_COMPARE(audio.state(), "paused");
        QTRY_COMPARE(label("playShow"), "Resume show");
        clickShow();
        QTRY_COMPARE_WITH_TIMEOUT(label("playShow"), "Replay show", 10000);
        QCOMPARE(audio.state(), "paused");
        QCOMPARE(audio.positionMs(), audio.durationMs());
        QCOMPARE(label("showPosition"), "Part 1 from start");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        window->close();
    }

  private:
    void deliverReminder(QQmlApplicationEngine &engine) {
        engine.globalObject().setProperty("win", engine.newQObject(window));
        engine.globalObject().setProperty("feed", engine.newQObject(window->findChild<QObject *>("scoreSource")));
        const auto seed = engine.evaluate(R"JS(
            var start = new Date();
            start.setDate(start.getDate() + 1);
            start.setHours(19,0,0,0);
            var when = start.getTime() - 15 * 60000;
            var fixture = {id:"nhl:123", providerGameId:"123", league:"nhl", isValid:true,
                status:"scheduled", startTime:start.toISOString(), awayScore:null, homeScore:null,
                awayTeam:{id:"nhl:10", abbreviation:"TOR"}, homeTeam:{id:"nhl:6", abbreviation:"BOS"},
                radio:{home:["WBZ-FM"]}, venue:"TD Garden"};
            feed.applyFixture("nhl",[fixture],when-1000);
        )JS");
        QVERIFY2(!seed.isError(), qPrintable(seed.toString()));
        QTRY_VERIFY(engine.evaluate("win.gameAlerts.upcomingIds.includes(fixture.id)").toBool());
        engine.evaluate("feed.roll(when)");
        QTRY_VERIFY(item("reminderListen") && item("reminderRecord") && item("reminderDetails"));
    }

    void openGameWindow(QQmlApplicationEngine &engine, TestDesktop &desktop, Profile &profile, Audio &audio) {
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "library",
                      {{"liveMode", true},
                       {"scorePolling", false},
                       {"desktopService", QVariant::fromValue(&desktop)},
                       {"audioService", QVariant::fromValue(&audio)},
                       {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        audio.retry();
        QTRY_VERIFY_WITH_TIMEOUT(audio.ready() && audio.library()["available"].toBool(), 10000);
        auto *source = window->findChild<QObject *>("scoreSource");
        QVERIFY(source);
        engine.globalObject().setProperty("feed", engine.newQObject(source));
        engine.globalObject().setProperty("win", engine.newQObject(window));
    }

  private slots:
    void recordingWeek() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}}));
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", tmp.filePath("library")});
        QQmlApplicationEngine engine;
        openGameWindow(engine, desktop, profile, audio);
        auto run = [&](const QString &code) {
            const auto result = engine.evaluate(code);
            QVERIFY2(!result.isError() && result.toBool(), qPrintable(result.toString()));
            QTRY_VERIFY(!engine.evaluate("win.dvr.busy").toBool());
            const auto error = engine.evaluate("win.dvr.problem").toString();
            QVERIFY2(error.isEmpty(), qPrintable(error));
        };
        run("win.dvr.send('settings', {settings:Object.assign({}, win.dvr.settings, {concurrency:1, storageCapBytes:44000000, freeSpaceReserveBytes:0})})");
        run(R"JS(
            var tomorrow = new Date(Date.now() + 86400000);
            var show = {kind:"weekly",stationId:"wbz-fm",enabled:true,timezone:"UTC",
                label:"Morning highlights",startTime:"12:00",endTime:"13:00",
                weekdays:[tomorrow.getUTCDay(),(tomorrow.getUTCDay()+1)%7,(tomorrow.getUTCDay()+2)%7]};
            win.dvr.send("schedule",{schedule:show})
        )JS");
        run(R"JS(
            var match = {kind:"once",stationId:"weei-fm",enabled:true,timezone:"UTC",
                label:"Pregame show",date:tomorrow.toISOString().slice(0,10),
                startTime:"13:00",endTime:"14:30",preRollSeconds:300};
            win.dvr.send("schedule",{schedule:match})
        )JS");
        auto value = [&](const QString &code) { return engine.evaluate("win.dvr." + code); };
        QTRY_COMPARE(value("week.scheduled.length").toInt(), 4);
        QCOMPARE(value("week.conflicts.length").toInt(), 1);
        click("libraryWeek");
        QTRY_VERIFY(item("weekList") && !value("busy").toBool());
        QCOMPARE(item("weekList")->property("count").toInt(), 4);
        QCOMPARE(value("capacity.projected").toInt(), 49500000);
        QVERIFY(label("weekCapacity").contains("library limit"));
        capture("week-planner");
        window->resize(760, 560);
        click("weekConflicts");
        QTRY_COMPARE(item("weekList")->property("count").toInt(), 2);
        capture("week-conflicts");
        click("weekConflicts");
        QTRY_COMPARE(item("weekList")->property("count").toInt(), 4);
        const auto key = value("week.scheduled[0].occurrenceKey").toString();
        QVERIFY(!key.isEmpty());
        click("weekSkip-" + key);
        QTRY_COMPARE(value("week.scheduled.length").toInt(), 3);
        QCOMPARE(value("week.conflicts.length").toInt(), 0);
        QCOMPARE(label("weekSkip-" + key), "Restore");
        QCOMPARE(value("schedules.length").toInt(), 2);
        QVERIFY(value("week.rows[0].skipped").toBool());
        QCOMPARE(value("capacity.projected").toInt(), 38700000);
        QVERIFY(!label("weekCapacity").contains("library limit"));
        capture("week-skipped");
        click("weekSkip-" + key);
        QTRY_COMPARE(value("week.scheduled.length").toInt(), 4);
        QCOMPARE(value("week.conflicts.length").toInt(), 1);
        QCOMPARE(label("weekSkip-" + key), "Skip once");
        click("weekEdit-" + key);
        QTRY_VERIFY(item("scheduleStart"));
        QCOMPARE(label("scheduleStart"), "12:00");
        click("closeSports");
        window->resize(1120, 896);
        QVERIFY(!engine.evaluate("feed.applyFixture('mlb', [], Date.now()); win.navigate(0)").isError());
        QTRY_VERIFY(item("emptyDailyAgenda"));
        click("emptyDailyAgenda");
        click("agendaRange");
        QTRY_VERIFY(item("agenda-schedule-" + key));
        capture("agenda-captures");
        click("agenda-schedule-" + key);
        QTRY_VERIFY(item("recordingWeekDialog"));
        QCOMPARE(item("recordingWeekDialog")->property("selectedKey").toString(), key);
        click("closeSports");
        QTRY_VERIFY(item("dailyAgendaList"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void savedGameReview() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}}));
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", tmp.filePath("library")});
        QQmlApplicationEngine engine;
        openGameWindow(engine, desktop, profile, audio);
        const auto seed = engine.evaluate(R"JS(
            var now = Date.now();
            var start = Math.floor(now / 60000) * 60000 + 7200000;
            function iso(ms) { return new Date(ms).toISOString(); }
            function stamp(ms) { return iso(ms).slice(11,16); }
            var fixture = {id:"mlb:321", league:"mlb", providerGameId:"321",
                awayTeam:{id:"mlb:10"}, homeTeam:{id:"mlb:2"}, status:"scheduled",
                startTime:iso(start), venue:"Fenway Park"};
            feed.applyFixture("mlb",[fixture],now);
            win.dvr.send("schedule", {schedule:{kind:"once",stationId:"weei-fm",
                enabled:true,timezone:"UTC",gameId:fixture.id,label:"Boston baseball",
                date:iso(start).slice(0,10),startTime:stamp(start),endTime:stamp(start+7200000),
                preRollSeconds:120,postRollSeconds:600}})
        )JS");
        QVERIFY2(!seed.isError() && seed.toBool(), qPrintable(seed.toString()));
        auto booking = [&] { return audio.library()["schedules"].toList().value(0).toMap(); };
        QTRY_VERIFY(!booking().isEmpty());
        const auto original = booking();
        const auto station = audio.stationId();
        const auto id = original.value("id").toString();
        QVERIFY(!engine.evaluate(R"JS(
            fixture.startTime = iso(start + 3600000);
            fixture.radio = {home:["WBZ-FM"]};
            feed.applyFixture("mlb",[fixture],now+1000);
            win.navigate(0)
        )JS").isError());
        QTRY_VERIFY(item("followingNextBooking"));
        QTRY_VERIFY(item("followingAttention"));
        capture("following-review");
        click("followingAttention");
        QTRY_VERIFY(item("scheduleChange-" + id));
        QVERIFY(item("scheduleBroadcast-" + id));
        capture("saved-change");
        click("editSchedule-" + id);
        QTRY_VERIFY(item("useNewGameTime") && item("useListedStation"));
        click("useNewGameTime");
        click("useListedStation");
        QCOMPARE(booking(), original);
        QCOMPARE(label("scheduleStart"), engine.evaluate("stamp(start+3600000)").toString());
        QCOMPARE(label("scheduleEnd"), engine.evaluate("stamp(start+10800000)").toString());
        click("submitRecording");
        QTRY_COMPARE(label("submitRecording"), "Save schedule");
        QCOMPARE(booking(), original);
        click("submitRecording");
        QTRY_COMPARE(booking()["stationId"].toString(), "wbz-fm");
        QCOMPARE(booking()["id"].toString(), id);
        QCOMPARE(booking()["preRollSeconds"].toInt(), 120);
        QCOMPARE(booking()["postRollSeconds"].toInt(), 600);
        QCOMPARE(booking()["gameId"].toString(), "mlb:321");
        QCOMPARE(audio.stationId(), station);
        QTRY_VERIFY(!item("scheduleChange-" + id) && !item("scheduleBroadcast-" + id));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void recorderAvailabilityAndSchedule() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}}));
        TestDesktop desktop;
        QFile obstruction(tmp.filePath("blocked"));
        QVERIFY(obstruction.open(QIODevice::WriteOnly));
        obstruction.close();
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", tmp.filePath("blocked/library")});
        QQmlApplicationEngine engine;
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "library",
                         {{"liveMode", true}, {"scorePolling", false},
                          {"desktopService", QVariant::fromValue(&desktop)},
                          {"audioService", QVariant::fromValue(&audio)},
                          {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->resize(760, 560);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        QTRY_COMPARE(label("libraryEmptyTitle"), "Loading library…");
        QVERIFY(!item("libraryEmptyAction"));
        QVERIFY(!item("libraryEmptyReason"));
        QVERIFY(!label("libraryStatus").contains("Loading"));
        const auto recordingsTab = [this] { return item("libraryRecordings")->mapToScene(QPointF()); };
        const auto startingTab = recordingsTab();
        capture("library-loading");
        audio.retry();
        QTRY_COMPARE(label("libraryEmptyTitle"), "Recorder unavailable");
        QVERIFY(audio.ready());
        QVERIFY(!label("libraryEmptyReason").isEmpty());
        QVERIFY(item("recordNow") && !item("recordNow")->isEnabled());
        QCOMPARE(label("libraryEmptyAction"), "Retry");
        QCOMPARE(recordingsTab(), startingTab);
        QVERIFY(label("libraryStatus") != label("libraryEmptyTitle"));
        capture("library-unavailable");
        click("librarySchedules");
        QTRY_COMPARE(label("libraryEmptyTitle"), "Recorder unavailable");
        QVERIFY(item("openTeamRecord") && !item("openTeamRecord")->isEnabled());
        QVERIFY(obstruction.remove());
        click("libraryEmptyAction");
        QTRY_VERIFY(audio.library()["available"].toBool());
        click("libraryRecordings");
        QTRY_COMPARE(label("libraryEmptyTitle"), "No recordings yet");
        QCOMPARE(label("libraryEmptyAction"), "Record now");
        QVERIFY(item("libraryEmptyAction")->isEnabled());
        QCOMPARE(recordingsTab(), startingTab);
        capture("library-restored");

        QVariantMap rule{{"kind", "once"}, {"stationId", "weei-fm"}, {"stationName", "WEEI"},
                         {"date", QDate(QDate::currentDate().year() + 1, 12, 31).toString(Qt::ISODate)},
                         {"label", "New Year's Eve overnight sports roundup and postgame interviews"},
                         {"startTime", "23:55"}, {"endTime", "01:00"}, {"timezone", "America/Los_Angeles"},
                         {"preRollSeconds", 150}, {"postRollSeconds", 305}, {"enabled", true}};
        QVERIFY(audio.libraryCommand("schedule", {{"revision", audio.library()["revision"]}, {"schedule", rule}}));
        QTRY_COMPARE(audio.library()["schedules"].toList().size(), 1);
        const QString id = audio.library()["schedules"].toList().first().toMap()["id"].toString();
        click("compactButton");
        click("compactSchedules");
        for (const auto size : {QSize(480, 480), QSize(360, 240)}) {
            window->resize(size);
            QTRY_COMPARE(label("compactProgram-" + id), "Program  Dec 31 23:55–Jan 1 01:00");
            QCOMPARE(label("compactCapture-" + id), "Capture  Dec 31 23:52:30–Jan 1 01:05:05");
            QCOMPARE(label("compactZone-" + id), "America/Los_Angeles");
            QTRY_VERIFY(item("compactArtwork-" + id));
            QCOMPARE(item("compactArtwork-" + id)->property("stationId").toString(), "weei-fm");
            QVERIFY(item("compactNowArtwork"));
            QVERIFY(QQuickTest::qWaitForPolish(window));
            for (const auto prefix : {"compactProgram-", "compactCapture-", "compactZone-"}) {
                auto *line = item(prefix + id);
                QVERIFY(!line->property("truncated").toBool());
                QVERIFY(line->mapToScene({0, line->height()}).y() <= item("compactNow")->mapToScene({0, 0}).y());
            }
            capture("schedule-overnight-" + QString::number(size.width()));
        }
        rule["id"] = id;
        rule["enabled"] = false;
        QVERIFY(audio.libraryCommand("schedule", {{"revision", audio.library()["revision"]}, {"schedule", rule}}));
        QTRY_VERIFY(item("compactItem-" + id) && item("compactItem-" + id)->property("hint").toString().contains("Paused"));
        QVERIFY(!item("compactCapture-" + id));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        window->close();
    }

    void profileBackupWorkflow() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}, {"highContrast", true}}));
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", tmp.filePath("DVR")});
        QQmlApplicationEngine engine;
        openGameWindow(engine, desktop, profile, audio);
        QVERIFY(!QTest::currentTestFailed());
        // Observe the restart request without quitting the entire test process.
        disconnect(&engine, &QQmlEngine::quit, nullptr, nullptr);
        QSignalSpy quit(&engine, &QQmlEngine::quit);
        QVERIFY(profile.save({{"highContrast", false}}));
        QVERIFY(profile.backups().size() >= 2);
        click("settings");
        QTRY_VERIFY(item("settingsProfileBackups"));
        click("settingsProfileBackups");
        QTRY_VERIFY(item("profileBackupPreview1"));
        capture("profile-backups");
        click("profileBackupPreview1");
        QTRY_VERIFY(item("profileBackupRestore"));
        window->resize(760, 560);
        capture("profile-restore");
        QVERIFY(window->setProperty("clipOpen", true));
        click("profileBackupRestore");
        QCOMPARE(quit.count(), 0);
        QVERIFY(!profile.restored());
        QVERIFY(window->setProperty("clipOpen", false));
        QTRY_VERIFY(engine.evaluate("win.updateBlockReason() === ''").toBool());
        click("profileBackupRestore");
        QTRY_COMPARE(quit.count(), 1);
        QVERIFY(profile.restored());
        QFile saved(tmp.filePath("profile.json"));
        QVERIFY(saved.open(QIODevice::ReadOnly));
        QVERIFY(QJsonDocument::fromJson(saved.readAll()).object()["settings"].toObject()["highContrast"].toBool());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        window->close();
    }

    void stationHealth() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        const QVariantMap saved{{"nhl:123", "wbz-fm"}};
        QVERIFY(profile.save({{"motion", false}, {"gameStations", saved}, {"rewindMinutes", 0}}));
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        const auto base = "http://127.0.0.1:" + QByteArray::number(server.serverPort());
        const auto weei = qgetenv("A_SPORTS_APP_WEEI_URL"), wbz = qgetenv("A_SPORTS_APP_WBZ_URL");
        const auto restore = qScopeGuard([&] {
            for (auto [key, value] : {std::pair{"A_SPORTS_APP_WEEI_URL", weei}, std::pair{"A_SPORTS_APP_WBZ_URL", wbz}}) {
                if (value.isNull())
                    qunsetenv(key);
                else
                    qputenv(key, value);
            }
        });
        QVERIFY(qputenv("A_SPORTS_APP_WEEI_URL", base + "/away"));
        QVERIFY(qputenv("A_SPORTS_APP_WBZ_URL", base + "/home"));
        QFile file(QFINDTESTDATA("../audio/ballpark.mp3"));
        QVERIFY(file.open(QIODevice::ReadOnly));
        const auto track = file.readAll();
        bool down = true;
        int requests = 0;
        connect(&server, &QTcpServer::newConnection, &server, [&] {
            auto *socket = server.nextPendingConnection();
            connect(socket, &QTcpSocket::readyRead, socket, [&, socket, served = false]() mutable {
                if (served || !socket->canReadLine())
                    return;
                served = true;
                const auto request = socket->readLine();
                const bool home = request.startsWith("GET /home ");
                QVERIFY(home || request.startsWith("GET /away "));
                ++requests;
                if (home && down) {
                    socket->write("HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n");
                    socket->disconnectFromHost();
                } else {
                    socket->write("HTTP/1.1 200 OK\r\nContent-Type: audio/mpeg\r\nConnection: close\r\n\r\n");
                    socket->write(track);
                }
            });
        });
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", tmp.filePath("DVR")});
        QQmlApplicationEngine engine;
        openGameWindow(engine, desktop, profile, audio);
        QVERIFY(!QTest::currentTestFailed());
        const auto seed = engine.evaluate(R"JS(
            var now = Date.now();
            feed.applyFixture("nhl", [{id:"nhl:123", providerGameId:"123", league:"nhl",
                isValid:true, status:"live", startTime:new Date(now-60000).toISOString(),
                awayTeam:{id:"nhl:10"}, homeTeam:{id:"nhl:6"}, awayScore:1, homeScore:1,
                radio:{home:["WBZ-FM"],away:["WEEI"]}}], now);
            win.navigate(3);
        )JS");
        QVERIFY2(!seed.isError(), qPrintable(seed.toString()));
        QCOMPARE(requests, 0);
        QTRY_VERIFY(item("stationInfo-weei-fm"));
        click("stationInfo-weei-fm");
        QTRY_VERIFY(item("infoCheck") && item("infoCheck")->isEnabled());
        QCOMPARE(requests, 0);
        click("infoCheck");
        QTRY_VERIFY(label("infoHealth").startsWith("Audio detected"));
        QCOMPARE(audio.state(), "idle");
        click("closeSports");
        click("stationHealth");
        QTRY_VERIFY2(item("automaticStationChecks"), qPrintable(warnings.join('\n')));
        click("automaticStationChecks");
        QVERIFY(profile.settings()["checkFavoriteStations"].toBool());
        click("automaticStationChecks");
        QVERIFY(!profile.settings().contains("checkFavoriteStations"));
        QTRY_COMPARE(label("healthStatus-weei-fm"), "Audio detected");
        click("healthCheck-wbz-fm");
        QTRY_COMPARE(label("healthStatus-wbz-fm"), "Access denied");
        QCOMPARE(audio.state(), "idle");
        QCOMPARE(requests, 2);
        capture("station-health");
        window->resize(760, 560);
        click("healthFilter-issues");
        QTRY_COMPARE(item("healthList")->property("count").toInt(), 1);
        capture("station-issues");
        click("healthFeeds-wbz-fm");
        QTRY_VERIFY(item("broadcast-weei-fm"));
        QVERIFY(item("check-broadcast-wbz-fm"));
        capture("station-alternatives");
        QCOMPARE(requests, 2);
        click("check-broadcast-wbz-fm");
        QTRY_COMPARE(requests, 3);
        QTRY_VERIFY(engine.evaluate("!win.stationHealth.busy").toBool());
        QCOMPARE(audio.state(), "idle");
        QTRY_VERIFY(item("broadcast-wbz-fm"));
        click("broadcast-wbz-fm");
        QTRY_VERIFY_WITH_TIMEOUT(audio.stationUnavailable(), 15000);
        QTRY_VERIFY(item("playerAlternatives"));
        QCOMPARE(requests, 7);
        capture("station-failure");
        engine.evaluate("win.switchSize()");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        capture("station-failure-compact");
        click("playerAlternatives");
        QTRY_VERIFY(item("broadcast-weei-fm"));
        click("broadcast-weei-fm");
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.stationId() == "weei-fm", 6000);
        QCOMPARE(profile.settings()["gameStations"].toMap(), saved);
        down = false;
        click("stationHealth");
        QTRY_VERIFY(item("healthCheck-wbz-fm"));
        click("healthFilter-issues");
        QTRY_COMPARE(item("healthList")->property("count").toInt(), 1);
        click("checkBundled");
        QTRY_VERIFY(engine.evaluate("!win.stationHealth.busy").toBool());
        QTRY_COMPARE(item("healthList")->property("count").toInt(), 0);
        click("healthFilter-all");
        QTRY_COMPARE(label("healthStatus-wbz-fm"), "Audio detected");
        QVERIFY(audio.playing());
        QCOMPARE(audio.stationId(), "weei-fm");
        QCOMPARE(requests, 9);
        QVERIFY(audio.library()["schedules"].toList().isEmpty());
        click("closeSports");
        // Switch between two pinned broadcasts from the small player. This
        // exercises the real helper with a local fixture and no speaker output.
        const auto pins = engine.evaluate(R"JS(
            feed.applyFixture("mlb", [{id:"mlb:456", providerGameId:"456", league:"mlb",
                isValid:true, status:"live", startTime:new Date(now-180000).toISOString(),
                awayTeam:{id:"mlb:7"}, homeTeam:{id:"mlb:2"}, awayScore:2, homeScore:1,
                radio:{home:["WEEI"]}}], Date.now());
            win.session.catalog.toggleScorePin("nhl:123");
            win.session.catalog.toggleScorePin("mlb:456");
            win.session.radio.toggleScore("nhl:123");
            win.switchSize();
        )JS");
        QVERIFY2(!pins.isError(), qPrintable(pins.toString()));
        QTRY_VERIFY(item("compactPinnedRadio"));
        click("compactPinnedRadio");
        QTRY_VERIFY(item("pinFeed-nhl:123-wbz-fm"));
        // The initial hockey fixture claims WEEI too. Do not offer either
        // shared assignment until a corrected listing resolves the overlap.
        QVERIFY(!item("pinFeed-mlb:456-weei-fm"));
        const auto corrected = engine.evaluate(R"JS(
            feed.applyFixture("nhl", [{id:"nhl:123", providerGameId:"123", league:"nhl",
                isValid:true, status:"live", startTime:new Date(now-60000).toISOString(),
                awayTeam:{id:"nhl:10"}, homeTeam:{id:"nhl:6"}, awayScore:1, homeScore:1,
                radio:{home:["WBZ-FM"]}}], Date.now());
        )JS");
        QVERIFY(!corrected.isError());
        QTRY_VERIFY(item("pinFeed-mlb:456-weei-fm"));
        QCOMPARE(requests, 9);
        capture("pinned-radio-compact");
        click("pinFeed-nhl:123-wbz-fm");
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.stationId() == "wbz-fm", 6000);
        QTRY_COMPARE(engine.evaluate("win.session.radio.linkedId").toString(), "nhl:123");
        QVERIFY(engine.evaluate("win.session.radio.rows['nhl:123'].masked").toBool());
        QTest::keyClick(window, Qt::Key_P, Qt::ControlModifier | Qt::ShiftModifier);
        QTRY_VERIFY(item("pinFeed-mlb:456-weei-fm"));
        click("pinFeed-mlb:456-weei-fm");
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.stationId() == "weei-fm", 6000);
        QTRY_COMPARE(engine.evaluate("win.session.radio.linkedId").toString(), "mlb:456");
        QCOMPARE(profile.settings()["gameStations"].toMap(), saved);
        QVERIFY(window->property("compact").toBool());
        QVERIFY(audio.library()["schedules"].toList().isEmpty());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        window->close();
    }

    void catchUpGame() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}, {"favoriteTeams", QStringList{"mlb:2"}}}));
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        const auto previous = qgetenv("A_SPORTS_APP_WEEI_URL");
        const auto restoreUrl = qScopeGuard([&] {
            if (previous.isNull())
                qunsetenv("A_SPORTS_APP_WEEI_URL");
            else
                qputenv("A_SPORTS_APP_WEEI_URL", previous);
        });
        const auto url = "http://127.0.0.1:" + QByteArray::number(server.serverPort()) + "/weei";
        QVERIFY(qputenv("A_SPORTS_APP_WEEI_URL", url));
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", tmp.filePath("DVR")});
        QQmlApplicationEngine engine;
        openGameWindow(engine, desktop, profile, audio);
        QVERIFY(!QTest::currentTestFailed());
        const auto seed = engine.evaluate(R"JS(
            var now = Date.now();
            var fixture = {id:"mlb:321", providerGameId:"321", league:"mlb", venueProvider:"espn",
                isValid:true, status:"live", startTime:new Date(now-3600000).toISOString(),
                awayTeam:{id:"mlb:1", providerTeamId:"1", abbreviation:"BAL"},
                homeTeam:{id:"mlb:2", providerTeamId:"2", abbreviation:"BOS"},
                awayScore:2, homeScore:3, periodLabel:"Bot 7th", clock:"1 out",
                radio:{home:["WEEI 93.7"]}, venue:"Fenway Park"};
            feed.applyFixture("mlb", [fixture], now);
            win.navigate(0);
        )JS");
        QVERIFY2(!seed.isError(), qPrintable(seed.toString()));
        QTRY_COMPARE(label("heroScore"), "2 – 3");
        click("tab1");
        click("scoreGridMode");
        QTRY_VERIFY(item("record-mlb:321") && item("listen-mlb:321"));
        QVERIFY(!item("replay-mlb:321"));
        click("record-mlb:321");
        QTRY_COMPARE(window->property("overlay").toString(), "Record");
        QCOMPARE(engine.evaluate("win.dvr.draft.gameId").toString(), "mlb:321");
        QCOMPARE(engine.evaluate("win.dvr.draft.stationId").toString(), "weei-fm");
        QVERIFY(!engine.evaluate("win.overlay=''").isError());
        click("game-mlb:321");
        QTRY_COMPARE(window->property("overlay").toString(), "GameDay");
        QCOMPARE(window->property("previewId").toString(), "mlb:321");
        QTRY_VERIFY(item("reportRows") && item("dayListen"));
        QVERIFY(!server.hasPendingConnections());
        QVERIFY(engine.evaluate("win.dvr.setRecordingNotifications(true)").toBool());
        QVERIFY(engine.evaluate("win.dvr.send('settings', {settings:Object.assign({}, win.dvr.settings, {freeSpaceReserveBytes:0})})").toBool());
        QTRY_VERIFY(!engine.evaluate("win.dvr.busy").toBool());
        const auto scheduled = engine.evaluate(R"JS(
            var start = new Date(Date.now() + 60000);
            win.dvr.send("schedule", {schedule: {kind:"once", stationId:"weei-fm",
                label:"Boston baseball",gameId:fixture.id, enabled:true, timezone:"UTC",
                date:start.toISOString().slice(0,10), startTime:start.toISOString().slice(11,16),
                endTime:new Date(+start+3600000).toISOString().slice(11,16), preRollSeconds:120}})
        )JS");
        QVERIFY2(scheduled.toBool() && !scheduled.isError(), qPrintable(scheduled.toString()));
        QTRY_VERIFY2_WITH_TIMEOUT(server.hasPendingConnections(), qPrintable(engine.evaluate("win.dvr.error").toString()), 10000);
        auto *socket = server.nextPendingConnection();
        QTRY_VERIFY(socket->canReadLine());
        QVERIFY(socket->readLine().startsWith("GET /weei "));
        QFile track(QFINDTESTDATA("../audio/ballpark.mp3"));
        QVERIFY(track.open(QIODevice::ReadOnly));
        socket->write("HTTP/1.1 200 OK\r\nContent-Type: audio/mpeg\r\nConnection: close\r\n\r\n");
        // Keep the connection moving at the fixture's source rate. A single
        // burst followed by silence is a stalled stream to the recorder.
        const auto bytes = track.readAll();
        QTimer stream;
        connect(&stream, &QTimer::timeout, socket, [socket, bytes, offset = 0]() mutable {
            if (socket->state() != QAbstractSocket::ConnectedState)
                return;
            const int length = qMin(1000, int(bytes.size()) - offset);
            socket->write(bytes.constData() + offset, length);
            offset += length;
            if (offset == bytes.size())
                offset = 45;
        });
        stream.start(100);
        const auto row = [&] { return audio.library()["recordings"].toList().value(0).toMap(); };
        QTRY_VERIFY_WITH_TIMEOUT(row()["growingFrames"].toLongLong() >= 2 * 48000, 15000);
        const auto id = row()["id"].toString();
        QCOMPARE(row()["gameId"].toString(), "mlb:321");
        QTRY_COMPARE(engine.evaluate("win.dvr.matchups[fixture.id]?.b").toString(), "mlb:2");
        QTRY_VERIFY(item("gamePlayback") && item("gamePlayback")->isEnabled());
        QCOMPARE(label("gamePlayback"), "Listen from beginning");
        click("dayProtection");
        QTRY_VERIFY(!item("reportRows"));
        capture("game-catch-up");
        click("gamePlayback");
        QTRY_COMPARE(audio.savedId(), id);
        QTRY_VERIFY(audio.positionMs() >= 250);
        audio.pause();
        QTRY_COMPARE(audio.state(), "paused");
        const int position = audio.positionMs();
        QVERIFY(engine.evaluate("win.dvr.canBookmark").toBool());
        QVERIFY(!engine.evaluate("win.dvr.bookmarkNow()").isError());
        QTRY_COMPARE(row()["bookmarks"].toList().size(), 1);
        QTRY_VERIFY(!engine.evaluate("win.dvr.busy").toBool());
        QVERIFY(engine.evaluate("win.dvr.send('stopRecord',{id:win.dvr.recordings[0].id})").toBool());
        QTRY_VERIFY_WITH_TIMEOUT(row()["playable"].toBool(), 10000);
        QCOMPARE(audio.savedId(), id);
        QCOMPARE(audio.positionMs(), position);
        QTRY_COMPARE(label("score-mlb:321"), "• – •");
        QTRY_VERIFY(item("replay-mlb:321"));
        capture("grid-catch-up");
        click("replay-mlb:321");
        QTRY_VERIFY(audio.playing());
        QCOMPARE(audio.savedId(), id);
        click("replay-mlb:321");
        QTRY_COMPARE(audio.state(), "paused");
        click("tab0");
        QTRY_COMPARE(label("heroScore"), "• – •");
        QVERIFY(!engine.evaluate("win.previewId=fixture.id; win.overlay='Details'").isError());
        QTRY_COMPARE(label("gamePlayback"), "Resume recording");
        window->resize(760, 560);
        capture("details-catch-up");
        window->resize(1120, 896);
        click("gamePlayback");
        QTRY_VERIFY(audio.playing());
        click("openGameRecording");
        QTRY_VERIFY(item("libraryList"));
        QVERIFY(!item("recordingMatchup"));
        QVERIFY(!engine.evaluate("win.session.radio.toggleScore(fixture.id)").isError());
        QTRY_VERIFY(item("recordingMatchup"));
        capture("game-library");
        window->resize(760,560);
        capture("game-library-small");
        window->resize(1120,896);
        QTRY_VERIFY(item("recordingMoments"));
        click("recordingMoments");
        QTRY_VERIFY(item("dayTab-moments") && item("gameDayPanel"));
        engine.globalObject().setProperty("dayPanel", engine.newQObject(item("gameDayPanel")));
        const auto report = engine.evaluate(R"JS(
            var rec = win.dvr.recordings[0];
            var startMs = Date.parse(rec.startedAt.replace(/(\.\d{3})\d+Z$/, "$1Z"));
            var event = {side:"home", score:"2 – 3", text:"Boston takes the lead on a double to left.",
                         period:"Bot 7", atMs:startMs+1500};
            var reportData = {plays:[event],scoring:[event],chapters:[{chapter:"Bottom of the seventh",atMs:startMs+50}]};
            dayPanel.report.cache = {[dayPanel.report.key]:{updated:now,attempt:now,data:reportData}};
            dayPanel.section;
        )JS");
        QVERIFY2(!report.isError(), qPrintable(report.toString()));
        QCOMPARE(report.toString(), "moments");
        QTRY_VERIFY(item("jumpEvent-2"));
        capture("game-moments");
        click("momentLater");
        QTRY_COMPARE(label("momentDelay"), "Radio +5 s");
        QTRY_VERIFY(!item("jumpEvent-1") && item("jumpEvent-0"));
        click("dayDetails");
        QTRY_COMPARE(window->property("overlay").toString(), "Details");
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(item("gameDayPanel"));
        engine.globalObject().setProperty("dayPanel", engine.newQObject(item("gameDayPanel")));
        QCOMPARE(engine.evaluate("dayPanel.section").toString(), "moments");
        QVERIFY(!engine.evaluate("dayPanel.report.cache = {[dayPanel.report.key]:{updated:now,attempt:now,data:reportData}}").isError());
        QTRY_COMPARE(label("momentDelay"), "Radio +5 s");
        click("momentEarlier");
        click("dayTab-scoring");
        QTRY_VERIFY(item("jumpEvent-0"));
        window->resize(760,560);
        capture("game-jump-small");
        window->resize(1120,896);
        click("dayProtection");
        QTRY_VERIFY(!item("reportRows") && !item("dayTab-moments") && !item("jumpEvent-0"));
        click("dayProtection");
        QVERIFY(!engine.evaluate("dayPanel.report.cache = {[dayPanel.report.key]:{updated:now,attempt:now,data:reportData}}").isError());
        click("dayTab-moments");
        QTRY_VERIFY(item("clipEvent-2"));
        click("clipEvent-2");
        QTRY_VERIFY(item("clipEditor"));
        QVERIFY(engine.evaluate("win.dvr.cut.moment && win.dvr.cut.playheadMs === 1500").toBool());
        capture("game-moment-clip");
        click("closeSports");
        QTRY_VERIFY(item("recordingMoments"));
        click("recordingMoments");
        QTRY_VERIFY(item("jumpEvent-0"));
        click("jumpEvent-0");
        QTRY_COMPARE(window->property("overlay").toString(), "");
        QTRY_VERIFY(audio.playing() && audio.savedId() == id);
        QVERIFY(!server.hasPendingConnections());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        window->close();
    }

    void gameDay() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}, {"favoriteTeams", QStringList{"mlb:2"}}}));
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        const auto previous = qgetenv("A_SPORTS_APP_WEEI_URL");
        const auto restoreUrl = qScopeGuard([&] {
            if (previous.isNull())
                qunsetenv("A_SPORTS_APP_WEEI_URL");
            else
                qputenv("A_SPORTS_APP_WEEI_URL", previous);
        });
        const auto url = "http://127.0.0.1:" + QByteArray::number(server.serverPort()) + "/weei";
        QVERIFY(qputenv("A_SPORTS_APP_WEEI_URL", url));
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", tmp.filePath("DVR")});
        QQmlApplicationEngine engine;
        openGameWindow(engine, desktop, profile, audio);
        QVERIFY(!QTest::currentTestFailed());
        const auto seed = engine.evaluate(R"JS(
            var now = Date.now();
            var fixture = {id:"mlb:321", providerGameId:"321", league:"mlb", venueProvider:"espn",
                isValid:true, status:"live", startTime:new Date(now-3600000).toISOString(),
                awayTeam:{id:"mlb:1", providerTeamId:"1", abbreviation:"BAL"},
                homeTeam:{id:"mlb:2", providerTeamId:"2", abbreviation:"BOS"},
                awayScore:2, homeScore:3, periodLabel:"Bot 7th", clock:"1 out",
                radio:{home:["WEEI 93.7"]}, venue:"Fenway Park"};
            feed.applyFixture("mlb", [fixture], now);
            win.navigate(0);
        )JS");
        QVERIFY2(!seed.isError(), qPrintable(seed.toString()));
        QTRY_COMPARE(label("heroScore"), "2 – 3");
        click("heroGameDay");
        QTRY_COMPARE(window->property("overlay").toString(), "GameDay");
        QCOMPARE(window->property("previewId").toString(), "mlb:321");
        QTRY_VERIFY(item("reportRows") && item("dayListen"));
        QVERIFY(!server.hasPendingConnections());
        click("dayListen");
        QTRY_VERIFY_WITH_TIMEOUT(server.hasPendingConnections(), 5000);
        auto *socket = server.nextPendingConnection();
        QTRY_VERIFY(socket->canReadLine());
        QVERIFY(socket->readLine().startsWith("GET /weei "));
        QFile track(QFINDTESTDATA("../audio/ballpark.mp3"));
        QVERIFY(track.open(QIODevice::ReadOnly));
        socket->write("HTTP/1.1 200 OK\r\nContent-Type: audio/mpeg\r\nConnection: close\r\n\r\n");
        socket->write(track.readAll());
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing(), 5000);
        QCOMPARE(audio.stationId(), "weei-fm");
        QCOMPARE(window->property("overlay").toString(), "GameDay");
        QTRY_VERIFY(item("dayPause") && item("reportRows"));
        capture("game-day");

        click("dayPause");
        QTRY_COMPARE(audio.state(), "paused");
        QTRY_COMPARE(label("dayScore"), "• – •");
        QVERIFY(!item("reportRows"));
        QVERIFY(!profile.settings()["protectedGames"].toStringList().isEmpty());
        // A new score must stay hidden while the listener is behind.
        QVERIFY(!engine.evaluate("fixture.awayScore++; feed.applyFixture('mlb', [fixture], now + 1000)").isError());
        QCOMPARE(label("dayScore"), "• – •");
        QVERIFY(!item("reportRows"));
        capture("game-day-protected");
        click("dayPause");
        QTRY_VERIFY(audio.playing());
        QCOMPARE(label("dayScore"), "• – •");
        click("dayProtection");
        QTRY_VERIFY(item("reportRows"));
        QTRY_COMPARE(label("heroScore"), "3 – 3");
        click("dayStop");
        QTRY_COMPARE(audio.state(), "idle");
        QCOMPARE(window->property("overlay").toString(), "GameDay");
        click("dayRecord");
        QTRY_VERIFY(item("recordStationList"));
        QVERIFY(engine.evaluate("win.dvr.draft.mode === 'once' && win.dvr.draft.stationId === 'weei-fm'"
                                " && win.dvr.draft.gameId === fixture.id").toBool());
        QVERIFY(audio.library()["schedules"].toList().isEmpty());
        QVERIFY(audio.library()["recordings"].toList().isEmpty());
        QVERIFY(!server.hasPendingConnections());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        window->close();
    }

    void smartReminder() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}, {"favoriteTeams", QStringList{"nhl:6"}},
                              {"alerts", true}, {"desktopAlerts", false}}));
        TestDesktop desktop;
        QTcpServer server;
        QVERIFY(server.listen(QHostAddress::LocalHost));
        const auto base = "http://127.0.0.1:" + QByteArray::number(server.serverPort());
        const auto previous = qgetenv("A_SPORTS_APP_WBZ_URL");
        const auto restoreUrl = qScopeGuard([&] {
            if (previous.isNull())
                qunsetenv("A_SPORTS_APP_WBZ_URL");
            else
                qputenv("A_SPORTS_APP_WBZ_URL", previous);
        });
        QVERIFY(qputenv("A_SPORTS_APP_WBZ_URL", base + "/listed"));
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", tmp.filePath("DVR")});
        QQmlApplicationEngine engine;
        openGameWindow(engine, desktop, profile, audio);
        QVERIFY(!QTest::currentTestFailed());
        engine.evaluate("win.navigate(0)");
        deliverReminder(engine);
        QVERIFY(!QTest::currentTestFailed());
        const auto day = window->property("noticeDay").toString();
        const auto replay = [&] {
            emit desktop.fallback("nhl:123", day, "TOR at BOS   ·   7:00 PM", "pregame-reminder");
        };
        capture("reminder");
        engine.evaluate("win.switchSize()");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        const auto station = engine.evaluate("win.session.station.name").toString();
        QVERIFY(!station.isEmpty());
        QTRY_VERIFY(label("reminderStation").contains(station));
        QVERIFY(!item("compactStations") && item("play"));
        capture("reminder-compact");
        window->resize(360, 240);
        QTRY_COMPARE(window->size(), QSize(360, 240));
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QVERIFY(label("reminderStation").contains(station));
        capture("reminder-min");
        auto *banner = item("reminderBanner");
        auto *player = item("compactPlayer");
        auto *matchup = item("compactHeader");
        QVERIFY(banner && player && matchup);
        QTRY_VERIFY(banner->mapRectToScene(banner->boundingRect()).top()
                    >= matchup->mapRectToScene(matchup->boundingRect()).bottom());
        QTRY_VERIFY(banner->mapRectToScene(banner->boundingRect()).bottom()
                    <= player->mapRectToScene(player->boundingRect()).top());
        for (const auto *button : {"reminderListen", "reminderRecord", "reminderGameDay", "reminderDetails"}) {
            auto *key = item(button);
            QVERIFY(key);
            QTRY_VERIFY(QRectF(QPointF(), window->size()).contains(key->mapRectToScene(key->boundingRect())));
        }
        click("dismissReminder");
        QVERIFY(!item("reminderBanner"));
        QVERIFY(item("compactStations") && !item("reminderStation"));
        replay();
        click("reminderRecord");
        QTRY_VERIFY(item("recordStationList"));
        QVERIFY(engine.evaluate("win.dvr.draft.stationId === 'wbz-fm' && win.dvr.draft.gameId === fixture.id"
                                " && win.dvr.draft.originalStartMs === start.getTime()").toBool());
        QCOMPARE(audio.state(), "idle");
        QVERIFY(audio.library()["schedules"].toList().isEmpty());
        emit desktop.reminderAction("nhl:123", day, "listen");
        QCOMPARE(window->property("overlay").toString(), "Record");
        QVERIFY(!server.hasPendingConnections());
        click("closeSports");
        replay();
        click("reminderGameDay");
        QTRY_COMPARE(window->property("overlay").toString(), "GameDay");
        QCOMPARE(window->property("previewId").toString(), "nhl:123");
        QCOMPARE(audio.state(), "idle");
        click("closeSports");
        replay();
        click("reminderDetails");
        QTRY_VERIFY(item("detailListen"));
        QCOMPARE(window->property("previewId").toString(), "nhl:123");
        click("closeSports");
        replay();
        click("reminderListen");
        QTRY_VERIFY_WITH_TIMEOUT(server.hasPendingConnections(), 5000);
        auto *socket = server.nextPendingConnection();
        QTRY_VERIFY(socket->canReadLine());
        QVERIFY(socket->readLine().startsWith("GET /listed "));
        QFile track(QFINDTESTDATA("../audio/ballpark.mp3"));
        QVERIFY(track.open(QIODevice::ReadOnly));
        socket->write("HTTP/1.1 200 OK\r\nContent-Type: audio/mpeg\r\nConnection: close\r\n\r\n");
        socket->write(track.readAll());
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing(), 5000);
        QCOMPARE(audio.stationId(), "wbz-fm");
        replay();
        QVERIFY(!item("reminderListen"));
        QVERIFY(item("reminderRecord"));
        // Pausing a linked game shields that game's own alerts. Verify an
        // ordinary station session, as if tuned from the station picker.
        engine.evaluate("win.dismissNotice(); win.session.radio.linkedKey = ''; win.switchSize()");
        QTRY_VERIFY(item("compactStations"));
        click("play");
        QTRY_COMPARE(audio.state(), "paused");
        const int paused = audio.positionMs();
        QTRY_VERIFY(audio.durationMs() - paused > 1000);
        replay();
        const auto tuned = engine.evaluate("win.session.station.name").toString();
        QVERIFY(tuned != station && !tuned.isEmpty());
        QTRY_VERIFY(label("reminderStation").contains(tuned));
        QVERIFY(label("liveButton").contains("Paused"));
        capture("reminder-paused");
        QCOMPARE(audio.positionMs(), paused);
        QVERIFY(item("reminderListen") && item("reminderRecord"));
        engine.evaluate("win.session.radio.toggleSpoilerMode()");
        QVERIFY(!item("reminderRecord"));
        emit desktop.reminderAction("nhl:123", day, "record");
        QVERIFY(window->property("overlay").toString().isEmpty());
        engine.evaluate("win.session.radio.toggleSpoilerMode(); fixture.status = 'postponed';"
                        "feed.applyFixture('nhl', [fixture], when + 1500)");
        replay();
        QVERIFY(!item("reminderDetails"));
        emit desktop.reminderAction("nhl:123", day, "record");
        QVERIFY(window->property("overlay").toString().isEmpty());
        QVERIFY(audio.library()["schedules"].toList().isEmpty());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        window->close();
    }

    void automaticTeamGames() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}, {"favoriteTeams", QStringList{"nhl:6"}}}));
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", tmp.filePath("DVR")});
        QQmlApplicationEngine engine;
        openGameWindow(engine, desktop, profile, audio);
        QVERIFY(!QTest::currentTestFailed());
        auto jobs = [&] { return audio.library()["schedules"].toList(); };
        auto first = [&] { return jobs().value(0).toMap(); };
        const auto seed = engine.evaluate(R"JS(
            // Exercise the real service and recorder with a synthetic slate and
            // no provider calls. All windows are several hours in the future.
            feed.transport = {request(route, done) {}};
            var slot = Math.floor(Date.now() / 60000) * 60000 + 4 * 3600000;
            var fixture = {id:"nhl:2026020123", providerGameId:"2026020123", league:"nhl",
                status:"scheduled", startTime:new Date(slot).toISOString(),
                awayTeam:{id:"nhl:6"}, homeTeam:{id:"nhl:8"}, venue:"Bell Centre",
                radio:{away:["WBZ-FM"]}};
            function publishGame() {
                feed.publish("nhl", {games:[fixture], errors:[]}, "", "nhl", feed.day("nhl"));
            }
            feed.enabled = true;
            publishGame();
        )JS");
        QVERIFY2(!seed.isError(), qPrintable(seed.toString()));
        QVERIFY(engine.evaluate("win.dvr.saveCatchUp({protectTeamGames:true})").toBool());
        click("librarySchedules");
        click("openTeamRecord");
        QTRY_VERIFY(item("saveTeamRule"));
        QVERIFY(jobs().isEmpty());
        QCOMPARE(label("teamDuration"), "180");
        click("teamOvertime");
        click("saveTeamRule");
        QTRY_VERIFY2_WITH_TIMEOUT(!jobs().isEmpty(), qPrintable(label("teamRecordSummary") + warnings.join(' ')), 5000);
        QCOMPARE(jobs().size(), 1);
        QCOMPARE(first()["stationId"].toString(), "wbz-fm");
        QCOMPARE(first()["teamGame"].toString(), "nhl:2026020123");
        QVERIFY(first()["autoExtend"].toBool());
        QCOMPARE(first()["preRollSeconds"].toInt(), 300);
        QCOMPARE(first()["postRollSeconds"].toInt(), 1800);
        QCOMPARE(first()["timezone"].toString(), "UTC");
        QTRY_VERIFY(label("teamPlan-nhl:2026020123").contains("Scheduled"));
        QVERIFY(engine.evaluate("win.gameAlerts.options(fixture.id).booked"
                                " && !win.gameAlerts.options(fixture.id).record").toBool());
        QTRY_VERIFY(profile.settings()["protectedGames"].toStringList().contains("nhl:2026020123"));
        QVERIFY(!engine.evaluate("win.session.radio.toggleScore(fixture.id)").isError());
        QTRY_VERIFY(profile.settings()["protectedGames"].toStringList().isEmpty());
        capture("team-rule");
        window->resize(760, 560);
        capture("team-rule-compact");
        window->resize(1120, 896);
        const auto oldStart = first()["startTime"];
        QVERIFY(!engine.evaluate("fixture.startTime=new Date(slot + 3600000).toISOString(); "
                                 "fixture.radio={away:['WEEI']}; publishGame()").isError());
        QTRY_COMPARE(first()["stationId"].toString(), "weei-fm");
        QVERIFY(first()["startTime"] != oldStart);
        QVERIFY(profile.settings()["protectedGames"].toStringList().isEmpty());
        QCOMPARE(jobs().size(), 1);
        QTRY_VERIFY(item("skipTeamGame-nhl:2026020123")->isEnabled());
        click("skipTeamGame-nhl:2026020123");
        QTRY_VERIFY(jobs().isEmpty());
        QTRY_COMPARE(label("skipTeamGame-nhl:2026020123"), "Restore");
        QVERIFY(engine.evaluate("win.gameAlerts.options(fixture.id).record").toBool());
        click("skipTeamGame-nhl:2026020123");
        QTRY_COMPARE(jobs().size(), 1);
        click("closeSports");
        QTRY_VERIFY(item("manageTeamGame-team-nhl-2026020123"));
        capture("team-schedules");
        click("manageTeamGame-team-nhl-2026020123");
        QTRY_VERIFY(item("removeTeamRule"));
        click("removeTeamRule");
        click("removeTeamRule");
        QTRY_VERIFY(jobs().isEmpty());
        QVERIFY(!profile.settings().contains("teamRecordings"));
        click("closeSports");
        QVERIFY(!engine.evaluate("win.previewId = fixture.id; win.overlay = 'Details'").isError());
        QTRY_VERIFY(item("recordTeam"));
        click("recordTeam");
        QTRY_VERIFY(item("saveTeamRule"));
        QVERIFY(jobs().isEmpty());
        QVERIFY(!profile.settings().contains("teamRecordings"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

#ifdef Q_OS_LINUX
    void loginRecorderUpdate() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}}));
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_FAKE_AUDIO"),
                    {"--fake", "live-recorder", "--live", "--library", tmp.filePath("DVR")});
        QQmlApplicationEngine engine;
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "library",
                      {{"liveMode", true},
                       {"scorePolling", false},
                       {"desktopService", QVariant::fromValue(&desktop)},
                       {"audioService", QVariant::fromValue(&audio)},
                       {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->resize(760, 560);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        audio.retry();
        QTRY_VERIFY(audio.ready() && audio.library()["loginUpdateAvailable"].toBool());
        click("openRecorder");
        QTRY_VERIFY(item("updateLogin") && item("updateLogin")->isEnabled());
        capture("recorder-update");
        click("updateLogin");
        QTRY_VERIFY(item("confirmLogin") && item("confirmLogin")->isEnabled());
        capture("recorder-update-confirm");
        click("cancelLogin");
        QVERIFY(audio.library()["loginUpdateAvailable"].toBool());
        click("updateLogin");
        click("confirmLogin");
        QTRY_VERIFY(!audio.library()["loginUpdateAvailable"].toBool());
        QVERIFY(audio.library()["loginEnabled"].toBool());
        QTRY_VERIFY(!item("updateLogin"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

#endif
    void metadataWorkflow() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}}));
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"),
                    {"--live", "--null-output", "--library", tmp.filePath("DVR")});
        QQmlApplicationEngine engine;
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "library",
                      {{"liveMode", true},
                       {"scorePolling", false},
                       {"desktopService", QVariant::fromValue(&desktop)},
                       {"audioService", QVariant::fromValue(&audio)},
                       {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        audio.retry();
        auto metadata = [&] { return audio.library()["metadata"].toMap(); };
        auto revision = [&] { return audio.library()["revision"].toLongLong(); };
        auto open = [&] {
            click("openRecorder");
            QTRY_VERIFY(item("openMetadata"));
            click("openMetadata");
            QTRY_VERIFY(item("metadataPath"));
        };
        QTRY_VERIFY_WITH_TIMEOUT(audio.ready() && metadata()["writable"].toBool(), 10000);
        click("openRecorder");
        QTRY_VERIFY(label("recorderReadiness").contains("No upcoming schedules"));
        capture("recorder");
        QVERIFY(item("changeLogin"));
        if (item("changeLogin")->isEnabled()) {
            click("changeLogin");
            QTRY_VERIFY(item("cancelLogin"));
            capture("login-confirm");
            click("cancelLogin");
            QVERIFY(!item("confirmLogin"));
            QVERIFY(!audio.library()["loginEnabled"].toBool());
        }
#ifdef Q_OS_LINUX
        // No active jobs. These controls only change the temporary profile.
        for (const QString key : {"sleepProtection", "notifyStarts", "notifyOutcomes"}) {
            click(key);
            QTRY_VERIFY(audio.library()["options"].toMap()[key].toBool());
        }
        QCOMPARE(audio.library()["sleepProtection"].toString(), "standby");
        for (const QString key : {"sleepProtection", "notifyStarts", "notifyOutcomes"}) {
            click(key);
            QTRY_VERIFY(!audio.library()["options"].toMap()[key].toBool());
        }
#endif
        click("openMetadata");
        QTRY_VERIFY(item("metadataPath"));
        click("metadataBackup");
        QTRY_COMPARE(metadata()["backups"].toList().value(0).toMap()["reason"].toString(), "Manual");
        const auto path = tmp.filePath("DVR backup.json");
        QVERIFY(item("metadataPath")->setProperty("text", path));
        click("metadataExport");
        QTRY_VERIFY(label("metadataStatus").contains("exported"));
        QFile exported(path);
        QVERIFY(exported.open(QIODevice::ReadOnly));
        const auto original = exported.readAll();
        exported.close();
        QVERIFY(!original.isEmpty());
        click("metadataExport");
        QTRY_VERIFY(label("metadataStatus").contains("never overwritten"));
        QVERIFY(exported.open(QIODevice::ReadOnly));
        QCOMPARE(exported.readAll(), original);
        exported.close();
        const auto before = revision();
        click("metadataPreview");
        QTRY_VERIFY(item("metadataRestore"));
        QCOMPARE(revision(), before);
        capture("metadata-preview");
        click("metadataCancel");
        QVERIFY(!item("metadataRestore"));
        QCOMPARE(revision(), before);
        click("metadataPreview");
        QTRY_VERIFY(item("metadataRestore"));
        // A file changed after review must never be applied with the old token.
        QVERIFY(exported.open(QIODevice::Append));
        QCOMPARE(exported.write(" "), 1);
        exported.close();
        click("metadataRestore");
        QTRY_VERIFY(label("metadataStatus").contains("preview again"));
        QVERIFY(!item("metadataRestore"));
        QCOMPARE(revision(), before);
        click("metadataSnapshot0");
        QTRY_VERIFY(item("metadataRestore"));
        click("closeSports");
        open();
        QVERIFY(!item("metadataRestore"));
        QCOMPARE(revision(), before);
        capture("metadata");
        click("metadataSnapshot0");
        QTRY_VERIFY(item("metadataRestore"));
        click("metadataRestore");
        QTRY_VERIFY(label("metadataStatus").contains("Metadata restored"));
        QCOMPARE(revision(), before + 1);
        QVERIFY(!item("metadataRestore"));
        QVERIFY(!metadata().contains("preview"));
        click("closeSports");
        window->close();
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void importWorkflow() {
        warnings.clear();
        QTemporaryDir workspace;
        QVERIFY(workspace.isValid());
        const auto write = [&](const QString &path, const QByteArray &bytes) {
            QFile file(workspace.filePath(path));
            QVERIFY(QDir().mkpath(QFileInfo(file).absolutePath()));
            QVERIFY(file.open(QIODevice::WriteOnly));
            QCOMPARE(file.write(bytes), bytes.size());
        };
        write(
            "legacy/sportray-desktop/profile.json",
            R"({"schemaVersion":1,"favoriteTeamIds":["nhl:6","nba:2"],"alertsEnabled":true,"tickerSpeed":"slow","closeGame":true,"enabledLeagues":["nhl","nba"]})");
        write(
            "legacy/sportray-widget/sportray.json",
            R"({"schemaVersion":3,"favoriteTeamIds":["nhl:6","nba:2","mlb:2","nfl:17","usa.1:189","eng.1:382"],"enabledLeagues":["nhl","nba","mlb","nfl","usa.1","eng.1"],"notifications":{"gameFinal":true,"gameStart":true,"pregameReminder":true,"pregameReminderLeadMinutes":60},"ticker":{"speed":"fast","position":"top"},"hideBettingOdds":true})");
        write("legacy/yakker-desktop/desktop.json",
              R"({"Listening":{"Station":"wbz-fm","Volume":65},"Buffer":15})");
        write("legacy/yakker-widget/stations.json", "[]");
        const auto paths = Migration::Paths::discover(workspace.path());
        auto profile = std::make_unique<Profile>(paths.profile({}));
        QVERIFY(profile->save({{"motion", false}}));
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"), {"--live", "--null-output"});
        audio.retry();
        QTRY_VERIFY(audio.ready());
        ImportService migration(workspace.path(), qEnvironmentVariable("SPORTS_TEST_APP"));
        {
            QQmlApplicationEngine engine;
            connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
                for (const auto &e : errors)
                    warnings << e.toString();
            });
            loadSportsWindow(engine, "library",
                          {{"liveMode", true},
                           {"scorePolling", false},
                           {"audioService", QVariant::fromValue(&audio)},
                           {"profile", QVariant::fromValue(profile.get())},
                           {"migration", QVariant::fromValue(&migration)}});
            QVERIFY(!engine.rootObjects().isEmpty());
            window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
            window->resize(1120, 896);
            QVERIFY(QTest::qWaitForWindowExposed(window));
            click("settings");
            click("importData");
            QTRY_VERIFY(!migration.busy());
            QVERIFY2(migration.report()["ready"].toBool(), qPrintable(migration.error()));
            click("import-sports-widget");
            QTRY_VERIFY(!migration.busy());
            QCOMPARE(migration.report()["teams"].toInt(), 6);
            capture("import");
            click("importExpand");
            QTRY_VERIFY(!item("import-sports-widget"));
            capture("import-review");
            click("importExpand");
            click("importStage");
            QTRY_VERIFY_WITH_TIMEOUT(!migration.busy(), 15000);
            QVERIFY2(migration.report()["staged"].toBool(), qPrintable(migration.error()));
            click("importActivate");
            QVERIFY(item("importConfirm"));
            capture("import-confirm");
            click("importCancel");
            QVERIFY(migration.pendingAction().isEmpty());
            click("closeSports");
            QVERIFY(profile->settings().value("favoriteTeams").toStringList().isEmpty());
            const auto id = migration.report()["token"].toString();
            QVERIFY(Migration::run(paths, "activate", {}, {}, id).contains("error"));
            QVERIFY(migration.requestSwitch("activate", id));
            QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        }
        profile.reset();
        QVERIFY(migration.reviewSports()["settings"].toMap().isEmpty());
        const auto id = migration.pendingToken();
        // The app, unlike this test executable, has the helper beside it inside the Mac bundle.
        QProcess activation;
        activation.start(qEnvironmentVariable("SPORTS_TEST_APP"),
                         {"--migration", migration.pendingAction(), "--workspace", workspace.path(),
                          "--token", id});
        QVERIFY2(activation.waitForFinished(), qPrintable(activation.errorString()));
        QCOMPARE(activation.exitStatus(), QProcess::NormalExit);
        QVERIFY2(activation.exitCode() == 0, activation.readAllStandardError().constData());
        QCOMPARE(QJsonDocument::fromJson(activation.readAllStandardOutput())["active"].toString(), id);
        QString error;
        QCOMPARE(Migration::active(paths, error), id);
        Profile copy(paths.profile(id));
        QVERIFY(copy.isOpen());
        QCOMPARE(copy.settings()["favoriteTeams"].toStringList().size(), 6);
        QCOMPARE(copy.settings()["stationId"].toString(), "wbz-fm");
        QVERIFY(!copy.settings()["alerts"].toBool());
        // Simulate post-import edits and a changed legacy installation. Review
        // must use only the original winning source and leave those edits alone.
        QVERIFY(copy.save({{"tickerSpeed", "normal"}}));
        write("legacy/sportray-widget/sportray.json", "{}");
        const auto before = copy.settings();
        const auto review = migration.reviewSports();
        QVERIFY2(review["error"].toString().isEmpty(), qPrintable(review["error"].toString()));
        QCOMPARE(review["source"].toString(), "Sportray widget");
        const QVariantMap expected{{"startAlerts", true}, {"tickerPosition", "top"},
                                   {"tickerSpeed", "fast"}, {"reminderMinutes", 60}};
        QCOMPARE(review["settings"].toMap(), expected);
        QCOMPARE(copy.settings(), before);
        write("data/imports/" + id + "/backup/metadata/sportray-widget/sportray.json", "{}");
        const auto changed = migration.reviewSports();
        QVERIFY(!changed["error"].toString().isEmpty());
        QVERIFY(changed["settings"].toMap().isEmpty());
        QCOMPARE(copy.settings(), before);
    }

    void savedOutputsRestart() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const QString id = "airplay-0123456789abcdef0123456789abcdef";
        {
            Profile first(tmp.path());
            const QVariantMap row{{"id", id}, {"name", "Bedroom"}, {"paired", true}, {"delayMs", 1100}};
            QVERIFY(first.save({{"rememberedOutputs", QVariantList{row}}, {"defaultDelayMs", 1700}}));
        }
        Profile profile(tmp.path());
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_FAKE_AUDIO"), {"--fake", "live-restart", "--live"});
        QQmlApplicationEngine engine;
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "radio", {{"liveMode", true}, {"scorePolling", false},
                         {"desktopService", QVariant::fromValue(&desktop)},
                         {"audioService", QVariant::fromValue(&audio)},
                         {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        audio.retry();
        QTRY_VERIFY(audio.ready());
        click("outputButton");
        QTRY_VERIFY(audio.ready() && !audio.outputBusy() && item("reconnectOutput-" + id));
        QCOMPARE(audio.state(), "idle");
        QVERIFY(audio.outputId().isEmpty());
        click("outputSettings");
        QCOMPARE(label("outputDelay"), "1.7 s");
        click("backToOutputs");
        click("forgetOutput-" + id);
        QTRY_VERIFY(!audio.outputBusy());
        QCOMPARE(profile.settings()["rememberedOutputs"].toList().size(), 1);
        QTRY_VERIFY(label("outputProblem").contains("keyring"));
        click("forgetOutput-" + id);
        QTRY_VERIFY(!audio.outputBusy() && profile.settings()["rememberedOutputs"].toList().isEmpty());
        QVERIFY(audio.ready() && audio.outputId().isEmpty());
        QCOMPARE(audio.state(), "idle");
        window->close();
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void airplayPicker() {
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_FAKE_AUDIO"), {"--fake", "live", "--live"});
        QQmlApplicationEngine engine;
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "radio", {{"liveMode", true}, {"scorePolling", false},
                         {"desktopService", QVariant::fromValue(&desktop)},
                         {"audioService", QVariant::fromValue(&audio)},
                         {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        audio.retry();
        QTRY_VERIFY(audio.ready());
        const QString id = "airplay-0123456789abcdef0123456789abcdef";
        const auto row = "outputDevice-" + id;
        click("outputButton");
        QTRY_VERIFY(item("discoverAirplay") && !audio.outputBusy());
        click("discoverAirplay");
        QTRY_VERIFY(item(row));
        capture("airplay-picker");
        click(row);
        QTRY_VERIFY(item("airplayPin") && item("airplayPin")->hasActiveFocus());
        QVERIFY(audio.outputBusy());
        capture("airplay-pair");
        click("cancelAirplay");
        QTRY_VERIFY(audio.pairingId().isEmpty() && item(row));
        click(row);
        QTRY_VERIFY(item("airplayPin"));
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(audio.pairingId().isEmpty() && !item("outputPicker"));
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        click("outputButton");
        QTRY_VERIFY(item(row) && !audio.outputBusy());
        capture("airplay-compact");
        click(row);
        QTRY_VERIFY(item("airplayPin") && item("airplayPin")->hasActiveFocus());
        for (auto key : {Qt::Key_0, Qt::Key_A, Qt::Key_1, Qt::Key_2})
            QTest::keyClick(window, key);
        QVERIFY(item("pairAirplay") && !item("pairAirplay")->isEnabled());
        QTest::keyClick(window, Qt::Key_3);
        QVERIFY(item("pairAirplay")->isEnabled());
        QVERIFY(item("airplayPin")->property("displayText").toString() != "0123");
        capture("airplay-pair-compact");
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(audio.outputId(), id);
        QTRY_VERIFY(!item("airplayPin") && item("outputDefault"));
        QCOMPARE(audio.state(), "idle");
        click("outputSettings");
        click("delayPlusSecond");
        click("delayPlusTenth");
        QCOMPARE(label("outputDelay"), "1.1 s");
        capture("delay-compact");
        click("rememberOutput");
        QTRY_VERIFY(!audio.outputBusy() && item("forgetOutput"));
        const auto saved = [&] { return profile.settings()["rememberedOutputs"].toList(); };
        QCOMPARE(saved().size(), 1);
        QCOMPARE(saved().first().toMap()["delayMs"].toInt(), 1100);
        QVERIFY(saved().first().toMap()["paired"].toBool());
        click("backToOutputs");
        click("outputDefault");
        QTRY_VERIFY(audio.outputId().isEmpty());
        QTRY_VERIFY(item("reconnectLabel-" + id) && item("reconnectLabel-" + id)->width() > 40);
        capture("saved-compact");
        click("outputSettings");
        QCOMPARE(label("outputDelay"), "0.0 s");
        click("delayPlusSecond");
        QCOMPARE(profile.settings()["defaultDelayMs"].toInt(), 1000);
        click("resetDelay");
        QCOMPARE(profile.settings()["defaultDelayMs"].toInt(), 0);
        click("closeOutputs");
        click("restore");
        QTRY_COMPARE(window->size(), QSize(1120, 896));
        click("outputButton");
        QTRY_VERIFY(!audio.outputBusy() && item("reconnectOutput-" + id));
        capture("saved-full");
        click("reconnectOutput-" + id);
        QTRY_COMPARE(audio.outputId(), id);
        QVERIFY(audio.pairingId().isEmpty());
        click("outputSettings");
        QCOMPARE(label("outputDelay"), "1.1 s");
        capture("delay-full");
        click("forgetOutput");
        QTRY_VERIFY(saved().isEmpty() && !audio.outputBusy());
        QCOMPARE(label("outputDelay"), "1.1 s");
        QCOMPARE(audio.outputId(), id);
        QCOMPARE(audio.state(), "idle");
        click("closeOutputs");
        window->close();
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    // Explicit manual check only. CI exercises the same controls on loopback.
    void castDiscovery() {
        if (qEnvironmentVariable("SPORTS_CHECK_CAST") != "1")
            QSKIP("Opt-in local network discovery without playback");
        checkDiscovery("Cast");
    }

    void airplayDiscovery() {
        if (qEnvironmentVariable("SPORTS_CHECK_AIRPLAY") != "1")
            QSKIP("Opt-in local network discovery without playback");
        checkDiscovery("Airplay");
    }

    void sonosDiscovery() {
        if (qEnvironmentVariable("SPORTS_CHECK_SONOS") != "1")
            QSKIP("Opt-in local network discovery without playback");
        checkDiscovery("Sonos");
    }

  private:
    void checkDiscovery(const QString &kind) {
        const auto prefix = kind.toLower();
        warnings.clear();
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        TestDesktop desktop;
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"), {"--live"});
        QQmlApplicationEngine engine;
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "radio", {{"liveMode", true}, {"scorePolling", false},
                         {"desktopService", QVariant::fromValue(&desktop)},
                         {"audioService", QVariant::fromValue(&audio)},
                         {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        audio.retry();
        QTRY_VERIFY_WITH_TIMEOUT(audio.ready(), 10000);
        click("outputButton");
        QTRY_VERIFY(item("outputDefault") && !audio.outputBusy());
        QVERIFY(item("discoverCast") && item("discoverSonos") && item("discoverAirplay"));
        click("discover" + kind);
        QTRY_VERIFY(audio.outputBusy());
        QTRY_VERIFY(!audio.outputBusy());
        QVERIFY2(audio.outputError().isEmpty(), qPrintable(audio.outputError()));
        QStringList ids;
        for (const auto &row : audio.outputDevices()) {
            const auto id = row.toMap()["id"].toString();
            if (id.startsWith(prefix + "-"))
                ids << id;
        }
        qInfo().noquote() << kind << "receivers found" << ids.size();
        QVERIFY(!ids.isEmpty());
        QTRY_VERIFY(item("outputDevice-" + ids.first()));
        capture(prefix + "-picker");
        click("closeOutputs");
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        click("outputButton");
        QTRY_VERIFY(item("outputDevice-" + ids.first()) && !audio.outputBusy());
        capture(prefix + "-compact");
        click("closeOutputs");
        QCOMPARE(audio.state(), "idle");
        QVERIFY(!audio.playing() && audio.outputId().isEmpty());
        window->close();
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

  private slots:
    void publicStations() {
        if (qEnvironmentVariable("SPORTS_CHECK_STATIONS") != "1")
            QSKIP("Opt in to the muted public station check with SPORTS_CHECK_STATIONS=1.");
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"volume", 0.0}}));
        Audio audio(qEnvironmentVariable("SPORTS_TEST_HELPER"), {"--live"});
        QQmlApplicationEngine engine;
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "radio",
                      {{"liveMode", true},
                       {"scorePolling", true},
                       {"audioService", QVariant::fromValue(&audio)},
                       {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        audio.retry();
        QTRY_VERIFY(audio.ready() && audio.volume() == 0.);
        click("play");
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.positionMs() > 500, 25000);
        QCOMPARE(audio.stationId(), "weei-fm");
        click("play");
        QTRY_COMPARE(audio.state(), "paused");
        const int cursor = audio.positionMs();
        const int end = audio.durationMs();
        for (int i = 0; i < 5; ++i) {
            click(QString("tab%1").arg(i));
            QCOMPARE(window->property("page").toInt(), i);
            QCOMPARE(audio.state(), "paused");
        }
        click("tab0");
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        QTRY_VERIFY_WITH_TIMEOUT(audio.durationMs() > end, 20000);
        QCOMPARE(audio.positionMs(), cursor);
        click("play");
        QTRY_VERIFY(audio.playing() && audio.positionMs() > cursor);
        click("liveButton");
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.durationMs() - audio.positionMs() < 1500,
                                 6000);
        click("restore");
        click("tab3");
        click("station-wbz-fm");
        QTRY_VERIFY_WITH_TIMEOUT(
            audio.playing() && audio.stationId() == "wbz-fm" && audio.positionMs() > 500, 25000);
        QCOMPARE(audio.volume(), 0.);
        click("stop");
        QTRY_COMPARE(audio.state(), "idle");
        window->close();
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join(QChar::LineFeed)));
    }
    void liveSession_data() {
        QTest::addColumn<QString>("league");
        QTest::addColumn<bool>("controls");
#ifdef Q_OS_LINUX
        if (qEnvironmentVariableIsSet("SPORTS_BENCHMARK_MS"))
            QTest::newRow("runtime") << QString("runtime") << false;
#endif
        QTest::newRow("chase") << QString("chase") << false;
        QTest::newRow("dvr") << QString("dvr") << false;
        QTest::newRow("radio") << QString() << false;
        QTest::newRow("presets") << QString("presets") << false;
        QTest::newRow("controls") << QString() << true;
        QTest::newRow("hockey") << QString("nhl") << false;
        QTest::newRow("baseball") << QString("mlb") << false;
    }
    void liveSession() {
        QFETCH(QString, league);
        QFETCH(bool, controls);
        warnings.clear();
        const auto helper = qEnvironmentVariable("SPORTS_TEST_HELPER");
        QVERIFY2(QFile::exists(helper), qPrintable(helper));
        QFile file(QFINDTESTDATA("../audio/ballpark.mp3"));
        QVERIFY(file.open(QIODevice::ReadOnly));
        const auto track = file.readAll();
        QVERIFY(track.size() > 400000);

        QTcpServer server;
        QVERIFY2(server.listen(QHostAddress::LocalHost), qPrintable(server.errorString()));
        const auto base = "http://127.0.0.1:" + QByteArray::number(server.serverPort());
        QVERIFY(qputenv("A_SPORTS_APP_WEEI_URL", base + "/weei"));
        QVERIFY(qputenv("A_SPORTS_APP_WBZ_URL", base + "/wbz"));
        int weei = 0, wbz = 0;
        bool outage = false;
        QPointer<QTcpSocket> latest;
        connect(&server, &QTcpServer::newConnection, &server, [&] {
            auto *socket = server.nextPendingConnection();
            connect(socket, &QTcpSocket::disconnected, socket, &QObject::deleteLater);
            connect(socket, &QTcpSocket::readyRead, socket, [&, socket, served = false]() mutable {
                if (served || !socket->canReadLine())
                    return;
                const auto request = socket->readLine();
                served = true;
                if (request.startsWith("GET /weei ")) {
                    ++weei;
                } else {
                    QVERIFY(request.startsWith("GET /wbz "));
                    ++wbz;
                }
                if (outage && (!league.isEmpty() || request.startsWith("GET /weei "))) {
                    socket->write("HTTP/1.1 503 Unavailable\r\nContent-Length: 0\r\n\r\n");
                    socket->disconnectFromHost();
                    return;
                }
                latest = socket;
                // Seed 40 seconds of history quickly, then keep the live edge
                // moving at roughly the fixture's 80 kbps encoding rate.
                socket->write("HTTP/1.1 200 OK\r\nContent-Type: audio/mpeg\r\nConnection: close\r\n");
                if (controls)
                    socket->write("icy-metaint: 400000\r\n");
                socket->write("\r\n");
                socket->write(track.constData(), 400000);
                if (controls)
                    socket->write(QByteArray("\x02StreamTitle='Community Sports';").leftJustified(33, '\0'));
                auto *timer = new QTimer(socket);
                // This loopback server shares the renderer's event loop. A
                // slow frame coalesces timer ticks, but a real station keeps
                // sending bytes. Catch up by elapsed time at the same rate.
                QElapsedTimer pacing;
                pacing.start();
                connect(timer, &QTimer::timeout, socket, [&, socket, pacing, offset = 400000]() mutable {
                    if (socket->state() != QAbstractSocket::ConnectedState)
                        return;
                    auto bytes = qMin<qint64>(pacing.restart() * 12, 24000);
                    while (bytes > 0) {
                        const auto count = qMin<qint64>(bytes, track.size() - offset);
                        socket->write(track.constData() + offset, count);
                        offset += int(count);
                        bytes -= count;
                        if (offset == track.size())
                            offset = 45; // Skip the fixture's ID3 header on repeats.
                    }
                });
                timer->start(50);
            });
        });

        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"volume", 0.32}, {"stationId", "weei-fm"},
                              {"favoriteTeams", QStringList{"nhl:6", "mlb:2"}}}));
        if (league == "dvr")
            QVERIFY(profile.save({{"alerts", true}, {"desktopAlerts", false}}));
        if (league == "presets")
            QVERIFY(profile.save({{"favoriteStations", QStringList{
                "weei-fm", "wbz-fm", "wscr", "wmvp-am", "wzgc-fm", "wbns-fm", "wkrk-fm"}}}));
        TestDesktop desktop;
        QStringList arguments{"--live", "--null-output"};
        if (!league.isEmpty() || !controls)
            arguments << "--library" << tmp.filePath("DVR");
        Audio audio(helper, arguments);
        QQmlApplicationEngine engine;
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "radio",
                      {{"liveMode", true},
                       {"scorePolling", false},
                       {"desktopService", QVariant::fromValue(&desktop)},
                       {"audioService", QVariant::fromValue(&audio)},
                       {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        auto *session = window->findChild<QObject *>("session");
        QVERIFY(session);
        audio.retry();
        QTRY_VERIFY_WITH_TIMEOUT(audio.ready(), 10000);
        QTRY_COMPARE(audio.volume(), 0.32);
        QCOMPARE(audio.state(), "idle");
        QVERIFY(!item("record"));
        QVERIFY(!item("waveform"));
        QCOMPARE(weei + wbz, 0);
        if (controls || !league.isEmpty()) {
            if (league == "runtime") {
                measureRuntime(audio, profile);
                QCOMPARE(weei, 1);
                QCOMPARE(wbz, 0);
            } else if (league == "chase") {
                QTest::keyClick(window, Qt::Key_R, Qt::ControlModifier);
                QTRY_VERIFY(item("pairingStation1"));
                click("pairingStation1");
                click("submitRecording");
                const auto row = [&] { return audio.library()["recordings"].toList().value(0).toMap(); };
                // Listen enables after a single Opus page (about 200 ms).
                // Leave room to advance past 250 ms and pause behind the
                // writer without first running into the uncommitted edge.
                QTRY_VERIFY_WITH_TIMEOUT(row()["growingFrames"].toLongLong() >= 2 * 48000, 15000);
                QTRY_VERIFY_WITH_TIMEOUT(item("listenGrowing") && item("listenGrowing")->isEnabled(), 15000);
                const auto id = row()["id"].toString();
                QVERIFY(!id.isEmpty());
                QCOMPARE(row()["stationId"].toString(), "wbz-fm");
                // The recorder can enable Listen before the Library's Flow
                // has drawn the new label. Aim at the rendered button and
                // verify that the pointer actually reaches it through the Flickable.
                QSignalSpy frames(window, &QQuickWindow::frameSwapped);
                window->update();
                QTRY_VERIFY(!frames.isEmpty());
                QVERIFY(QQuickTest::qWaitForPolish(window));
                QPointer<QQuickItem> listen = item("listenGrowing");
                QVERIFY(listen && listen->isEnabled());
                const auto center = listen->mapToScene(listen->boundingRect().center()).toPoint();
                QVERIFY(QRect(QPoint(), window->size()).contains(center));
                QTest::mouseMove(window, center);
                QTRY_VERIFY(listen && listen->property("hovered").toBool());
                QSignalSpy pressed(listen, SIGNAL(pressed()));
                QSignalSpy listened(listen, SIGNAL(clicked()));
                QSignalSpy replies(&audio, &Audio::libraryResult);
                QTest::mousePress(window, Qt::LeftButton, Qt::NoModifier, center);
                QTest::mouseRelease(window, Qt::LeftButton, Qt::NoModifier, center);
                QCOMPARE(pressed.count(), 1);
                QCOMPARE(listened.count(), 1);
                QTRY_VERIFY_WITH_TIMEOUT(!replies.isEmpty(), 10000);
                const auto reply = replies.first().first().toMap();
                QCOMPARE(reply["action"].toString(), "playGrowing");
                QVERIFY2(reply["error"].toString().isEmpty(), qPrintable(reply["error"].toString()));
                QTRY_COMPARE(audio.savedId(), id);
                QTRY_VERIFY2_WITH_TIMEOUT(audio.playing(), qPrintable(audio.state() + " " + audio.error()), 10000);
                QTRY_VERIFY(audio.positionMs() > 250);
                const int length = audio.durationMs();
                click("play");
                QTRY_COMPARE(audio.state(), "paused");
                const int position = audio.positionMs();
                // Extend the very file being read. The writer must keep advancing
                // after the new deadline is acknowledged, without moving the reader.
                const auto planned = row()["plannedEnd"].toString();
                const auto end = QDateTime::fromString(row()["captureEnd"].toString(), Qt::ISODate);
                QVERIFY(end.isValid());
                click("extendRecord15");
                QTRY_COMPARE(row()["extensionMinutes"].toInt(), 15);
                QCOMPARE(QDateTime::fromString(row()["captureEnd"].toString(), Qt::ISODate), end.addSecs(15 * 60));
                QCOMPARE(row()["plannedEnd"].toString(), planned);
                const int extendedLength = audio.durationMs();
                QTRY_VERIFY_WITH_TIMEOUT(audio.durationMs() > extendedLength, 10000);
                QCOMPARE(audio.state(), "paused");
                QCOMPARE(audio.savedId(), id);
                QCOMPARE(audio.positionMs(), position);
                QCOMPARE(row()["status"].toString(), "recording");
                capture("chase");
                click("savedSpeed-1.25");
                QTRY_COMPARE(audio.speed(), 1.25);
                click("stop");
                QTRY_VERIFY(audio.savedId().isEmpty() && row()["resumePosition"].toDouble() > 0);
                QCOMPARE(wbz, 1);
                click("compactButton");
                click("compactLibrary");
                QTRY_VERIFY(item("compactItem-" + id));
                capture("chase-mini");
                click("compactItem-" + id);
                QTRY_VERIFY(audio.playing() && audio.positionMs() >= position - 2);
                QVERIFY(item("compactSpeed") && item("compactBookmark") && !item("compactClip"));
                QTRY_VERIFY(item("compactBookmark")->isEnabled());
                click("compactBookmark");
                QTRY_COMPARE(row()["bookmarks"].toList().size(), 1);
                const auto mark = row()["bookmarks"].toList().first().toMap();
                QVERIFY(mark["position"].toDouble() > 0);
                capture("compact-growing-bookmark");
                click("liveButton");
                QTRY_VERIFY(audio.savedId().isEmpty() && audio.playing() && audio.stationId() == "wbz-fm");
                QCOMPARE(weei, 0);
                QCOMPARE(wbz, 2);
                click("restore");
                click("tab4");
                QTRY_VERIFY(item("restartGrowing"));
                click("restartGrowing");
                QTRY_COMPARE(audio.savedId(), id);
                click("stopRecord");
                click("confirmLibraryEdit");
                QTRY_VERIFY_WITH_TIMEOUT(row()["playable"].toBool(), 10000);
                QCOMPARE(audio.savedId(), id);
                QVERIFY(audio.durationMs() >= length);
                QCOMPARE(audio.library()["activeCount"].toInt(), 0);
                QCOMPARE(row()["extensionMinutes"].toInt(), 15);
                QCOMPARE(row()["bookmarks"].toList().value(0).toMap(), mark);
                click("stop");
                QTRY_VERIFY(audio.savedId().isEmpty() && item("playSaved"));
                click("playSaved");
                QTRY_VERIFY(audio.playing() && audio.savedId() == id && audio.positionMs() > 0);
                QVERIFY(audio.durationMs() >= extendedLength);
                QCOMPARE(wbz, 2);
                click("liveButton");
                QTRY_VERIFY(audio.savedId().isEmpty() && audio.playing() && audio.stationId() == "wbz-fm");
                QCOMPARE(wbz, 3);
                QCOMPARE(weei, 0);
                QCOMPARE(row()["id"].toString(), id);
                QCOMPARE(audio.library()["activeCount"].toInt(), 0);
                click("stop");
                QTRY_COMPARE(audio.state(), "idle");
            } else if (league == "presets") {
                click("filter");
                QTRY_VERIFY(item("presetDown-weei-fm"));
                click("presetDown-weei-fm");
                const auto first = [&] { return profile.settings()["favoriteStations"].toStringList().value(0); };
                QTRY_COMPARE(first(), "wbz-fm");
                QTest::keyClick(window, Qt::Key_Up, Qt::AltModifier);
                QTRY_COMPARE(first(), "weei-fm");
                capture("radio-order");
                QTest::keyClick(window, Qt::Key_2);
                QTRY_COMPARE(session->property("stationId").toString(), "wbz-fm");
                click("compactButton");
                QTRY_VERIFY(item("compactPresets"));
                QVERIFY(!item("preset-weei-fm"));
                click("compactPresets");
                QTRY_VERIFY(item("preset-weei-fm"));
                click("preset-weei-fm");
                QTRY_COMPARE(session->property("stationId").toString(), "weei-fm");
                click("nextStation");
                QTRY_COMPARE(session->property("stationId").toString(), "wbz-fm");
                QTest::keyClick(window, Qt::Key_Left, Qt::ControlModifier);
                QTRY_COMPARE(session->property("stationId").toString(), "weei-fm");
                QCOMPARE(audio.state(), "idle");
                QCOMPARE(weei + wbz, 0);
                QVERIFY(profile.recentStations().isEmpty());
                click("play");
                QTRY_VERIFY(audio.playing() && audio.stationId() == "weei-fm");
                QTest::mouseMove(window, QPoint(4, 4));
                capture("presets-tall");
                for (const auto size : {QSize(480, 414), QSize(480, 320), QSize(360, 240)}) {
                    window->resize(size);
                    QTRY_COMPARE(window->size(), size);
                    QTRY_VERIFY(item("preset-wbz-fm"));
                    QVERIFY(QQuickTest::qWaitForPolish(window));
                    capture("presets-" + QString::number(size.height()));
                    auto box = [&](const char *id) {
                        auto *target = item(id);
                        return target->mapRectToScene(target->boundingRect());
                    };
                    QVERIFY(item("compactPlayer") && item("compactTitle"));
                    QVERIFY(item("compactStations") && item("compactPresets"));
                    const auto preset = box("preset-wbz-fm");
                    QVERIFY(box("compactStations").bottom() + 4 <= preset.top());
                    QVERIFY(box("compactPresets").bottom() + 4 <= preset.top());
                    QVERIFY(preset.bottom() + 4 <= box("compactPlayer").top());
                    const auto deck = box("compactPlayer");
                    auto right = deck.left();
                    for (auto key : {"previousStation", "rewind", "play", "forward", "nextStation"}) {
                        QVERIFY2(item(key), key);
                        const auto button = box(key);
                        QVERIFY2(deck.contains(button) && button.left() >= right, key);
                        right = button.right();
                    }
                }
                QCOMPARE(weei, 1);
                QTest::keyClick(window, Qt::Key_2);
                QTRY_VERIFY(audio.playing() && audio.stationId() == "wbz-fm");
                QTRY_COMPARE(profile.recentStations(), QStringList({"wbz-fm", "weei-fm"}));
                QTest::keyClick(window, Qt::Key_2);
                click("compactStations");
                QTRY_VERIFY(item("searchStations") && item("searchStations")->hasActiveFocus());
                auto stationCount = [&] {
                    const auto *list = item("stationsList");
                    return list ? list->property("count").toInt() : -1;
                };
                // Check the pointer path before typing a query. A search should
                // never change the saved history or trigger a station shortcut.
                QTRY_VERIFY(item("filterRecent"));
                click("filterRecent");
                QTRY_VERIFY(item("filterRecent") && item("filterRecent")->property("selected").toBool());
                QTRY_COMPARE(stationCount(), 2);
                capture("recent-mini");
                QVERIFY(item("searchStations"));
                item("searchStations")->forceActiveFocus();
                QTest::keyClick(window, Qt::Key_Left, Qt::ControlModifier);
                QTest::keyClick(window, Qt::Key_1);
                QCOMPARE(item("searchStations")->property("text").toString(), "1");
                QCOMPARE(session->property("stationId").toString(), "wbz-fm");
                QTest::keyClick(window, Qt::Key_Escape);
                QTRY_VERIFY(!item("closeStations"));
                QCOMPARE(weei, 1);
                QCOMPARE(wbz, 1);
                capture("presets-last");
                click("lastStation");
                QTRY_VERIFY(audio.playing() && audio.stationId() == "weei-fm");
                QCOMPARE(profile.recentStations(), QStringList({"weei-fm", "wbz-fm"}));
                QTest::keyClick(window, Qt::Key_L);
                QTRY_VERIFY(audio.playing() && audio.stationId() == "wbz-fm");
                QCOMPARE(weei, 2);
                QCOMPARE(wbz, 2);
                QTRY_COMPARE(profile.recentStations(), QStringList({"wbz-fm", "weei-fm"}));
                // Reopen with the keyboard and check that the previous search
                // was discarded. Activate Recent using the keyboard this time.
                QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
                QTRY_VERIFY(item("searchStations") && item("searchStations")->hasActiveFocus());
                QCOMPARE(label("searchStations"), QString());
                QTRY_VERIFY(item("filterRecent"));
                item("filterRecent")->forceActiveFocus(Qt::TabFocusReason);
                QTest::keyClick(window, Qt::Key_Space);
                QTRY_VERIFY(item("filterRecent") && item("filterRecent")->property("selected").toBool());
                QTRY_COMPARE(stationCount(), 2);
                QTest::keyClick(window, Qt::Key_Escape);
                QTRY_VERIFY(!item("closeStations"));
                click("previousStation");
                QTRY_VERIFY(audio.playing() && audio.stationId() == "weei-fm");
                QTest::keyClick(window, Qt::Key_Right, Qt::ControlModifier);
                QTRY_VERIFY(audio.playing() && audio.stationId() == "wbz-fm");
                click("restore");
                QTRY_VERIFY(item("filterRecent"));
                click("filterRecent");
                window->resize(760, 560);
                capture("recent-narrow");
                window->resize(1120, 896);
                capture("recent");
                click("clearRecent");
                QCOMPARE(profile.recentStations().size(), 2);
                click("clearRecent");
                QVERIFY(profile.recentStations().isEmpty());
                QVERIFY(!item("lastStation") && audio.playing());
                click("stop");
                QTRY_COMPARE(audio.state(), "idle");
            } else if (league == "dvr")
                libraryControls(audio, tmp.path(), weei, wbz, engine, desktop, profile);
            else if (controls)
                radioControls(audio, profile, session, QString::fromLatin1(base), weei, wbz);
            else
                gameNight(league, engine, audio, profile, desktop, latest, outage, league == "nhl" ? wbz : weei);
            window->close();
            QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
            return;
        }

        for (int i = 0; i < 5; ++i) {
            click(QString("tab%1").arg(i));
            QVERIFY(!item("playerStrip"));
            QCOMPARE(item("play") != nullptr, i == 3);
        }
        click("tab3");
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        QTest::keyClick(window, Qt::Key_F1);
        QTRY_VERIFY(item("shortcutHelp"));
        capture("compact-keys");
        QTest::keyClick(window, Qt::Key_Right, Qt::ControlModifier);
        QCOMPARE(session->property("stationId").toString(), "weei-fm");
        QTest::keyClick(window, Qt::Key_Escape);
        click("compactStations");
        QTRY_VERIFY(item("searchStations") && item("searchStations")->hasActiveFocus());
        QVERIFY(item("searchStations")->setProperty("text", "Boston"));
        QTRY_VERIFY(item("stationsList")->property("count").toInt() >= 3);
        capture("compact-stations");
        QVERIFY(item("searchStations")->setProperty("text", "Hub USA Boston"));
        QTRY_COMPARE(item("stationsList")->property("count").toInt(), 1);
        QTest::keyClick(window, Qt::Key_Down);
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(profile.settings()["stationId"].toString(), "wbz-fm");
        QTRY_VERIFY(!item("closeStations"));
        QCOMPARE(audio.state(), "idle");
        QCOMPARE(window->size(), QSize(480, 480));
        const bool savedFavorite = engine.newQObject(session).property("favorites").toVariant().toStringList().contains("wbz-fm");
        click("compactFavorite");
        QCOMPARE(profile.settings()["favoriteStations"].toStringList().contains("wbz-fm"), !savedFavorite);
        click("compactFavorite");
        QCOMPARE(profile.settings()["favoriteStations"].toStringList().contains("wbz-fm"), savedFavorite);
        click("compactSleep");
        click("sleep-30");
        QVERIFY(session->property("sleepUntil").toDouble() > 0);
        click("compactSleep");
        click("sleep-0");
        QCOMPARE(session->property("sleepUntil").toDouble(), 0.);
        click("compactLibrary");
        QVERIFY(item("compactFiles"));
        click("compactSchedules");
        QVERIFY(item("compactPlans"));
        click("compactListen");
        QCOMPARE(audio.state(), "idle");
        click("play");
        QTRY_VERIFY(audio.playing() && audio.stationId() == "wbz-fm");
        QTRY_VERIFY(audio.durationMs() > 38000);
        click("liveButton");
        QTRY_VERIFY(audio.playing() && audio.durationMs() - audio.positionMs() < 1000);
        capture("radio-tall");
        window->resize(941, 1026);
        capture("radio-tiled");
        window->resize(480, 320);
        capture("radio-mini");
        window->resize(360, 240);
        capture("radio-minimum");
        window->resize(480, 480);
        // Use the same stream through Live only, temporary rewind and return.
        audio.setRewindMinutes(0);
        QTRY_VERIFY(audio.playing() && audio.rewindMinutes() == 0 && !item("waveform"));
        QTRY_COMPARE(label("audioError"), "Live only · Silent output");
        QVERIFY(!item("rewind")->isEnabled() && !item("forward")->isEnabled());
        capture("radio-live-only");
        click("play");
        QTRY_VERIFY(audio.state() == "paused" && item("waveform"));
        QPointer<QQuickItem> temporaryTrack = item("waveform");
        click("liveButton");
        QTRY_VERIFY(temporaryTrack.isNull());
        QTRY_VERIFY(audio.playing() && !item("waveform"));
        audio.setRewindMinutes(30);
        QTRY_VERIFY(audio.playing() && item("waveform"));
        QVERIFY(audio.playing());
        QCOMPARE(wbz, 1);
        click("stop");
        QTRY_COMPARE(audio.state(), "idle");
        QVERIFY(!item("compactScore") && item("compactStations"));
        // Record and replay in the small layout without starting live playback.
        window->resize(480, 320);
        click("recordRadio");
        click("minutes-15");
        capture("radio-record");
        QCOMPARE(wbz, 1);
        click("compactConfirm");
        QTRY_VERIFY(item("recordingStatus") && wbz == 2);
        QCOMPARE(audio.state(), "idle");
        const auto recording = [&] { return audio.library()["recordings"].toList().value(0).toMap(); };
        QCOMPARE(recording()["stationId"].toString(), "wbz-fm");
        const auto recordingId = recording()["id"].toString();
        QVERIFY(!recordingId.isEmpty());
        const auto recordedPath = QDir(recording()["folder"].toString()).filePath(recording()["filename"].toString());
        // The fifth filter, both tabs and a full recording row still fit
        // at the smallest supported size without taking over the transport.
        window->resize(360, 240);
        click("compactLibrary");
        click("shows-active");
        QTRY_VERIFY(item("compactItem-" + recordingId));
        QTRY_VERIFY(item("compactArtwork-" + recordingId));
        QCOMPARE(item("compactArtwork-" + recordingId)->property("stationId").toString(), "wbz-fm");
        auto *activeFilter = item("shows-active");
        auto *activeRow = item("compactItem-" + recordingId);
        QVERIFY(activeFilter && activeFilter->mapToScene(activeFilter->boundingRect().topRight()).x() <= 360);
        QVERIFY(activeRow->mapToScene(activeRow->boundingRect().bottomLeft()).y()
                <= item("compactNow")->mapToScene(QPointF()).y());
        capture("radio-active-minimum");
        click("compactListen");
        window->resize(480, 320);
        QTRY_VERIFY_WITH_TIMEOUT(QFileInfo(recordedPath).size() > 20000, 15000);
        click("recordingStatus");
        click("compactConfirm");
        QTRY_VERIFY(recording()["playable"].toBool() && recording()["status"] != "recording");
        QCOMPARE(recording()["reason"].toString(), "stopped by user via compact player");
        QTest::keyClick(window, Qt::Key_4, Qt::ControlModifier);
        QTRY_VERIFY(item("compactItem-" + recordingId));
        click("shows-unplayed");
        QTRY_VERIFY(item("compactItem-" + recordingId));
        capture("radio-files");
        click("compactItem-" + recordingId);
        QTRY_VERIFY(audio.playing() && audio.savedId() == recordingId);
        QCOMPARE(profile.recentStations(), QStringList{"wbz-fm"});
        QTRY_VERIFY(item("compactTitle") && !item("recordRadio"));
        QVERIFY(!item("previousStation") && !item("nextStation"));
        QTest::keyClick(window, Qt::Key_Left, Qt::ControlModifier);
        QTest::keyClick(window, Qt::Key_1);
        QCOMPARE(session->property("stationId").toString(), "wbz-fm");
        QCOMPARE(audio.savedId(), recordingId);
        capture("radio-replay");
        click("compactLibrary");
        click("shows-resume");
        QTRY_VERIFY(item("compactItem-" + recordingId));
        capture("radio-continue");
        click("compactListen");
        click("stop");
        QTRY_VERIFY(audio.savedId().isEmpty() && audio.state() == "idle");
        QCOMPARE(wbz, 2);
        window->resize(480, 480);
        const int initialRequests = wbz;
        QTest::keyClick(window, Qt::Key_3, Qt::ControlModifier);
        QTRY_VERIFY(item("closeStations"));
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!item("closeStations"));
        QCOMPARE(window->size(), QSize(480, 480));
        QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
        QTRY_VERIFY(item("searchStations") && item("searchStations")->hasActiveFocus());
        QVERIFY(item("searchStations")->setProperty("text", "weei"));
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(profile.settings()["stationId"].toString(), "weei-fm");
        QCOMPARE(weei + wbz, initialRequests);
        click("restore");
        click("settings");
        click("openShortcuts");
        QTRY_VERIFY(item("shortcutHelp"));
        capture("shortcuts");
        QTest::keyClick(window, Qt::Key_R);
        QTest::keyClick(window, Qt::Key_M);
        QCOMPARE(audio.volume(), 0.32);
        QCOMPARE(audio.state(), "idle");
        click("closeSports");
        QTest::keyClick(window, Qt::Key_R);
        QTRY_VERIFY_WITH_TIMEOUT(audio.playing() && audio.durationMs() > 38000, 10000);
        QCOMPARE(audio.stationId(), "weei-fm");
        QVERIFY(item("waveform"));
        // Backgrounding must leave the same stream and buffer in place.
        audio.watchWindow(window);
        QVERIFY(audio.presenting());
        click("liveButton");
        QTRY_VERIFY(audio.positionMs() > 30000);
        QVERIFY(profile.save({{"background", "busy"}}));
        QVERIFY(!window->close());
        QVERIFY(!window->isVisible());
        QCOMPARE(desktop.station, "WEEI 93.7");
        QTRY_VERIFY(item("waveform") && !item("waveform")->property("presenting").toBool());
        QVERIFY(!audio.presenting());
        const auto edgeBeforeHide = audio.durationMs();
        // A growing buffer alone does not mean the live-edge seek has
        // resumed playback. The desktop ignores Pause while buffering.
        QTRY_VERIFY(audio.durationMs() > edgeBeforeHide && audio.playing() && desktop.state == "playing");
        QCOMPARE(desktop.durationMs, audio.durationMs());
        emit desktop.command("pause");
        QTRY_COMPARE(desktop.state, "paused");
        const auto cursor = audio.positionMs();
        emit desktop.seekRequested(-5);
        QTRY_VERIFY(qAbs(audio.positionMs() - (cursor - 5000)) < 100);
        QCOMPARE(desktop.positionMs, audio.positionMs());
        emit desktop.volumeRequested(0.24);
        QTRY_COMPARE(desktop.volume, 0.24);
        emit desktop.volumeRequested(0.32);
        QTRY_COMPARE(desktop.volume, 0.32);
        emit desktop.command("play");
        QTRY_VERIFY(audio.playing());
        emit desktop.command("show");
        QTRY_VERIFY(window->isVisible());
        QVERIFY(QTest::qWaitForWindowExposed(window));
        QTRY_VERIFY(item("waveform") && item("waveform")->property("presenting").toBool());
        QVERIFY(audio.presenting());
        QCOMPARE(item("waveform")->property("peaks").toList(), audio.peaks());
        QCOMPARE(window->findChild<QObject *>("session"), session);
        QCOMPARE(weei, 1);
        QVERIFY(profile.save({{"background", false}}));
        click("liveButton");
        QTRY_VERIFY(audio.playing() && audio.durationMs() - audio.positionMs() < 1000);
        const auto peaks = audio.peaks();
        QVERIFY(std::any_of(peaks.cbegin(), peaks.cend(),
                            [](const QVariant &n) { return n.toDouble() > 0; }));
        click("play");
        QTRY_COMPARE(audio.state(), "paused");
        const int pausedAt = audio.positionMs();
        const int buffered = audio.durationMs();
        for (int i = 0; i < 5; ++i) {
            click(QString("tab%1").arg(i));
            QCOMPARE(window->property("page").toInt(), i);
            QCOMPARE(audio.state(), "paused");
            QCOMPARE(item("playerStrip") != nullptr, i != 3);
            // Count hidden objects too. Radio should never build a second
            // transport or a preview directory behind the live station list.
            QTRY_COMPARE(window->findChildren<QQuickItem *>("playerStrip").size(), i == 3 ? 0 : 1);
            if (i == 3)
                QCOMPARE(window->findChildren<QQuickItem *>("radioDirectory").size(), 1);
            QVERIFY(!item("record"));
        }
        click("compactButton");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        QCOMPARE(window->findChild<QObject *>("session"), session);
        QTRY_VERIFY(audio.durationMs() > buffered);
        QCOMPARE(audio.positionMs(), pausedAt);
        QCOMPARE(weei, 1);
        QCOMPARE(wbz, initialRequests);
        click("play");
        QTRY_VERIFY(audio.playing() && audio.positionMs() > pausedAt);
        QVERIFY(audio.positionMs() - pausedAt < 3000);
        click("liveButton");
        QTRY_VERIFY(audio.playing() && audio.durationMs() - audio.positionMs() < 1000);
        click("play");
        QTRY_COMPARE(audio.state(), "paused");
        const int edge = audio.positionMs();
        QTest::keyClick(window, Qt::Key_BracketLeft);
        QTRY_VERIFY(qAbs(audio.positionMs() - (edge - 30000)) < 2);
        QTest::keyClick(window, Qt::Key_BracketRight);
        QTRY_VERIFY(qAbs(audio.positionMs() - edge) < 2);
        auto *replayTrack = item("waveform");
        QVERIFY(replayTrack);
        const auto startDrag = replayTrack->mapToScene(QPointF(replayTrack->width() / 4, replayTrack->height() / 2)).toPoint();
        const auto middle = replayTrack->mapToScene(replayTrack->boundingRect().center()).toPoint();
        QTest::mousePress(window, Qt::LeftButton, Qt::NoModifier, startDrag);
        QTest::mouseMove(window, middle);
        QTRY_VERIFY(label("seekPreview").startsWith("−"));
        capture("replay-preview");
        QCOMPARE(audio.positionMs(), edge);
        QTest::mouseRelease(window, Qt::LeftButton, Qt::NoModifier, middle);
        QTRY_VERIFY(qAbs(audio.positionMs() - audio.durationMs() / 2) < 1000);
        QCOMPARE(audio.state(), "paused");
        QCOMPARE(weei, 1);
        // Rapid adjustments must accumulate even while the helper is busy.
        for (int i = 0; i < 3; ++i)
            QTest::keyClick(window, Qt::Key_Left);
        QTRY_COMPARE(audio.volume(), 0.17);
        QTest::keyClick(window, Qt::Key_Right);
        QTest::keyClick(window, Qt::Key_Right);
        QTRY_COMPARE(audio.volume(), 0.27);
        QTest::keyClick(window, Qt::Key_Right);
        QTRY_COMPARE(audio.volume(), 0.32);
        QTest::keyClick(window, Qt::Key_M);
        QTRY_COMPARE(audio.volume(), 0.);
        click("mute");
        QTRY_COMPARE(audio.volume(), 0.32);
        QTest::keyClick(window, Qt::Key_G);
        QTRY_VERIFY(audio.playing() && audio.durationMs() - audio.positionMs() < 1000);
        click("restore");
        QTRY_COMPARE(window->size(), QSize(1120, 896));
        click("tab3");

        QVERIFY(latest);
        outage = true;
        latest->abort();
        QTRY_COMPARE(audio.state(), "interrupted");
        QTRY_VERIFY(weei >= 2);
        click("station-wbz-fm");
        QTRY_VERIFY(audio.playing() && audio.stationId() == "wbz-fm");
        QCOMPARE(wbz, initialRequests + 1);
        QCOMPARE(profile.settings()["stationId"].toString(), "wbz-fm");
        // A terminal failure leaves navigation and the helper available.
        click("station-weei-fm");
        click("tab1");
        QTRY_COMPARE_WITH_TIMEOUT(audio.state(), "error", 15000);
        QCOMPARE(profile.recentStations().value(0), "wbz-fm");
        QVERIFY(audio.ready());
        QVERIFY(item("audioError"));
        click("tab0");
        outage = false;
        click("retryAudio");
        QTRY_VERIFY(audio.playing() && audio.stationId() == "weei-fm");
        QVERIFY(audio.error().isEmpty());
        click("stop");
        QTRY_COMPARE(audio.state(), "idle");
        QVERIFY(!audio.playing());
        QVERIFY(!item("waveform"));
        window->close();
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }
    void missedRecordingActions() {
        QQmlApplicationEngine engine;
        engine.loadData(R"QML(
            import QtQuick
            Window {
                id: app
                visible: true
                width: 800
                height: 600
                property color mint: "lightgreen"
                property string typeface: "Sans"
                property string overlay: ""
                property string reason: "library storage cap reached"
                property bool hasRule: true
                property string teamGame: ""
                property bool pending: false
                property QtObject dvr: QtObject {
                    property bool managed: false
                    property var teams: ({problem:""})
                    property bool masked: true
                    property bool available: true
                    property bool busy: app.pending
                    property string problem: ""
                    property var schedules: app.hasRule ? [{id: "rule", teamGame: app.teamGame, kind: "once", date: "2026-01-02",
                        stationName: "Test", startTime: "01:00", endTime: "02:00", timezone: "UTC"}] : []
                    property var recordings: [{id: "miss", scheduleId: "rule", label: "Private title",
                        stationName: "Test", plannedStart: "2026-01-02T01:00:00Z", status: "missed", reason: app.reason}]
                    function editSchedule(rule) { app.overlay = rule.teamGame || "Edit " + rule.id }
                    function showLibrary(tab, id) { app.overlay = tab + " " + id }
                }
                Schedules { anchors.fill: parent }
            }
        )QML", QUrl("qrc:/ui/MissedTest.qml"));
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        const QString action = "missedAction-miss";
        auto check = [&](const QString &reason, const QString &button, const QString &result) {
            window->setProperty("overlay", QString());
            window->setProperty("reason", reason);
            QTRY_COMPARE(label(action), button);
            QVERIFY(label("scheduleStatus-miss").contains(reason));
            QVERIFY(!label("scheduleTitle-miss").contains("Private title"));
            click(action);
            QTRY_COMPARE(window->property("overlay").toString(), result);
        };
        check("library storage cap reached", "Storage", "Storage");
        check("scheduled interval elapsed while app was unavailable", "Recorder", "Recorder");
        check("simultaneous recording limit reached", "Edit schedule", "Edit rule");
        check("start time does not exist because of a timezone transition", "Edit schedule", "Edit rule");
        window->setProperty("teamGame", "mlb:321");
        check("simultaneous recording limit reached", "Team recording", "mlb:321");
        window->setProperty("hasRule", false);
        check("simultaneous recording limit reached", "Details", "Recordings miss");
        check("unknown failure", "Details", "Recordings miss");
        window->setProperty("pending", true);
        QTRY_VERIFY(item(action) && !item(action)->isEnabled());
    }
};

QTEST_MAIN(LiveAudioTests)
#include "live_audio.moc"

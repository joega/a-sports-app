#include "QuickItems.h"
#include "TestDesktop.h"
#include "audio.h"
#include "backend.h"
#include "profile.h"
#include "stations.h"
#include <QAccessible>
#include <QScreen>
#include <QSet>
#include <QQmlIncubationController>
#include <QQuickImageProvider>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QtTest>
#include <algorithm>
#include <utility>

// Feed normalized provider snapshots to the real session. The separate score
// suite tests the HTTP boundary, raw provider fixtures and backoff clocks.
class LiveScoreTests : public QObject {
    Q_OBJECT
    QQuickWindow *window = nullptr;
    QStringList warnings;
    QQuickItem *item(const QString &name, QQuickItem *parent = nullptr) {
        return QuickItems::visible(parent ? parent : window->contentItem(), name);
    }
    void click(const QString &name) {
        QuickItems::clickCenter(window, name);
    }
    void waitForDelegates(QQmlApplicationEngine &engine) {
        // A ListView can start incubating buffered rows during polish.
        // Finish them before the next synthetic click unloads the page.
        QVERIFY(QQuickTest::qWaitForPolish(window));
        QTRY_VERIFY(!engine.incubationController() || !engine.incubationController()->incubatingObjectCount());
    }
    QString label(const QString &name) {
        auto *target = item(name);
        return target ? target->property("text").toString() : QString();
    }
    void capture(const QString &name) {
        const auto dir = qEnvironmentVariable("SPORTS_TEST_CAPTURES");
        if (!dir.isEmpty()) {
            // The last button can be underneath another dialog by now. Move
            // off the controls so captures and subsequent clicks are not
            // obscured by a tooltip that opened during the frame grab.
            QTest::mouseMove(window, QPoint(4, 4));
            QTest::qWait(500);
            QVERIFY(window->grabWindow().save(QDir(dir).filePath(name + ".png")));
        }
    }

    void openUi(QQmlApplicationEngine &engine, Audio &audio, Profile &profile, TestDesktop *desktop = nullptr, bool welcome = false) {
        QVERIFY(profile.isOpen());
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "following",
                      {{"liveMode", true},
                       {"initialCompact", profile.startsCompact()},
                       {"welcome", welcome && profile.needsWelcome()},
                       {"scorePolling", false},
                       {"desktopService", QVariant::fromValue(desktop)},
                       {"audioService", QVariant::fromValue(&audio)},
                       {"profile", QVariant::fromValue(&profile)}});
        QVERIFY(!engine.rootObjects().isEmpty());
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
        QVERIFY(window);
        // Most recorded game scenarios exercise an established fan's feed.
        // Supply their teams in memory so first-run and write-failure tests
        // can still start with a pristine directory.
        if (!welcome && !profile.settings().contains("favoriteTeams")) {
            auto catalog = engine.newQObject(window).property("session").property("catalog");
            catalog.setProperty("favoriteTeams", engine.toScriptValue(QStringList{"nhl:6", "mlb:2"}));
        }
        if (!profile.startsCompact())
            window->resize(1120, 896);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        auto *source = window->findChild<QObject *>("scoreSource");
        QVERIFY(source);
        engine.globalObject().setProperty("feed", engine.newQObject(source));
    }
    void evaluate(QQmlApplicationEngine &engine, const QString &script) {
        const auto value = engine.evaluate(script);
        QVERIFY2(!value.isError(), qPrintable(value.toString()));
        QCoreApplication::processEvents();
    }
    void fixtures(QQmlApplicationEngine &engine, qint64 time, bool afterRestart = false) {
        engine.globalObject().setProperty("afterRestart", afterRestart);
        engine.globalObject().setProperty("fixtureTime", double(time));
        evaluate(engine, R"JS(
            const now = fixtureTime;
            function game(id, away, home, venue, status, a, b) {
                const league = id.split(":")[0];
                return {id, league, providerGameId:id.split(":")[1], status, venue,
                  broadcasts:["NESN","Sportsnet"], startTime:new Date(now+3600000).toISOString(),
                  awayTeam:{id:league+":"+away},homeTeam:{id:league+":"+home},
                  awayScore:a,homeScore:b,periodLabel:"2nd",clock:"06:48"};
            }
            var hockey = game("nhl:123",10,6,"TD Garden","live",1,2);
            var other = game("nhl:456",24,1,"Prudential Center","postponed",null,null);
            var baseball = afterRestart ? game("mlb:999",10,2,"Fenway Park","final",3,4)
                                        : game("mlb:789",10,2,"Fenway Park","scheduled",null,null);
            function hockeyUpdate() {feed.applyFixture("nhl",[hockey,other],fixtureTime,"");}
            function baseballUpdate() {feed.applyFixture("mlb",[baseball],fixtureTime,"");}
            hockeyUpdate(); baseballUpdate();
        )JS");
    }

  private slots:
    void initTestCase() { QQuickStyle::setStyle("Basic"); }
    void init() { warnings.clear(); }

    void nativeScores() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        TestPanel panel;
        TestDesktop desktop;
        desktop.scoresPanel = &panel;
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile, &desktop);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        QVERIFY(panel.cache.isEmpty());
        panel.connected = true;
        emit panel.clientsChanged();
        const auto bar = [&] { return panel.cache.value("bar").toMap(); };
        const auto board = [&] { return panel.cache.value("board").toMap(); };
        const auto report = [&] { return panel.cache.value("report").toMap(); };
        QTRY_COMPARE(bar().value("kind").toString(), "live-favorite");
        QTRY_VERIFY(desktop.following.join(" ").contains("1 – 2"));
        QCOMPARE(panel.cache.size(), 1);
        panel.expanded = true;
        emit panel.clientsChanged();
        QTRY_COMPARE(board().value("total").toInt(), 2);
        emit panel.action("badges", {{"ids",QVariantList{"nhl:6", "../private"}}});
        QCOMPARE(panel.cache.value("marks").toMap(), QVariantMap({{"nhl:6", "nhl:6"}}));
        QVERIFY(panel.cache.value("directory").toMap().isEmpty());
        emit panel.action("directory", {{"active",true}});
        QTRY_VERIFY(panel.cache.value("directory").toMap().value("teams").toList().size() > 50);
        emit panel.action("directory", {{"active",false}});
        QTRY_VERIFY(panel.cache.value("directory").toMap().isEmpty());
        emit panel.action("favorite", {{"id","nhl:10"}});
        QTRY_COMPARE(board().value("favorites").toList().size(), 3);
        emit panel.action("undo");
        QTRY_COMPARE(board().value("favorites").toList().size(), 2);
        emit panel.action("option", {{"id","scoreAlerts"},{"value",false}});
        QTRY_VERIFY(!panel.cache.value("preferences").toMap().value("options").toMap().value("scoreAlerts").toBool());
        emit panel.action("option", {{"id","background"},{"value",true}});
        QVERIFY(!profile.settings().value("background").toBool());
        emit panel.action("filter", {{"filter","live"}});
        QTRY_COMPARE(board().value("total").toInt(), 1);
        emit panel.action("filter", {{"filter","all"}});
        QTRY_COMPARE(board().value("total").toInt(), 2);
        const auto agenda = [&] { return panel.cache.value("agenda").toMap(); };
        emit panel.action("agenda", {{"active",true},{"id","nhl:6"},{"page",0}});
        QTRY_COMPARE(agenda().value("count").toInt(), 1);
        QVERIFY(!agenda().value("ready").toBool());
        emit panel.action("loadAgenda");
        QTRY_COMPARE(agenda().value("games").toList().size(), 1);
        const QVariantMap pick{{"id", "nhl:123"}};
        emit panel.action("detail", pick);
        QTRY_COMPARE(report().value("game").toMap().value("score").toString(), "1 – 2");
        emit panel.action("watch", pick);
        QTRY_VERIFY(report().value("game").toMap().value("watched").toBool());
        emit panel.action("undo");
        QTRY_VERIFY(!report().value("game").toMap().value("watched").toBool());
        evaluate(engine, "win.session.radio.spoilerMode = true; win.session.radio.revealed = ['nhl:123@'+feed.liveDay('nhl')]");
        QTRY_VERIFY(bar().value("hidden").toBool());
        QTRY_COMPARE(desktop.following, QStringList{"Scores hidden"});
        QTRY_VERIFY(report().value("revealable").toBool());
        QTRY_VERIFY(agenda().value("hidden").toBool());
        QVERIFY(agenda().value("games").toList().isEmpty());
        QCOMPARE(report().size(), 2);
        for (auto entry : board().value("games").toList()) {
            QVERIFY(entry.toMap().value("masked").toBool());
            QVERIFY(!entry.toMap().contains("score"));
            QVERIFY(!entry.toMap().contains("detail"));
        }
        emit panel.action("watch", pick);
        emit panel.action("reveal", pick);
        QTRY_VERIFY(report().value("revealed").toBool());
        QCOMPARE(desktop.following, QStringList{"Scores hidden"});
        QVERIFY(!report().value("game").toMap().value("watched").toBool());
        QVERIFY(bar().value("hidden").toBool());
        panel.expanded = false;
        emit panel.clientsChanged();
        panel.expanded = true;
        emit panel.clientsChanged();
        emit panel.action("detail", pick);
        QTRY_VERIFY(report().value("revealable").toBool());
        emit panel.action("view", {{"scope","nhl"},{"date",""},{"table",true}});
        QTRY_VERIFY(panel.cache.value("standings").toMap().value("hidden").toBool());
        QTRY_VERIFY(report().isEmpty());
        const auto past = QDate::currentDate().addDays(-2).toString("yyyyMMdd");
        emit panel.action("view", {{"scope","all"},{"date",past}});
        QTRY_COMPARE(board().value("date").toString(), past);
        emit panel.action("view", {{"scope","all"},{"date","99991340"}});
        evaluate(engine, "win.session.radio.spoilerMode = false");
        QTRY_COMPARE(bar().value("kind").toString(), "live-favorite");
        QCOMPARE(board().value("date").toString(), past);
        QVERIFY(engine.evaluate("!!feed.panelView && !feed.dateKey").toBool());
        panel.expanded = false;
        emit panel.clientsChanged();
        QVERIFY(engine.evaluate("!feed.panelView").toBool());
        evaluate(engine, "feed.applyFixture('nhl', [], Date.now(), '', true)");
        QTRY_VERIFY(!desktop.following.join(" ").contains("1 – 2"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join("\n")));
    }

    void radioScoreRefresh() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        click("tab3");
        auto catalog = engine.newQObject(window).property("session").property("catalog");
        engine.globalObject().setProperty("model", catalog);
        evaluate(engine, R"JS(
            function refresh() {
                feed.roll(++fixtureTime);
                feed.pending = {nhl:{date:feed.day("nhl")}};
                feed.clearPending("nhl");
                feed.publish("nhl", {games:JSON.parse(JSON.stringify([hockey, other])), errors:[]}, "", "nhl");
            }
            refresh();
        )JS");
        auto *object = catalog.toQObject();
        const auto *meta = object->metaObject();
        QSignalSpy rows(object, meta->property(meta->indexOfProperty("games")).notifySignal());
        QSignalSpy teams(object, meta->property(meta->indexOfProperty("teams")).notifySignal());
        for (bool compact : {false, true}) {
            if (compact)
                click("compactButton");
            rows.clear();
            QElapsedTimer timer;
            timer.start();
            evaluate(engine, "for (let i=0; i<50; ++i) refresh()");
            qInfo() << "Radio, compact" << compact << "50 unchanged replies (ms)" << timer.elapsed()
                    << "model updates" << rows.count();
            QCOMPARE(rows.count(), 0);
            QVERIFY(engine.evaluate("model.health('nhl').updatedAt === fixtureTime").toBool());
            teams.clear();
            timer.restart();
            evaluate(engine, "for (let i=0; i<50; ++i) { hockey.homeScore++; refresh(); }");
            qInfo() << "Radio, compact" << compact << "50 score changes (ms)" << timer.elapsed()
                    << "team updates" << teams.count();
            QCOMPARE(teams.count(), 0);
            QVERIFY(!rows.isEmpty());
            QVERIFY(engine.evaluate("model.games[hockey.id].scoreSample.homeScore === hockey.homeScore").toBool());
            evaluate(engine, "feed.applyFixture('nhl', [], ++fixtureTime, 'offline')");
            QVERIFY(engine.evaluate("model.games[hockey.id].stale").toBool());
            evaluate(engine, "refresh()");
            QVERIFY(!engine.evaluate("model.games[hockey.id].stale").toBool());
        }
        // An unlisted team must follow the provider through corrections
        // and disappear when the game leaves the current slate.
        evaluate(engine, R"JS(
            other.awayTeam = {id:"nhl:unlisted", abbreviation:"NEW", name:"New club"};
            refresh();
        )JS");
        QCOMPARE(engine.evaluate("model.teams['nhl:unlisted'].code").toString(), "NEW");
        evaluate(engine, "other.awayTeam.name = 'Renamed club'; refresh()");
        QCOMPARE(engine.evaluate("model.teams['nhl:unlisted'].name").toString(), "Renamed club");
        evaluate(engine, "feed.applyFixture('nhl', [hockey], ++fixtureTime, '')");
        QVERIFY(engine.evaluate("!model.teams['nhl:unlisted']").toBool());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void sceneSoak() {
        if (!qEnvironmentVariableIsSet("SPORTS_SCENE_CYCLES"))
            QSKIP("Set SPORTS_SCENE_CYCLES to benchmark scene switching");
        const int cycles = qEnvironmentVariableIntValue("SPORTS_SCENE_CYCLES");
        QVERIFY(cycles > 0);
        const bool motion = !qEnvironmentVariableIntValue("SPORTS_SCENE_NO_MOTION");
        QList<QPair<QString, QString>> route{
            {"manhattan", "wfan"}, {"chicago", "wscr"}, {"los-angeles", "klac"},
            {"london", "talksport"}, {"dallas", "krld-fm"}, {"toronto", "tsn-1050"},
            {"atlanta", "wzgc-fm"}, {"philadelphia", "wip-fm"}, {"montreal", "tsn-690"},
            {"detroit", "wxyt-fm"}, {"seattle", "kiro-am"}, {"minneapolis", "kfan"},
            {"san-diego", "kpbs"}, {"denver", "kkfn-fm"}, {"pittsburgh", "kdka-fm"},
            {"columbus", "wbns-fm"}, {"cleveland", "wkrk-fm"}, {"cincinnati", "wlw-am"}, {"dublin", "off-the-ball"}, {"washington", "wjfk-fm"},
            {"boston", "weei-fm"}};
        // Exercise the remaining skylines directly, including game-only markets.
        for (const auto *id : {"san-francisco", "miami", "houston", "phoenix", "tampa", "salt-lake-city",
                               "baltimore", "charlotte", "kansas-city", "buffalo", "indianapolis", "las-vegas",
                               "milwaukee", "nashville", "st-louis",
                               "new-orleans", "jacksonville", "sacramento", "calgary", "vancouver",
                               "ottawa", "memphis", "winnipeg", "edmonton", "san-antonio",
                               "orlando", "portland", "oklahoma-city", "raleigh"})
            route.append({id, QString()});
        // Exercise the other photographs directly, without synthesizing games.
        if (qEnvironmentVariableIntValue("SPORTS_SCENE_ALL"))
            for (const auto *id : {"fenway", "arena", "baseball", "football", "basketball",
                                   "soccer", "yankee", "united-ice", "united-court"})
                route.append({id, QString()});

        const auto memory = [] {
            QFile status("/proc/self/status");
            if (!status.open(QIODevice::ReadOnly))
                return QString("RSS unavailable");
            QStringList fields;
            for (const auto &line : status.readAll().split('\n'))
                if (line.startsWith("VmRSS:") || line.startsWith("VmHWM:"))
                    fields << QString::fromLatin1(line.simplified());
            return fields.join(' ');
        };
        const auto distribution = [](QList<qint64> times) {
            std::sort(times.begin(), times.end());
            return QString("%1/%2/%3").arg(times[(times.size() - 1) / 2])
                .arg(times[(95 * times.size() - 1) / 100]).arg(times.last());
        };
        // Wait on the actual QML property notifications. A polling interval
        // would dominate the time to load a cached or small photograph.
        const auto awaitChange = [](QObject *object, const char *name, auto done) {
            const auto *meta = object->metaObject();
            QSignalSpy spy(object, meta->property(meta->indexOfProperty(name)).notifySignal());
            QDeadlineTimer deadline(5000);
            while (!done())
                if (deadline.hasExpired() || !spy.wait(int(deadline.remainingTime())))
                    return false;
            return true;
        };

        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"stationId", "weei-fm"}, {"motion", motion}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        QElapsedTimer timer;
        timer.start();
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, "win.navigate(3)");
        const auto displayedScene = [&](const QString &id) {
            return awaitChange(window, "displayedScene", [&] {
                return window->property("displayedScene").toString() == id;
            });
        };
        QVERIFY(displayedScene("boston"));
        qInfo().noquote() << "open through Boston displayed (ms)" << timer.elapsed()
                          << "motion" << motion << memory();
        auto *deck = item("sceneBackdrop");
        QVERIFY(deck);
        auto *photos = static_cast<ScenePhotos *>(engine.imageProvider("scenes"));
        QVERIFY(photos);
        const auto layer = [deck](const char *name) { return deck->property(name).value<QObject *>(); };
        QVERIFY(awaitChange(deck, "current", [&] { return layer("current") == layer("displayedLayer"); }));
        for (int pass = 1; pass <= cycles; ++pass) {
            QList<qint64> ready, displayed, settled;
            for (const auto &[id, station] : route) {
                auto *next = layer("incoming");
                QVERIFY(next);
                auto *photo = next->property("photo").value<QObject *>();
                QVERIFY(photo);
                const auto action = station.isEmpty() ? QString("win.backdrop.select('%1')").arg(id)
                                                      : QString("win.session.tune('%1')").arg(station);
                timer.restart();
                const auto result = engine.evaluate(action);
                QVERIFY2(!result.isError(), qPrintable(result.toString()));
                QVERIFY2(awaitChange(photo, "status", [&] {
                    return photo->property("status").toInt() == 1; // Image.Ready
                }), qPrintable(id));
                ready << timer.elapsed();
                QVERIFY2(displayedScene(id), qPrintable(id));
                displayed << timer.elapsed();
                if (motion)
                    QVERIFY(deck->property("blend").toDouble() > 0);
                QVERIFY2(awaitChange(deck, "current", [&] { return layer("current") == next; }), qPrintable(id));
                settled << timer.elapsed();
                QCOMPARE(deck->property("blend").toDouble(), 0.);
                QCOMPARE(layer("displayedLayer"), next);
                const auto sample = next->property("sample").value<QImage>();
                QVERIFY(!sample.isNull());
                QCOMPARE(sample, photos->sample(id + "/soft-dusk"));
            }
            qInfo().noquote() << "cycle" << pass << "n" << route.size() << "ms p50/p95/max"
                              << "ready" << distribution(ready) << "displayed" << distribution(displayed)
                              << "settled" << distribution(settled) << memory();
            QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        }
    }

    void bundledLogos() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        auto *provider = static_cast<QQuickImageProvider *>(engine.imageProvider("badges"));
        QVERIFY(provider);
        const auto ids = engine.evaluate("feed.teamCatalog.map(t => t.id)").toVariant().toStringList();
        QCOMPARE(ids.size(), 269);
        for (auto id : ids) {
            const auto mark = provider->requestImage(id.replace(':', '-'), nullptr, QSize(48, 48));
            QCOMPARE(mark.size(), QSize(48, 48));
            bool visible = false;
            for (int y = 0; y < mark.height() && !visible; ++y)
                for (int x = 0; x < mark.width() && !visible; ++x)
                    visible = qAlpha(mark.pixel(x, y)) > 128;
            QVERIFY2(visible, qPrintable(id));
        }
        // Same city, different sports. Both colleges share an ESPN school ID.
        auto logo = [provider](const QString &key) {
            return provider->requestImage(key, nullptr, QSize(64, 64));
        };
        QVERIFY(logo("nfl-3") != logo("nba-4"));
        const auto first = logo("nhl-6");
        QSize reported;
        const auto shared = provider->requestImage("bru", &reported, QSize(72, 64));
        QCOMPARE(reported, first.size());
        QCOMPARE(shared.cacheKey(), first.cacheKey());
        // A caller writing to its copy must not alter future badge requests.
        auto copy = logo("nhl-6");
        copy.fill(Qt::transparent);
        QCOMPARE(logo("nhl-6"), first);
        for (int side = 116; side <= 120; ++side)
            QCOMPARE(provider->requestImage("nhl-6", nullptr, QSize(side, side)).width(), side);
        const auto rebuilt = logo("nhl-6");
        QVERIFY(rebuilt.cacheKey() != first.cacheKey());
        QCOMPARE(rebuilt, first);
        // Washington's dark wordmark should keep a light edge at list size.
        auto lightPixels = [](const QImage &mark) {
            int count = 0;
            for (int y = 0; y < mark.height(); ++y)
                for (int x = 0; x < mark.width(); ++x) {
                    const auto pixel = mark.pixelColor(x, y);
                    if (pixel.alpha() > 128 && qGray(pixel.rgb()) > 200)
                        ++count;
                }
            return count;
        };
        QVERIFY(lightPixels(logo("nhl-15")) > 100);
        // Bright marks keep their original margins. The white Dodgers mark
        // has a two-pixel gap at the top at this size.
        const auto dodgers = logo("mlb-19");
        for (int x = 0; x < dodgers.width(); ++x)
            QVERIFY(qAlpha(dodgers.pixel(x, 1)) < 64);
        QCOMPARE(logo("college-football-2016").size(), QSize(64, 64));
        QCOMPARE(logo("college-football-2016"), logo("mens-college-basketball-2016"));
        QCOMPARE(logo("college-football-9999999").width(), 1);
        QCOMPARE(logo("../scenes/boston").width(), 1);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void firstVisit_data() {
        QTest::addColumn<QString>("action");
        QTest::newRow("teams") << QString("welcomeTeams");
        QTest::newRow("radio") << QString("welcomeRadio");
        QTest::newRow("scores") << QString("welcomeDone");
    }

    void firstVisit() {
        QFETCH(QString, action);
        QTemporaryDir tmp;
        {
            Profile profile(tmp.path());
            Audio audio(tmp.filePath("missing"), {"--live"});
            QQmlApplicationEngine engine;
            openUi(engine, audio, profile, nullptr, true);
            QTRY_VERIFY(item(action) && item(action)->isVisible());
            engine.globalObject().setProperty("win", engine.newQObject(window));
            QCOMPARE(engine.evaluate("win.session.catalog.favoriteTeams.length").toInt(), 0);
            QCOMPARE(label("welcomeDone"), "Browse scores");
            QVERIFY(!item("followingScores"));
            if (action == "welcomeTeams")
                capture("first-visit");
            window->resize(760, 560);
            waitForDelegates(engine);
            if (action == "welcomeDone") {
                capture("first-visit-small");
                item(action)->forceActiveFocus();
                QTest::keyClick(window, Qt::Key_Return);
            } else
                click(action);
            QTRY_VERIFY(!window->property("welcome").toBool());
            if (action == "welcomeTeams")
                QTRY_COMPARE(window->property("overlay").toString(), "Following");
            else if (action == "welcomeRadio") {
                QTRY_COMPARE(window->property("page").toInt(), 3);
                QTRY_VERIFY(item("searchStations") && item("searchStations")->hasActiveFocus());
            } else {
                QCOMPARE(window->property("page").toInt(), 1);
                click("tab0");
                QTRY_VERIFY(!item("followingScores"));
                QTRY_VERIFY(item("emptyChooseTeams"));
                click("emptyChooseTeams");
                QTRY_COMPARE(window->property("overlay").toString(), "Following");
            }
            QCOMPARE(engine.evaluate("win.session.catalog.favoriteTeams.length").toInt(), 0);
            QVERIFY(!profile.settings().contains("favoriteTeams"));
            QVERIFY(!profile.settings().contains("favoriteStations"));
            QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        }
        Profile reopened(tmp.path());
        QVERIFY(reopened.isOpen());
        QVERIFY(!reopened.needsWelcome());
        QVERIFY(!reopened.settings().contains("favoriteTeams"));
    }

    void scoreRecovery() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"enabledLeagues", QStringList{"nhl"}}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            var now = Date.now(), catalog = win.session.catalog;
            feed.applyFixture("nhl", [], now, "offline");
            var health = {nhl:{state:"paused", errorCode:"rate-limited", retryAt:now+60000}};
            if (!catalog.recovery(["nhl"], health, true, now).includes("Next check"))
                throw new Error("Missing retry time");
            if (catalog.recovery(["mlb"], health, true, now))
                throw new Error("Other league affected");
            health.nhl.refreshing = true;
            if (!catalog.recovery(["nhl"], health, true, now).includes("Checking now"))
                throw new Error("Missing retry feedback");
        )JS");
        QTRY_COMPARE(label("emptyTitle"), "Scores unavailable");
        QTRY_VERIFY(label("followingFeedStatus").contains("could not be reached"));
        capture("offline-following");
        click("tab1");
        QTRY_VERIFY(label("scoreEmptyStatus").contains("could not be reached"));
        click("openProviders");
        QTRY_VERIFY(label("providerFailures-nhl").contains("Cannot reach provider"));
        click("closeSports");
        evaluate(engine, "feed.applyFixture('nhl', [], now+5000, 'private response text')");
        QTRY_VERIFY(!label("scoreEmptyStatus").contains("private"));
        evaluate(engine, "feed.applyFixture('nhl', [], now+10000)");
        QTRY_COMPARE(label("scoreEmptyStatus"), "No games scheduled");
        click("tab0");
        QTRY_COMPARE(label("emptyTitle"), "No games scheduled");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void followingRadio() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        const QStringList leagues{"eng.1", "nhl", "nfl", "nba"};
        QVERIFY(profile.save({{"enabledLeagues", leagues}, {"followedLeagues", leagues},
                              {"favoriteTeams", QStringList{}}, {"motion", false}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        window->resize(944, 1030);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            function fixture(league, n, a, b, hour) {
                return {id:league+":"+n, providerGameId:String(n), league, status:"scheduled",
                        awayTeam:{id:league+":"+a}, homeTeam:{id:league+":"+b},
                        startTime:new Date(Date.UTC(2026,11,21,hour)).toISOString()};
            }
            var match = Object.assign(fixture("eng.1", 320, 362, 363, 20), {
                venue:"Stamford Bridge", broadcasts:["USA Net","Universo"],
                status:"live", periodLabel:"37′", clock:"37′", awayScore:1, homeScore:0});
            function update() { feed.applyFixture("eng.1",[match],Date.now(),""); }
            update();
            feed.applyFixture("nfl",[fixture("nfl",500,17,12,25)],Date.now(),"");
            feed.applyFixture("nhl",[fixture("nhl",501,15,10,24),fixture("nhl",502,6,3,24),
                                     fixture("nhl",503,8,7,25)],Date.now(),"");
            feed.applyFixture("nba",[fixture("nba",504,11,13,27),fixture("nba",505,15,24,26),
                                     fixture("nba",506,9,18,24)],Date.now(),"");
            win.session.catalog.feature(match.id);
        )JS");
        QTRY_COMPARE(label("heroScore"), "1 – 0");
        QCOMPARE(label("heroDetail").count("37′"), 1);
        QCOMPARE(label("listenGame"), "Listen");
        QVERIFY(item("listenGame")->property("hint").toString().contains("talkSPORT"));
        QVERIFY(!item("favoriteStations") && !item("playerStrip"));
        QVERIFY(item("listenGame")->property("hint").toString().contains("unconfirmed"));
        capture("following-focus");
        if (!qEnvironmentVariableIsEmpty("SPORTS_TEST_CAPTURES")) {
            window->resize(1400, 1120);
            capture("following-1400");
            window->resize(760, 560);
            capture("following-760");
            click("tab1");
            capture("scores-760");
            click("tab0");
            window->resize(944, 1030);
        }
        click("openDailyAgenda");
        QTRY_VERIFY(item("dailyAgendaList"));
        QCOMPARE(item("dailyAgendaList")->property("count").toInt(), 0);
        evaluate(engine, "win.session.catalog.favoriteTeams = ['eng.1:362','nba:11','nhl:6','nfl:17']");
        QTRY_COMPARE(item("dailyAgendaList")->property("count").toInt(), 4);
        capture("daily-agenda");
        window->resize(760, 560);
        capture("daily-agenda-narrow");
        click("closeDailyAgenda");
        window->resize(944, 1030);
        evaluate(engine, "win.session.catalog.favoriteTeams = []");
        QTRY_COMPARE(label("heroScore"), "1 – 0");
        evaluate(engine, "match.radio = {national:['BBC Radio 5 Live']}; update()");
        QVERIFY(item("listenGame")->property("hint").toString().contains("BBC Radio 5 Live"));
        const auto hint = item("listenGame")->property("hint").toString();
        QVERIFY(hint.contains("National") && hint.contains("Game listing") && !hint.contains("unconfirmed"));
        evaluate(engine, "match.radio = {national:['Unavailable station']}; update()");
        QVERIFY(!item("listenGame"));
        click("heroDetails");
        QVERIFY(label("radioEvidence").contains("National broadcast unavailable"));
        QCOMPARE(label("gameRadioSettings"), "Browse stations");
        capture("radio-unavailable");
        click("gameRadioSettings");
        QVERIFY(item("pairingStation0"));
        QVERIFY(!item("pairingListen")->isEnabled());
        QTest::keyClick(window, Qt::Key_Escape);
        evaluate(engine, "win.openGameDay(match.id)");
        QTRY_VERIFY(item("dayFindStation"));
        QVERIFY(label("dayBroadcastEvidence").contains("Unavailable station"));
        QVERIFY(!item("dayListen"));
        capture("day-no-broadcast");
        click("dayFindStation");
        QTRY_VERIFY(item("pairingStation0"));
        QCOMPARE(audio.state(), "idle");
        QTest::keyClick(window, Qt::Key_Escape);
        evaluate(engine, "match.radio = {}; match.status = 'final'; update()");
        QVERIFY(!item("listenGame"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void matchupSpacing() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        const QStringList leagues{"nba"};
        QVERIFY(profile.save({{"enabledLeagues", leagues}, {"followedLeagues", leagues},
                              {"favoriteTeams", QStringList{}}, {"motion", false}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            const games = [11, 2, 3].map((away, i) => ({
                id:"nba:"+(345+i), providerGameId:String(345+i), league:"nba", status:"scheduled",
                awayTeam:{id:"nba:"+away}, homeTeam:{id:"nba:"+(13+i)},
                venue:"crypto.com Arena", broadcasts:["NBA TV","Spectrum"],
                startTime:new Date(Date.now()+3600000).toISOString()
            }));
            feed.applyFixture("nba", games, Date.now(), "");
            win.session.catalog.feature("nba:345");
        )JS");
        QTRY_COMPARE(label("heroVenue"), "crypto.com Arena   ·   TV  NBA TV, Spectrum");
        QCOMPARE(label("heroName-nba:11"), "Indiana Pacers");
        QCOMPARE(label("heroName-nba:13"), "Los Angeles Lakers");
        // The Lakers now have a usual station. Keep the extra action in
        // the narrow layout and distinguish it from a confirmed listing.
        QTRY_VERIFY(item("listenGame"));
        const auto radioHint = item("listenGame")->property("hint").toString();
        QVERIFY2(radioHint.contains("ESPN LA 710") && radioHint.contains("unconfirmed"),
                 qPrintable(radioHint));
        for (const auto size : {QSize(920, 800), QSize(760, 560)}) {
            window->resize(size);
            QVERIFY(QTest::qWaitForWindowExposed(window));
            QCoreApplication::processEvents();
            auto *venue = item("heroVenue");
            QVERIFY(venue);
            QVERIFY(!venue->property("truncated").toBool());
            auto *away = item("heroMark-nba:11");
            auto *home = item("heroMark-nba:13");
            QVERIFY(away && home);
            // Center anchors round independently. Allow one pixel of the six-pixel inset.
            QVERIFY(away->mapToItem(venue, QPointF(away->width(), 0)).x() <= -5);
            QVERIFY(home->mapToItem(venue, QPointF()).x() >= venue->width() + 5);
            for (const auto &team : {"nba:11", "nba:13"}) {
                auto *name = item(QString("heroName-") + team);
                QVERIFY(name);
                QVERIFY(name->mapToItem(venue, QPointF()).y() >= venue->height() + 16);
            }
            auto *picker = item("favoritePicker");
            QVERIFY(picker);
            const auto content = picker->property("contentItem").value<QQuickItem *>();
            const auto arrow = picker->property("indicator").value<QQuickItem *>();
            QVERIFY(content && arrow);
            QVERIFY(content->x() >= 12 && content->x() + content->width() + 6 <= arrow->x());
            QVERIFY(!content->property("truncated").toBool());
            const auto center = [](QQuickItem *key) { return key->mapToScene(key->boundingRect().center()).y(); };
            for (const auto &name : {"heroGameDay", "heroDetails", "hideScore", "watchGame", "automatic"}) {
                auto *key = item(name);
                QVERIFY2(key, name);
                QVERIFY2(qAbs(center(key) - center(item("listenGame"))) < 1, name);
            }
            capture(QString("matchup-%1").arg(size.width()));
            if (size.width() == 760 && QGuiApplication::platformName() == "offscreen") {
                // Compare actual painted edges, not just the border.width property.
                // At 80% scale a non-antialiased 1px stroke used to lose its bottom.
                const QImage framed = window->grabWindow();
                const QStringList controls{"favoritePicker", "heroGameDay", "automatic",
                                           "matchupTools", "navigationTools", "tab0"};
                for (const auto &name : controls) {
                    auto *control = item(name);
                    QVERIFY2(control, qPrintable(name));
                    engine.globalObject().setProperty("edgeProbe", engine.newQObject(control));
                    evaluate(engine, "(edgeProbe.background || edgeProbe).border.color = 'transparent'");
                }
                const QImage blank = window->grabWindow();
                QVERIFY(!framed.isNull() && blank.size() == framed.size());
                // The software backend can return a physical image tagged 1x.
                const auto dpr = qreal(framed.width()) / window->width();
                for (const auto &name : controls) {
                    const auto *control = item(name);
                    const QRectF rect = control->mapRectToScene(control->boundingRect());
                    for (const auto &point : {QPointF(rect.center().x(), rect.top()), QPointF(rect.center().x(), rect.bottom()),
                                              QPointF(rect.left(), rect.center().y()), QPointF(rect.right(), rect.center().y())}) {
                        const auto mid = (point * dpr).toPoint();
                        bool ink = false;
                        for (int i = -2; i <= 2; ++i)
                            for (int j = -2; j <= 2; ++j) {
                                const auto pixel = mid + QPoint(i, j);
                                if (framed.rect().contains(pixel) &&
                                    qAbs(qGray(framed.pixel(pixel)) - qGray(blank.pixel(pixel))) > 12)
                                    ink = true;
                            }
                        QVERIFY2(ink, qPrintable(QString("Missing %1 border at %2,%3").arg(name).arg(mid.x()).arg(mid.y())));
                    }
                }
            }
        }
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void marketScenes_data() {
        QTest::addColumn<QString>("city");
        QTest::addColumn<QStringList>("stations");
        QTest::addColumn<QString>("league");
        QTest::addColumn<QString>("venue");
        QTest::addColumn<int>("away");
        QTest::addColumn<int>("home");
        QTest::addColumn<QString>("scene");
        QSet<QString> covered;
        const auto market = [&](const char *tag, const QString &city, const QStringList &stations) -> QTestData & {
            for (const auto &id : stations)
                covered.insert(id);
            return QTest::newRow(tag) << city << stations;
        };
        market("boston", "boston", {"weei-fm", "wbz-fm", "wbz-am", "wbur"})
            << QString("mlb") << QString("Fenway Park") << 10 << 2 << QString("fenway");
        market("new-york", "manhattan", {"wfan", "espn-new-york", "wepn-am", "wins", "wnyc-fm", "waxq-fm", "wrcn-fm"})
            << QString("mlb") << QString("Yankee Stadium") << 2 << 10 << QString("yankee");
        market("chicago-hockey", "chicago", {"wscr", "wbbm-am", "wmvp-am", "wgn-am"})
            << QString("nhl") << QString("United Center") << 6 << 16 << QString("united-ice");
        market("chicago-basketball", "chicago", {"wscr"})
            << QString("nba") << QString("United Center") << 2 << 4 << QString("united-court");
        market("los-angeles", "los-angeles", {"klac", "knx-am", "kpcc", "kabc-am", "kspn-am", "kfi-am", "klaa-am", "ducks-stream"})
            << QString("nfl") << QString("SoFi Stadium") << 25 << 14 << QString("los-angeles");
        market("london", "london", {"bbc-radio-5-live", "talksport", "talksport-2"})
            << QString("eng.1") << QString("Emirates Stadium") << 367 << 359 << QString("london");
        market("dallas", "dallas", {"krld-fm", "ktck-am"})
            << QString("nfl") << QString("AT&T Stadium") << 21 << 6 << QString("dallas");
        market("toronto", "toronto", {"sportsnet-590", "tsn-1050"})
            << QString("usa.1") << QString("BMO Field") << 9720 << 7318 << QString("toronto");
        market("atlanta", "atlanta", {"wzgc-fm", "wcnn-am"})
            << QString("mlb") << QString("Truist Park") << 22 << 15 << QString("atlanta");
        market("philadelphia", "philadelphia", {"wip-fm", "kyw-am", "wpen-fm"})
            << QString("nba") << QString("Xfinity Mobile Arena") << 2 << 20 << QString("philadelphia");
        market("montreal", "montreal", {"tsn-690"})
            << QString("nhl") << QString("Centre Bell") << 10 << 8 << QString("montreal");
        market("detroit", "detroit", {"wxyt-fm", "wwj-am", "wcsx-fm", "wjr-am"})
            << QString("mlb") << QString("Comerica Park") << 5 << 6 << QString("detroit");
        market("seattle", "seattle", {"kiro-am", "kuow", "kjr-fm", "kjr-am"})
            << QString("nfl") << QString("Lumen Field") << 25 << 26 << QString("seattle");
        market("minneapolis", "minneapolis", {"kfan", "know", "wcco-am", "ktlk-am", "kfan-plus"})
            << QString("nba") << QString("Target Center") << 7 << 16 << QString("minneapolis");
        market("san-diego", "san-diego", {"kwfn-fm", "kpbs", "kgb-am"})
            << QString("mlb") << QString("Petco Park") << 19 << 25 << QString("san-diego");
        market("denver", "denver", {"kkfn-fm", "kcfr", "koa-am", "kkse-fm"})
            << QString("nba") << QString("Ball Arena") << 13 << 7 << QString("denver");
        market("pittsburgh", "pittsburgh", {"kdka-fm", "wdve-fm", "wxdx-fm"})
            << QString("nfl") << QString("Acrisure Stadium") << 33 << 23 << QString("pittsburgh");
        market("columbus", "columbus", {"wbns-fm", "wodc-fm"})
            << QString("nhl") << QString("Nationwide Arena") << 17 << 29 << QString("columbus");
        market("cleveland", "cleveland", {"wkrk-fm", "wtam-am", "wmms-fm"})
            << QString("mlb") << QString("Progressive Field") << 17 << 5 << QString("cleveland");
        // Synthetic college matchup for venue artwork only. No scheduled event is implied.
        market("dublin", "dublin", {"off-the-ball"})
            << QString("college-football") << QString("Aviva Stadium") << 103 << 87 << QString("dublin");

        market("cincinnati", "cincinnati", {"wlw-am", "wcky-am", "webn-fm"})
            << QString("mlb") << QString("Great American Ball Park") << 16 << 17 << QString("cincinnati");
        market("washington", "washington", {"wjfk-fm", "wtem-am", "wdch-fm", "wbig-fm"})
            << QString("nhl") << QString("Capital One Arena") << 6 << 15 << QString("washington");
        market("san-francisco", "san-francisco", {"knbr-am", "kgmz-fm", "sharks-audio"})
            << QString("mlb") << QString("Oracle Park") << 19 << 26 << QString("san-francisco");
        market("miami", "miami", {"wbgg-fm", "winz-am", "wqam-am"})
            << QString("nfl") << QString("Hard Rock Stadium") << 17 << 15 << QString("miami");
        market("houston", "houston", {"kbme-am", "ktrh-am", "kprc-am", "kilt-am"})
            << QString("mlb") << QString("Daikin Park") << 2 << 18 << QString("houston");
        market("baltimore", "baltimore", {"wbal-am", "wiyy-fm"})
            << QString("mlb") << QString("Oriole Park at Camden Yards") << 2 << 1 << QString("baltimore");
        market("new-orleans", "new-orleans", {"wwl-am"})
            << QString("nba") << QString("Smoothie King Center") << 2 << 3 << QString("new-orleans");
        market("jacksonville", "jacksonville", {"wjxl-am"})
            << QString("nfl") << QString("EverBank Stadium") << 2 << 30 << QString("jacksonville");
        market("sacramento", "sacramento", {"kste-am", "khtk-am"})
            << QString("nba") << QString("Golden 1 Center") << 2 << 23 << QString("sacramento");
        market("calgary", "calgary", {"chqr-am"})
            << QString("nhl") << QString("Scotiabank Saddledome") << 6 << 20 << QString("calgary");
        market("vancouver", "vancouver", {"ckks-fm"})
            << QString("nhl") << QString("Rogers Arena") << 6 << 23 << QString("vancouver");
        market("ottawa", "ottawa", {"tsn-1200"})
            << QString("nhl") << QString("Canadian Tire Centre") << 6 << 9 << QString("ottawa");
        market("memphis", "memphis", {"wmfs-fm"})
            << QString("nba") << QString("FedExForum") << 2 << 29 << QString("memphis");
        market("winnipeg", "winnipeg", {"cjob-am"})
            << QString("nhl") << QString("Canada Life Centre") << 6 << 52 << QString("winnipeg");
        market("edmonton", "edmonton", {"ched-am"})
            << QString("nhl") << QString("Rogers Place") << 6 << 22 << QString("edmonton");
        market("san-antonio", "san-antonio", {"woai-am"})
            << QString("nba") << QString("Frost Bank Center") << 2 << 24 << QString("san-antonio");
        market("orlando", "orlando", {"wygm-am"})
            << QString("nba") << QString("Kia Center") << 2 << 19 << QString("orlando");
        market("portland", "portland", {"kpoj-am"})
            << QString("nba") << QString("Moda Center") << 2 << 22 << QString("portland");
        market("oklahoma-city", "oklahoma-city", {"wwls-fm"})
            << QString("nba") << QString("Paycom Center") << 2 << 25 << QString("oklahoma-city");
        market("raleigh", "raleigh", {"wcmc-fm"})
            << QString("nhl") << QString("Lenovo Center") << 6 << 12 << QString("raleigh");
        market("milwaukee", "milwaukee", {"wtmj-am", "writ-fm"})
            << QString("mlb") << QString("American Family Field") << 2 << 8 << QString("milwaukee");
        market("st-louis", "st-louis", {"wxos-fm", "kmox-am"})
            << QString("mlb") << QString("Busch Stadium") << 8 << 24 << QString("st-louis");
        market("buffalo", "buffalo", {"wgr-am", "wgrf-fm"})
            << QString("nhl") << QString("KeyBank Center") << 6 << 7 << QString("buffalo");
        market("indianapolis", "indianapolis", {"wibc-hd2"})
            << QString("nba") << QString("Gainbridge Fieldhouse") << 2 << 11 << QString("indianapolis");
        market("nashville", "nashville", {"wgfx-fm", "wprt-fm"})
            << QString("nhl") << QString("Bridgestone Arena") << 6 << 18 << QString("nashville");
        market("las-vegas", "las-vegas", {"krlv-am", "komp-fm", "kvgs-fm", "koas-fm"})
            << QString("nhl") << QString("T-Mobile Arena") << 6 << 54 << QString("las-vegas");
        market("charlotte", "charlotte", {"wfnz-fm", "wrfx-fm"})
            << QString("nba") << QString("Spectrum Center") << 2 << 30 << QString("charlotte");
        market("kansas-city", "kansas-city", {"kfnz-fm"})
            << QString("nfl") << QString("Arrowhead Stadium") << 2 << 12 << QString("kansas-city");
        market("phoenix", "phoenix", {"kmvp-fm"})
            << QString("nba") << QString("Mortgage Matchup Center") << 2 << 21 << QString("phoenix");
        market("tampa", "tampa", {"wdae-fm", "wxtb-fm", "whpt-fm"})
            << QString("nhl") << QString("Benchmark International Arena") << 6 << 14 << QString("tampa");
        market("salt-lake-city", "salt-lake-city", {"kall-am", "kzns-fm"})
            << QString("usa.1") << QString("America First Field") << 191 << 4771 << QString("salt-lake-city");

        // Every bundled station must run through both Radio and Library.
        const Stations bundled(QString{});
        QSet<QString> expected;
        for (const auto &entry : bundled.entries())
            expected.insert(entry.toMap().value("id").toString());
        QCOMPARE(covered, expected);
    }

    void marketScenes() {
        QFETCH(QString, city);
        QFETCH(QStringList, stations);
        QFETCH(QString, league);
        QFETCH(QString, venue);
        QFETCH(int, away);
        QFETCH(int, home);
        QFETCH(QString, scene);
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        if (stations.isEmpty()) {
            // Exercise the custom directory rather than inventing bundled feeds.
            auto words = city.split('-');
            for (auto &word : words)
                word[0] = word[0].toUpper();
            Stations directory(tmp.path());
            const auto station = directory.store({}, "Sample Sports Radio", words.join(' '),
                                                 "https://radio.example/live", "US");
            QVERIFY2(!station.isEmpty(), qPrintable(directory.error()));
            stations.append(station);
        }
        QVERIFY(profile.save({{"enabledLeagues", QStringList{league}}, {"followedLeagues", QStringList{league}},
                              {"stationId", stations.first()}, {"favoriteStations", stations},
                              {"favoriteTeams", QStringList{}}, {"motion", false}}));
        const auto helper = qEnvironmentVariable("SPORTS_TEST_HELPER");
        Audio audio(helper.isEmpty() ? tmp.filePath("missing") : helper, {"--live", "--null-output"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        if (!helper.isEmpty()) {
            audio.retry();
            QTRY_VERIFY(audio.ready());
        }
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, "win.navigate(3)");
        QTRY_COMPARE(window->property("displayedScene").toString(), city);
        capture(city);
        window->resize(760, 560);
        capture(city + "-tiled");
        const auto checkStations = [&] {
            for (const auto &station : stations) {
                evaluate(engine, QString("win.session.tune('%1')").arg(station));
                QCOMPARE(engine.evaluate("win.session.stationId").toString(), station);
                QCOMPARE(window->property("scene").toString(), city);
                QTRY_COMPARE(window->property("displayedScene").toString(), city);
            }
        };
        checkStations();
        evaluate(engine, QString("win.session.tune('%1')").arg(stations.first()));
        waitForDelegates(engine);
        evaluate(engine, "win.navigate(4)");
        QCOMPARE(window->property("scene").toString(), city);
        capture(city + "-library");
        checkStations();
        evaluate(engine, "win.session.tune('weei-fm')");
        QTRY_COMPARE(window->property("displayedScene").toString(), "boston");
        window->resize(1120, 896);
        // A different market on the radio must not override the featured game.
        evaluate(engine, QString(R"JS(
            const league = "%1", id = league + ":345";
            const team = n => ({id: league + ":" + n});
            const soccer = [1, 2, "2nd half", "73′"];
            const football = [14, 17, "3rd", "06:48"];
            const [awayScore, homeScore, periodLabel, clock] = ({
                mlb: [4, 3, "Top 7th", ""], nhl: [2, 3, "3rd", "06:48"], nba: [89, 91, "4th", "08:12"],
                nfl: football, "college-football": football, "eng.1": soccer, "usa.1": soccer
            })[league];
            feed.applyFixture(league, [{id, league, providerGameId:"345", status:"live", venue:"%2",
                startTime:new Date().toISOString(), awayTeam:team(%3), homeTeam:team(%4),
                awayScore, homeScore, periodLabel, clock}], Date.now(), "");
            win.session.catalog.feature(id);
            win.navigate(0);
        )JS").arg(league, venue).arg(away).arg(home));
        QTRY_COMPARE(window->property("displayedScene").toString(), scene);
        for (int team : {away, home}) {
            const auto name = QString("heroMark-%1:%2").arg(league).arg(team);
            QTRY_VERIFY(item(name) && item(name)->property("hasLogo").toBool());
        }
        evaluate(engine, QString("win.session.tune('%1')").arg(stations.first()));
        const QString photo = scene == city ? scene + "-game" : scene;
        capture(photo);
        window->resize(760, 560);
        capture(photo + "-tiled");
        window->resize(1400, 1120);
        capture(photo + "-full");
        evaluate(engine, "win.switchSize()");
        QTRY_COMPARE(window->size(), QSize(480, 480));
        QTRY_COMPARE(window->property("displayedScene").toString(), city);
        capture(photo + "-compact");
        window->resize(360, 240);
        capture(photo + "-small");
        evaluate(engine, "win.session.toggleScore()");
        QVERIFY(!item("compactScore") && item("compactStations"));
        QCOMPARE(window->property("scene").toString(), city);
        capture(photo + "-hidden");
        evaluate(engine, "win.session.toggleScore()");
        evaluate(engine, "win.session.tune('weei-fm'); win.session.toggleContrast()");
        QCOMPARE(window->property("scene").toString(), "boston");
        capture(photo + "-contrast");
        evaluate(engine, "win.switchSize(); win.navigate(3)");
        QTRY_COMPARE(window->property("displayedScene").toString(), "boston");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void gameLocationChanges() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"enabledLeagues", QStringList{"mlb"}}, {"motion", false},
                              {"stationId", "talksport"}, {"followedLeagues", QStringList{"mlb"}}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            const game = {id:"mlb:678", providerGameId:"678", league:"mlb", status:"live",
                startTime:new Date().toISOString(), awayTeam:{id:"mlb:2"}, homeTeam:{id:"mlb:19"},
                awayScore:3, homeScore:1, periodLabel:"Top 6th"};
            function move(fields) {
                feed.applyFixture("mlb", [Object.assign({}, game, fields)], Date.now(), "");
            }
            move({venue:"Exhibition Park", venueCity:"Los Angeles", venueState:"CA"});
            win.session.catalog.feature(game.id);
            win.session.toggleScore();
        )JS");
        QCOMPARE(label("heroScore"), "• – •");
        QTRY_COMPARE(window->property("displayedScene").toString(), "los-angeles");
        evaluate(engine, "win.navigate(4)");
        QTRY_COMPARE(window->property("displayedScene").toString(), "london");
        evaluate(engine, "move({venue:'Wrigley Field'}); win.navigate(0)");
        QTRY_COMPARE(window->property("displayedScene").toString(), "chicago");
        evaluate(engine, "move({venue:'Citi Field'})");
        QTRY_COMPARE(window->property("displayedScene").toString(), "manhattan");
        evaluate(engine, "move({venue:'Citi Field', neutralSite:true})");
        QTRY_COMPARE(window->property("displayedScene").toString(), "baseball");
        QCOMPARE(label("heroScore"), "• – •");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void sportScenes() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        const QStringList leagues{"nfl", "nba", "mlb", "eng.1", "college-football"};
        QVERIFY(profile.save({{"enabledLeagues", leagues}, {"followedLeagues", leagues},
                              {"favoriteTeams", QStringList{}}, {"motion", false}}));
        const auto helper = qEnvironmentVariable("SPORTS_TEST_HELPER");
        Audio audio(helper.isEmpty() ? tmp.filePath("missing") : helper, {"--live", "--null-output"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        if (!helper.isEmpty()) {
            audio.retry();
            QTRY_VERIFY(audio.ready());
        }
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            function feature(league, away, home) {
                const id = league + ":123";
                const team = n => ({id:league+":"+n, abbreviation:"UNK", name:"Guest"});
                const [awayScore, homeScore, periodLabel, clock] = ({
                    nba:[86, 91, "4th", "08:12"], mlb:[4, 2, "Top 7th", ""],
                    "eng.1":[1, 1, "2nd half", "73′"]
                })[league] || [14, 17, "3rd", "06:48"];
                feed.applyFixture(league, [{id, league, providerGameId:"123", status:"live",
                    startTime:new Date().toISOString(), awayTeam:team(away), homeTeam:team(home),
                    awayScore, homeScore, periodLabel, clock}], Date.now(), "");
                win.session.catalog.feature(id);
            }
        )JS");
        const QList<QStringList> games{{"nfl", "3", "2", "football"}, {"nba", "4", "2", "basketball"},
                                       {"mlb", "12", "21", "baseball"}, {"eng.1", "359", "364", "soccer"},
                                       {"college-football", "2016", "9999999", "football"}};
        for (const auto &game : games) {
            const auto &league = game[0];
            evaluate(engine, QString("feature('%1',%2,%3)").arg(league, game[1], game[2]));
            QTRY_COMPARE(window->property("scene").toString(), game[3]);
            for (int i : {1, 2}) {
                const auto name = "heroMark-" + league + ":" + game[i];
                QTRY_VERIFY(item(name));
                QTRY_COMPARE(item(name)->property("hasLogo").toBool(), game[i] != "9999999");
            }
            capture(league);
            if (league == "nfl") {
                click("compactButton");
                QTRY_COMPARE(window->size(), QSize(480, 480));
                QCOMPARE(window->property("scene").toString(), "boston");
                capture("nfl-compact");
                click("restore");
                click("tab1");
                click("filter-nba");
                QTRY_COMPARE(window->property("scene").toString(), "basketball");
                click("tab0");
                QTRY_COMPARE(window->property("scene").toString(), "football");
            }
        }
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void settingsTab(const QString &name) {
        click(name);
        // Qt Quick positioners lay out newly visible controls on the next polish pass.
        QSignalSpy frame(window, &QQuickWindow::frameSwapped);
        window->update();
        QVERIFY(frame.wait());
    }

    void switchSetting(const QString &name) {
        click("panelBack");
        settingsTab(name);
    }

    void keyboardNavigation() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        const auto focused = [&](const QString &name) { return item(name) && item(name)->hasActiveFocus(); };
        const auto volume = [&] { return engine.evaluate("win.session.volume").toNumber(); };
        const auto initialVolume = volume();
        window->resize(760, 560);
        QTest::keyClick(window, Qt::Key_F6);
        QTRY_VERIFY(focused("tab0"));
        QTRY_VERIFY(item("heroScore"));
        const auto font = item("heroScore")->property("font").value<QFont>();
        QCOMPARE(font.weight(), QFont::Bold);
#if QT_VERSION >= QT_VERSION_CHECK(6, 7, 0)
        QVERIFY(font.isFeatureSet(QFont::Tag("tnum")));
#endif
        QTest::keyClick(window, Qt::Key_Left);
        QTRY_VERIFY(focused("tab4") && item("libraryPanel"));
        QTest::keyClick(window, Qt::Key_Left);
        QTRY_VERIFY(focused("tab3") && item("radioDirectory"));
        QCOMPARE(volume(), initialVolume);
        QTest::keyClick(window, Qt::Key_Home);
        QTRY_VERIFY(focused("tab0"));
        QTest::keyClick(window, Qt::Key_End);
        QTRY_VERIFY(focused("tab4"));
        QTest::keyClick(window, Qt::Key_Tab, Qt::ControlModifier);
        QTRY_VERIFY(focused("tab0"));
        QTest::keyClick(window, Qt::Key_Right);
        QTRY_VERIFY(focused("tab1") && item("searchScores"));
        capture("keyboard-scores");
        QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
        QTRY_VERIFY(focused("searchScores"));
        for (auto key : {Qt::Key_B, Qt::Key_Space, Qt::Key_S})
            QTest::keyClick(window, key);
        QCOMPARE(label("searchScores").toLower(), "b s");
        QTest::keyClick(window, Qt::Key_F6);
        QTRY_VERIFY(focused("tab1"));
        QTest::keyClick(window, Qt::Key_F6);
        QTRY_VERIFY(focused("searchScores"));
        QTest::keyClick(window, Qt::Key_E, Qt::ControlModifier);
        QTRY_VERIFY(focused("compactListen"));
        QCOMPARE(item("compactTitle")->property("font").value<QFont>().weight(), QFont::Bold);
        QTest::keyClick(window, Qt::Key_Right);
        QTRY_VERIFY(focused("compactLibrary"));
        QTest::keyClick(window, Qt::Key_End);
        QTRY_VERIFY(focused("compactSchedules"));
        QTest::keyClick(window, Qt::Key_Tab, Qt::ControlModifier | Qt::ShiftModifier);
        QTRY_VERIFY(focused("compactLibrary"));
        QTest::keyClick(window, Qt::Key_Home);
        QTRY_VERIFY(focused("compactListen"));
        QCOMPARE(volume(), initialVolume);
        capture("keyboard-compact");
        QTest::keyClick(window, Qt::Key_4, Qt::ControlModifier);
        QTRY_VERIFY(focused("compactLibrary") && item("compactNow"));
        item("compactNow")->forceActiveFocus(Qt::TabFocusReason);
        QTest::keyClick(window, Qt::Key_Space);
        QTRY_VERIFY(focused("compactListen") && !item("compactNow"));
        QTest::keyClick(window, Qt::Key_Right);
        QTRY_VERIFY(focused("compactLibrary"));
        QTest::keyClick(window, Qt::Key_Home);
        QTRY_VERIFY(focused("compactListen"));
        QTest::keyClick(window, Qt::Key_E, Qt::ControlModifier);
        QTRY_VERIFY(focused("searchScores"));
        QCOMPARE(label("searchScores").toLower(), "b s");
        QCOMPARE(window->size(), QSize(760, 560));
        item("settings")->forceActiveFocus(Qt::TabFocusReason);
        QTest::keyClick(window, Qt::Key_Space);
        QTRY_COMPARE(window->property("overlay").toString(), "Settings");
        QTest::keyClick(window, Qt::Key_F6);
        QTest::keyClick(window, Qt::Key_Tab, Qt::ControlModifier);
        QCOMPARE(window->property("page").toInt(), 1);
        QVERIFY(!focused("tab1"));
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(focused("settings"));
        // Returning with Ctrl+Tab must not be interrupted by a deferred
        // restoration of the document's old text-field focus.
        QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
        QTRY_VERIFY(focused("searchScores"));
        QTest::keyClick(window, Qt::Key_Tab, Qt::ControlModifier);
        QTRY_VERIFY(focused("tab2"));
        QTest::keyClick(window, Qt::Key_Tab, Qt::ControlModifier | Qt::ShiftModifier);
        waitForDelegates(engine);
        QTRY_VERIFY(focused("tab1"));
        QCOMPARE(label("searchScores").toLower(), "b s");
        QCOMPARE(volume(), initialVolume);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void desktopNavigation() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        for (const auto size : {QSize(1100, 734), QSize(760, 560), QSize(940, 1024), QSize(1440, 900)}) {
            // Rows reposition their children in the next polish pass.
            QSignalSpy frame(window, &QQuickWindow::frameSwapped);
            window->resize(size);
            window->update();
            QVERIFY(frame.wait());
            QCOMPARE(window->size(), size);
            const QStringList controls{"tab0", "tab1", "tab2", "tab3", "tab4",
                                       "scenes", "refresh", "settings", "compactButton"};
            QRectF previous;
            QHash<QString, QRectF> bounds;
            for (const auto &name : controls) {
                auto *key = item(name);
                QVERIFY2(key, qPrintable(name));
                const auto box = key->mapRectToScene(key->boundingRect());
                QVERIFY2(QRectF(QPointF(), size).contains(box), qPrintable(name));
                QVERIFY2(box.left() >= previous.right(), qPrintable(name));
                bounds.insert(name, box);
                previous = box;
            }
            auto *toolbar = item("navigationTools");
            QVERIFY(toolbar);
            const auto tools = toolbar->mapRectToScene(toolbar->boundingRect());
            const auto left = size.width() - tools.right(); // Symmetric header gutters.
            const auto midpoint = (left + tools.left()) / 2;
            const auto sports = bounds["tab0"].united(bounds["tab2"]);
            const auto audioTabs = bounds["tab3"].united(bounds["tab4"]);
            QVERIFY(sports.right() < midpoint && audioTabs.left() > midpoint);
            QVERIFY(qAbs(sports.center().x() - (left + midpoint) / 2) <= 1);
            QVERIFY(qAbs(audioTabs.center().x() - (midpoint + tools.left()) / 2) <= 1);
            for (int page = 0; page < 5; ++page) {
                click(QString("tab%1").arg(page));
                QCOMPARE(window->property("page").toInt(), page);
                waitForDelegates(engine);
                const QStringList panels{"followingScores", "browsePanel", "browsePanel", "radioDirectory", "libraryPanel"};
                auto *panel = item(panels[page]);
                QVERIFY2(panel, qPrintable(panels[page]));
                const auto box = panel->mapRectToScene(panel->boundingRect());
                QVERIFY(box.isValid() && QRectF(QPointF(), size).contains(box));
                QVERIFY(box.top() >= tools.bottom());
                if (page == 2) {
                    auto *sheet = item("standingsSurface");
                    auto *notice = item("standingsPlaceholder");
                    QVERIFY(sheet && notice);
                    QVERIFY(sheet->height() < panel->height() / 2);
                    QVERIFY(notice->y() > sheet->height());
                    QVERIFY(notice->y() + notice->height() < panel->height());
                }
                if (page == 3) {
                    auto *mark = item("radioStationArtwork");
                    auto *title = item("radioStationName");
                    QVERIFY(mark && title);
                    const auto mid = [](QQuickItem *item) { return item->mapToScene(item->boundingRect().center()).x(); };
                    QVERIFY(qAbs(mid(mark) - mid(title)) < 1.5);
                    auto *player = item("radioPlayer");
                    QVERIFY(player);
                    QVERIFY(player->mapRectToScene(player->boundingRect()).bottom() < box.top());
                    auto *list = item("stationsList");
                    QVERIFY(list);
                    const auto step = list->property("rowHeight").toReal();
                    QVERIFY(step >= 52);
                    if (list->height() >= 156)
                        QVERIFY(list->height() + 0.01 >= 3 * step);
                    if (player->property("statusOnly").toBool())
                        QVERIFY(player->height() <= 156);
                }
                const QStringList pages{"following", "scores", "standings", "radio", "library"};
                auto *design = window->property("design").value<QObject *>();
                QVERIFY(design);
                // Selection is immediate. When motion is enabled the old
                // fill fades out while the newly selected tab fades in.
                for (int i = 0; i < 5; ++i) {
                    auto *tab = item(QString("tab%1").arg(i));
                    QVERIFY(tab);
                    QCOMPARE(tab->property("highlighted").toBool(), i == page);
                    QCOMPARE(tab->property("outlined").toBool(), i == page);
                    QCOMPARE(tab->property("selectedFill").value<QColor>(),
                             design->property("selected").value<QColor>());
                    QTRY_COMPARE_WITH_TIMEOUT(tab->property("fill").value<QColor>().alpha() > 0, i == page, 1000);
                }
                capture(QString("desktop-%1-%2").arg(size.width()).arg(pages[page]));
            }
            QCOMPARE(item("scenes")->property("glyph").toString(), "heart");
            click("scenes");
            QVERIFY(item("closeFollowing"));
            waitForDelegates(engine);
            capture(QString("desktop-%1-teams").arg(size.width()));
            click("closeFollowing");
        }
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void favoriteOutsideLoadedSlates() {
        QTemporaryDir tmp;
        const QString team = "college-football:987654";
        {
            Profile profile(tmp.path());
            QVERIFY(profile.save({{"favoriteTeams", QStringList{"nhl:6", team}}}));
        }
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        click("scenes");
        click("teams-2");
        QTRY_VERIFY(item("favorite-" + team));
        QVERIFY(item("favorite-" + team)->property("hint").toString().contains("NCAAF · Team 987654"));
        click("up-" + team);
        QCOMPARE(profile.settings()["favoriteTeams"].toStringList(), QStringList({team, "nhl:6"}));
        QVERIFY(item("searchTeams")->setProperty("text", "987654"));
        QTRY_VERIFY(!item("favorite-nhl:6"));
        click("favorite-" + team);
        QCOMPARE(profile.settings()["favoriteTeams"].toStringList(), QStringList{"nhl:6"});
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void smallDesktopSettings() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        TestDesktop desktop;
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile, &desktop);
        window->resize(760, 560);
        click("settings");
        capture("settings-min");
        click("settingsTeams");
        capture("preferences-min");
        waitForDelegates(engine);
        click("panelBack");
        click("settingsPlayback");
        QVERIFY(item("gameContext") && !item("listeningRecorder") && !item("listeningOutput"));
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(item("settingsOutputs"));
        click("settingsOutputs");
        QTRY_VERIFY(item("outputPicker"));
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(item("dailySettings"));
        click("dailySettings");
        capture("alerts-min");
        click("panelBack");
        click("openDiagnostics");
        QVERIFY(item("diagnosticsPreview"));
        click("closeSports");
        QVERIFY(window->property("overlay").toString().isEmpty());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void settingsSearch() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        TestDesktop desktop;
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile, &desktop);
        window->resize(760, 560);
        click("settings");
        QTRY_COMPARE(window->activeFocusItem(), item("searchSettings"));
        const auto search = [&](const QByteArray &query) {
            QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
            QTRY_COMPARE(window->activeFocusItem(), item("searchSettings"));
            for (const auto letter : query)
                QTest::keyClick(window, letter);
            QTRY_COMPARE(label("searchSettings"), QString::fromLatin1(query));
        };
        search("speed scroll");
        QTRY_VERIFY(item("settingsTicker"));
        QVERIFY(!item("settingsDesktop") && !item("settingsPlayback"));
        capture("settings-search");
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_VERIFY(item("toggle-ticker"));
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(item("settingsTicker") && item("settingsTicker")->hasActiveFocus());
        QCOMPARE(label("searchSettings"), "speed scroll");
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(label("searchSettings").isEmpty() && item("settingsDesktop"));
        search("keep busy");
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_VERIFY(item("settingsDesktop") && item("settingsDesktop")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_VERIFY(item("toggle-background"));
        click("panelBack");
        QTRY_VERIFY(item("settingsDesktop") && item("settingsDesktop")->hasActiveFocus());
        search("game links on radio");
        QVERIFY(item("settingsPlayback"));
        search("send test");
        QVERIFY(item("dailySettings"));
        search("simultaneous recordings");
        QVERIFY(item("settingsRecorder") && !item("settingsProfileBackups"));
        search("rewind and sleep timer");
        QVERIFY(item("settingsPlayback"));
        search("buffer");
        QVERIFY(item("settingsPlayback"));
        search("quiet hours");
        QVERIFY(item("dailySettings"));
        search("speaker");
        QVERIFY(item("settingsOutputs"));
        search("spoilers");
        QVERIFY(item("spoilerMode"));
        const auto before = profile.settings();
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_VERIFY(item("spoilerMode")->hasActiveFocus());
        QCOMPARE(profile.settings(), before);
        search("zzzzzz");
        QVERIFY(item("noSettingsResults") && !item("spoilerMode"));
        click("clearSettingsSearch");
        QTRY_VERIFY(item("settingsTeams") && item("searchSettings")->hasActiveFocus());
        search("backup");
        QVERIFY(item("settingsRecorder") && item("settingsProfileBackups") && !item("importData"));
        QTest::keyClick(window, Qt::Key_Up);
        QTRY_COMPARE(window->activeFocusItem(), item("settingsProfileBackups"));
        search("metadata backup");
        QVERIFY(item("settingsRecorder") && !item("settingsProfileBackups"));
        search("profile backup");
        QVERIFY(!item("settingsRecorder") && item("settingsProfileBackups"));
        click("closeSports");
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, "var reviews = 0; win.migration = {reviewSports: () => { ++reviews; return {}; }}");
        click("settings");
        QTRY_VERIFY(item("settingsTeams") && label("searchSettings").isEmpty());
        QTRY_VERIFY(item("importData") && item("settingsSportray"));
        capture("settings-all");
        search("sportray");
        QCOMPARE(engine.evaluate("reviews").toInt(), 0);
        click("settingsSportray");
        QTRY_COMPARE(engine.evaluate("reviews").toInt(), 1);
        click("panelBack");
        QTRY_VERIFY(item("settingsSportray") && item("settingsSportray")->hasActiveFocus());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void widgetFirst() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        TestDesktop desktop;
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
            for (const auto &e : errors)
                warnings << e.toString();
        });
        loadSportsWindow(engine, "following", {{"liveMode", true}, {"startInTray", true}, {"scorePolling", false},
            {"desktopService", QVariant::fromValue(&desktop)}, {"audioService", QVariant::fromValue(&audio)},
            {"profile", QVariant::fromValue(&profile)}});
        window = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
        QVERIFY(window);
        QCoreApplication::processEvents();
        QVERIFY(!window->isVisible());
        auto *page = window->findChild<QObject *>("pageLoader");
        auto *header = window->findChild<QObject *>("desktopHeader");
        QVERIFY(page && header);
        QVERIFY(!page->property("active").toBool() && !header->property("active").toBool());
        QCOMPARE(window->property("displayedScene").toString(), "neutral");
        QTRY_VERIFY(desktop.stations.size() > 10);
        emit desktop.stationRequested("wbz-fm");
        QCOMPARE(profile.settings().value("stationId").toString(), "wbz-fm");
        emit desktop.stationRequested("not-in-the-catalog");
        QCOMPARE(profile.settings().value("stationId").toString(), "wbz-fm");
        QVERIFY(!window->isVisible());
        emit desktop.command("show");
        QTRY_VERIFY(window->isVisible());
        QVERIFY(page->property("active").toBool() && header->property("active").toBool());
        QTRY_VERIFY(item("settings"));
        window->close();
        QVERIFY(!window->isVisible());
        QVERIFY(page->property("active").toBool());
        // A brief shell reload must not steal the workspace.
        desktop.available = false;
        emit desktop.availableChanged();
        QTest::qWait(80);
        desktop.available = true;
        emit desktop.availableChanged();
        QVERIFY(!window->isVisible());
        desktop.available = false;
        emit desktop.availableChanged();
        QTRY_VERIFY_WITH_TIMEOUT(window->isVisible(), 6000);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void dailyPreferences() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        TestDesktop desktop;
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile, &desktop);
        QVERIFY(!QTest::currentTestFailed());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        click("settings");
        click("settingsDesktop");
        click("toggle-background");
        click("toggle-background");
        QCOMPARE(profile.settings()["background"].toString(), "busy");
        QVERIFY(!engine.evaluate("win.daily.keepOnClose").toBool());
        click("toggle-background");
        QCOMPARE(profile.settings()["background"], false);
        switchSetting("dailySettings");
        click("reminder60");
        click("toggle-reminders");
        click("toggle-startAlerts");
        click("toggle-closeAlerts");
        click("testDelivery");
        QCOMPARE(desktop.types, QStringList{"preview"});
        click("inAppDelivery");
        click("testDelivery");
        QVERIFY(window->property("notice").toString().startsWith("Test notification"));
        QCOMPARE(desktop.alerts.size(), 1);
        click("snoozeAlerts");
        QVERIFY(engine.evaluate("win.daily.snoozed").toBool());
        click("snoozeAlerts");
        QVERIFY(!engine.evaluate("win.daily.snoozed").toBool());
        evaluate(engine, "win.notify('')");
        switchSetting("settingsTeamAlerts");
        click("customTeam");
        QTRY_VERIFY2(profile.settings().contains("teamAlerts"), qPrintable(profile.error()));
        click("team-scoreAlerts");
        auto *reminders = item("team-reminders");
        QVERIFY(reminders);
        for (auto *parent = reminders->parentItem(); parent; parent = parent->parentItem()) {
            if (parent->clip())
                QVERIFY(parent->boundingRect().contains(reminders->mapRectToItem(parent, reminders->boundingRect())));
        }
        click("team-reminders");
        capture("teams");
        const auto team = profile.settings()["teamAlerts"].toMap()["nhl:6"].toMap();
        QCOMPARE(team.size(), 5);
        QVERIFY(!team["scoreAlerts"].toBool());
        QVERIFY(team["reminders"].toBool());
        QVERIFY(engine.evaluate("win.daily.scoreAlerts && !win.daily.reminders && win.daily.reminderMinutes === 60").toBool());
        click("nextFavorite");
        QVERIFY(!item("team-scoreAlerts")->isEnabled());
        switchSetting("settingsTicker");
        click("tickerTop");
        click("tickerFast");
        click("toggle-tickerPaused");
        QCOMPARE(profile.settings()["tickerPosition"].toString(), "top");
        QCOMPARE(profile.settings()["tickerSpeed"].toString(), "fast");
        QVERIFY(profile.settings()["tickerPaused"].toBool());
        emit desktop.command("pauseTicker");
        QVERIFY(!profile.settings()["tickerPaused"].toBool());
        capture("ticker-options");
        click("closeSports");
        evaluate(engine, "win.session.catalog.favorite('nhl:6')");
        QVERIFY(profile.settings()["teamAlerts"].toMap().isEmpty());
        QVERIFY(!profile.settings()["alerts"].toBool());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void teamReminderSettings() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"alerts", true}, {"reminders", true}, {"reminderMinutes", 15}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        click("settings");
        click("settingsTeamAlerts");
        QVERIFY(!item("toggle-alerts"));
        click("customTeam");
        const auto team = [&] { return profile.settings()["teamAlerts"].toMap()["nhl:6"].toMap(); };
        QTRY_VERIFY(item("teamReminder0") && item("teamReminder0")->property("selected").toBool());
        QVERIFY(!team().contains("reminderMinutes"));
        click("teamReminder30");
        QTRY_COMPARE(team()["reminderMinutes"].toInt(), 30);
        capture("team-reminders");
        click("nextFavorite");
        QTRY_VERIFY(!item("teamReminder30"));
        click("previousFavorite");
        QTRY_VERIFY(item("teamReminder30") && item("teamReminder30")->property("selected").toBool());
        switchSetting("dailySettings");
        click("reminder60");
        switchSetting("settingsTeamAlerts");
        QCOMPARE(team()["reminderMinutes"].toInt(), 30);
        QVERIFY(label("teamReminder0").contains("60 min"));
        click("teamReminder0");
        QTRY_VERIFY(!team().contains("reminderMinutes"));
        QVERIFY(team()["reminders"].toBool());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void reviewLegacyOptions() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"alerts", true}, {"reminderMinutes", 0}, {"tickerSpeed", "slow"}, {"startAlerts", false}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            var flags = {startAlerts:false, scoreAlerts:true, closeAlerts:true, finalAlerts:true, reminders:true};
            win.migration = {reviewSports: () => ({source:"Sportray widget", settings:{
                alerts:true, ticker:true, startAlerts:true, closeAlerts:true, tickerSpeed:"fast",
                tickerPosition:"top", reminderMinutes:60, teamAlerts:{"nhl:6":flags, "nhl:10":flags}
            }})};
        )JS");
        const auto before = profile.settings();
        click("settings");
        click("settingsSportray");
        QTRY_VERIFY(item("applySportsReview"));
        QVERIFY(!item("applySportsReview")->isEnabled());
        QCOMPARE(profile.settings(), before);
        QVERIFY(!item("toggle-alerts"));
        click("disableReviewAlerts");
        QTRY_VERIFY(!item("disableReviewAlerts"));
        QTRY_VERIFY(item("applySportsReview")->isEnabled());
        capture("review");
        click("applySportsReview");
        QTRY_VERIFY(!item("applySportsReview"));
        const auto saved = profile.settings();
        QCOMPARE(saved["teamAlerts"].toMap().keys(), QStringList{"nhl:6"});
        QCOMPARE(saved["tickerSpeed"].toString(), "slow");
        QCOMPARE(saved["tickerPosition"].toString(), "top");
        QCOMPARE(saved["reminderMinutes"].toInt(), 60);
        QVERIFY(!saved["reminders"].toBool());
        QVERIFY(!saved["startAlerts"].toBool());
        QVERIFY(saved["closeAlerts"].toBool());
        QVERIFY(!saved["alerts"].toBool());
        QVERIFY(!saved.contains("ticker"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void watchedFinalWhileBrowsing() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"alerts", true}, {"favoriteTeams", QStringList{}}}));
        TestDesktop desktop;
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile, &desktop);
        QVERIFY(!QTest::currentTestFailed());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, R"JS(
            var catalog = win.session.catalog;
            hockey = Object.assign({}, hockey, {isValid:true});
            hockeyUpdate();
            catalog.watch(hockey.id);
            catalog.moveDay(1);
        )JS");
        const auto policy = engine.evaluate("win.daily.generation").toInt();
        evaluate(engine, R"JS(
            hockey = Object.assign({}, hockey, {status:"final"});
            feed.applyFixture("nhl",[hockey],fixtureTime,"",true);
        )JS");
        QTRY_COMPARE(desktop.types, QStringList{"game-final"});
        QTRY_VERIFY(engine.evaluate("catalog.watches[hockey.id] <= Date.now() + 6 * 3600000").toBool());
        QCOMPARE(engine.evaluate("win.daily.generation").toInt(), policy);
        evaluate(engine, "feed.applyFixture('nhl',[],fixtureTime,'outage',true)");
        emit desktop.fallback("nhl:123", desktop.days.first(), "stale score");
        QVERIFY(window->property("noticeGame").toString().isEmpty());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void startAndFinalAcrossRestart() {
        QTemporaryDir tmp;
        TestDesktop desktop;
        const auto now = QDateTime::currentMSecsSinceEpoch();
        for (int launch = 0; launch < 2; ++launch) {
            Profile profile(tmp.path());
            if (!launch)
                QVERIFY(profile.save({{"alerts", true}, {"startAlerts", true}, {"scoreAlerts", false}}));
            Audio audio(tmp.filePath("missing"), {"--live"});
            QQmlApplicationEngine engine;
            openUi(engine, audio, profile, &desktop);
            QVERIFY(!QTest::currentTestFailed());
            engine.globalObject().setProperty("win", engine.newQObject(window));
            fixtures(engine, now);
            evaluate(engine, R"JS(
                function update(status, awayScore, homeScore) {
                    hockey = Object.assign({}, hockey, {isValid:true, status, awayScore, homeScore});
                    hockeyUpdate();
                }
                update("scheduled", null, null);
            )JS");
            emit desktop.command("hide");
            QVERIFY(!window->isVisible());
            evaluate(engine, "update('live', 0, 0)");
            QTRY_COMPARE(desktop.types.size(), launch ? 2 : 1);
            evaluate(engine, "update('final', 2, 3)");
            // Flush both the snapshot check and the deferred delivery.
            QCoreApplication::processEvents();
            QCOMPARE(desktop.types, QStringList({"game-start", "game-final"}));
            QTRY_COMPARE(profile.noticeHistory()["rows"].toList().size(), 2);
            QCOMPARE(desktop.gameIds, QStringList({"nhl:123", "nhl:123"}));
            QVERIFY(!window->isVisible());
            if (!launch) {
                emit desktop.openGame(desktop.gameIds.last(), desktop.days.last());
                QTRY_VERIFY(window->isVisible());
                QTRY_COMPARE(engine.evaluate("win.session.gameId").toString(), "nhl:123");
                QCOMPARE(label("heroScore"), "2 – 3");
                click("settings");
                click("openNotifications");
                QTRY_VERIFY(item("notificationSearch"));
                capture("notifications");
                click("closeSports");
            }
            QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        }
    }

    void openOlderNotification() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        TestDesktop desktop;
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile, &desktop);
        QVERIFY(!QTest::currentTestFailed());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        const auto yesterday = QDate::currentDate().addDays(-1).toString("yyyyMMdd");
        emit desktop.openGame("nhl:456", yesterday);
        QCOMPARE(engine.evaluate("feed.dateKey").toString(), yesterday);
        QVERIFY(engine.evaluate("!!win.pendingMatch").toBool());
        evaluate(engine, "hockeyUpdate()");
        QTRY_COMPARE(engine.evaluate("win.session.gameId").toString(), "nhl:456");
        QCOMPARE(window->property("page").toInt(), 0);
        // A late response must never take the user back out of Radio.
        emit desktop.openGame("nhl:123", QDate::currentDate().addDays(-2).toString("yyyyMMdd"));
        QVERIFY(engine.evaluate("!!win.pendingMatch").toBool());
        evaluate(engine, "win.navigate(3); hockeyUpdate()");
        QTest::qWait(20);
        QCOMPARE(window->property("page").toInt(), 3);
        QVERIFY(!engine.evaluate("!!win.pendingMatch").toBool());
        emit desktop.openGame("nhl:999", yesterday);
        QCOMPARE(window->property("page").toInt(), 1);
        QVERIFY(window->property("notice").toString().contains("unavailable"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void reminderWithoutPlayer() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"alerts", true}, {"reminders", true}}));
        TestDesktop desktop;
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile, &desktop);
        QVERIFY(!QTest::currentTestFailed());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            var start = new Date();
            start.setHours(19, 0, 0, 0);
            var due = start.getTime() - win.daily.reminderMinutes * 60000;
            var game = {league:"nhl", id:"nhl:912", providerGameId:"912", isValid:true,
                awayTeam:{id:"nhl:10", abbreviation:"TOR"}, homeTeam:{id:"nhl:6", abbreviation:"BOS"},
                status:"scheduled", startTime:start.toISOString(), awayScore:null, homeScore:null,
                radio:{home:["WBZ-FM"]}};
            feed.applyFixture("nhl", [game], due - 1000);
        )JS");
        QTRY_VERIFY(engine.evaluate("win.gameAlerts.upcomingIds.includes(game.id)").toBool());
        evaluate(engine, "feed.roll(due)");
        QTRY_COMPARE(desktop.types, QStringList{"pregame-reminder"});
        QVERIFY(!desktop.listenOffered && !desktop.recordOffered);
        emit desktop.fallback(desktop.gameIds.first(), desktop.days.first(), desktop.alerts.first(), desktop.types.first());
        QTRY_VERIFY(item("reminderDetails"));
        QVERIFY(!item("reminderListen") && !item("reminderRecord"));
        evaluate(engine, "win.daily.setOption('reminders',false)");
        QVERIFY(!item("reminderDetails"));
        emit desktop.reminderAction("nhl:912", desktop.days.first(), "details");
        QVERIFY(window->property("overlay").toString().isEmpty());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void alertsWhileBrowsing() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"alerts", true}, {"ticker", true}}));
        TestDesktop desktop;
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile, &desktop);
        QVERIFY(!QTest::currentTestFailed());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, R"JS(
            var catalog = win.session.catalog;
            var liveDay = feed.liveDay("nhl");
            hockey = Object.assign({}, hockey, {isValid:true, awayTeam:{id:"nhl:10",abbreviation:"TOR"},
                homeTeam:{id:"nhl:6",abbreviation:"BOS"}});
            hockeyUpdate();
        )JS");
        evaluate(engine, R"JS(
            catalog.moveDay(1);
            var tomorrow = Object.assign({}, hockey, {id:"nhl:999", providerGameId:"999", homeScore:7});
            feed.applyFixture("nhl", [tomorrow], fixtureTime);
        )JS");
        evaluate(engine, "tomorrow.homeScore = 8; feed.applyFixture('nhl', [tomorrow], fixtureTime)");
        QVERIFY(desktop.alerts.isEmpty());
        evaluate(engine, "hockey = Object.assign({}, hockey, {homeScore:3}); feed.applyFixture('nhl',[hockey],fixtureTime,'',true)");
        QTRY_COMPARE(desktop.gameIds, QStringList{"nhl:123"});
        QCOMPARE(desktop.days.first(), engine.evaluate("liveDay").toString());
        QVERIFY(engine.evaluate("!!feed.dateKey && !!catalog.games['nhl:999'] && !catalog.games['nhl:123']").toBool());
        auto *ticker = window->findChild<QObject *>("sportsTicker");
        QVERIFY(ticker);
        engine.globalObject().setProperty("strip", engine.newQObject(ticker));
        QVERIFY(engine.evaluate("strip.rows.some(row => row.id === 'nhl:123' && row.score === '1 – 3')").toBool());
        emit desktop.openGame(desktop.gameIds.first(), desktop.days.first());
        QTRY_VERIFY(engine.evaluate("!feed.dateKey && win.session.gameId === 'nhl:123'").toBool());
        QCOMPARE(label("heroScore"), "1 – 3");
        evaluate(engine, "catalog.moveDay(-1); win.daily.setOption('desktopAlerts',false)");
        evaluate(engine, "hockey = Object.assign({}, hockey, {homeScore:4}); feed.applyFixture('nhl',[hockey],fixtureTime,'',true)");
        QTRY_COMPARE(window->property("noticeGame").toString(), "nhl:123");
        click("openNotice");
        QTRY_VERIFY(engine.evaluate("!feed.dateKey").toBool());
        QCOMPARE(label("heroScore"), "1 – 4");
        QCOMPARE(desktop.alerts.size(), 1);
        evaluate(engine, "catalog.moveDay(1); win.session.radio.toggleSpoilerMode()");
        evaluate(engine, "hockey = Object.assign({}, hockey, {homeScore:5}); feed.applyFixture('nhl',[hockey],fixtureTime,'',true)");
        QVERIFY(engine.evaluate("strip.rows.some(row => row.id === 'nhl:123' && row.masked)").toBool());
        QVERIFY(window->property("noticeGame").toString().isEmpty());
        QCOMPARE(desktop.alerts.size(), 1);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void desktopSession() {
        QTemporaryDir tmp;
        TestDesktop desktop;
        const auto start = QDateTime::currentMSecsSinceEpoch();
        for (int launch = 0; launch < 2; ++launch) {
            Profile profile(tmp.path());
            Audio audio(tmp.filePath("missing"), {"--live"});
            QQmlApplicationEngine engine;
            openUi(engine, audio, profile, &desktop);
            QVERIFY(!QTest::currentTestFailed());
            engine.globalObject().setProperty("win", engine.newQObject(window));
            fixtures(engine, start);
            evaluate(engine, R"JS(
                hockey = Object.assign({}, hockey, {isValid:true, awayTeam:{id:"nhl:10",abbreviation:"TOR"},
                    homeTeam:{id:"nhl:6",abbreviation:"BOS"}});
                hockeyUpdate();
            )JS");
            const auto ticker = []() -> QWindow * {
                for (auto *w : QGuiApplication::allWindows())
                    if (w->objectName() == "sportsTicker" && w->isVisible())
                        return w;
                return nullptr;
            };
            if (!launch) {
                QVERIFY(!ticker());
                QVERIFY(!engine.evaluate("win.daily.alerts || win.daily.background").toBool());
                click("settings");
                click("settingsTicker");
                // Focus moves straight from the dismiss button to the selected setting.
                QVERIFY(!item("dailySportray") && !item("dailyAlerts") && !item("toggle-alerts"));
                QTest::keyClick(window, Qt::Key_Tab);
                QTRY_COMPARE(window->activeFocusItem()->objectName(), "toggle-ticker");
                QTest::keyClick(window, Qt::Key_Space);
                QTRY_VERIFY(profile.settings()["ticker"].toBool());
                window->requestActivate();
                QTRY_VERIFY(window->isActive());
                switchSetting("settingsDesktop");
                click("toggle-background");
                switchSetting("dailySettings");
                click("toggle-alerts");
                QTRY_VERIFY(ticker());
                click("reminder5");
                click("toggle-quietHours");
                click("quietStartEarlier");
                QCOMPARE(profile.settings()["quietStart"].toInt(), 1290);
                QVERIFY(engine.evaluate("win.daily.quietAt(new Date(2026, 2, 10, 21, 30).getTime())").toBool());
                QVERIFY(engine.evaluate("win.daily.quietAt(new Date(2026, 2, 11, 6, 59).getTime())").toBool());
                QVERIFY(!engine.evaluate("win.daily.quietAt(new Date(2026, 2, 11, 7, 0).getTime())").toBool());
                capture("desktop");
                click("toggle-quietHours");
                click("closeSports");
                QVERIFY(!window->close());
                QVERIFY(!window->isVisible());
                QVERIFY(ticker());
                emit desktop.command("show");
                QTRY_VERIFY(window->isVisible());
                emit desktop.command("hide");
                QVERIFY(!window->isVisible());
                desktop.available = false;
                emit desktop.availableChanged();
                QTRY_VERIFY(window->isVisible());
                desktop.available = true;
                emit desktop.availableChanged();
            } else {
                QTRY_VERIFY(ticker());
                QCOMPARE(profile.settings()["reminderMinutes"].toInt(), 5);
                emit desktop.command("ticker");
                QTRY_VERIFY(!ticker());
            }
            evaluate(engine, "hockey = Object.assign({}, hockey, {homeScore:3}); hockeyUpdate()");
            QTest::qWait(50);
            QCOMPARE(desktop.alerts.size(), 1);
            QVERIFY(desktop.alerts.first().contains("TOR 1 – 3 BOS"));
            QVERIFY(profile.settings()["alertHistory"].toMap().contains("fingerprints"));
            evaluate(engine, R"JS(
                win.queueGameNotice("nhl:123", "stale", true);
                win.daily.setOption("alerts", false);
                win.daily.setOption("alerts", true);
            )JS");
            QTest::qWait(20);
            QCOMPARE(desktop.alerts.size(), 1);
            if (launch) {
                evaluate(engine, R"JS(
                    win.session.radio.toggleSpoilerMode();
                    hockey = Object.assign({}, hockey, {homeScore:4, status:"final"});
                    hockeyUpdate();
                )JS");
                QTest::qWait(50);
                QCOMPARE(desktop.alerts.size(), 1);
                desktop.available = false;
                emit desktop.availableChanged();
                QVERIFY(window->close());
            }
            QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        }
    }

    void scoreRowActions() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        window->resize(760, 560);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, "hockey.isValid=true; hockeyUpdate();");
        click("tab1");
        click("filter-nhl");
        QTRY_VERIFY(item("watch-nhl:123") && item("newScoreWindow"));
        QCOMPARE(label("newScoreWindow"), "");
        QCOMPARE(item("newScoreWindow")->property("glyph").toString(), "window");
        QCOMPARE(label("watch-nhl:123"), "");
        QCOMPARE(item("watch-nhl:123")->property("glyph").toString(), "watch");
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_VERIFY(item("game-nhl:123")->hasActiveFocus());
        auto *row = QAccessible::queryAccessibleInterface(item("game-nhl:123"));
        QVERIFY(row);
        QCOMPARE(row->role(), QAccessible::Button);
        const auto name = row->text(QAccessible::Name);
        QVERIFY2(name.startsWith("Feature NHL") && name.contains("Bruins") && name.contains("06:48")
                 && name.contains("1 – 2"), qPrintable(name));
        QTest::keyClick(window, Qt::Key_W);
        QTRY_COMPARE(item("watch-nhl:123")->property("glyph").toString(), "watched");
        QTest::keyClick(window, Qt::Key_Tab);
        QTRY_VERIFY(item("details-nhl:123")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_VERIFY(item("detailScore"));
        click("closeSports");
        evaluate(engine, "win.session.radio.toggleSpoilerMode()");
        QVERIFY(!item("watch-nhl:123"));
        QTRY_VERIFY(item("game-nhl:123"));
        row = QAccessible::queryAccessibleInterface(item("game-nhl:123"));
        QVERIFY(row);
        QCOMPARE(row->text(QAccessible::Name), name.section(". ", 0, 0) + ". Score protected");
        QVERIFY(!row->text(QAccessible::Description).contains("Watch"));
        auto *details = QAccessible::queryAccessibleInterface(item("details-nhl:123"));
        QVERIFY(details);
        QCOMPARE(details->text(QAccessible::Description), "Score protected");
        QVERIFY(row->actionInterface());
        row->actionInterface()->doAction(QAccessibleActionInterface::pressAction());
        QTRY_COMPARE(window->property("page").toInt(), 0);
        QCOMPARE(engine.evaluate("win.session.gameId").toString(), "nhl:123");
        for (auto key : {Qt::Key_Return, Qt::Key_Enter, Qt::Key_Space}) {
            click("tab1");
            QTRY_VERIFY(item("game-nhl:123"));
            item("game-nhl:123")->forceActiveFocus(Qt::TabFocusReason);
            QTest::keyClick(window, key);
            QTRY_COMPARE(window->property("page").toInt(), 0);
            QCOMPARE(engine.evaluate("win.session.gameId").toString(), "nhl:123");
        }
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void sportsShortcuts() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        window->resize(760, 560);
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, R"JS(
            hockey.lines = {away:[{period:1, value:1}], home:[{period:1, value:2}]};
            hockeyUpdate();
        )JS");
        QTest::keyClick(window, Qt::Key_G);
        QTRY_COMPARE(window->property("overlay").toString(), "Calendar");
        QTest::keyClick(window, Qt::Key_S);
        QCOMPARE(window->property("page").toInt(), 0);
        QCOMPARE(window->property("overlay").toString(), "Calendar");
        click("closeSports");
        click("heroDetails");
        QTRY_VERIFY(item("detailOverview") && item("lineScore"));
        auto *view = item("detailOverview");
        QTRY_VERIFY(view->property("contentHeight").toReal() > view->height());
        QTest::keyClick(window, Qt::Key_PageDown);
        QTRY_VERIFY(view->property("contentY").toReal() > 0);
        QTest::keyClick(window, Qt::Key_PageUp);
        QTRY_COMPARE(view->property("contentY").toReal(), 0.0);
        click("closeSports");
        click("tab1");
        QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
        QTRY_VERIFY(item("searchScores")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_S);
        QTest::keyClick(window, Qt::Key_G);
        QCOMPARE(label("searchScores").toLower(), "sg");
        QCOMPARE(window->property("page").toInt(), 1);
        QVERIFY(window->property("overlay").toString().isEmpty());
        click("clearScoreSearch");
        QTRY_VERIFY(item("game-nhl:123"));
        item("game-nhl:123")->forceActiveFocus(Qt::TabFocusReason);
        QTest::keyClick(window, Qt::Key_S);
        QTRY_COMPARE(window->property("page").toInt(), 2);
        click("tab3");
        QTest::keyClick(window, Qt::Key_S);
        QTest::keyClick(window, Qt::Key_G);
        QCOMPARE(window->property("page").toInt(), 3);
        QVERIFY(window->property("overlay").toString().isEmpty());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void repeatedSportsTabs() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        if (qEnvironmentVariableIsSet("SPORTS_MEASURE_TABS")) {
            QList<qint64> samples;
            for (int i = -4; i < 40; ++i) {
                QElapsedTimer elapsed;
                elapsed.start();
                click(i % 2 ? "tab0" : "tab1");
                QVERIFY(QQuickTest::qWaitForPolish(window));
                QVERIFY(item(i % 2 ? "heroScore" : "game-nhl:123"));
                if (i >= 0)
                    samples.append(elapsed.nsecsElapsed());
            }
            std::sort(samples.begin(), samples.end());
            qInfo() << "Live tab dispatch and polish (ms) median" << samples[19] / 1e6
                    << "p95" << samples[37] / 1e6;
        }
        QPointer<QQuickItem> hero = item("heroScore");
        QVERIFY(hero);
        QCOMPARE(label("heroScore"), "1 – 2");
        click("tab1");
        QVERIFY(hero && !hero->isVisible() && !hero->isEnabled());
        click("filter-nhl");
        QPointer<QQuickItem> search = item("searchScores");
        QVERIFY(search);
        QCOMPARE(window->property("browseLeague").toString(), "nhl");
        QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
        QTRY_VERIFY(item("searchScores")->hasActiveFocus());
        evaluate(engine, "win.session.radio.toggleSpoilerMode(); hockey.homeScore=4; hockeyUpdate();");
        click("tab0");
        QVERIFY(hero && hero == item("heroScore"));
        QCOMPARE(label("heroScore"), "• – •");
        QVERIFY(search && !search->isVisible() && !search->isEnabled());
        QVERIFY(window->property("browseLeague").toString().isEmpty());
        click("tab1");
        QVERIFY(search && search == item("searchScores"));
        QCOMPARE(window->property("browseLeague").toString(), "nhl");
        evaluate(engine, "win.session.radio.toggleSpoilerMode()");
        QTest::keyClick(window, Qt::Key_Tab, Qt::ControlModifier | Qt::ShiftModifier);
        QTRY_VERIFY(item("tab0")->hasActiveFocus());
        QVERIFY(hero && hero == item("heroScore"));
        QCOMPARE(label("heroScore"), "1 – 4");
        click("tab2");
        QTRY_VERIFY(!hero && !search);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void navigationContinuity() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        click("tab1");
        click("filter-nhl");
        QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
        QTRY_VERIFY(item("searchScores")->hasActiveFocus());
        for (char key : QByteArray("bruins"))
            QTest::keyClick(window, key);
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_VERIFY(item("game-nhl:123") && item("game-nhl:123")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_D);
        QTRY_VERIFY(item("detailScore"));
        QTest::keyClick(window, Qt::Key_Left, Qt::AltModifier);
        QTRY_VERIFY(item("game-nhl:123")->hasActiveFocus());
        click("tab2");
        QTRY_VERIFY(!item("searchScores"));
        click("tab1");
        QTRY_COMPARE(label("searchScores").toLower(), "bruins");
        QVERIFY(item("filter-nhl")->property("selected").toBool());
        QCOMPARE(item("scoreRows")->property("count").toInt(), 1);
        QVERIFY(item("searchScores")->setProperty("text", "nomatch"));
        QTRY_VERIFY(item("resetScoreFilters"));
        capture("scores-no-match");
        click("resetScoreFilters");
        QTRY_VERIFY(!item("resetScoreFilters"));
        QVERIFY(label("searchScores").isEmpty());
        QVERIFY(item("filter-")->property("selected").toBool());
        QVERIFY(item("scoreRows")->property("count").toInt() > 1);
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_COMPARE(window->property("page").toInt(), 0);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void browseScores() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", true}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, "hockey.isValid=true; hockeyUpdate();");
        click("tab1");
        QVERIFY(item("game-nhl:456") && item("game-mlb:789"));
        QVERIFY(!item("changed-nhl:123"));
        click("liveOnly");
        QVERIFY(item("game-nhl:123") && !item("game-nhl:456") && !item("game-mlb:789"));
        click("liveOnly");
        QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
        QTRY_VERIFY(item("searchScores")->hasActiveFocus());
        for (char key : QByteArray("bruins"))
            QTest::keyClick(window, key);
        QTRY_VERIFY(!item("game-nhl:456") && !item("game-mlb:789"));
        QVERIFY(item("game-nhl:123"));
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_VERIFY(item("game-nhl:123")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_W);
        QTRY_VERIFY(profile.settings()["watchedGames"].toMap().contains("nhl:123"));
        QTest::keyClick(window, Qt::Key_D);
        QTRY_VERIFY(item("detailScore"));
        click("closeSports");
        click("clearScoreSearch");
        evaluate(engine, "hockey.clock='04:33'; hockeyUpdate();");
        QVERIFY(!item("changed-nhl:123"));
        evaluate(engine, "hockey.homeScore=3; hockeyUpdate();");
        QTRY_VERIFY(item("changed-nhl:123"));
        evaluate(engine, "hockey.status='final'; hockeyUpdate();");
        QTRY_COMPARE(label("outcome-nhl:123-0"), "L");
        QCOMPARE(label("outcome-nhl:123-1"), "W");
        capture("filtered-scores");
        evaluate(engine, "win.session.radio.toggleSpoilerMode()");
        QVERIFY(!item("outcome-nhl:123-0") && !item("changed-nhl:123"));
        QVERIFY(!item("liveOnly")->isEnabled());
        evaluate(engine, "win.session.radio.toggleSpoilerMode()");
        QVERIFY(!item("changed-nhl:123"));
        evaluate(engine, "hockey.awayScore=3; hockeyUpdate();");
        QVERIFY(!item("outcome-nhl:123-0"));
        evaluate(engine, "feed.applyFixture('nhl',[],fixtureTime,'timeout')");
        QVERIFY(!item("changed-nhl:123"));
        evaluate(engine, "hockey.homeScore=4; hockeyUpdate();");
        QVERIFY(!item("changed-nhl:123"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void broadcastDiscovery() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, R"JS(
            hockey.radio = {home:["WBZ-FM"],away:["TSN 1050"]};
            hockey.startTime = new Date(fixtureTime - 1e6).toISOString();
            hockeyUpdate();
            baseball.status = "live";
            baseball.startTime = new Date(fixtureTime - 2e6).toISOString();
            baseball.radio = {home:["WEEI 93.7"],away:["WFAN"]};
            baseball.awayScore = 1; baseball.homeScore = 3;
            baseball.periodLabel = "Top 5th"; baseball.clock = "";
            baseballUpdate();
            win.session.catalog.toggleScorePin("mlb:789");
            win.session.catalog.toggleScorePin("nhl:123");
        )JS");
        click("tab0");
        QTRY_VERIFY(item("listen-nhl:123") && item("listen-mlb:789"));
        QTRY_VERIFY(item("featured-nhl:123"));
        click("game-mlb:789");
        QTRY_VERIFY(item("featured-mlb:789") && !item("featured-nhl:123"));
        click("game-nhl:123");
        click("automatic");
        capture("following-radio-rows");
        click("tab1");
        QTRY_VERIFY(item("listen-mlb:789"));
        QVERIFY(item("listen-mlb:789")->property("hint").toString().contains("WEEI"));
        QVERIFY(!item("listen-nhl:456")); // Postponed
        capture("score-radio-rows");
        item("game-nhl:456")->forceActiveFocus();
        QTest::keyClick(window, Qt::Key_Return, Qt::ShiftModifier);
        QCOMPARE(window->property("page").toInt(), 1);
        QVERIFY(window->property("overlay").toString().isEmpty());
        item("game-mlb:789")->forceActiveFocus();
        QTest::keyClick(window, Qt::Key_Return, Qt::ShiftModifier);
        QTRY_VERIFY(item("broadcast-weei-fm") && item("broadcast-wfan"));
        QCOMPARE(audio.state(), "idle");
        click("closeSports");
        click("listen-mlb:789");
        QTRY_VERIFY(item("broadcast-weei-fm") && item("broadcast-wfan"));
        QCOMPARE(audio.state(), "idle");
        click("closeSports");
        click("tab3");
        QTRY_VERIFY(item("onAirNow") && item("onAirNext"));
        QTRY_COMPARE(label("onAirConfidence"), "Listed");
        const auto first = label("onAirMatchup");
        QVERIFY(first.contains("BOS"));
        auto *radio = engine.newQObject(window).property("session").property("radio").toQObject();
        QVERIFY(radio);
        const auto *meta = radio->metaObject();
        QSignalSpy listings(radio, meta->property(meta->indexOfProperty("onAir")).notifySignal());
        evaluate(engine, "hockey.clock = '06:47'; hockey.homeScore++; hockeyUpdate()");
        QCOMPARE(listings.count(), 0);
        QVERIFY(engine.evaluate("win.session.catalog.games[hockey.id].scoreSample.homeScore === hockey.homeScore").toBool());
        evaluate(engine, "hockey.radio = {home:['WEEI 93.7']}; hockeyUpdate()");
        QVERIFY(!listings.isEmpty());
        QVERIFY(engine.evaluate("win.session.radio.broadcastGames[hockey.id].radio.home[0] === 'WEEI 93.7'").toBool());
        evaluate(engine, R"JS(
            hockey.clock = "06:48";
            hockey.homeScore--;
            hockey.radio = {home:["WBZ-FM"],away:["TSN 1050"]};
            hockeyUpdate();
        )JS");
        capture("radio-on-air");
        QTRY_VERIFY(item("searchStations"));
        QVERIFY(item("searchStations")->setProperty("text", "Red Sox"));
        QTRY_VERIFY(item("stationInfo-weei-fm"));
        QTRY_VERIFY(label("stationContext-weei-fm").contains("Listed"));
        capture("station-search");
        click("stationInfo-weei-fm");
        QTRY_VERIFY(item("infoTeam-mlb:2") && item("infoGame-mlb:789"));
        QVERIFY(label("infoRestrictions").contains("New England"));
        QCOMPARE(audio.state(), "idle");
        capture("station-info");
        click("closeSports");
        QTRY_VERIFY(item("searchStations"));
        QVERIFY(item("searchStations")->setProperty("text", ""));
        click("onAirNext");
        QTRY_VERIFY(label("onAirMatchup") != first);
        const auto selected = label("onAirMatchup");
        QVERIFY(!selected.isEmpty());
        click("compactButton");
        QTRY_VERIFY(item("compactPlayer"));
        click("restore");
        QTRY_COMPARE(label("onAirMatchup"), selected);
        click("tab1");
        QTRY_VERIFY(item("scoreRows"));
        click("tab3");
        QTRY_COMPARE(label("onAirMatchup"), selected);
        click("onAirPrevious");
        QCOMPARE(label("onAirMatchup"), first);
        click("onAirListen");
        QTRY_VERIFY(item("broadcast-weei-fm") && item("broadcast-wfan"));
        QCOMPARE(audio.state(), "idle");
        click("closeSports");
        click("pinnedRadio");
        QTRY_VERIFY(item("pinFeed-mlb:789-weei-fm") && item("pinFeed-nhl:123-wbz-fm"));
        capture("pinned-radio");
        click("closeSports");
        window->resize(760, 560);
        QTRY_COMPARE(window->width(), 760);
        QTRY_VERIFY(item("stationsList") && item("onAirNow"));
        auto *directory = item("stationsList");
        QTRY_VERIFY(directory->height() >= 2 * directory->property("rowHeight").toReal());
        QVERIFY(directory->property("rowHeight").toReal() >= 52);
        capture("radio-on-air-small");
        click("onAirGameDay");
        QTRY_COMPARE(window->property("overlay").toString(), "GameDay");
        QCOMPARE(window->property("previewId").toString(), "mlb:789");
        click("dayProtection");
        click("closeSports");
        click("tab3");
        QTRY_VERIFY(item("onAirNow") && !item("onAirNext"));
        QTRY_VERIFY(item("stationInfo-weei-fm"));
        click("stationInfo-weei-fm");
        QTRY_VERIFY(item("infoTeam-mlb:2"));
        QVERIFY(!item("infoGame-mlb:789"));
        capture("station-info-hidden");
        click("closeSports");
        QVERIFY(!label("onAirMatchup").contains("NYY"));
        evaluate(engine, "win.session.radio.toggleScore('nhl:123')");
        QTRY_VERIFY(!item("onAirNow"));
        click("tab1");
        QTRY_VERIFY(item("listen-mlb:789"));
        QCOMPARE(label("score-mlb:789"), "• – •");
        QVERIFY(!item("listen-mlb:789")->property("hint").toString().contains("Top 5th"));
        click("listenOnly");
        QTRY_COMPARE(item("scoreRows")->property("count").toInt(), 2);
        QVERIFY(item("listen-mlb:789"));
        click("scoreGridMode");
        click("pinnedOnly");
        QTRY_COMPARE(label("score-mlb:789"), "• – •");
        capture("listen-filter-small");
        click("newScoreWindow");
        auto *view = window->findChild<QQuickWindow *>("scoreWindow");
        QVERIFY(view && view->isVisible());
        QTRY_COMPARE(item("scoreRows", view->contentItem())->property("count").toInt(), 3);
        QuickItems::clickCenter(view, "listenOnly");
        QTRY_COMPARE(item("scoreRows", view->contentItem())->property("count").toInt(), 2);
        QVERIFY(view->close());
        evaluate(engine, "win.session.radio.toggleScore('nhl:123'); win.session.radio.toggleScore('mlb:789')");
        click("pinnedOnly");
        click("liveOnly");
        QTRY_COMPARE(item("scoreRows")->property("count").toInt(), 2);
        capture("listen-filter-live");
        click("nextDay");
        click("tab3");
        QTRY_VERIFY(item("onAirNow"));
        QVERIFY(!engine.evaluate("win.session.catalog.dateKey").toString().isEmpty());
        QCOMPARE(audio.state(), "idle");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void scoreboardGrid() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, R"JS(
            hockey.liveDetail = "BOS power play";
            hockey.radio = {home:["98.5 The Sports Hub"]};
            other.status = "final"; other.awayScore = 3; other.homeScore = 1;
            baseball.radio = {home:["WEEI 93.7"],away:["WFAN"]};
            var ducks = game("nhl:510",7,8,"Centre Bell","scheduled",null,null);
            var late = game("nhl:511",26,28,"SAP Center","live",3,3);
            late.periodLabel = "3rd"; late.clock = "01:24";
            var liveBall = game("mlb:801",3,4,"Ballpark","live",2,4);
            liveBall.liveDetail = "1 out · On 1st & 3rd";
            liveBall.clock = ""; liveBall.periodLabel = "Bot 7th";
            var night = game("mlb:802",1,12,"Ballpark","scheduled",null,null);
            var finalBall = game("mlb:803",21,16,"Ballpark","final",3,5);
            var order = [hockey,baseball,liveBall,other,late,ducks,night,finalBall];
            order.forEach((g,i) => g.startTime = new Date(fixtureTime + i * 60000).toISOString());
            feed.applyFixture("nhl",[hockey,other,ducks,late],fixtureTime,"");
            feed.applyFixture("mlb",[baseball,liveBall,night,finalBall],fixtureTime,"");
        )JS");
        click("tab1");
        QTRY_VERIFY(item("scoreRows"));
        QVERIFY(!window->property("scoreGridMode").toBool());
        click("scoreGridMode");
        QTRY_VERIFY(item("pin-nhl:123"));
        QCOMPARE(label("scoreTeam-nhl:123-0"), "Toronto Maple Leafs");
        QCOMPARE(label("scorePoints-nhl:123-0"), "1");
        QCOMPARE(label("scorePoints-nhl:123-1"), "2");
        QCOMPARE(label("liveDetail-nhl:123"), "BOS power play");
        waitForDelegates(engine);
        auto *marker = item("liveMarker-nhl:123");
        auto *clock = item("status-nhl:123");
        QVERIFY(marker && clock);
        const auto dot = marker->mapRectToItem(clock, marker->boundingRect());
        QVERIFY(dot.right() < clock->width() - clock->property("paintedWidth").toReal());
        QVERIFY(qAbs(dot.center().y() - clock->height() / 2) < 1);
        QVERIFY(!item("liveMarker-mlb:789"));
        auto *badge = item("leagueBadge-nhl:123");
        QVERIFY(badge && badge->property("onField").toBool());
        QVERIFY(!badge->property("truncated").toBool());
        click("pin-nhl:123");
        click("pin-mlb:789");
        QTRY_COMPARE(profile.scoreboardSettings()["pins"].toList().size(), 2);
        QVERIFY(profile.scoreboardSettings()["grid"].toBool());
        QVERIFY(profile.settings()["watchedGames"].toMap().isEmpty());
        QTest::mouseMove(window, QPoint(4, 4));
        capture("score-grid");
        click("listen-mlb:789");
        QTRY_COMPARE(window->property("overlay").toString(), "Broadcasts");
        QCOMPARE(audio.state(), "idle");
        evaluate(engine, "win.overlay=''");
        click("game-nhl:123");
        QTRY_COMPARE(window->property("overlay").toString(), "GameDay");
        QCOMPARE(window->property("previewId").toString(), "nhl:123");
        click("dayProtection");
        evaluate(engine, "win.overlay=''");
        QTRY_COMPARE(label("score-nhl:123"), "• – •");
        QCOMPARE(label("scorePoints-nhl:123-0"), "•");
        QCOMPARE(label("scorePoints-nhl:123-1"), "•");
        QVERIFY(!item("liveDetail-nhl:123") && !item("watch-nhl:123"));
        QVERIFY(!item("liveMarker-nhl:123"));
        auto *protectedBadge = item("leagueBadge-nhl:123");
        QVERIFY(protectedBadge && !protectedBadge->property("onField").toBool());
        window->resize(760, 560);
        waitForDelegates(engine);
        QTRY_COMPARE(window->width(), 760);
        QTRY_COMPARE(item("scoreRows")->property("columns").toInt(), 2);
        QVERIFY(item("filter-nhl") && item("pinnedOnly"));
        QVERIFY(qAbs(item("filter-nhl")->mapToScene({}).y() - item("pinnedOnly")->mapToScene({}).y()) < 2);
        capture("score-grid-small");
        click("pinnedOnly");
        QTRY_COMPARE(item("scoreRows")->property("count").toInt(), 2);
        click("newScoreWindow");
        auto *view = window->findChild<QQuickWindow *>("scoreWindow");
        QVERIFY(view);
        QTRY_VERIFY(view->isVisible());
        QVERIFY(view->property("gridMode").toBool());
        QVERIFY(!view->property("pinnedOnly").toBool());
        QCOMPARE(window->findChildren<QObject *>("scoreSource").size(), 1);
        auto *mainWindow = window;
        window = view;
        view->resize(660, view->minimumHeight());
        waitForDelegates(engine);
        QTRY_COMPARE(item("scoreRows")->property("count").toInt(), 8);
        click("pinnedOnly");
        QTRY_COMPARE(label("score-nhl:123"), "• – •");
        capture("detached-grid");
        click("scoreListMode");
        QVERIFY(!view->property("gridMode").toBool());
        QVERIFY(mainWindow->property("scoreGridMode").toBool());
        click("scoreGridMode");
        click("pin-mlb:789");
        QTRY_COMPARE(item("scoreRows")->property("count").toInt(), 1);
        window = mainWindow;
        QTRY_COMPARE(item("scoreRows")->property("count").toInt(), 1);
        evaluate(engine, "win.switchSize()");
        QTRY_VERIFY(window->property("compact").toBool());
        QVERIFY(!item("scoreRows"));
        QVERIFY(view->isVisible() && view->property("gridMode").toBool());
        QuickItems::clickCenter(view, "clearScorePins");
        QTRY_VERIFY(profile.scoreboardSettings()["pins"].toList().isEmpty());
        evaluate(engine, "win.session.catalog.undoLast()");
        QTRY_COMPARE(profile.scoreboardSettings()["pins"].toList(), QVariantList{"nhl:123"});
        QVERIFY(view->close());
        QTRY_COMPARE(engine.evaluate("win.scoreWindows.length").toInt(), 0);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void scoreboardBusyDay() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"motion", false}}));
        QVERIFY(profile.saveScoreboardSettings({{"grid", true}, {"pins", QVariantList{"nhl:1000"}}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, R"JS(
            var bigSlate = [];
            for (let i = 0; i < 120; ++i) {
                let match = game("nhl:"+(1000+i),10,6,"Arena","live",1,2);
                match.isValid = true;
                match.startTime = new Date(fixtureTime + i * 1000).toISOString();
                bigSlate.push(match);
            }
            function publishMany() { feed.applyFixture("nhl",bigSlate,fixtureTime,""); }
            publishMany();
        )JS");
        window->resize(1400, 1120);
        QPointer<QQuickItem> priorHero = item("heroScore");
        QVERIFY(priorHero);
        click("tab1");
        QTRY_VERIFY(!priorHero);
        QVERIFY(window->property("scoreGridMode").toBool());
        QTRY_VERIFY(item("scoreGridMode"));
        QTRY_COMPARE(item("scoreRows")->property("count").toInt(), 121);
        QTRY_VERIFY(item("pin-nhl:1000"));
        waitForDelegates(engine);
        auto *rows = item("scoreRows");
        auto *content = rows->property("contentItem").value<QQuickItem *>();
        QVERIFY(content);
        const int delegates = content->childItems().size();
        QVERIFY(delegates < 60);
        QElapsedTimer clock;
        clock.start();
        for (int i = 0; i < 10; ++i)
            evaluate(engine, "bigSlate[0].homeScore++; publishMany()");
        QTRY_COMPARE(label("score-nhl:1000"), "1 – 12");
        qInfo() << "121 games, visible and buffered items" << delegates << "ten refreshes (ms)" << clock.elapsed();
        QVERIFY(content->childItems().size() < 60);

        // Jump beyond the buffered rows in both directions. An offscreen
        // matchup must never lend its highlight or focus to the next game.
        engine.globalObject().setProperty("win", engine.newQObject(window));
        engine.globalObject().setProperty("slate", engine.newQObject(rows));
        evaluate(engine, "win.session.motion = true; bigSlate[1].homeScore++; publishMany()");
        QTRY_VERIFY(item("changed-nhl:1001"));
        clock.restart();
        for (int index : {48, 96, 119, 72, 24, 0}) {
            evaluate(engine, QString("slate.focusRow(%1)").arg(index));
            QVERIFY(QQuickTest::qWaitForPolish(window));
            QCOMPARE(rows->property("currentIndex").toInt(), index);
            auto *current = rows->property("currentItem").value<QQuickItem *>();
            QVERIFY(current);
            const auto id = current->property("modelData").toString();
            QVERIFY(!id.isEmpty());
            auto *key = item("game-" + id, current);
            QVERIFY(key && key->hasActiveFocus());
            QVERIFY(!item("changed-" + id));
        }
        qInfo() << "Six long grid jumps (ms)" << clock.elapsed();
        QVERIFY(!item("changed-nhl:1001"));
        QVERIFY(content->childItems().size() < 60);

        // Reflow around a focused game well below the first viewport.
        evaluate(engine, "slate.focusRow(72)");
        QPointer<QQuickItem> selected = rows->property("currentItem").value<QQuickItem *>();
        QVERIFY(selected);
        const auto key = "game-" + selected->property("modelData").toString();
        for (const QSize size : {QSize(760, 560), QSize(1000, 900), QSize(1400, 1120)}) {
            window->resize(size);
            waitForDelegates(engine);
            QTRY_COMPARE(rows->property("currentIndex").toInt(), 72);
            QTRY_VERIFY(item(key) && item(key)->hasActiveFocus());
            QVERIFY(selected);
            const auto rect = selected->mapRectToItem(rows, selected->boundingRect());
            QVERIFY(rect.top() >= -1 && rect.bottom() <= rows->height() + 1);
        }
        const auto busyHeight = rows->property("cellHeight").toReal();
        capture("scores-busy-grid");
        click("pinnedOnly");
        QTRY_COMPARE(rows->property("count").toInt(), 1);
        QVERIFY(item("game-nhl:1000"));
        QTRY_COMPARE(rows->property("columns").toInt(), 1);
        QTRY_VERIFY(rows->property("cellHeight").toReal() > busyHeight);
        QTRY_COMPARE(rows->height(), rows->property("cellHeight").toReal());
        QVERIFY(rows->width() < rows->parentItem()->width() / 2);
        capture("scores-one-grid");
        click("scoreListMode");
        QTRY_COMPARE(rows->height(), 96.);
        capture("scores-one-list");
        click("pinnedOnly");
        QTRY_COMPARE(rows->property("count").toInt(), 121);
        QTRY_VERIFY(rows->property("cellHeight").toReal() < 82);
        capture("scores-busy-list");
        QVERIFY(profile.save({{"scoreDensity", "comfortable"}}));
        QTRY_COMPARE(rows->property("cellHeight").toReal(), 96.);
        click("scoreGridMode");
        QTRY_COMPARE(rows->property("cellHeight").toReal(), 244.);
        QVERIFY(profile.save({{"scoreDensity", "compact"}}));
        QTRY_COMPARE(rows->property("cellHeight").toReal(), 196.);
        click("scoreListMode");
        QTRY_COMPARE(rows->property("cellHeight").toReal(), 64.);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void detachedScores() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"sceneTreatment", "warm-sepia"}}));
        QVERIFY(!profile.save({{"sceneTreatment", "unknown"}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        click("tab1");
        click("filter-nhl");
        click("newScoreWindow");
        auto *view = window->findChild<QQuickWindow *>("scoreWindow");
        QVERIFY(view);
        QTRY_VERIFY(view->isVisible());
        auto *board = view->findChild<QQuickItem *>("scoreBackdrop");
        QVERIFY(board);
        QCOMPARE(board->property("treatment").toString(), "warm-sepia");
        click("settings");
        // Until the picker Row is laid out, every treatment overlaps at x = 0.
        settingsTab("backgroundSettings");
        click("treatment-soft-dusk");
        click("closeBackground");
        QCOMPARE(board->property("treatment").toString(), "soft-dusk");
        QVERIFY(item("game-nhl:123", view->contentItem()));
        QVERIFY(!item("game-mlb:789", view->contentItem()));
        auto *mainWindow = window;
        window = view;
        click("filter-mlb");
        QVERIFY(!item("game-nhl:123") && item("game-mlb:789"));
        click("nextDay");
        QTRY_COMPARE(engine.evaluate("feed.extraDates.length").toInt(), 1);
        QVERIFY(engine.evaluate("feed.dateKey").toString().isEmpty());
        QVERIFY(!item("game-mlb:789"));
        evaluate(engine, R"JS(
            var tomorrow = feed.extraDates[0];
            feed.publish("mlb", {games:[game("mlb:900",10,2,"Fenway","live",2,4)],errors:[]}, "", "fixture", tomorrow);
        )JS");
        QTRY_COMPARE(label("score-mlb:900"), "2 – 4");
        capture("detached");
        evaluate(engine, "win.session.radio.toggleSpoilerMode()");
        QCOMPARE(label("score-mlb:900"), "• – •");
        QVERIFY(!item("watch-mlb:900"));
        click("details-mlb:900");
        window = mainWindow;
        QTRY_COMPARE(label("detailScore"), "• – •");
        QCOMPARE(window->findChildren<QObject *>("scoreSource").size(), 1);
        QVERIFY(view->close());
        QTRY_COMPARE(engine.evaluate("win.scoreWindows.length").toInt(), 0);
        QTRY_COMPARE(engine.evaluate("feed.extraDates.length").toInt(), 0);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void detachedFollowing() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        auto *mainWindow = window;
        evaluate(engine, R"JS(
            var catalog = win.session.catalog;
            catalog.followingFilter = "mlb";
            win.newScoreWindow("mlb");
            win.newScoreWindow();
            var first = win.scoreWindows[0], second = win.scoreWindows[1];
        )JS");
        window = qobject_cast<QQuickWindow *>(engine.evaluate("first").toQObject());
        QVERIFY(window && QTest::qWaitForWindowExposed(window));
        click("boardFollowing");
        QTRY_VERIFY(item("game-nhl:123") && item("game-mlb:789") && !item("game-nhl:456"));
        evaluate(engine, "catalog.watch('nhl:456')");
        QTRY_VERIFY(item("game-nhl:456"));
        click("liveOnly");
        QTRY_VERIFY(!item("game-mlb:789"));
        evaluate(engine, "win.session.radio.toggleScore(baseball.id)");
        QTRY_VERIFY(!item("liveOnly")->isEnabled());
        QTRY_COMPARE(label("score-mlb:789"), "• – •");
        capture("detached-following");
        auto *picker = item("favoritePicker");
        QVERIFY(picker);
        window->requestActivate();
        QTRY_VERIFY(window->isActive());
        picker->forceActiveFocus();
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_COMPARE(engine.evaluate("first.followingFilter").toString(), "nhl");
        QVERIFY(!item("game-mlb:789"));
        QCOMPARE(engine.evaluate("catalog.followingFilter").toString(), "mlb");
        evaluate(engine, "second.following = true; second.moveDay(1)");
        QCOMPARE(engine.evaluate("second.followingFilter").toString(), "");
        QVERIFY(engine.evaluate("!first.dateKey && !feed.dateKey").toBool());
        click("nextDay");
        QTRY_COMPARE(engine.evaluate("feed.extraDates.length").toInt(), 1);
        evaluate(engine, R"JS(
            feed.publish("nhl", {games:[game("nhl:901",10,6,"Arena","live",2,4)],errors:[]}, "", "fixture", first.dateKey);
        )JS");
        QTRY_COMPARE(label("score-nhl:901"), "2 – 4");
        click("today");
        evaluate(engine, "catalog.watch('nhl:456'); catalog.favorite('nhl:6')");
        QTRY_COMPARE(engine.evaluate("first.followingFilter").toString(), "");
        QTRY_VERIFY(!item("game-nhl:123") && item("game-mlb:789"));
        evaluate(engine, "catalog.followLeague('nhl')");
        QTRY_VERIFY(item("game-nhl:456"));
        click("boardFollowing");
        QTRY_VERIFY(!item("game-nhl:456") && item("game-mlb:789"));
        window = mainWindow;
        QCOMPARE(window->findChildren<QObject *>("scoreSource").size(), 1);
        evaluate(engine, "first.close(); second.close()");
        QTRY_COMPARE(engine.evaluate("feed.extraDates.length").toInt(), 0);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void desktopAccent() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
#ifdef Q_OS_LINUX
        const auto previous = qgetenv("XDG_STATE_HOME");
        const auto reset = qScopeGuard([&] {
            if (previous.isNull())
                qunsetenv("XDG_STATE_HOME");
            else
                qputenv("XDG_STATE_HOME", previous);
        });
        QVERIFY(qputenv("XDG_STATE_HOME", QFile::encodeName(tmp.path())));
#endif
        Profile profile(tmp.path());
        QVERIFY(!profile.save({{"omarchyAccent", "yes"}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        const QColor mint("#7df4d2");
        const auto accent = [&] { return window->property("mint").value<QColor>(); };
        QCOMPARE(accent(), mint);
        click("settings");
        QTRY_VERIFY(item("option1"));
#if defined(Q_OS_LINUX) && !defined(Q_OS_ANDROID)
        click("omarchyAccent");
        QTRY_VERIFY(profile.settings()["omarchyAccent"].toBool());
        QCOMPARE(accent(), mint);
        const auto current = tmp.filePath("omarchy/current");
        const auto theme = current + "/theme";
        QVERIFY(QDir().mkpath(theme));
        const auto save = [&](const QByteArray &line) {
            QSaveFile file(theme + "/colors.toml");
            QVERIFY(file.open(QIODevice::WriteOnly));
            QCOMPARE(file.write(line), line.size());
            QVERIFY(file.commit());
        };
        save("accent = '#ffde87' # sunny\n");
        QTRY_COMPARE(accent(), QColor("#ffde87"));
        capture("omarchy-accent");
        engine.globalObject().setProperty("themeWindow", engine.newQObject(window));
        QCOMPARE(engine.evaluate("themeWindow.accentFill(50, '#323fcfbd')").toVariant().value<QColor>(),
                 QColor(255, 222, 135, 50));
        save("accent = #011255\n");
        QTRY_VERIFY(accent() != QColor("#ffde87"));
        QVERIFY(accent() != mint && accent().blue() > accent().red() && accent().red() > 150);
        save("invalid_accent = '#ffaabb'\naccent = bad\n");
        QTRY_COMPARE(accent(), mint);
        QVERIFY(QDir().rename(theme, tmp.filePath("old")));
        QVERIFY(QDir().mkpath(tmp.filePath("new")));
        QVERIFY(QFile::link(tmp.filePath("new"), theme));
        save("accent = \"#8effee\"\n");
        QTRY_COMPARE(accent(), QColor("#8effee"));
        QVERIFY(QFile::remove(theme));
        QVERIFY(QFile::link(tmp.filePath("old"), theme));
        QTRY_COMPARE(accent(), mint);
        save("accent = #aaffaa\n");
        QTRY_COMPARE(accent(), QColor("#aaffaa"));
        click("omarchyAccent");
        QTRY_COMPARE(accent(), mint);
        QVERIFY(!profile.settings()["omarchyAccent"].toBool());
        QVERIFY(!profile.settings().contains("sceneTreatment"));
#else
        QVERIFY(!item("omarchyAccent"));
        QVERIFY(profile.save({{"omarchyAccent", true}}));
        QCOMPARE(accent(), mint);
#endif
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void watchedLeagueFilter() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            var catalog = win.session.catalog;
            catalog.watch("nhl:456");
            catalog.favorite("nhl:6");
            catalog.followingFilter = "nhl";
        )JS");
        QCOMPARE(engine.evaluate("catalog.followingChoices.join(',')").toString(), ",mlb,nhl,mlb:2");
        QCOMPARE(engine.evaluate("catalog.following.join(',')").toString(), "nhl:456");
        QCOMPARE(engine.evaluate("catalog.followedLeagues.length").toInt(), 0);
        evaluate(engine, "catalog.followLeague('nhl')");
        QCOMPARE(engine.evaluate("catalog.followingChoices.join(',')").toString(), ",nhl,mlb,mlb:2");
        QCOMPARE(engine.evaluate("catalog.following.length").toInt(), 2);
        evaluate(engine, "catalog.followLeague('nhl'); catalog.watch('nhl:456')");
        QCOMPARE(engine.evaluate("catalog.followingFilter").toString(), "");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void followingLiveOnly() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        window->resize(760, 560);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        const auto now = QDateTime::currentMSecsSinceEpoch();
        fixtures(engine, now);
        evaluate(engine, "var catalog = win.session.catalog; catalog.feature(baseball.id)");
        const auto start = QDateTime::fromMSecsSinceEpoch(now + 3600000).time();
        QTRY_VERIFY(label("heroDetail").endsWith(QLocale().toString(start, QLocale::ShortFormat)));
        evaluate(engine, "baseball.timeKnown = false; baseballUpdate()");
        QTRY_VERIFY(label("heroDetail").endsWith("Time TBD"));
        QCOMPARE(label("followingLiveOnly"), "Live only (1)");
        click("followingLiveOnly");
        QTRY_COMPARE(engine.evaluate("win.session.gameId").toString(), "nhl:123");
        QCOMPARE(engine.evaluate("win.session.following.join(',')").toString(), "nhl:123");
        QVERIFY(label("heroDetail").endsWith("06:48"));
        capture("following-live");
        evaluate(engine, "catalog.followingFilter = 'mlb'");
        QTRY_COMPARE(label("emptyTitle"), "No live games in this view");
        capture("following-live-empty");
        click("clearFollowingLive");
        QTRY_COMPARE(engine.evaluate("win.session.gameId").toString(), "mlb:789");
        QCOMPARE(engine.evaluate("catalog.followingFilter").toString(), "mlb");
        evaluate(engine, "catalog.followingFilter = ''; hockey.status = 'intermission'; hockeyUpdate()");
        click("followingLiveOnly");
        QTRY_COMPARE(engine.evaluate("win.session.gameId").toString(), "nhl:123");
        evaluate(engine, "feed.applyFixture('nhl', [], fixtureTime, 'timeout')");
        QTRY_VERIFY(item("clearFollowingLive"));
        evaluate(engine, "hockeyUpdate()");
        QTRY_COMPARE(engine.evaluate("win.session.gameId").toString(), "nhl:123");
        // Protect a scheduled game excluded by the active filter.
        evaluate(engine, "win.session.radio.toggleScore(baseball.id)");
        QTRY_COMPARE(label("followingLiveOnly"), "Live only");
        QVERIFY(!item("followingLiveOnly")->isEnabled());
        QVERIFY(!engine.evaluate("catalog.followingLiveOnly").toBool());
        QCOMPARE(engine.evaluate("win.session.following.length").toInt(), 2);
        click("hideScore");
        click("followingLiveOnly");
        evaluate(engine, "win.session.radio.toggleSpoilerMode()");
        QTRY_COMPARE(label("followingLiveOnly"), "Live only");
        QVERIFY(!item("followingLiveOnly")->isEnabled());
        QVERIFY(!engine.evaluate("catalog.followingLiveOnly").toBool());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void weeklyAgenda() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        window->resize(944, 1030);
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            var catalog = win.session.catalog;
            function start(day, hour, minute = 0) {
                const when = new Date(fixtureTime);
                when.setDate(when.getDate() + day);
                when.setHours(hour, minute, 0, 0);
                return when.toISOString();
            }
            function future(id, home, day) {
                const row = game("nhl:" + id, 6, home, "Arena", "scheduled", null, null);
                row.startTime = start(day, 19);
                return row;
            }
            feed.scheduleFixtures = {"nhl:6": [hockey, future(901, 8, 1), future(902, 3, 6), future(903, 4, 7)],
                                     "mlb:2": [baseball]};
            // Populate the in-memory view before opening it. No recorder is running.
            win.dvr.schedules.push({id:"book", teamGame:"nhl:901", enabled:true,
                nextCaptureStart:start(1, 18, 45), stationName:"98.5 The Sports Hub"},
                {id:"show", label:"Afternoon sports", stationName:"WEEI", enabled:true, nextStart:start(3, 14)});
            win.dvr.recordings.push({id:"saved", label:"Morning show", status:"complete", endedAt:start(0, 10)});
        )JS");
        QTRY_VERIFY(item("openDailyAgenda"));
        click("openDailyAgenda");
        QTRY_VERIFY(item("dailyAgendaList"));
        QTRY_COMPARE(item("dailyAgendaList")->property("count").toInt(), 3);
        QVERIFY(engine.evaluate("Object.keys(feed.schedule.cache).length === 0").toBool());
        click("agendaRange");
        QTRY_COMPARE(item("dailyAgendaList")->property("count").toInt(), 6);
        QTRY_VERIFY(item("agenda-game-nhl:901"));
        const auto hint = [this] { return item("agenda-game-nhl:901")->property("hint").toString(); };
        QVERIFY(hint().contains("NESN"));
        QVERIFY(hint().contains("Booked"));
        QVERIFY(hint().contains("98.5 The Sports Hub"));
        QVERIFY(item("agenda-schedule-show"));
        QVERIFY(!item("agenda-game-nhl:903"));
        capture("weekly-agenda");
        click("agenda-game-nhl:901");
        QTRY_VERIFY(label("agendaDetailSource").contains("Schedule only"));
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_COMPARE(label("agendaRange"), "Today");
        evaluate(engine, "catalog.selectDate('20300418')");
        QTRY_COMPARE(item("dailyAgendaList")->property("count").toInt(), 6);
        window->resize(760, 560);
        capture("weekly-agenda-narrow");
        evaluate(engine, "win.session.radio.toggleSpoilerMode()");
        QTRY_COMPARE(item("dailyAgendaList")->property("count").toInt(), 5);
        QVERIFY(label("agendaCaption").contains("protect scores"));
        QVERIFY(!item("agenda-game-nhl:901"));
        click("agendaRange");
        QTRY_COMPARE(item("dailyAgendaList")->property("count").toInt(), 3);
        QCOMPARE(engine.evaluate("catalog.dateKey").toString(), "20300418");
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!item("dailyAgendaList"));
        // Changing the date may have replaced the featured game with an empty slate.
        QTRY_VERIFY((item("openDailyAgenda") && item("openDailyAgenda")->hasActiveFocus())
                    || (item("emptyDailyAgenda") && item("emptyDailyAgenda")->hasActiveFocus()));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void followingFiltersAndEmptyDay() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        window->resize(760, 560);
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            var catalog = win.session.catalog;
            feed.scheduleFixtures = {"nhl:6": [hockey, game("nhl:900",6,24,"Arena","final",4,3)]};
        )JS");
        auto *picker = item("favoritePicker");
        QVERIFY(picker);
        picker->forceActiveFocus();
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_COMPARE(engine.evaluate("catalog.followingFilter").toString(), "nhl");
        QCOMPARE(engine.evaluate("catalog.followedLeagues.length").toInt(), 0);
        QCOMPARE(engine.evaluate("catalog.following.join(',')").toString(), "nhl:123");
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_COMPARE(engine.evaluate("catalog.followingFilter").toString(), "mlb");
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_COMPARE(engine.evaluate("catalog.followingFilter").toString(), "nhl:6");
        QCOMPARE(engine.evaluate("catalog.following.length").toInt(), 1);
        evaluate(engine, "feed.applyFixture('nhl',[other],fixtureTime)");
        QTRY_VERIFY(item("emptyTitle"));
        capture("following-empty-team");
        click("followingRecent");
        QTRY_VERIFY(item("agendaDetails-nhl:900"));
        click("agendaDetails-nhl:900");
        QTRY_COMPARE(label("detailScore"), "4 – 3");
        QVERIFY(label("agendaDetailSource").contains("Schedule only"));
        QVERIFY(!item("recordGame") && !item("detailListen") && !item("detailWatch"));
        evaluate(engine, "win.session.radio.toggleSpoilerMode()");
        QTRY_VERIFY(!item("detailScore") && !item("agendaDetailSource"));
        evaluate(engine, "win.session.radio.toggleSpoilerMode()");
        QTRY_COMPARE(label("detailScore"), "4 – 3");
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(item("agendaDetails-nhl:900") && item("agendaDetails-nhl:900")->hasActiveFocus());
        click("closeSports");
        click("followingUpcoming");
        QTRY_VERIFY(item("scheduleGame-nhl:123"));
        click("closeSports");
        click("nextDay");
        QCOMPARE(engine.evaluate("catalog.followingFilter").toString(), "nhl:6");
        click("today");
        evaluate(engine, "win.session.radio.toggleSpoilerMode()");
        QVERIFY(!item("followingUpcoming") && !item("followingRecent"));
        evaluate(engine, "catalog.favorite('nhl:6')");
        QTRY_COMPARE(engine.evaluate("catalog.followingFilter").toString(), "");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void scheduleResultClassification() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        evaluate(engine, R"JS(
            function entry(id, offset, status) {
                const start = new Date(fixtureTime);
                start.setDate(start.getDate() + offset);
                return Object.assign(game("nhl:" + id, 10, 6, "Garden", status, 1, 2),
                                     {startTime: start.toISOString()});
            }
            feed.scheduleFixtures = {"nhl:6": [
                entry(801, -2, "scheduled"), entry(802, -2, "postponed"),
                entry(803, -1, "live"), entry(804, -1, "intermission"),
                entry(805, -1, "final"), entry(806, 0, "final"),
                entry(807, 0, "postponed"), entry(808, 1, "scheduled"),
                entry(809, 1, "canceled"), entry(810, 1, "final")
            ]};
        )JS");
        click("heroDetails");
        click("teamSchedule-nhl:6");
        QTRY_VERIFY(item("agendaList"));
        auto *list = item("agendaList");
        QTRY_COMPARE(list->property("count").toInt(), 4);
        for (int id : {803, 804, 807, 808})
            QTRY_VERIFY(item(QString("scheduleGame-nhl:%1").arg(id)));
        click("recentGames");
        QTRY_COMPARE(list->property("count").toInt(), 2);
        QTRY_VERIFY(item("scheduleGame-nhl:806") && item("scheduleGame-nhl:805"));
        QVERIFY(item("scheduleGame-nhl:806")->y() < item("scheduleGame-nhl:805")->y());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void agendaReturnPosition() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        evaluate(engine, R"JS(
            const slate = Array.from({length:24}, (_, i) => game("nhl:" + (100+i), 10, 6, "Garden", "live", 1, 2));
            feed.applyFixture("nhl", slate, fixtureTime);
        )JS");
        click("openCalendar");
        auto *list = item("agendaList");
        QVERIFY(list);
        QTRY_VERIFY(list->property("count").toInt() >= 24);
        QVERIFY(list->setProperty("contentY", 1380.0));
        QTRY_VERIFY(item("scheduleGame-nhl:118"));
        const double offset = list->property("contentY").toDouble();
        click("agendaDetails-nhl:118");
        QTRY_COMPARE(label("detailScore"), "1 – 2");
        QVERIFY(label("agendaDetailSource").contains("Scoreboard"));
        click("panelBack");
        QTRY_VERIFY(item("agendaDetails-nhl:118") && item("agendaDetails-nhl:118")->hasActiveFocus());
        QVERIFY(qAbs(item("agendaList")->property("contentY").toDouble() - offset) < 1.0);
        click("scheduleGame-nhl:118");
        QTRY_COMPARE(profile.settings()["gameId"].toString(), "nhl:118");
        click("backToAgenda");
        QTRY_VERIFY(item("scheduleGame-nhl:118"));
        QTRY_VERIFY(item("scheduleGame-nhl:118")->hasActiveFocus());
        QVERIFY(qAbs(item("agendaList")->property("contentY").toDouble() - offset) < 1.0);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void scheduleAcrossProviders() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        evaluate(engine, R"JS(
            var scheduleGame = Object.assign({}, baseball, {id:"mlb:555", providerGameId:"555", timeKnown:true});
            var context = {overlay:"Schedule", team:"mlb:2", date:feed.activeDate};
            win.openAgendaGame(scheduleGame, context);
        )JS");
        QTRY_COMPARE(profile.settings()["gameId"].toString(), "mlb:789");
        // Never guess when a doubleheader has two identical listed times.
        evaluate(engine, R"JS(
            feed.applyFixture("mlb", [baseball, Object.assign({}, baseball, {id:"mlb:777",providerGameId:"777"})], fixtureTime);
            win.openAgendaGame(scheduleGame, context);
        )JS");
        QCOMPARE(window->property("page").toInt(), 1);
        QVERIFY(window->property("notice").toString().contains("unavailable"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void detailsAndUndo() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, R"JS(
            hockey.isValid = true;
            hockey.status = "scheduled";
            hockey.seasonRecords = {away:"4-1-0", home:"5-0-0"};
            hockey.link = "https:/" + "/www.nhl.com/gamecenter/123";
            hockeyUpdate();
            const S = feed.schedule;
            const id = hockey.awayTeam.id;
            const d = S.selection(id, 0);
            const covered = Object.keys(S.table(id).coverage);
            const games = covered.slice(9, 14).map((dateKey, i) => Object.assign({}, hockey, {
                id:"nhl:" + i, dateKey, status:"final", timeKnown:true,
                startTime:dateKey + "T12:00:00", awayScore:i%2 ? 1 : 3, homeScore:2
            }));
            S.cache = {[id + "/" + d.start]: {id, updated:feed.nowMs, games, covered,startDate:d.start,endDate:d.end}};
        )JS");
        click("heroDetails");
        QTRY_VERIFY(item("detailLink-source"));
        QVERIFY(label("detailSeasonRecords").contains("4-1-0"));
        QVERIFY(label("detailRecentForm").contains("W  L  W  L  W"));
        capture("pregame");
        click("detailFavorite-nhl:10");
        QCOMPARE(label("detailFavorite-nhl:10"), "Favorited");
        click("undoScoreEdit");
        QCOMPARE(label("detailFavorite-nhl:10"), "Favorite");
        click("detailWatch");
        QCOMPARE(label("detailWatch"), "Watching");
        QTest::keyClick(window, Qt::Key_Z, Qt::ControlModifier);
        QTRY_COMPARE(label("detailWatch"), "Watch game");
        click("detailProtection");
        QVERIFY(!item("detailRecentForm") && !item("detailSeasonRecords") && !item("detailWatch") && !item("detailLink-source"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void providerHealth() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, R"JS(
            feed.publish("mlb", {games:[baseball], errors:[]}, "", "espn");
            feed.mlbHealth = {espn: {consecutiveFailures:3, lastFailureAtMs:fixtureTime}};
            feed.publish("mlb", null, "timeout", "espn");
            feed.cooldowns = {cooldowns:{"api-web.nhle.com":fixtureTime + 95000}};
        )JS");
        click("tab1");
        click("openProviders");
        QTRY_COMPARE(label("providerState-nhl"), "Shared pause");
        QVERIFY(label("providerSource-mlb").contains("MLB StatsAPI"));
        QVERIFY(label("providerFailures-mlb").contains("1"));
        QVERIFY(label("providerSuccess-mlb").contains("Last"));
        capture("providers");
        click("closeSports");
        click("nextDay");
        click("openProviders");
        QVERIFY(item("providerLive"));
        click("providerLive");
        QTRY_COMPARE(label("providerState-nhl"), "Shared pause");
        click("providerViewed");
        QVERIFY(!label("providerFailures-mlb").contains("1"));
        QCOMPARE(engine.evaluate("feed.sequence").toInt(), 0);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void gameReports() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, R"JS(
            hockey.venueProvider = "nhl";
            hockey.liveDetail = "BOS power play";
            hockey.awayTeam.providerTeamId = "10";
            hockey.homeTeam.providerTeamId = "6";
            hockeyUpdate();
            var requests = [];
            feed.ready = false;
            feed.transport = {request:(route, done) => {
                if (route.kind?.startsWith("game-"))
                    requests.push({route, done});
            }};
            feed.enabled = true;
            feed.timer.stop();
            function respond(extraPlays = 0) {
                feed.nowMs += 4000;
                feed.browse.advance();
                const job = requests[requests.length - 1];
                const data = {id:123,awayTeam:{id:10,sog:17},homeTeam:{id:6,sog:22}};
                const skater = (name, goals, assists, shots, hits, blockedShots) =>
                    ({name:{default:name},goals,assists,points:goals+assists,plusMinus:goals,sog:shots,
                      toi:"14:42",hits,blockedShots,giveaways:1,takeaways:shots,powerPlayGoals:0});
                if (job.route.kind === "game-box") {
                    data.playerByGameStats = {
                        awayTeam:{forwards:[skater("A. Martin",1,0,4,1,1),skater("J. Bennett",0,1,2,4,0),
                            skater("M. Taylor",0,0,3,0,2),skater("T. Brooks",0,0,1,3,1)],
                            defense:[skater("S. Cole",0,0,2,1,3),skater("C. King",0,0,1,2,1)]},
                        homeTeam:{forwards:[skater("T. Peters",1,1,5,3,1),skater("N. Brown",1,0,3,0,1)],
                            defense:[skater("J. Lewis",0,1,1,0,4)]}
                    };
                } else {
                    data.rosterSpots = ["Martin","Peters","Brown","Bennett","Lewis"].map((name,i) =>
                        ({playerId:i+1,lastName:{default:name}}));
                    const goal = (period, time, player, team, other, a, b) => ({
                        periodDescriptor:{number:period},timeInPeriod:time,typeDescKey:"goal",
                        details:{scoringPlayerId:player,eventOwnerTeamId:team,assist1PlayerId:other,
                            awayScore:a,homeScore:b,shotType:"wrist"}});
                    data.plays = [goal(1,"07:22",1,10,4,1,0),goal(1,"12:07",2,6,5,1,1),
                        goal(2,"08:31",3,6,2,1,2),{periodDescriptor:{number:2},timeInPeriod:"09:22",
                            typeDescKey:"shot-on-goal",details:{eventOwnerTeamId:10,shootingPlayerId:4,shotType:"slap"}},
                        {periodDescriptor:{number:2},timeInPeriod:"12:50",typeDescKey:"penalty",
                            details:{eventOwnerTeamId:6,committedByPlayerId:5,descKey:"tripping",duration:2}}];
                    for (let i = 0; i < extraPlays; ++i)
                        data.plays.push({periodDescriptor:{number:2},timeInPeriod:"13:" + (10+i),
                            typeDescKey:"faceoff",details:{eventOwnerTeamId:6}});
                }
                job.done({body:JSON.stringify(data),exitCode:0,completedAt:feed.nowMs});
            }
        )JS");
        QTRY_COMPARE(label("heroSituation"), "BOS power play");
        QCOMPARE(label("heroLeague"), "NHL");
        QVERIFY(item("heroLive"));
        click("heroDetails");
        QTRY_VERIFY2(item("reportTab-players"), qPrintable(warnings.join('\n')));
        QCOMPARE(engine.evaluate("feed.browse.pending.length").toInt(), 0);
        capture("report-overview");
        item("reportTab-overview")->forceActiveFocus(Qt::TabFocusReason);
        QTest::keyClick(window, Qt::Key_Right);
        QTRY_VERIFY(item("reportTab-players")->hasActiveFocus());
        QTRY_COMPARE(engine.evaluate("feed.browse.pending.length").toInt(), 1);
        evaluate(engine, "respond()");
        const auto count = [&] { return item("reportRows") ? item("reportRows")->property("count").toInt() : -1; };
        QTRY_COMPARE(count(), 8);
        capture("report-box");
        window->resize(760, 560);
        auto *rows = item("reportRows");
        QTRY_VERIFY(rows->property("contentHeight").toReal() > rows->height());
        QTest::keyClick(window, Qt::Key_PageDown);
        QTRY_VERIFY(rows->property("contentY").toReal() > rows->property("originY").toReal());
        QTest::keyClick(window, Qt::Key_PageUp);
        QTRY_COMPARE(rows->property("contentY").toReal(), rows->property("originY").toReal());
        window->resize(1120, 896);
        click("reportTeam-home");
        QTRY_COMPARE(count(), 5);
        click("reportTab-stats");
        QTRY_COMPARE(count(), 6);
        capture("report-stats");
        window->resize(760, 560);
        click("reportTab-scoring");
        QTRY_COMPARE(engine.evaluate("feed.browse.pending.length").toInt(), 1);
        evaluate(engine, "respond()");
        QTRY_COMPARE(count(), 3);
        capture("report-scoring");
        click("reportTab-plays");
        QTRY_COMPARE(count(), 5);
        capture("report-plays");
        click("reportTab-players");
        QTRY_COMPARE(count(), 5);
        QCOMPARE(engine.evaluate("requests.length").toInt(), 2);
        QCOMPARE(engine.evaluate("feed.browse.pending.length").toInt(), 0);
        item("reportTab-players")->forceActiveFocus(Qt::TabFocusReason);
        QTest::keyClick(window, Qt::Key_Home);
        QTRY_VERIFY(item("reportTab-overview")->hasActiveFocus());
        click("detailProtection");
        QTRY_COMPARE(label("detailScore"), "• – •");
        QVERIFY(!item("reportTab-players") && !item("reportRows"));
        QVERIFY(!item("heroSituation") && !item("heroLive"));
        click("detailGameDay");
        QTRY_COMPARE(label("dayScore"), "• – •");
        QVERIFY(!item("reportRows"));
        QCOMPARE(engine.evaluate("feed.browse.pending.length").toInt(), 0);
        click("dayProtection");
        QTRY_COMPARE(engine.evaluate("feed.browse.pending.length").toInt(), 1);
        evaluate(engine, "respond()");
        QTRY_COMPARE(count(), 5);
        capture("day-plays-small");
        rows = item("reportRows");
        QTest::keyClick(window, Qt::Key_PageDown);
        QTRY_VERIFY(rows->property("contentY").toReal() > rows->property("originY").toReal());
        QTest::keyClick(window, Qt::Key_PageUp);
        QTRY_COMPARE(rows->property("contentY").toReal(), rows->property("originY").toReal());
        // Follow the newest play only when the reader is already at the top.
        const auto refresh = [&](int extra) {
            evaluate(engine, "feed.nowMs += 61000");
            click("reportRefresh");
            QTRY_COMPARE(engine.evaluate("feed.browse.pending.length").toInt(), 1);
            evaluate(engine, QString("respond(%1)").arg(extra));
            QTRY_COMPARE(count(), 5 + extra);
        };
        refresh(10);
        QTRY_COMPARE(rows->property("contentY").toReal(), rows->property("originY").toReal());
        QTest::keyClick(window, Qt::Key_PageDown);
        const auto offset = [&] { return rows->property("contentY").toReal() - rows->property("originY").toReal(); };
        QTRY_VERIFY(offset() > 0);
        const qreal before = offset();
        QPointer<QQuickItem> retained = item("reportEvent-4");
        QVERIFY(retained);
        const auto oldY = retained->mapToScene({}).y();
        refresh(10);
        QCOMPARE(offset(), before);
        QCOMPARE(item("reportEvent-4"), retained.data());
        QVERIFY(retained);
        refresh(12);
        QTRY_VERIFY(item("reportEvent-6"));
        QTRY_VERIFY(qAbs(item("reportEvent-6")->mapToScene({}).y() - oldY) < 2);
        refresh(0);
        QTRY_COMPARE(offset(), 0); // A corrected feed removed the anchor.
        window->resize(1120, 896);
        capture("day-plays");
        item("dayTab-plays")->forceActiveFocus(Qt::TabFocusReason);
        QTest::keyClick(window, Qt::Key_Right);
        QTRY_VERIFY(item("dayTab-scoring")->hasActiveFocus());
        QTRY_COMPARE(count(), 3);
        click("dayTab-stats");
        QTRY_COMPARE(engine.evaluate("feed.browse.pending.length").toInt(), 1);
        evaluate(engine, "respond()");
        QTRY_COMPARE(count(), 6);
        click("dayTab-players");
        QTRY_COMPARE(count(), 8);
        click("reportTeam-home");
        QTRY_COMPARE(count(), 5);
        click("dayProtection");
        QTRY_COMPARE(label("dayScore"), "• – •");
        QVERIFY(!item("reportRows"));
        QCOMPARE(engine.evaluate("requests.length").toInt(), 8);
        evaluate(engine, "feed.enabled = false; feed.applyFixture('nhl', [other], fixtureTime)");
        QTRY_VERIFY(!item("dayProtection") && !item("reportRows") && !item("dayListen"));
        click("closeSports");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void scheduledGameDay() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        evaluate(engine, "baseball.radio = {home:['WEEI 93.7'],away:['WFAN']}; baseballUpdate()");
        click("game-mlb:789");
        window->resize(760, 560);
        capture("day-following");
        click("heroGameDay");
        QTRY_COMPARE(label("dayScore"), "vs");
        QVERIFY(!item("reportRows") && item("dayListen"));
        const auto first = label("dayStation");
        QVERIFY(!first.isEmpty());
        click("dayNextFeed");
        QVERIFY(label("dayStation") != first);
        const auto selected = label("dayStation");
        click("dayDetails");
        QTRY_VERIFY(item("detailListen"));
        click("detailListen");
        QTRY_VERIFY(item("broadcastSettings"));
        click("broadcastSettings");
        QTRY_VERIFY(item("pairingBack"));
        click("pairingBack");
        QTRY_VERIFY(item("broadcastSettings"));
        click("panelBack");
        QTRY_VERIFY(item("detailListen"));
        auto *team = item("teamSchedule-mlb:2");
        QVERIFY(team);
        click("teamSchedule-mlb:2");
        QTRY_VERIFY(item("agendaList"));
        capture("team-back");
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(item("detailListen"));
        click("panelBack");
        QTRY_COMPARE(label("dayStation"), selected);
        QVERIFY(!item("panelBack"));
        click("dayNextFeed");
        QCOMPARE(label("dayStation"), first);
        QCOMPARE(audio.state(), "idle");
        capture("day-scheduled");
        evaluate(engine, "baseball.status = 'final'; baseball.awayScore = 4; baseball.homeScore = 2; baseballUpdate()");
        QTRY_VERIFY(!item("dayListen") && !item("dayNextFeed"));
        click("dayDetails");
        QTRY_COMPARE(label("detailScore"), "4 – 2");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void teamPages() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        engine.globalObject().setProperty("win", engine.newQObject(window));
        evaluate(engine, R"JS(
            feed.standingsFixtures = {nhl: JSON.stringify({standings:[
                {teamAbbrev:{default:"BOS"},conferenceName:"Eastern",conferenceSequence:1,
                 divisionName:"Atlantic",divisionSequence:1,l10Wins:7,l10Losses:2,l10OtLosses:1,
                 streakCode:"W",streakCount:3,wins:48,losses:23,otLosses:11,gamesPlayed:82,points:107},
                {teamAbbrev:{default:"TOR"},conferenceName:"Eastern",conferenceSequence:2,
                 wins:45,losses:25,otLosses:12,gamesPlayed:82,points:102},
                {teamAbbrev:{default:"ANA"},conferenceName:"Western",conferenceSequence:1,
                 wins:41,losses:27,otLosses:14,gamesPlayed:82,points:96}]})};
            var nextGame = game("nhl:901",6,1,"Prudential Center","scheduled",null,null);
            nextGame.startTime = new Date(fixtureTime + 86400000).toISOString();
            nextGame.isValid = true;
            var prior = game("nhl:900",6,24,"Arena","final",4,3);
            prior.isValid = true;
            feed.scheduleFixtures = {"nhl:6":[hockey,prior,nextGame]};
        )JS");
        click("heroTeam-nhl:6");
        QTRY_COMPARE(label("teamTitle"), "Boston Bruins");
        QTRY_VERIFY(item("scheduleGame-nhl:123"));
        QTRY_VERIFY(item("teamSummary"));
        capture("team-upcoming");
        click("teamRecentSummary");
        QTRY_COMPARE(label("result-nhl:900"), "Final   4 – 3");
        capture("team-recent");
        click("teamUpcomingSummary");
        QTRY_VERIFY(item("scheduleGame-nhl:123"));
        click("recentGames");
        QTRY_COMPARE(label("result-nhl:900"), "Final   4 – 3");
        click("agendaDetails-nhl:900");
        click("panelBack");
        QTRY_COMPARE(label("result-nhl:900"), "Final   4 – 3");
        click("teamTabStandings");
        QTRY_VERIFY(item("teamStanding-nhl:6") && item("teamStanding-nhl:10"));
        QVERIFY(!item("teamStanding-nhl:24") && !item("result-nhl:900"));
        capture("team-standings");
        click("teamTabRadio");
        QTRY_VERIFY(item("teamRadioListen-wbz-fm"));
        click("teamRadioChoose");
        QTRY_VERIFY(item("pairingStation0"));
        click("pairingStation0");
        QTRY_VERIFY(item("teamRadioClear"));
        QVERIFY(!profile.settings()["teamStations"].toMap().value("nhl:6").toString().isEmpty());
        QCOMPARE(audio.state(), "idle");
        click("teamRadioClear");
        QVERIFY(!profile.settings()["teamStations"].toMap().contains("nhl:6"));
        window->resize(760, 560);
        capture("team-radio");
        click("teamFavorite");
        QVERIFY(!profile.settings()["favoriteTeams"].toStringList().contains("nhl:6"));
        click("teamFavorite");
        QVERIFY(profile.settings()["favoriteTeams"].toStringList().contains("nhl:6"));
        click("teamTabStandings");
        evaluate(engine, "win.session.radio.toggleScore('nhl:123')");
        QTRY_VERIFY(label("teamStandingsStatus").contains("hidden"));
        QVERIFY(!item("teamStanding-nhl:6"));
        click("recentGames");
        QTRY_VERIFY(label("scheduleStatus").contains("hidden"));
        QVERIFY(!item("result-nhl:900"));
        click("closeSports");
        evaluate(engine, "win.session.radio.toggleScore('nhl:123')");
        click("tab2");
        click("standings-nhl");
        QTRY_VERIFY(item("standing-nhl:6") && item("standing-nhl:10"));
        capture("standings-league");
        item("standing-nhl:6")->forceActiveFocus(Qt::TabFocusReason);
        QTest::keyClick(window, Qt::Key_Down);
        QTRY_VERIFY(item("standing-nhl:10")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_Right);
        QTRY_VERIFY(item("standingFavorite-nhl:10") && item("standingFavorite-nhl:10")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_Left);
        QTRY_VERIFY(item("standing-nhl:10")->hasActiveFocus());
        click("standingFavorites");
        QTRY_VERIFY(item("standing-nhl:6") && !item("standing-nhl:10"));
        capture("standings-favorites");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void compactHeaderLifetime() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!window->findChild<QQuickItem *>("compactHeader"));
        click("tab3");
        click("compactButton");
        QPointer<QQuickItem> header = item("compactHeader");
        QPointer<QQuickItem> player = item("compactPlayer");
        QVERIFY(header && player);
        click("compactSchedules");
        QTRY_VERIFY(item("compactNow"));
        click("restore");
        QTRY_VERIFY(item("radioPlayer"));
        QTRY_VERIFY(player.isNull());
        QVERIFY(header && !header->isVisible() && !header->isEnabled());
        QTest::keyClick(window, Qt::Key_E, Qt::ControlModifier);
        QTRY_VERIFY(item("compactListen") && item("compactListen")->hasActiveFocus());
        QCOMPARE(item("compactHeader"), header.data());
        QVERIFY(!item("compactNow"));
        QTest::keyClick(window, Qt::Key_Right);
        QTRY_VERIFY(item("compactLibrary")->hasActiveFocus() && item("compactNow"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void compactParksDesktopLayout() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        click("tab3");
        waitForDelegates(engine);
        auto *header = item("desktopHeader");
        auto *directory = item("desktopStations");
        QVERIFY(header && directory);
        QPointer<QQuickItem> stations = directory->property("item").value<QQuickItem *>();
        QVERIFY(stations);
        QPointer<QQuickItem> play = item("play");
        QVERIFY(play);
        const auto desktop = header->size();
        const auto scale = stations->property("artworkScale").toReal();
        QVERIFY(scale > 0 && scale < 1);
        QSignalSpy widthChanges(header, &QQuickItem::widthChanged);
        QSignalSpy heightChanges(header, &QQuickItem::heightChanged);
        const auto *meta = stations->metaObject();
        QSignalSpy scaleChanges(stations, meta->property(meta->indexOfProperty("artworkScale")).notifySignal());

        click("compactButton");
        QTRY_VERIFY(item("compactPlayer"));
        QCOMPARE(item("play"), play.data());
        window->resize(360, 240);
        QTRY_COMPARE(window->size(), QSize(360, 240));
        QVERIFY(!header->isVisible() && !directory->isVisible());
        QCOMPARE(header->size(), desktop);
        QCOMPARE(widthChanges.count(), 0);
        QCOMPARE(heightChanges.count(), 0);
        QCOMPARE(scaleChanges.count(), 0);

        click("restore");
        QTRY_VERIFY(item("stationsList"));
        QVERIFY(stations && header->isVisible());
        QCOMPARE(header->size(), desktop);
        QCOMPARE(stations->property("artworkScale").toReal(), scale);
        // Change both aspect ratio and scale, above the desktop scale floor.
        window->resize(1440, 1000);
        QTRY_VERIFY(header->size() != desktop);
        QTRY_VERIFY(stations->property("artworkScale").toReal() != scale);
        // Change both dimensions and the scale policy in a single switch.
        // No transient desktop scale at the compact bounds (or vice versa).
        auto *stage = header->parentItem();
        const auto fullScale = stage->scale();
        QSignalSpy scaleSteps(stage, &QQuickItem::scaleChanged);
        click("compactButton");
        QTRY_VERIFY(item("compactPlayer"));
        QVERIFY(stage->scale() != fullScale);
        QCOMPARE(scaleSteps.count(), 1);
        scaleSteps.clear();
        click("restore");
        QTRY_VERIFY(item("stationsList"));
        QCOMPARE(stage->scale(), fullScale);
        QCOMPARE(scaleSteps.count(), 1);
        QVERIFY(play);
        QCOMPARE(item("play"), play.data());
        // With no active stream or recording there is no dock to host the keys.
        click("tab1");
        QTRY_VERIFY(!play);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void compactStationRowsExpire() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        click("tab3");
        waitForDelegates(engine);
        QPointer<QQuickItem> list = item("stationsList");
        QPointer<QQuickItem> toolbar = item("filterAll");
        QVERIFY(list && toolbar);
        const int count = list->property("count").toInt();
        QVERIFY(count > 5);
        list->forceActiveFocus(Qt::TabFocusReason);
        for (int i = 0; i < 5; ++i)
            QTest::keyClick(window, Qt::Key_Down);
        QTRY_COMPARE(list->property("currentIndex").toInt(), 5);
        QPointer<QQuickItem> row = list->property("currentItem").value<QQuickItem *>();
        QVERIFY(row);
        QTest::keyClick(window, Qt::Key_E, Qt::ControlModifier);
        QTRY_VERIFY(item("compactPlayer"));
        QTRY_VERIFY_WITH_TIMEOUT(row.isNull(), 2500);
        QVERIFY(list && toolbar && !toolbar->isEnabled());
        QCOMPARE(list->property("count").toInt(), 0);
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_COMPARE(item("filterAll"), toolbar.data());
        QTRY_COMPARE(list->property("count").toInt(), count);
        QTRY_COMPARE(list->property("currentIndex").toInt(), 5);
        QTRY_VERIFY(list->hasActiveFocus());
        click("tab1");
        QTRY_VERIFY(list.isNull() && toolbar.isNull());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void compactStationLifetime() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        click("tab3");
        waitForDelegates(engine);
        QPointer<QQuickItem> directory = item("stationsList");
        QPointer<QQuickItem> player = item("radioPlayer");
        QVERIFY(directory && player);
        click("filterNews");
        auto *search = item("searchStations");
        QVERIFY(search && search->setProperty("text", "Boston"));
        search->forceActiveFocus();
        QTest::keyClick(window, Qt::Key_E, Qt::ControlModifier);
        QTRY_VERIFY(item("compactPlayer"));
        QVERIFY(!item("stationsList") && !item("searchStations"));
        QVERIFY(directory && !directory->isEnabled());
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(item("searchStations") && item("searchStations")->hasActiveFocus());
        QCOMPARE(item("stationsList"), directory.data());
        QCOMPARE(label("searchStations"), "Boston");
        QVERIFY(item("filterNews")->property("selected").toBool());
        QTRY_VERIFY(player.isNull());

        // A separate compact picker must not share a query or receive a
        // second focus request from a hidden desktop search box.
        click("compactButton");
        QTest::keyClick(window, Qt::Key_F, Qt::ControlModifier);
        QTRY_VERIFY(item("closeStations") && item("searchStations")->hasActiveFocus());
        QCOMPARE(label("searchStations"), QString());
        QTRY_VERIFY(directory.isNull());
        click("closeStations");
        click("restore");
        QTRY_COMPARE(label("searchStations"), "Boston");
        directory = item("stationsList");
        QVERIFY(directory);
        click("compactButton");
        QTRY_VERIFY_WITH_TIMEOUT(directory.isNull(), 2500);
        QVERIFY(item("compactPlayer"));
        click("restore");
        QTRY_COMPARE(label("searchStations"), "Boston");
        directory = item("stationsList");
        QVERIFY(directory);
        click("tab1");
        QTRY_VERIFY(directory.isNull());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void compactRadioTransitionFrames() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        click("tab3");
        waitForDelegates(engine);
        QTRY_COMPARE(window->property("displayedScene").toString(), "boston");
        const auto title = label("radioStationName");
        QVERIFY(!title.isEmpty());
        const auto full = window->size();
        struct Frame {
            QSize size;
            bool compact;
            QString scene, title;
            QList<QRectF> boxes;
        };
        QList<Frame> frames;
        // Inspect the tree being handed to the renderer. Waiting for a
        // screenshot alone can conceal a frame with no incoming player.
        // Qt blocks the GUI thread during synchronization, so collect only
        // geometry here and perform the assertions back on the GUI thread.
        QObject observer;
        connect(window, &QQuickWindow::beforeSynchronizing, &observer, [&] {
            const bool small = window->property("compact").toBool();
            Frame frame{window->size(), small, window->property("displayedScene").toString(),
                        label(small ? "compactTitle" : "radioStationName"), {}};
            for (const auto *name : {"sceneBackdrop", small ? "compactPlayer" : "radioPlayer",
                                    small ? "compactStationLogo" : "radioStationArtwork",
                                    small ? "compactListen" : "filterAll",
                                    small ? "restore" : "searchStations",
                                    "play", "rewind", "forward", "volume"}) {
                auto *control = item(name);
                frame.boxes << (control && control->opacity() > 0
                    ? control->mapRectToScene(control->boundingRect()) : QRectF());
            }
            frames << frame;
        }, Qt::DirectConnection);
        QSignalSpy swapped(window, &QQuickWindow::frameSwapped);
        for (const auto &mini : {QSize(480, 480), QSize(480, 320), QSize(360, 240)}) {
            window->setProperty("smallSize", mini);
            for (bool entering : {true, false}) {
                frames.clear();
                click(entering ? "compactButton" : "restore");
                // A small or scaled display can constrain the floating window.
                const auto available = window->screen()->availableSize();
                const auto expected = entering ? mini.boundedTo(available).expandedTo(QSize(360, 240)) : full;
                QTRY_COMPARE(window->size(), expected);
                waitForDelegates(engine);
                window->update();
                QVERIFY(swapped.wait());
                QVERIFY(!frames.isEmpty());
                QCOMPARE(frames.last().size, expected);
                QCOMPARE(frames.last().compact, entering);
                for (const auto &frame : std::as_const(frames)) {
                    QCOMPARE(frame.scene, "boston");
                    QCOMPARE(frame.title, title);
                    const QRectF viewport(QPointF(), frame.size);
                    QCOMPARE(frame.boxes.first().size().toSize(), frame.size);
                    for (const auto &box : frame.boxes) {
                        QVERIFY(!box.isEmpty());
                        QVERIFY(viewport.adjusted(-1, -1, 1, 1).contains(box));
                    }
                    if (frame.size == expected) {
                        QCOMPARE(frame.compact, entering);
                        QCOMPARE(frame.boxes, frames.last().boxes);
                    }
                }
                capture(QString("transition-%1-%2").arg(mini.height()).arg(entering ? "entry" : "restore"));
            }
        }
        window->close();
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void compactRadioResizeContinuity() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        click("compactButton");
        QHash<QString, QRectF> previous;
        int lastHeight = 0;
        // Include both sides of the former breakpoint. Each extra pixel
        // should go to the player or the space above it, never a jump.
        for (int height : {320, 360, 400, 413, 414, 440, 480}) {
            window->resize(480, height);
            auto *scene = item("sceneBackdrop");
            QVERIFY(scene);
            QTRY_COMPARE(scene->mapRectToScene(scene->boundingRect()).size().toSize(), QSize(480, height));
            QVERIFY(QQuickTest::qWaitForPolish(window));
            for (auto name : {"compactStations", "compactPlayer", "play", "stop", "volume"}) {
                auto *control = item(name);
                QVERIFY2(control, name);
                const auto box = control->mapRectToScene(control->boundingRect());
                if (lastHeight) {
                    const auto before = previous.value(name);
                    const auto delta = height - lastHeight;
                    QVERIFY2(qAbs(box.top() - before.top()) <= delta + 1, name);
                    QVERIFY2(qAbs(box.bottom() - before.bottom()) <= delta + 1, name);
                    QVERIFY2(box.height() >= before.height(), name);
                    // Small increments can round to the same control height.
                    if (delta >= 40)
                        QVERIFY2(box.height() > before.height(), name);
                }
                previous.insert(name, box);
            }
            lastHeight = height;
        }
        window->close();
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void compactRadioSize() {
        QTemporaryDir tmp;
        for (int pass = 0; pass < 3; ++pass) {
            Profile profile(tmp.path());
            Audio audio(tmp.filePath("missing"), {"--live"});
            QQmlApplicationEngine engine;
            openUi(engine, audio, profile);
            QVERIFY(!QTest::currentTestFailed());
            click("compactButton");
            QTRY_COMPARE(window->size(), pass == 0 ? QSize(480, 480) :
                         pass == 1 ? QSize(480, 320) : QSize(420, 430));
            QVERIFY(!item("compactMatchup") && item("compactStations"));
            QCOMPARE(window->property("tallRadio").toBool(), pass != 1);
            if (pass == 0) {
                for (const auto size : {QSize(360, 240), QSize(480, 413), QSize(480, 414),
                                        QSize(480, 480), QSize(941, 1026), QSize(1440, 320), QSize(480, 320)}) {
                    window->resize(size);
                    QTRY_COMPARE(window->property("tallRadio").toBool(), size.height() >= 414);
                    auto *scene = item("sceneBackdrop");
                    QTRY_COMPARE(scene->mapRectToScene(scene->boundingRect()).size().toSize(), size);
                    QVERIFY(QQuickTest::qWaitForPolish(window));
                    for (const auto *name : {"compactStations", "play", "volume", "restore", "outputButton"}) {
                        auto *button = item(name);
                        QVERIFY2(button, name);
                        QVERIFY2(QRectF(QPointF(), size).contains(button->mapRectToScene(button->boundingRect())), name);
                    }
                    auto *deck = item("compactPlayer");
                    const auto box = deck->mapRectToScene(deck->boundingRect());
                    auto *mute = item("mute");
                    auto *volumeLabel = item("compactVolume");
                    QVERIFY(mute && volumeLabel);
                    const auto left = mute->mapToScene({0, 0}).x() - box.left();
                    const auto right = box.right() - volumeLabel->mapToScene({volumeLabel->width(), 0}).x();
                    QVERIFY(left >= 8 && qAbs(left - right) <= 1);
                    QVERIFY(!volumeLabel->property("truncated").toBool());
                    QVERIFY(box.width() <= 534 && box.height() <= 247);
                    QVERIFY(qAbs(box.center().x() - size.width() / 2.) <= 1);
                    const auto *bar = item("compactHeader");
                    QVERIFY(bar);
                    const auto barBox = bar->mapRectToScene(bar->boundingRect());
                    QVERIFY(qAbs(barBox.center().x() - box.center().x()) <= 1);
                    QVERIFY(barBox.width() <= 560);
                    QVERIFY(box.bottom() - barBox.top() <= 540);
                    auto *play = item("play");
                    QVERIFY(play->mapRectToScene(play->boundingRect()).height() <= 74);
                    auto *station = item("compactStations");
                    QVERIFY(station->mapRectToScene(station->boundingRect()).bottom() + 8 <= box.top());
                    const auto key = QString("compact-%1x%2").arg(size.width()).arg(size.height());
                    capture(key + "-listen");
                    if (size.width() <= 480 || size.height() > 540) {
                        for (const auto &tab : {"Library", "Schedules"}) {
                            click(QString("compact") + tab);
                            waitForDelegates(engine);
                            auto *status = item("compactListStatus");
                            QVERIFY(status);
                            QCOMPARE(status->property("text").toString(), QString(tab) == "Schedules"
                                ? QStringLiteral("Loading schedules…") : QStringLiteral("Loading library…"));
                            auto *manage = item("compactManage");
                            QVERIFY(manage);
                            auto *rule = item("compactFooterRule");
                            QVERIFY(rule);
                            QVERIFY(rule->mapRectToScene(rule->boundingRect()).height()
                                    * window->effectiveDevicePixelRatio() >= 0.999);
                            const auto button = manage->mapRectToScene(manage->boundingRect());
                            QVERIFY(QRectF(QPointF(), size).contains(button));
                            auto *header = item("compactHeader");
                            QVERIFY(header);
                            QCOMPARE(header->mapRectToScene(header->boundingRect()), barBox);
                            QVERIFY(header->mapRectToScene(header->boundingRect()).bottom() < button.top());
                            capture(key + "-" + tab);
                        }
                        click("compactListen");
                    }
                }
                click("restore");
                QTRY_COMPARE(window->size(), QSize(1120, 896));
                QCOMPARE(profile.compactSize(), QSize(480, 320));
            } else if (pass == 1) {
                window->resize(420, 430);
            }
            window->close();
            QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        }
    }

    void compactFollowingWindow() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        click("compactButton");
        window->resize(360, 240);
        QVERIFY(QQuickTest::qWaitForPolish(window));
        auto *heart = item("compactFollowing");
        auto *lastTab = item("compactSchedules");
        QVERIFY(heart && lastTab);
        QVERIFY(lastTab->mapRectToScene(lastTab->boundingRect()).right()
                < heart->mapRectToScene(heart->boundingRect()).left());
        capture("compact-following");
        click("compactFollowing");
        auto *view = window->findChild<QQuickWindow *>("scoreWindow");
        QVERIFY(view && view->property("following").toBool());
        QVERIFY(view->property("dateKey").toString().isEmpty());
        evaluate(engine, "win.scoreWindows[0].moveDay(1); win.scoreWindows[0].showMinimized()");
        const auto day = view->property("dateKey").toString();
        QVERIFY(!day.isEmpty());
        click("compactFollowing");
        QTRY_VERIFY(view->visibility() != QWindow::Minimized);
        QCOMPARE(view->property("dateKey").toString(), day);
        QCOMPARE(engine.evaluate("win.scoreWindows.length").toInt(), 1);
        QVERIFY(window->property("compact").toBool());
        QCOMPARE(window->size(), QSize(360, 240));
        evaluate(engine, "win.scoreWindows[0].following = false; win.newScoreWindow(); win.newScoreWindow()");
        QTRY_VERIFY(!heart->isEnabled());
        evaluate(engine, "win.scoreWindows[1].following = true");
        QTRY_VERIFY(heart->isEnabled());
        evaluate(engine, "win.scoreWindows.slice().forEach(w => w.close())");
        QTRY_COMPARE(engine.evaluate("win.scoreWindows.length").toInt(), 0);
        evaluate(engine, "win.leagueShortcut('nhl')");
        QTRY_VERIFY(!window->property("compact").toBool());
        QCOMPARE(profile.compactSize(), QSize(360, 240));
        window->showMaximized();
        QTRY_COMPARE(window->visibility(), QWindow::Maximized);
        click("compactButton");
        QTRY_COMPARE(window->visibility(), QWindow::Windowed);
        click("restore");
        QTRY_COMPARE(window->visibility(), QWindow::Maximized);
        window->close();
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void compactPreferences() {
        QTemporaryDir tmp;
        for (int pass = 0; pass < 2; ++pass) {
            Profile profile(tmp.path());
            Audio audio(tmp.filePath("missing"), {"--live"});
            QQmlApplicationEngine engine;
            openUi(engine, audio, profile);
            QVERIFY(!QTest::currentTestFailed());
            const bool supported = !QGuiApplication::platformName().startsWith("wayland");
            if (pass == 0) {
                click("settings");
                click("settingsPersonalization");
                click("launchMode-compact");
                QVERIFY(profile.startsCompact());
                click("launchMode-tray");
                QCOMPARE(profile.launchMode(), "tray");
                QVERIFY(!profile.startsCompact());
                click("launchMode-last");
                capture("window-preferences");
                QVERIFY(!profile.startsCompact());
                QVERIFY(item("compactOnTop"));
                QCOMPARE(item("compactOnTop")->isEnabled(), supported);
                if (supported)
                    click("compactOnTop");
                QVERIFY(!window->flags().testFlag(Qt::WindowStaysOnTopHint));
                click("closeSports");
                click("compactButton");
                QVERIFY(profile.startsCompact());
            } else {
                QVERIFY(item("restore"));
                QCOMPARE(profile.launchMode(), "last");
            }
            QCOMPARE(window->flags().testFlag(Qt::WindowStaysOnTopHint), supported);
            if (pass == 1) {
                click("restore");
                window->resize(1120, 896);
                QVERIFY(!profile.startsCompact());
                QVERIFY(!window->flags().testFlag(Qt::WindowStaysOnTopHint));
                click("settings");
                click("settingsPersonalization");
                click("resetPersonalization");
                QCOMPARE(profile.launchMode(), "full");
                QVERIFY(!profile.compactOnTop());
            }
            window->close();
            QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
        }
    }

    void personalization() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"favoriteTeams", QStringList{"nhl:6", "mlb:2"}}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        QTRY_VERIFY(item("game-nhl:123"));
        const auto standard = item("game-nhl:123")->height();
        window->resize(760, 560);
        click("settings");
        click("settingsPersonalization");
        click("startPage-radio");
        click("scoreDensity-compact");
        click("favoriteOrder");
        QCOMPARE(profile.settings()["startPage"].toString(), "radio");
        QCOMPARE(profile.settings()["scoreDensity"].toString(), "compact");
        QVERIFY(profile.settings()["favoriteOrder"].toBool());
        capture("personalization");
        click("orderFavorites");
        QTRY_VERIFY(item("up-mlb:2"));
        click("up-mlb:2");
        const QStringList order{"mlb:2", "nhl:6"};
        QTRY_COMPARE(profile.settings()["favoriteTeams"].toStringList(), order);
        QTRY_VERIFY(item("favorite-mlb:2"));
        item("favorite-mlb:2")->forceActiveFocus();
        QTest::keyClick(window, Qt::Key_Down, Qt::ControlModifier);
        const QStringList reversed{"nhl:6", "mlb:2"};
        QTRY_COMPARE(profile.settings()["favoriteTeams"].toStringList(), reversed);
        QTRY_VERIFY(item("favorite-mlb:2") && item("favorite-mlb:2")->hasActiveFocus());
        QTest::keyClick(window, Qt::Key_Down, Qt::ControlModifier);
        QCOMPARE(profile.settings()["favoriteTeams"].toStringList(), reversed);
        QTest::keyClick(window, Qt::Key_Up, Qt::ControlModifier);
        QTRY_COMPARE(profile.settings()["favoriteTeams"].toStringList(), order);
        QTRY_VERIFY(item("favorite-mlb:2") && item("favorite-mlb:2")->hasActiveFocus());
        click("schedule-mlb:2");
        QTRY_COMPARE(label("teamTitle"), "Boston Red Sox");
        click("closeSports");
        window->resize(1120, 896);
        QTRY_VERIFY(item("game-nhl:123") && item("game-nhl:123")->height() < standard);
        click("tab1");
        QTRY_VERIFY(item("game-mlb:789") && item("game-nhl:123"));
        QVERIFY(item("game-mlb:789")->mapToScene(QPointF()).y() < item("game-nhl:123")->mapToScene(QPointF()).y());
        click("tab0");
        click("settings");
        click("settingsPersonalization");
        click("scoreDensity-comfortable");
        QTRY_VERIFY(item("game-nhl:123")->height() > standard);
        click("resetPersonalization");
        for (const auto *key : {"startPage", "scoreDensity", "favoriteOrder"})
            QVERIFY(!profile.settings().contains(key));
        QCOMPARE(profile.settings()["favoriteTeams"].toStringList(), order);
        click("closeSports");
        QTRY_COMPARE(item("game-nhl:123")->height(), standard);
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void dailyTools() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        fixtures(engine, QDate::currentDate().startOfDay().addSecs(12 * 3600).toMSecsSinceEpoch());
        evaluate(engine, R"JS(
            hockey.lines = {away:[{period:1, value:1}], home:[{period:1, value:2}]};
            hockey.stats = {away:[{key:"shots",label:"Shots",value:12}],
                            home:[{key:"shots",label:"Shots",value:16}]};
            hockey.odds = {provider:"Sample",details:"BOS -1",overUnder:5};
            hockeyUpdate();
        )JS");
        click("heroDetails");
        QTRY_COMPARE(label("detailScore"), "1 – 2");
        QVERIFY(item("lineScore"));
        QCOMPARE(label("stat-shots-2"), "16");
        QVERIFY(!item("oddsLine"));
        click("toggleOdds");
        QVERIFY(label("oddsLine").contains("Sample"));
        QVERIFY(profile.settings()["showOdds"].toBool());
        capture("details");
        click("detailProtection");
        QCOMPARE(label("detailScore"), "• – •");
        QVERIFY(!item("stat-shots-2") && !item("lineScore") && !item("oddsLine"));
        click("closeSports");
        click("tab1");
        click("details-nhl:123");
        QCOMPARE(label("detailScore"), "• – •");
        click("detailProtection");
        click("closeSports");
        click("openCalendar");
        capture("calendar");
        click("nextMonth");
        auto next = QDate::currentDate().addMonths(1);
        click("calendar-" + next.toString("yyyyMMdd"));
        QVERIFY(item("calendarScores"));
        click("calendarScores");
        QVERIFY(item("backToAgenda"));
        click("backToAgenda");
        QTRY_VERIFY(item("calendar-" + next.toString("yyyyMMdd")));
        click("calendarScores");
        QVERIFY(!item("game-nhl:123"));
        click("today");
        QTRY_VERIFY(item("game-nhl:123"));
        click("manageTeams");
        for (const auto &id : {"nba", "nfl", "college-football", "mens-college-basketball", "eng.1", "usa.1"}) {
            click(QStringLiteral("enable-") + id);
            click(QStringLiteral("follow-") + id);
        }
        click("teams-nba");
        click("favorite-nba:2");
        click("leagueOrder");
        click("leagueDown-nba");
        QCOMPARE(profile.settings()["followedLeagues"].toStringList().first(), "nfl");
        click("leagueOrder");
        capture("leagues");
        click("closeFollowing");
        QCOMPARE(profile.settings()["enabledLeagues"].toStringList().size(), 8);
        QCOMPARE(profile.settings()["followedLeagues"].toStringList().size(), 6);
        QVERIFY(profile.settings()["favoriteTeams"].toStringList().contains("nba:2"));
        click("filter-nba");
        QVERIFY(!item("game-nhl:123"));
        evaluate(engine, "feed.applyFixture('nba',[game('nba:19',2,3,'Garden','final',104,103)],fixtureTime,'')");
        QTRY_COMPARE(label("score-nba:19"), "104 – 103");
        capture("scores");
        evaluate(engine, R"JS(
            feed.standingsFixtures = {nhl: JSON.stringify({standings:[
                {teamAbbrev:{default:"BOS"},conferenceName:"Eastern",conferenceSequence:1,
                 wins:48,losses:23,otLosses:11,gamesPlayed:82,points:107},
                {teamAbbrev:{default:"TOR"},conferenceName:"Eastern",conferenceSequence:2,
                 wins:45,losses:25,otLosses:12,gamesPlayed:82,points:102},
                {teamAbbrev:{default:"ANA"},conferenceName:"Western",conferenceSequence:1,
                 wins:41,losses:27,otLosses:14,gamesPlayed:82,points:96} ]})};
            feed.scheduleFixtures = {"nhl:6":[hockey,game("nhl:900",6,24,"Arena","final",4,3)]};
        )JS");
        click("tab2");
        QTRY_VERIFY(item("standing-nhl:6"));
        capture("standings");
        click("standing-nhl:6");
        QTRY_VERIFY(item("scheduleGame-nhl:123"));
        click("recentGames");
        QCOMPARE(label("result-nhl:900"), "Final   4 – 3");
        capture("schedule");
        click("scheduleGame-nhl:900");
        click("backToAgenda");
        QTRY_COMPARE(label("result-nhl:900"), "Final   4 – 3");
        click("nextSchedule");
        QVERIFY(item("scheduleCoverage"));
        click("scheduleToday");
        click("scheduleFavorites");
        QTRY_VERIFY(item("scheduleGame-nhl:123"));
        capture("favorites-agenda");
        click("scheduleGame-nhl:123");
        QTRY_VERIFY(item("heroDetails"));
        click("backToAgenda");
        QTRY_VERIFY(item("scheduleGame-nhl:123"));
        click("closeSports");
        click("tab1");
        QVERIFY(item("filter-nba")->property("selected").toBool());
        click("filter-");
        click("game-nhl:123");
        click("hideScore");
        click("tab2");
        QTRY_VERIFY(label("standingsStatus").contains("hidden"));
        QVERIFY(!item("standing-nhl:6"));
        click("tab0");
        click("heroDetails");
        click("teamSchedule-nhl:6");
        QTRY_VERIFY(label("scheduleStatus").contains("hidden"));
        QVERIFY(!item("scheduleGame-nhl:123"));
        click("closeSports");

        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void liveScores() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        {
            Profile profile(tmp.path());
            Audio audio(tmp.filePath("missing"), {"--live"});
            QQmlApplicationEngine engine;
            openUi(engine, audio, profile);
            QVERIFY(!QTest::currentTestFailed());
            auto *session = window->findChild<QObject *>("session");
            auto *source = window->findChild<QObject *>("scoreSource");
            auto *catalog = window->findChild<QObject *>("liveCatalog");
            QVERIFY(session && source && catalog);
            audio.retry();
            QTRY_VERIFY(!audio.error().isEmpty());
            QVERIFY(!item("playerStrip"));
            QVERIFY(item("emptyTitle"));
            click("tab3");
            QVERIFY(item("retryAudio"));
            click("tab0");
            fixtures(engine, QDateTime::currentMSecsSinceEpoch());
            QTRY_COMPARE(label("heroScore"), "1 – 2");
            QCOMPARE(session->property("gameId").toString(), "nhl:123");
            QCOMPARE(window->property("scene").toString(), "boston");
            capture("following");
            click("tab1");
            QCOMPARE(label("score-nhl:123"), "1 – 2");
            click("watch-nhl:456");
            QVERIFY(profile.settings()["watchedGames"].toMap().contains("nhl:456"));
            click("game-mlb:789");
            QCOMPARE(label("heroScore"), "vs");
            QCOMPARE(window->property("scene").toString(), "fenway");
            evaluate(engine, "hockey.homeScore=3; hockeyUpdate()");
            QCOMPARE(session->property("gameId").toString(), "mlb:789");
            click("automatic");
            QTRY_COMPARE(label("heroScore"), "1 – 3");
            click("compactButton");
            QTRY_COMPARE(window->size(), QSize(480, 480));
            QVERIFY(!item("compactScore") && item("compactStations"));
            evaluate(engine, "hockey.homeScore=2; hockeyUpdate()");
            evaluate(engine, "feed.applyFixture('nhl',[],Date.now(),'unavailable')");
            QVERIFY(!item("compactScore") && !item("compactStatus"));
            click("restore");
            QCOMPARE(label("heroScore"), "1 – 2");
            QTRY_COMPARE(window->size(), QSize(1120, 896));
            QVERIFY(label("leagueStatus").contains("Stale"));
            click("tab1");
            // A score correction should update the delegate in place. Replacing
            // the model here would send a scrolled scoreboard back to the top.
            auto *rows = item("scoreRows");
            QVERIFY(rows);
            QSignalSpy replacements(rows, SIGNAL(modelChanged()));
            QVERIFY(replacements.isValid());
            evaluate(engine, "hockey.homeScore=4; hockeyUpdate()");
            QTRY_COMPARE(label("score-nhl:123"), "1 – 4");
            QCOMPARE(replacements.count(), 0);
            QVERIFY(!label("leagueStatus").contains("Stale"));
            click("nextDay");
            QTRY_VERIFY(!item("game-nhl:123"));
            click("today");
            QTRY_VERIFY(item("game-nhl:123"));
            click("game-nhl:123");
            click("hideScore");
            click("tab1");
            QCOMPARE(label("score-nhl:123"), "• – •");
            QCOMPARE(window->findChild<QObject *>("scoreSource"), source);
            QVERIFY(!source->property("enabled").toBool());
            click("manageTeams");
            QTRY_VERIFY(item("favorite-nhl:24"));
            capture("preferences");
            click("favorite-nhl:24");
            click("follow-mlb");
            click("enable-nhl");
            click("teams-2");
            click("up-mlb:2");
            click("closeFollowing");
            QTRY_VERIFY(!item("game-nhl:123"));
            QVERIFY(item("game-mlb:789"));
            click("tab0");
            QCOMPARE(session->property("gameId").toString(), "mlb:789");
            QCOMPARE(session->property("stationId").toString(), "weei-fm");
            window->close();
        }
        Profile restored(tmp.path());
        QVERIFY(restored.isOpen());
        const auto saved = restored.settings();
        QCOMPARE(saved["favoriteTeams"].toStringList(), QStringList({"mlb:2", "nhl:6", "nhl:24"}));
        QCOMPARE(saved["enabledLeagues"].toStringList(), QStringList{"mlb"});
        QCOMPARE(saved["followedLeagues"].toStringList(), QStringList{"mlb"});
        QCOMPARE(saved["gameId"].toString(), "nhl:123");
        QVERIFY(saved["watchedGames"].toMap().contains("nhl:456"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void hideKeepsSelectionAndCancelsPendingResults() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        QVERIFY(profile.save({{"favoriteTeams", QStringList{"mlb:2", "nhl:6"}}}));
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        engine.globalObject().setProperty("appWindow", engine.newQObject(window));
        QCOMPARE(label("heroScore"), "1 – 2");
        evaluate(engine, "appWindow.queueGameNotice('nhl:123','First result')");
        QTRY_COMPARE(window->property("notice").toString(), "First result");
        evaluate(engine, R"JS(
            appWindow.queueGameNotice("nhl:123","Queued goal");
            appWindow.session.toggleScore();
        )JS");
        QCOMPARE(label("heroScore"), "• – •");
        QCOMPARE(window->property("scene").toString(), "boston");
        QVERIFY(window->property("notice").toString().isEmpty());
        evaluate(engine, "appWindow.queueGameNotice('nhl:123','New goal')");
        QVERIFY(window->property("notice").toString().isEmpty());
        click("hideScore");
        QCOMPARE(label("heroScore"), "1 – 2");
        evaluate(engine, R"JS(
            appWindow.queueGameNotice("nhl:123","Old result");
            appWindow.session.radio.toggleSpoilerMode();
            appWindow.session.radio.toggleSpoilerMode();
        )JS");
        QVERIFY(window->property("notice").toString().isEmpty());
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void failedProtectionWrite() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        const auto blocked = tmp.filePath("profile.json");
        QVERIFY(QDir().mkdir(blocked));
        click("hideScore");
        QCOMPARE(label("heroScore"), "• – •");
        QVERIFY(!profile.error().isEmpty());
        QVERIFY(profile.settings().isEmpty());
        QVERIFY(QDir().rmdir(blocked));
        click("settings");
        click("option0");
        QVERIFY(profile.error().isEmpty());
        QCOMPARE(profile.settings()["protectedGames"].toStringList(), QStringList{"nhl:123"});
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void clubRadioEvidence() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        evaluate(engine, R"JS(
            hockey = game("nhl:2026020594", 8, 29, "Nationwide Arena", "scheduled", null, null);
            hockey.startTime = "2026-12-23T00:00:00Z";
            hockeyUpdate();
            win.session.catalog.feature(hockey.id);
            if (feed.clubDemand[0]?.id !== hockey.id) throw new Error("No club demand");
        )JS");
        QTRY_VERIFY(item("listenGame")->property("hint").toString().contains("93.3 The Bus"));
        click("heroDetails");
        click("detailListen");
        QTRY_VERIFY(item("broadcast-wodc-fm") && item("broadcast-tsn-690"));
        evaluate(engine, R"JS(
            feed.clubs.pages = {"nhl:29":{league:"nhl", club:"CBJ", rows:[
                {a:"nhl:8", b:"nhl:29", start:Date.parse(hockey.startTime), station:"WBNS-FM"}
            ]}};
        )JS");
        QTRY_VERIFY(item("broadcast-wbns-fm") && !item("broadcast-wodc-fm"));
        QVERIFY(item("broadcast-wbns-fm")->property("hint").toString().contains("Club schedule"));
        item("broadcast-wbns-fm")->forceActiveFocus(Qt::TabFocusReason);
        QTest::keyClick(window, Qt::Key_Return);
        QTRY_COMPARE(window->property("overlay").toString(), QString());
        QCOMPARE(engine.evaluate("win.session.stationId").toString(), "wbns-fm");
        click("tab3");
        evaluate(engine, "if (feed.clubDemand.length) throw new Error('Hidden club demand')");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void gameRadioEvidence() {
        QTemporaryDir tmp;
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        engine.globalObject().setProperty("win", engine.newQObject(window));
        fixtures(engine, QDateTime::currentMSecsSinceEpoch());
        click("tab1");
        click("game-mlb:789");
        QVERIFY(item("listenGame")->property("hint").toString().contains("unconfirmed"));
        evaluate(engine, R"JS(
            var g = win.session.radio.games[baseball.id];
            if (feed.radioDemand !== g.gameDay) throw new Error("Missing featured game demand");
            feed.radioDay = g.gameDay;
            feed.radioCache = {[g.gameDay]:{fetched:feed.nowMs, expires:feed.nowMs + 900000, rows:[{a:g.a, b:g.b, start:g.start, radio:{home:["WEEI","WEEI 93.7"], away:["WFAN"]}}]}};
        )JS");
        const auto hint = item("listenGame")->property("hint").toString();
        QVERIFY(hint.contains("MLB listing") && !hint.contains("unconfirmed"));
        click("heroDetails");
        QCOMPARE(label("radioEvidence"), hint);
        capture("radio-details");
        // A refresh replaces the feed objects while the user is choosing a reason.
        evaluate(engine, "var listed = feed.radioCache");
        click("broadcastNote-weei-fm");
        evaluate(engine, "feed.radioCache = {}");
        QTRY_VERIFY(label("radioEvidence").contains("unconfirmed"));
        QVERIFY(item("broadcastFlag-weei-fm-program"));
        click("broadcastNote-weei-fm");
        evaluate(engine, "feed.radioCache = listed");
        click("detailListen");
        QTRY_VERIFY(item("broadcast-wfan") && item("broadcast-weei-fm"));
        auto home = item("broadcast-weei-fm")->property("hint").toString();
        auto away = item("broadcast-wfan")->property("hint").toString();
        QVERIFY(home.contains("Home") && home.contains("New England") && home.contains("Fairfield"));
        QVERIFY(away.contains("Away") && away.contains("regional"));
        QCOMPARE(label("broadcastSide-weei-fm"), "Home · Boston Red Sox");
        QCOMPARE(label("broadcastSide-wfan"), "Away · New York Yankees");
        QCOMPARE(label("broadcastAction-weei-fm"), "Listen");
        QCOMPARE(label("broadcastAction-wfan"), "Listen");
        capture("radio-listings");
        click("broadcastNote-weei-fm");
        evaluate(engine, "feed.radioCache = {}");
        QTRY_VERIFY(item("broadcast-weei-fm")->property("hint").toString().contains("unconfirmed"));
        QVERIFY(label("broadcastSide-weei-fm").contains("Unconfirmed"));
        QVERIFY(item("broadcastFlag-weei-fm-program"));
        evaluate(engine, "feed.radioCache = listed");
        QVERIFY(!item("broadcastFlag-wfan-program"));
        capture("broadcast-feedback");
        click("broadcastFlag-weei-fm-program");
        QTRY_VERIFY(item("broadcast-weei-fm")->property("hint").toString().contains("Different program"));
        QCOMPARE(profile.broadcastFlags().size(), 1);
        QCOMPARE(window->property("overlay").toString(), "Broadcasts");
        evaluate(engine, R"JS(
            const radio = win.session.radio;
            if (radio.recommendedStation(g.id) !== "wfan" || radio.report(g.id).feeds[0].station !== "wfan")
                throw new Error("Flagged feed is still preferred");
            if (radio.failed("weei-fm")) throw new Error("Flag leaked into station health");
        )JS");
        click("broadcastNote-weei-fm");
        QCOMPARE(profile.broadcastFlags().size(), 0);
        click("broadcastNote-wfan");
        click("broadcastFlag-wfan-region");
        QTRY_VERIFY(item("broadcast-wfan")->property("hint").toString().contains("Region blocked"));
        capture("broadcast-flagged");
        click("broadcastNote-wfan");
        window->resize(760, 560);
        capture("radio-listings-tiled");
        click("broadcastNote-wfan");
        // A changed listing must also update a picker that is already open.
        evaluate(engine, R"JS(
            feed.radioCache = {[g.gameDay]:{fetched:feed.nowMs, expires:feed.nowMs + 900000, rows:[{a:g.a, b:g.b, start:g.start, radio:{home:["WBZ-FM","WEEI"], away:["Unknown"]}}]}};
        )JS");
        QTRY_VERIFY(item("broadcast-wbz-fm") && item("broadcast-weei-fm") && !item("broadcast-wfan"));
        QVERIFY(!item("broadcastFlag-wbz-fm-program") && !item("broadcastFlag-weei-fm-program"));
        click("closeSports");
        evaluate(engine, R"JS(
            win.session.radio.teamStations = {[g.a]:"wfan"};
            win.session.radio.toggleScore(baseball.id);
            // The disabled fixture transport invalidates cached MLB data on the next tick.
            baseball.radio = {home:["WBZ-FM","WEEI"], away:["Unknown"]};
            baseball.status = "live"; baseballUpdate();
            if (feed.radioDemand !== g.gameDay) throw new Error("Missing protected live demand");
            baseball.status = "final"; baseball.awayScore = 8; baseball.homeScore = 3; baseballUpdate();
            if (feed.radioDemand !== g.gameDay) throw new Error("Final revealed by listing demand");
        )JS");
        QCOMPARE(label("heroScore"), "• – •");
        const auto protectedHint = item("listenGame")->property("hint").toString();
        QVERIFY2(protectedHint.contains("Saved choice differs") && protectedHint.contains("Away broadcast unavailable"), qPrintable(protectedHint));
        QVERIFY(!protectedHint.contains("Unknown") && !protectedHint.contains("Final") && !protectedHint.contains("8 – 3"));
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }

    void protectionAndPairing() {
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        const auto time = QDateTime::currentMSecsSinceEpoch();
        {
            Profile profile(tmp.path());
            Audio audio(tmp.filePath("missing"), {"--live"});
            QQmlApplicationEngine engine;
            openUi(engine, audio, profile);
            QVERIFY(!QTest::currentTestFailed());
            fixtures(engine, time);
            click("tab1");
            click("game-mlb:789");
            QCOMPARE(label("heroScore"), "vs");
            QCOMPARE(label("listenGame"), "Listen");
            click("listenGame");
            QTRY_VERIFY(item("broadcast-wfan") && item("broadcast-weei-fm"));
            click("closeSports");
            click("heroDetails");
            click("gameRadioSettings");
            click("pairingStation0");
            click("pairingTeam1");
            click("pairingListen");
            QCOMPARE(label("listenGame"), "Listen");
            QVERIFY(item("listenGame")->property("hint").toString().contains("WEEI"));
            QCOMPARE(label("heroScore"), "• – •");
            QCOMPARE(label("heroDetail"), "·   Score protected");
            QVERIFY(!item("watchGame"));
            click("heroDetails");
            click("gameRadioSettings");
            click("pairingStation1");
            click("pairingGame");
            click("pairingListen");
            QCOMPARE(label("listenGame"), "Listen");
            QVERIFY(item("listenGame")->property("hint").toString().contains("98.5"));
            evaluate(engine, "baseball.status='live'; baseball.awayScore=3; baseball.homeScore=4; baseballUpdate()");
            QCOMPARE(label("heroScore"), "• – •");
            QCOMPARE(label("heroDetail"), "·   Score protected");
            click("tab1");
            QCOMPARE(label("score-nhl:123"), "1 – 2");
            QCOMPARE(label("status-mlb:789"), "Protected");
            QVERIFY(!item("watch-mlb:789"));
            window->close();
        }
        {
            // Start with an empty cache and a different provider's baseball id.
            Profile profile(tmp.path());
            Audio audio(tmp.filePath("missing"), {"--live"});
            QQmlApplicationEngine engine;
            openUi(engine, audio, profile);
            QVERIFY(!QTest::currentTestFailed());
            fixtures(engine, time, true);
            click("tab1");
            QCOMPARE(label("score-mlb:999"), "• – •");
            QCOMPARE(label("status-mlb:999"), "Protected");
            click("game-mlb:999");
            QCOMPARE(label("listenGame"), "Listen");
            QVERIFY(item("listenGame")->property("hint").toString().contains("98.5"));
            QCOMPARE(label("heroDetail"), "·   Score protected");
            click("heroDetails");
            click("gameRadioSettings");
            click("pairingClearGame");
            QCOMPARE(label("listenGame"), "Listen");
            QVERIFY(item("listenGame")->property("hint").toString().contains("WEEI"));
            click("pairingClearTeam1");
            QCOMPARE(label("listenGame"), "Listen");
            QTest::keyClick(window, Qt::Key_Escape);
            QTRY_COMPARE(label("detailScore"), "• – •");
            QVERIFY(!item("panelBack"));
            click("closeSports");
            click("compactButton");
            QTRY_COMPARE(window->size(), QSize(480, 480));
            QVERIFY(!item("compactScore") && !item("compactProtection") && !item("compactStatus"));
            click("restore");
            QCOMPARE(label("heroScore"), "• – •");
            click("hideScore");
            QCOMPARE(label("heroScore"), "3 – 4");
            QVERIFY(profile.settings()["protectedGames"].toStringList().isEmpty());
            QTRY_COMPARE(window->size(), QSize(1120, 896));
            click("settings");
            click("spoilerMode");
            QTest::keyClick(window, Qt::Key_Escape);
            QCOMPARE(label("heroScore"), "• – •");
            click("hideScore");
            QCOMPARE(label("heroScore"), "3 – 4");
            click("tab1");
            QCOMPARE(label("score-mlb:999"), "3 – 4");
            QCOMPARE(label("score-nhl:123"), "• – •");
            window->close();
        }
        // Global protection persists, while individual reveals are session-only.
        Profile profile(tmp.path());
        Audio audio(tmp.filePath("missing"), {"--live"});
        QQmlApplicationEngine engine;
        openUi(engine, audio, profile);
        QVERIFY(!QTest::currentTestFailed());
        fixtures(engine, time, true);
        QCOMPARE(label("heroScore"), "• – •");
        QCOMPARE(label("listenGame"), "Listen");
        click("tab1");
        QCOMPARE(label("score-mlb:999"), "• – •");
        QCOMPARE(label("score-nhl:123"), "• – •");
        QVERIFY2(warnings.isEmpty(), qPrintable(warnings.join('\n')));
    }
};

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    app.setAttribute(Qt::AA_Use96Dpi);
    LiveScoreTests tests;
    auto args = app.arguments();
    // Keep the normal Qt Test CLI (including running everything with no
    // arguments). Only CTest needs the complement of the marketScenes run.
    if (args.removeOne("--exclude-market-scenes")) {
        const auto &meta = LiveScoreTests::staticMetaObject;
        for (int i = meta.methodOffset(); i < meta.methodCount(); ++i) {
            const auto method = meta.method(i);
            if (method.methodType() != QMetaMethod::Slot || method.access() != QMetaMethod::Private ||
                method.parameterCount() || method.returnType() != QMetaType::Void)
                continue;
            const auto name = method.name();
            if (name == "marketScenes" || name.endsWith("_data") || name == "initTestCase" ||
                name == "cleanupTestCase" || name == "init" || name == "cleanup")
                continue;
            args.append(QString::fromLatin1(name));
        }
    }
    return QTest::qExec(&tests, args);
}
#include "live_scores.moc"

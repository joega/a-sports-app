#include "audio.h"
#include "backend.h"
#include "profile.h"
#include <QQuickStyle>
#include <QQuickWindow>
#include <QtTest>

// Feed normalized provider snapshots to the real session. The separate score
// suite tests the HTTP boundary, raw provider fixtures and backoff clocks.
class LiveScoreTests : public QObject {
    Q_OBJECT
    QQuickWindow *window = nullptr;
    QStringList warnings;
    QQuickItem *item(const QString &name, QQuickItem *parent = nullptr) {
        if (!parent)
            parent = window->contentItem();
        if (!parent->isVisible())
            return nullptr;
        if (parent->objectName() == name)
            return parent;
        for (auto *child : parent->childItems())
            if (auto *found = item(name, child))
                return found;
        return nullptr;
    }
    void click(const QString &name) {
        QCoreApplication::processEvents();
        auto *key = item(name);
        QVERIFY2(key && key->isEnabled(), qPrintable(name));
        auto point = key->mapToScene(key->boundingRect().center()).toPoint();
        QVERIFY2(QRect(QPoint(), window->size()).contains(point), qPrintable(name));
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, point);
        QCoreApplication::processEvents();
    }
    QString label(const QString &name) {
        auto *target = item(name);
        return target ? target->property("text").toString() : QString();
    }
    void capture(const QString &name) {
        const auto dir = qEnvironmentVariable("SPORTS_TEST_CAPTURES");
        if (!dir.isEmpty()) {
            QTest::qWait(500);
            QVERIFY(window->grabWindow().save(QDir(dir).filePath(name + ".png")));
        }
    }

  private slots:
    void liveScores() {
        QQuickStyle::setStyle("Basic");
        QTemporaryDir tmp;
        QVERIFY(tmp.isValid());
        {
            Profile profile(tmp.path());
            QVERIFY(profile.isOpen());
            Audio audio(tmp.filePath("missing"), {"--live"});
            QQmlApplicationEngine engine;
            connect(&engine, &QQmlEngine::warnings, this, [this](const QList<QQmlError> &errors) {
                for (const auto &e : errors)
                    warnings << e.toString();
            });
            loadPrototype(engine, "following",
                          {{"liveMode", true},
                           {"scorePolling", false},
                           {"audioService", QVariant::fromValue(&audio)},
                           {"profile", QVariant::fromValue(&profile)}});
            QVERIFY(!engine.rootObjects().isEmpty());
            window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
            QVERIFY(window);
            window->resize(1120, 896);
            QVERIFY(QTest::qWaitForWindowExposed(window));
            auto *session = window->findChild<QObject *>("session");
            auto *source = window->findChild<QObject *>("scoreSource");
            auto *catalog = window->findChild<QObject *>("liveCatalog");
            QVERIFY(session && source && catalog);
            audio.retry();
            QTRY_VERIFY(!audio.error().isEmpty());
            QVERIFY(item("retryAudio"));
            QVERIFY(item("emptyTitle"));
            engine.globalObject().setProperty("feed", engine.newQObject(source));
            auto evaluate = [&](const QString &script) {
                const auto value = engine.evaluate(script);
                QVERIFY2(!value.isError(), qPrintable(value.toString()));
                QCoreApplication::processEvents();
            };
            evaluate(R"JS(
                const now = Date.now();
                function game(id, away, home, venue, status, a, b) {
                    const league = id.split(":")[0];
                    return {id, league, providerGameId:id.split(":")[1], status, venue,
                      broadcasts:["NESN","Sportsnet"], startTime:new Date(now+3600000).toISOString(),
                      awayTeam:{id:league+":"+away},homeTeam:{id:league+":"+home},
                      awayScore:a,homeScore:b,periodLabel:"2nd",clock:"06:48"};
                }
                var hockey = game("nhl:123",10,6,"TD Garden","live",1,2);
                var other = game("nhl:456",24,1,"Prudential Center","postponed",null,null);
                var baseball = game("mlb:789",10,2,"Fenway Park","scheduled",null,null);
                function hockeyUpdate() {feed.applyFixture("nhl",[hockey,other],Date.now(),"");}
                function baseballUpdate() {feed.applyFixture("mlb",[baseball],Date.now(),"");}
                hockeyUpdate(); baseballUpdate();
            )JS");
            QTRY_COMPARE(label("heroScore"), "1 – 2");
            QCOMPARE(session->property("gameId").toString(), "nhl:123");
            QCOMPARE(window->property("scene").toString(), "arena");
            capture("following");
            click("tab1");
            QCOMPARE(label("score-nhl:123"), "1 – 2");
            click("watch-nhl:456");
            QVERIFY(profile.settings()["watchedGames"].toMap().contains("nhl:456"));
            click("game-mlb:789");
            QCOMPARE(label("heroScore"), "vs");
            QCOMPARE(window->property("scene").toString(), "fenway");
            evaluate("hockey.homeScore=3; hockeyUpdate()");
            QCOMPARE(session->property("gameId").toString(), "mlb:789");
            click("automatic");
            QTRY_COMPARE(label("heroScore"), "1 – 3");
            click("compactButton");
            QTRY_COMPARE(window->size(), QSize(480, 320));
            QCOMPARE(label("compactScore"), "1 – 3");
            evaluate("hockey.homeScore=2; hockeyUpdate()");
            QCOMPARE(label("compactScore"), "1 – 2");
            evaluate("feed.applyFixture('nhl',[],Date.now(),'unavailable')");
            QVERIFY(label("compactStatus").contains("Stale"));
            QCOMPARE(label("compactScore"), "1 – 2");
            click("restore");
            QTRY_COMPARE(window->size(), QSize(1120, 896));
            QVERIFY(label("leagueStatus").contains("Stale"));
            click("tab1");
            // A score correction should update the delegate in place. Replacing
            // the model here would send a scrolled scoreboard back to the top.
            auto *rows = item("scoreRows");
            QVERIFY(rows);
            QSignalSpy replacements(rows, SIGNAL(modelChanged()));
            QVERIFY(replacements.isValid());
            evaluate("hockey.homeScore=4; hockeyUpdate()");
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
};

QTEST_MAIN(LiveScoreTests)
#include "live_scores.moc"

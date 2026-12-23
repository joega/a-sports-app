// Loaded only by native_desktop_linux.py in isolated notification processes.
// Use the shipped QML fixture path and observe the window, leaving D-Bus,
// notification delivery, action handling and navigation to the app.
#include <QFile>
#include <QGenericPlugin>
#include <QGuiApplication>
#include <QQmlEngine>
#include <QTimer>
#include <QWindow>
#include <cstdio>

class DesktopFixture final : public QGenericPlugin {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QGenericPluginFactoryInterface_iid FILE "fixture.json")
  public:
    QObject *create(const QString &, const QString &) override {
        auto *timer = new QTimer;
        connect(timer, &QTimer::timeout, timer, [timer] {
            for (auto *window : QGuiApplication::topLevelWindows()) {
                if (!window->property("liveMode").toBool())
                    continue;
                timer->stop();
                auto *probe = new QTimer(window);
                auto *engine = qmlEngine(window);
                engine->globalObject().setProperty("win", engine->newQObject(window));
                const auto scenario = qEnvironmentVariable("FIXTURE_REMINDER");
                const bool reminder = !scenario.isEmpty();
                engine->globalObject().setProperty("reminder", reminder);
                engine->globalObject().setProperty("noFeed", scenario == "no-feed");
                auto result = engine->evaluate(R"JS(
                    win.scorePolling = false;
                    var catalog = win.session.catalog;
                    catalog.enabledLeagues = ["nhl"];
                    var feed = catalog.source;
                    var now = Date.now();
                    var start = now + win.daily.reminderMinutes * 60000 + 1000;
                    function update(score) {
                        feed.applyFixture("nhl", [{
                            id:"nhl:123", league:"nhl", providerGameId:"123", isValid:true,
                            awayTeam:{id:"nhl:10", abbreviation:"TOR"},
                            homeTeam:noFeed ? {id:"nhl:24", abbreviation:"ANA"} : {id:"nhl:6", abbreviation:"BOS"},
                            status:reminder ? "scheduled" : "live",
                            startTime:new Date(reminder ? start : now).toISOString(),
                            awayScore:reminder ? null : 1, homeScore:reminder ? null : score,
                            periodLabel:reminder ? "" : "2nd", clock:reminder ? "" : "06:48"
                        }], now, "", true);
                    }
                    update(2);
                    catalog.moveDay(1);
                )JS");
                if (result.isError())
                    qFatal("%s", qPrintable(result.toString()));
                connect(probe, &QTimer::timeout, engine, [engine, probe, reminder, stage = 0]() mutable {
                    auto check = [engine](const QString &script) {
                        auto value = engine->evaluate(script);
                        if (value.isError())
                            qFatal("%s", qPrintable(value.toString()));
                        return value.toBool();
                    };
                    if (!stage && check("!!catalog.dateKey && win.page === 3 && !!win.gameAlerts.previous['nhl:123']")) {
                        if (reminder && !check("win.dvr.available"))
                            return;
                        check(reminder ? "feed.roll(now + 1000)" : "update(3)");
                        ++stage;
                    } else if (stage == 1 && reminder) {
                        if (check("!win.daily.available && win.noticeType === 'pregame-reminder' && "
                                  "win.noticeGame === 'nhl:123' && win.noticeDay === feed.liveDay('nhl') && "
                                  "win.notice.includes('TOR at BOS')"))
                            puts("fallback");
                        else if (check("!catalog.dateKey && win.overlay === 'Broadcasts' && "
                                       "win.session.radio.pairingId === 'nhl:123'"))
                            puts("Listen");
                        else if (check("!catalog.dateKey && win.overlay === 'Record' && "
                                       "win.dvr.draft.gameId === 'nhl:123' && win.dvr.draft.originalStartMs === start"))
                            puts("Record");
                        else if (check("!catalog.dateKey && win.overlay === 'Details' && win.previewId === 'nhl:123'"))
                            puts("Game details");
                        else if (check("!catalog.dateKey && win.overlay === 'GameDay' && win.previewId === 'nhl:123'"))
                            puts("Game Day");
                        else
                            return;
                        fflush(stdout);
                        probe->stop();
                    } else if (stage == 1 && check("!catalog.dateKey && win.page === 0 && "
                            "win.session.gameId === 'nhl:123' && catalog.games['nhl:123'].score === '1 – 3'")) {
                        puts("routed");
                        fflush(stdout);
                        ++stage;
                    } else if (stage == 2 && QFile::exists("daemon-gone")) {
                        check("update(4)");
                        ++stage;
                    } else if (stage == 3 && check("!win.daily.available && win.noticeGame === 'nhl:123' "
                            "&& win.noticeDay === feed.liveDay('nhl') && win.notice.includes('TOR 1 – 4 BOS')")) {
                        puts("fallback");
                        fflush(stdout);
                        probe->stop();
                    }
                });
                probe->start(50);
                break;
            }
        });
        timer->start(25);
        return timer;
    }
};

#include "native_desktop_fixture.moc"

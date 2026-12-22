// Loaded only by native_desktop_linux.py in its second, isolated process.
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
                auto result = engine->evaluate(R"JS(
                    win.scorePolling = false;
                    var catalog = win.session.catalog;
                    catalog.enabledLeagues = ["nhl"];
                    var feed = catalog.source;
                    var now = Date.now();
                    function update(score) {
                        feed.applyFixture("nhl", [{
                            id:"nhl:123", league:"nhl", providerGameId:"123", isValid:true,
                            awayTeam:{id:"nhl:10", abbreviation:"TOR"},
                            homeTeam:{id:"nhl:6", abbreviation:"BOS"},
                            status:"live", startTime:new Date(now).toISOString(),
                            awayScore:1, homeScore:score, periodLabel:"2nd", clock:"06:48"
                        }], now, "", true);
                    }
                    update(2);
                    catalog.moveDay(1);
                )JS");
                if (result.isError())
                    qFatal("%s", qPrintable(result.toString()));
                connect(probe, &QTimer::timeout, engine, [engine, stage = 0]() mutable {
                    auto check = [engine](const QString &script) {
                        auto value = engine->evaluate(script);
                        if (value.isError())
                            qFatal("%s", qPrintable(value.toString()));
                        return value.toBool();
                    };
                    if (!stage && check("!!catalog.dateKey && win.page === 3 && !!win.gameAlerts.previous['nhl:123']")) {
                        check("update(3)");
                        ++stage;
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
                        ++stage;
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

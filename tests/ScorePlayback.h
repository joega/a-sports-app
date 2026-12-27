#pragma once

#include "audio.h"
#include <QElapsedTimer>
#include <QFile>
#include <QDir>
#include <functional>
#include <QQmlApplicationEngine>
#include <QTimer>
#include <algorithm>
#include <cstdio>
#include <ctime>

// Linux benchmark, basic render loop. Separate GUI thread time from
// the work of other threads in this process. Both exclude helper CPU time.
static qint64 clockNs(clockid_t id) {
    timespec t{};
    if (clock_gettime(id, &t))
        qFatal("Cannot sample benchmark clock");
    return t.tv_sec * 1000000000LL + t.tv_nsec;
}

// Test-only provider replay. Polling stays disabled so neither the score
// source nor the station needs a public network connection.
class ScorePlayback {
    QJSValue publish;
    QElapsedTimer clock;
    QTimer timer;
    int updates = 0;
    int compactUpdates = 0;
    int longestGap = 0;
    int previous = 0;
    int maxDrift = 0;

public:
    QString score;

    void start(QQmlApplicationEngine &engine, QObject *window, Audio *audio, bool multiLeague, bool allLeagues, bool profile,
               std::function<void()> heartbeat) {
        const QFileInfo nhl(qEnvironmentVariable("SPORTS_TEST_SCORE_FIXTURE"));
        QVariantMap bodies;
        auto load = [&](const QString &league, const QString &path) {
            QFile file(path);
            if (!file.open(QIODevice::ReadOnly))
                qFatal("Missing replay data for %s", qPrintable(league));
            bodies.insert(league, QString::fromUtf8(file.readAll()));
        };
        load("nhl", nhl.filePath());
        if (multiLeague) {
            const auto fixtures = nhl.dir();
            load("nba", fixtures.filePath("../espn/nba-live.json"));
            load("nfl", fixtures.filePath("../espn/nfl-live.json"));
            load("eng.1", fixtures.filePath("../espn/epl-live.json"));
            if (allLeagues) {
                load("mlb", fixtures.filePath("../mlb/mlb-live.json"));
                load("usa.1", fixtures.filePath("../espn/mls-live.json"));
                load("college-football", fixtures.filePath("../espn/ncaaf-live.json"));
                load("mens-college-basketball", fixtures.filePath("../espn/ncaab-live.json"));
            }
        }
        auto *source = window->findChild<QObject *>("scoreSource");
        if (!source || source->property("enabled").toBool())
            qFatal("Expected isolated score source");
        // Drive a burst of successful responses through the production parsers.
        // Check all rows after the last publish to catch overwritten leagues.
        auto create = engine.evaluate(R"JS(
            (function(feed, catalog, bodies) {
                const fixtures = Object.keys(bodies).map(league => {
                    const payload = JSON.parse(bodies[league]);
                    const nhl = league === "nhl";
                    const game = nhl ? payload.games[0] : payload.events[0];
                    const start = new Date(Date.now() - (nhl ? 1200000 : 600000)).toISOString();
                    if (nhl) game.startTimeUTC = start;
                    else game.date = start;
                    const home = nhl ? game.homeTeam :
                        game.competitions[0].competitors.find(t => t.homeAway === "home");
                    return {league, payload, home, provider: nhl ? "nhl" : "espn"};
                });
                return function(points) {
                    feed.roll(Date.now());
                    for (const f of fixtures) {
                        f.home.score = f.provider === "nhl" ? points : String(points);
                        const result = feed.parse(f.provider, JSON.stringify(f.payload), f.league);
                        if (!result || result.errors.length || result.games.length !== 1)
                            throw new Error("Invalid replay for " + f.league);
                        f.id = result.games[0].id;
                        feed.publish(f.league, result, "", f.provider);
                    }
                    for (const f of fixtures) {
                        const row = catalog.games[f.id];
                        if (!row?.live || row.stale || row.scoreSample.homeScore !== points)
                            throw new Error("Missing fresh score for " + f.id);
                    }
                    return catalog.games["nhl:2026020010"].score;
                };
            })
        )JS");
        publish = create.call({engine.newQObject(source), engine.newQObject(window).property("session").property("catalog"),
                               engine.toScriptValue(bodies)});
        if (!publish.isCallable())
            qFatal("Invalid score fixture: %s", qPrintable(publish.toString()));
        printf("score_feeds leagues=%s\n", qPrintable(bodies.keys().join(',')));
        clock.start();
        auto update = [this, window, audio, heartbeat, profile, start = audio->positionMs()] {
            const int now = int(clock.elapsed());
            longestGap = std::max(longestGap, now - previous);
            previous = now;
            if (audio->rewindMinutes()) {
                // Position becomes relative to the oldest sample once history fills.
                const int expected = std::min(start + now, audio->rewindMinutes() * 60000);
                maxDrift = std::max(maxDrift, std::abs(audio->positionMs() - expected));
                if (maxDrift > 2000)
                    qFatal("Playback cursor drifted from the paced stream");
            } else if (audio->durationMs()) {
                qFatal("Unexpected Live only history");
            }
            // Include every synchronous binding invalidated by the provider
            // burst. A subsequent frame and work on the helper are separate.
            const auto begin = profile ? clockNs(CLOCK_MONOTONIC) : 0;
            const auto cpu = profile ? clockNs(CLOCK_THREAD_CPUTIME_ID) : 0;
            const auto value = publish.call({++updates % 8});
            if (value.isError() || !value.isString())
                qFatal("Score update %d failed: %s", updates, qPrintable(value.toString()));
            score = value.toString();
            const bool compact = window->property("compact").toBool();
            compactUpdates += compact;
            if (profile) {
                const auto spent = clockNs(CLOCK_THREAD_CPUTIME_ID) - cpu;
                printf("score_trace update=%d compact=%d start_mono_ms=%.2f elapsed_ms=%.2f thread_ms=%.2f\n",
                       updates, int(compact), begin / 1e6, (clockNs(CLOCK_MONOTONIC) - begin) / 1e6, spent / 1e6);
            }
            if (updates % 60 == 1) {
                printf("score_progress elapsed_ms=%d updates=%d compact=%d full=%d max_gap_ms=%d max_drift_ms=%d position_ms=%d\n",
                       now, updates, compactUpdates, updates - compactUpdates, longestGap, maxDrift, audio->positionMs());
                heartbeat();
            }
        };
        update();
        QObject::connect(&timer, &QTimer::timeout, &timer, update);
        timer.setTimerType(Qt::PreciseTimer);
        timer.start(1000);
    }

    void finish() {
        timer.stop();
        const auto tail = clock.elapsed() - previous;
        if (longestGap > 2500 || tail > 2500)
            qFatal("Score refresh stalled: longest gap %d ms, final gap %lld ms",
                   longestGap, static_cast<long long>(tail));
        if (!compactUpdates || updates - compactUpdates < 2)
            qFatal("Score refresh skipped a layout: compact %d, full %d", compactUpdates, updates - compactUpdates);
        printf("score_playback elapsed_ms=%lld updates=%d compact=%d full=%d max_gap_ms=%d max_drift_ms=%d\n",
               static_cast<long long>(clock.elapsed()), updates, compactUpdates, updates - compactUpdates, longestGap, maxDrift);
    }
};

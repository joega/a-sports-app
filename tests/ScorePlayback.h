#pragma once

#include "audio.h"
#include <QElapsedTimer>
#include <QFile>
#include <QQmlApplicationEngine>
#include <QTimer>
#include <algorithm>
#include <cstdio>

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

    void start(QQmlApplicationEngine &engine, QObject *window, Audio *audio) {
        QFile file(qEnvironmentVariable("SPORTS_TEST_SCORE_FIXTURE"));
        auto *source = window->findChild<QObject *>("scoreSource");
        if (!source || source->property("enabled").toBool() || !file.open(QIODevice::ReadOnly))
            qFatal("Expected isolated score source and NHL fixture");
        // Use the same parser and publication path as a successful provider
        // response. Change the wire data, never the displayed score model.
        auto create = engine.evaluate(R"JS(
            (function(feed, catalog, body) {
                const payload = JSON.parse(body);
                const game = payload.games[0];
                game.startTimeUTC = new Date(Date.now() - 600000).toISOString();
                return function(points) {
                    game.homeTeam.score = points;
                    feed.roll(Date.now());
                    feed.publish("nhl", feed.parse("nhl", JSON.stringify(payload), "nhl"), "", "nhl");
                    const row = catalog.games["nhl:" + game.id];
                    if (!row?.live || row.stale || row.scoreSample.homeScore !== points)
                        throw new Error("Live score did not reach the catalog");
                    return row.score;
                };
            })
        )JS");
        publish = create.call({engine.newQObject(source), engine.newQObject(window).property("session").property("catalog"),
                               QString::fromUtf8(file.readAll())});
        if (!publish.isCallable())
            qFatal("Invalid score fixture: %s", qPrintable(publish.toString()));
        clock.start();
        auto update = [this, window, audio, start = audio->positionMs()] {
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
            const auto value = publish.call({++updates % 8});
            if (value.isError() || !value.isString())
                qFatal("Score update %d failed: %s", updates, qPrintable(value.toString()));
            score = value.toString();
            compactUpdates += window->property("compact").toBool();
        };
        update();
        QObject::connect(&timer, &QTimer::timeout, &timer, update);
        timer.setTimerType(Qt::PreciseTimer);
        timer.start(1000);
    }

    void finish() {
        timer.stop();
        if (!compactUpdates || updates - compactUpdates < 2 || longestGap > 2500 || clock.elapsed() - previous > 2500)
            qFatal("Score refresh stalled or skipped a layout");
        printf("score_playback elapsed_ms=%lld updates=%d compact=%d full=%d max_gap_ms=%d max_drift_ms=%d\n",
               static_cast<long long>(clock.elapsed()), updates, compactUpdates, updates - compactUpdates, longestGap, maxDrift);
    }
};

#include "QuickItems.h"
#include "ScorePlayback.h"
#include "audio.h"
#include "backend.h"
#include "profile.h"
#include <QFile>
#include <QPointer>
#include <QQmlExpression>
#include <QQuickStyle>
#include <QScreen>
#include <QSet>
#include <QTemporaryDir>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <ctime>
#include <optional>
#include <sys/resource.h>
#if defined(__GLIBC__) && defined(__linux__)
#include <malloc.h>
#endif

// Capture the visible fixture rows before leaving Radio. A list shell,
// search box or an offscreen delegate alone cannot satisfy the restore.
static QSet<QString> stationRows(QQuickItem *directory) {
    QSet<QString> rows;
    if (!directory || !QuickItems::visible(directory, "searchStations"))
        return rows;
    auto visit = [&](auto &self, QQuickItem *item) -> void {
        if (!item->isVisible() || item->opacity() == 0)
            return;
        if (item->objectName().startsWith("station-")) {
            if (directory->boundingRect().intersects(item->mapRectToItem(directory, item->boundingRect())))
                rows.insert(item->objectName());
            return;
        }
        for (auto *child : item->childItems())
            self(self, child);
    };
    visit(visit, directory);
    return rows;
}

static void report(const char *name, QList<double> samples) {
    std::sort(samples.begin(), samples.end());
    auto percentile = [&](double p) { return samples.at(std::ceil(p * samples.size()) - 1); };
    printf("%s n=%lld p50_ms=%.2f p95_ms=%.2f max_ms=%.2f\n", name, qlonglong(samples.size()),
           percentile(.50), percentile(.95), samples.last());
}

// Sample the Linux process between runs, outside measured clicks.
// RSS includes shared pages and allocator caches, so compare equal runs.
static qint64 residentKiB() {
    QFile status("/proc/self/status");
    if (!status.open(QIODevice::ReadOnly))
        return 0;
    for (const auto &line : status.readAll().split('\n'))
        if (line.startsWith("VmRSS:"))
            return line.simplified().split(' ').value(1).toLongLong();
    return 0;
}

static void memory(const char *phase) {
    if (const auto rss = residentKiB())
        printf("rss_kib phase=%s value=%lld\n", phase, rss);
}

// Read the kernel's page-table totals only at settled checkpoints.
// VmRSS also includes file-backed code and artwork that may vary by run.
static void settledMemory(const char *phase, QQuickWindow *window) {
    memory(phase);
#if defined(__GLIBC__) && defined(__linux__)
#if __GLIBC_PREREQ(2, 33)
    // glibc tracks free arena space separately from mmap allocations.
    // These are allocator statistics, not counts of resident pages.
    const auto heap = mallinfo2();
    printf("allocator_memory phase=%s used_kib=%zu free_kib=%zu mapped_kib=%zu\n", phase,
           heap.uordblks / 1024, heap.fordblks / 1024, heap.hblkhd / 1024);
#endif
#endif
    QFile rollup("/proc/self/smaps_rollup");
    if (!rollup.open(QIODevice::ReadOnly))
        return;
    for (const auto &line : rollup.readAll().split('\n')) {
        if (!line.startsWith("Anonymous:"))
            continue;
        printf("settled_memory phase=%s anonymous_kib=%lld window_objects=%lld\n", phase,
               line.simplified().split(' ').value(1).toLongLong(), qlonglong(window->findChildren<QObject *>().size()));
        break;
    }
}

// Linux schedstat field two counts time runnable but waiting for a CPU.
// Restricted or disabled counters must not prevent a benchmark run.
static qint64 queueNs() {
    QFile stats("/proc/thread-self/schedstat");
    if (!stats.open(QIODevice::ReadOnly))
        return -1;
    bool ok = false;
    const auto ns = stats.readLine().simplified().split(' ').value(1).toLongLong(&ok);
    return ok ? ns : -1;
}

// QTest::mouseClick also pumps events. Time the actual release handler so
// frames delivered by that event pump aren't charged to QML construction.
class DemoApplication : public QGuiApplication {
  public:
    using QGuiApplication::QGuiApplication;
    QElapsedTimer clock;
    QQuickWindow *tracked = nullptr;
    QSize requested;
    qint64 inputCpu = 0, resizeCpu = 0, releaseStart = 0, released = 0, resized = 0, resizeDone = 0;

    bool notify(QObject *receiver, QEvent *event) override {
        if (event->type() == QEvent::Resize && receiver == tracked && !resized
            && static_cast<QResizeEvent *>(event)->size() == requested) {
            resized = clock.nsecsElapsed();
            resizeCpu = clockNs(CLOCK_THREAD_CPUTIME_ID);
            const bool handled = QGuiApplication::notify(receiver, event);
            resizeDone = clock.nsecsElapsed();
            return handled;
        }
        if (event->type() == QEvent::MouseButtonRelease && receiver == tracked) {
            releaseStart = clock.nsecsElapsed();
            inputCpu = clockNs(CLOCK_THREAD_CPUTIME_ID);
            const bool handled = QGuiApplication::notify(receiver, event);
            released = clock.nsecsElapsed();
            return handled;
        }
        return QGuiApplication::notify(receiver, event);
    }
};

int main(int argc, char **argv) {
    DemoApplication app(argc, argv);
    QQuickStyle::setStyle("Basic");
    const bool playback = app.arguments().contains("--playback");
    const int scoreOption = app.arguments().indexOf("--score-seconds");
    const bool allLeagues = app.arguments().contains("--all-leagues");
    const bool multiLeague = allLeagues || app.arguments().contains("--multi-league");
    const bool withScores = scoreOption >= 0;
    const bool rewind = app.arguments().contains("--rewind");
    const bool live = playback || app.arguments().contains("--live-restore") || app.arguments().contains("--live-switches");
    std::optional<QTemporaryDir> root;
    std::optional<Profile> settings;
    std::optional<Audio> audio;
    QQmlApplicationEngine engine;
    if (live) {
        root.emplace();
        if (!root->isValid())
            qFatal("Cannot create isolated profile");
        settings.emplace(root->path());
        if (playback) {
            QVariantMap profile{{"stationId", "weei-fm"}, {"rewindMinutes", rewind ? 30 : 0}};
            if (multiLeague) {
                QStringList leagues{"nhl", "nba", "nfl", "eng.1"};
                if (allLeagues)
                    leagues << "mlb" << "usa.1" << "college-football" << "mens-college-basketball";
                profile["enabledLeagues"] = leagues;
            }
            if (!qEnvironmentVariable("A_SPORTS_APP_WEEI_URL").startsWith("http://127.0.0.1:") ||
                !settings->save(profile))
                qFatal("Expected an isolated loopback stream and profile");
            audio.emplace(qEnvironmentVariable("SPORTS_TEST_HELPER"), QStringList{"--live", "--null-output"});
        } else {
            audio.emplace(root->filePath("unused-helper"), QStringList{"--live"});
        }
        loadSportsWindow(engine, "radio", {{"liveMode", true}, {"welcome", false},
            {"scorePolling", false}, {"audioService", QVariant::fromValue(&*audio)},
            {"profile", QVariant::fromValue(&*settings)}});
    } else {
        loadSportsWindow(engine, "following");
    }
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
    if (!window || window->property("liveMode").toBool() != live)
        qFatal("Unexpected player mode");
    window->resize(1120, 896);
    if (!QTest::qWaitForWindowExposed(window))
        qFatal("Benchmark window unavailable");
    QTest::qWait(500);
    const auto full = window->size();
    setvbuf(stdout, nullptr, _IOLBF, 0);
    const double hz = window->screen()->refreshRate();
    printf("Qt %s %s %s %dx%d, reported refresh %.2f Hz, DPR %.2f\n", qVersion(),
           qPrintable(app.platformName()), live ? "live-ui" : "demo", full.width(), full.height(),
           hz, window->devicePixelRatio());
    auto visible = [&](const QString &name) { return QuickItems::visible(window->contentItem(), name); };

    auto &clock = app.clock;
    clock.start();
    QEventLoop loop;
    QTimer timeout;
    timeout.setSingleShot(true);
    QObject::connect(&timeout, &QTimer::timeout, &loop, &QEventLoop::quit);
    qint64 swap = 0, complete = 0;
    double lastComplete = 0;
    QSet<QString> expectedRows;
    QSize targetSize;
    bool targetCompact = false;
    const bool profile = app.arguments().contains("--profile");
    qint64 sync = 0, firstSizeSwap = 0, loaded = 0;
    qint64 renderStart = 0, renderEnd = 0, cpuStart = 0, cpuSwap = 0;
    qint64 processStart = 0, processSwap = 0;
    qint64 monotonicStart = 0, cpuSync = 0, cpuLoaded = 0;
    qint64 unloaded = 0, cpuUnloaded = 0, queueStart = -1, queueSwap = -1;
    // Count only this GUI thread, never the decoder or the compositor.
    rusage usageStart{}, usageSwap{};
    if (profile) {
        QObject::connect(window, &QQuickWindow::beforeRendering, &loop, [&] {
            if (app.tracked && !swap)
                renderStart = clock.nsecsElapsed();
        });
        QObject::connect(window, &QQuickWindow::afterRendering, &loop, [&] {
            if (app.tracked && !swap)
                renderEnd = clock.nsecsElapsed();
        });
        // Observe the selected loader in either the retained or recreated UI.
        // Its item can be published before the final layout and image reads.
        auto *surface = new QQmlExpression(qmlContext(window), window, "pageLoader.item", &loop);
        surface->setNotifyOnValueChanged(true);
        surface->evaluate();
        if (surface->hasError())
            qFatal("%s", qPrintable(surface->error().toString()));
        QObject::connect(surface, &QQmlExpression::valueChanged, &loop, [&, surface] {
            const auto item = surface->evaluate().value<QObject *>();
            if (!app.tracked)
                return;
            if (!item && !unloaded) {
                unloaded = clock.nsecsElapsed();
                cpuUnloaded = clockNs(CLOCK_THREAD_CPUTIME_ID);
            } else if (item) {
                loaded = clock.nsecsElapsed();
                cpuLoaded = clockNs(CLOCK_THREAD_CPUTIME_ID);
            }
        });
    }
    int stale = 0;
    bool ready = false, populated = false;
    // A resize can synchronously paint the background while the outgoing
    // loader is hidden and its replacement hasn't been constructed yet.
    QObject::connect(window, &QQuickWindow::beforeSynchronizing, &loop, [&] {
        if (complete || !targetSize.isValid())
            return;
        if (!swap) {
            sync = clock.nsecsElapsed();
            if (app.tracked)
                cpuSync = clockNs(CLOCK_THREAD_CPUTIME_ID);
        }
        auto *scene = visible("sceneBackdrop");
        auto *player = visible(targetCompact ? "compactPlayer" : "radioPlayer");
        auto *play = player ? QuickItems::visible(player, "play") : nullptr;
        const auto bounds = play ? play->mapRectToScene(play->boundingRect()) : QRectF();
        ready = window->size() == targetSize && scene && !bounds.isEmpty()
            && scene->mapRectToScene(scene->boundingRect()).size().toSize() == targetSize
            && QRectF(QPointF(), targetSize).contains(bounds);
        populated = ready && (targetCompact || ((!withScores || visible("onAirNow"))
                                                && stationRows(visible("radioDirectory")) == expectedRows));
    });
    // The basic render loop emits on the GUI thread, sometimes inside mouseClick.
    QObject::connect(window, &QQuickWindow::frameSwapped, &loop, [&] {
        // Wayland can present the old surface once more before acknowledging
        // the resize. Only count a frame at the requested geometry.
        if (complete)
            return;
        const auto now = clock.nsecsElapsed();
        if (targetSize.isValid()) {
            const bool matches = window->size() == targetSize
                && window->property("compact").toBool() == targetCompact;
            if (matches && !firstSizeSwap)
                firstSizeSwap = now;
            if (!matches || !ready) {
                ++stale;
                return;
            }
        }
        if (!swap) {
            swap = now;
            if (app.tracked) {
                cpuSwap = clockNs(CLOCK_THREAD_CPUTIME_ID);
                processSwap = clockNs(CLOCK_PROCESS_CPUTIME_ID);
                queueSwap = queueNs();
                if (getrusage(RUSAGE_THREAD, &usageSwap))
                    qFatal("Cannot read GUI thread usage");
            }
        }
        if (targetSize.isValid() && !populated)
            return;
        complete = now;
        loop.quit();
    });
    auto click = [&](const QString &name, QSize size = {}, int iteration = 0) {
        targetSize = size;
        targetCompact = name == "compactButton";
        auto *key = visible(name);
        if (!key || !key->isEnabled())
            qFatal("Missing control %s", qPrintable(name));
        const QPoint center = key->mapToScene(key->boundingRect().center()).toPoint();
        if (targetCompact && expectedRows.isEmpty()) {
            expectedRows = stationRows(visible("radioDirectory"));
            if (expectedRows.isEmpty())
                qFatal("Missing station rows in the initial Radio fixture");
        }
        swap = complete = firstSizeSwap = sync = unloaded = loaded = 0;
        ready = populated = false;
        app.tracked = profile && size.isValid() ? window : nullptr;
        app.requested = size;
        app.releaseStart = app.released = app.resized = app.resizeDone = 0;
        stale = 0;
        renderStart = renderEnd = 0;
        if (app.tracked) {
            if (getrusage(RUSAGE_THREAD, &usageStart))
                qFatal("Cannot read GUI thread usage");
            queueStart = queueNs();
            processStart = clockNs(CLOCK_PROCESS_CPUTIME_ID);
            cpuStart = clockNs(CLOCK_THREAD_CPUTIME_ID);
            // Correlate slow frames across processes without using wall time.
            monotonicStart = clockNs(CLOCK_MONOTONIC);
        }
        const auto start = clock.nsecsElapsed();
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, center);
        if (!complete) {
            timeout.start(3000);
            loop.exec();
            timeout.stop();
        }
        if (!swap)
            qFatal("No matching frame after %s, expected %dx%d but got %dx%d",
                   qPrintable(name), size.width(), size.height(), window->width(), window->height());
        if (!complete)
            qFatal("Player appeared but Radio did not restore its station directory");
        lastComplete = (complete - start) / 1e6;
        app.tracked = nullptr;
        if (profile && size.isValid()) {
            // Geometry and rendering can happen inside mouseClick. Report those
            // milestones relative to the click, without adding overlapping spans.
            auto elapsed = [&](qint64 time) { return time ? (time - start) / 1e6 : -1.; };
            printf("player_trace action=%s target=%dx%d iteration=%d input_ms=%.2f item_at_ms=%.2f "
                   "release_at_ms=%.2f resize_at_ms=%.2f "
                   "size_swap_at_ms=%.2f sync_at_ms=%.2f render_at_ms=%.2f rendered_at_ms=%.2f "
                   "thread_ms=%.2f process_ms=%.2f swap_at_ms=%.2f complete_at_ms=%.2f skipped_swaps=%d"
                   " resize_done_ms=%.2f minor_faults=%ld major_faults=%ld voluntary=%ld involuntary=%ld"
                   " start_mono_ms=%.2f thread_to_sync_ms=%.2f"
                   " thread_to_resize_ms=%.2f thread_to_item_ms=%.2f"
                   " thread_to_input_ms=%.2f unloaded_at_ms=%.2f thread_to_unload_ms=%.2f queue_ms=%.2f\n",
                   targetCompact ? "compact" : "restore", size.width(), size.height(), iteration,
                   elapsed(app.releaseStart), elapsed(loaded), elapsed(app.released), elapsed(app.resized),
                   elapsed(firstSizeSwap), elapsed(sync), elapsed(renderStart), elapsed(renderEnd),
                   (cpuSwap - cpuStart) / 1e6, (processSwap - processStart) / 1e6, elapsed(swap), lastComplete, stale,
                   elapsed(app.resizeDone), usageSwap.ru_minflt - usageStart.ru_minflt,
                   usageSwap.ru_majflt - usageStart.ru_majflt, usageSwap.ru_nvcsw - usageStart.ru_nvcsw,
                   usageSwap.ru_nivcsw - usageStart.ru_nivcsw, monotonicStart / 1e6,
                   sync ? (cpuSync - cpuStart) / 1e6 : -1.,
                   app.resized ? (app.resizeCpu - cpuStart) / 1e6 : -1.,
                   loaded ? (cpuLoaded - cpuStart) / 1e6 : -1.,
                   app.releaseStart ? (app.inputCpu - cpuStart) / 1e6 : -1., elapsed(unloaded),
                   unloaded ? (cpuUnloaded - cpuStart) / 1e6 : -1.,
                   queueStart >= 0 && queueSwap >= queueStart ? (queueSwap - queueStart) / 1e6 : -1.);
        }
        return (swap - start) / 1e6;
    };

    memory("initial");
    auto *session = window->findChild<QObject *>("session");
    auto settledRestore = [&] {
        // Outlast the previous 30-second retention window so both lifecycle
        // strategies must restore the full player after a long visit.
        QPointer<QQuickItem> previous = visible("radioPlayer");
        if (!session || !previous)
            qFatal("Missing full player before the settled check");
        const QSize mini(480, 320);
        click("compactButton", mini, -2);
        if (!visible("compactPlayer"))
            qFatal("Missing compact player before the settled check");
        memory("compact_before_expiry");
        QTest::qWait(1000);
        memory("compact_one_second");
        printf("hidden_player_alive=%d\n", !!previous);
        QTest::qWait(31000);
        if (previous || !visible("compactPlayer") || window->size() != mini)
            qFatal("The hidden player was retained or the compact player changed");
        settledMemory("compact_after_expiry", window);
        const double ms = click("restore", full, -2);
        if (!visible("radioPlayer") || window->findChild<QObject *>("session") != session)
            qFatal("Failed to restore Radio with the original session after expiry");
        printf("restore_after_expiry single_ms=%.2f complete_ms=%.2f\n", ms, lastComplete);
    };
    if (app.arguments().contains("--live-restore") || app.arguments().contains("--first-restore")) {
        if (!live)
            click("tab3");
        QTest::qWait(500);
        window->setProperty("smallSize", QSize(480, 320));
        settledRestore();
        return 0;
    }
    if (!live) {
        QList<double> tabs, seeks, intervals;
        for (int i = -4; i < 40; ++i) {
            if (i == 0)
                memory("warm_tabs");
            const bool scores = i % 2 == 0;
            const double ms = click(scores ? "tab1" : "tab0");
            if (window->property("page").toInt() != int(scores) || !visible(scores ? "browsePanel" : "heroScore"))
                qFatal("Tab failed to change");
            if (i >= 0)
                tabs << ms;
        }
        memory("after_40_tabs");
        click("tab3");
        QTest::qWait(500);
        for (int i = -6; i < 100; ++i) {
            const auto previous = swap;
            const bool rewind = i % 2 == 0;
            const double ms = click(rewind ? "rewind" : "forward");
            auto *wave = visible("waveform");
            if (!session || session->property("delay").toInt() != (rewind ? 30 : 0) || !wave ||
                (wave->property("head").toDouble() < 1) != rewind)
                qFatal("Seek failed to move the playhead");
            if (i >= 0)
                seeks << ms;
            if (i > 0)
                intervals << (swap - previous) / 1e6;
        }
        report("following_scores", tabs);
        report("seek", seeks);
        report("seek_frame_interval", intervals);
        if (app.platformName() == "wayland" && hz > 0) {
            // Long intervals can include input and compositor delays. These are
            // Qt swaps, not hardware presentation timestamps or a dropped-frame count.
            const auto slow = std::count_if(intervals.begin(), intervals.end(),
                                            [hz](double ms) { return ms > 1500.0 / hz; });
            printf("seek_intervals_over_1.5_periods=%lld/%lld\n", qlonglong(slow), qlonglong(intervals.size()));
        }
    }
    if (app.arguments().contains("--memory-stress")) {
        // Keep geometry fixed and let the application retire each page normally.
        const QSize mini(480, 320);
        window->setProperty("smallSize", mini);
        auto *loader = visible("pageLoader");
        QPointer<QObject> originalSession = session;
        if (!loader || !session)
            qFatal("Missing loader or session before stress run");
        struct Baseline {
            qint64 rss = 0;
            qsizetype objects = 0;
        } compactBase, fullBase;
        int released = 0;
        auto transition = [&](int trip, bool compact, bool sample) {
            QPointer<QObject> page = loader->property("item").value<QObject *>();
            QPointer<QQuickItem> player = visible(compact ? "radioPlayer" : "compactPlayer");
            if (!page || !player)
                qFatal("Missing outgoing page or player at trip %d", trip);
            click(compact ? "compactButton" : "restore", compact ? mini : full, trip);
            if (sample)
                QTest::qWait(500);
            else if (app.platformName() == "wayland")
                QTest::qWait(100);
            QCoreApplication::sendPostedEvents(nullptr, QEvent::DeferredDelete);
            if (page || player)
                qFatal("Trip %d entering %s retained page=%d player=%d", trip,
                       compact ? "compact" : "full", !!page, !!player);
            ++released;
            if (!originalSession || window->findChild<QObject *>("session") != originalSession
                || window->size() != (compact ? mini : full)
                || !visible(compact ? "compactPlayer" : "radioPlayer"))
                qFatal("Session or player changed after swap at trip %d", trip);
            if (!sample)
                return;
            const auto rss = residentKiB();
            const auto objects = window->findChildren<QObject *>().size();
            if (!rss)
                qFatal("Cannot sample process RSS");
            auto &base = compact ? compactBase : fullBase;
            if (trip == 1)
                base = {rss, objects};
            printf("memory_stress trip=%d layout=%s rss_kib=%lld delta_kib=%lld window_objects=%lld "
                   "delta_objects=%lld released_pages=%d released_players=%d\n",
                   trip, compact ? "compact" : "full", qlonglong(rss), qlonglong(rss - base.rss),
                   qlonglong(objects), qlonglong(objects - base.objects), released, released);
            // Broad runaway limits, not a leak detector. Compare like layouts.
            if (rss - base.rss > 128 * 1024 || objects - base.objects > 256)
                qFatal("Stress growth exceeded 128 MiB or 256 window descendants at trip %d", trip);
            if (compact && trip == 250) {
                // The earlier samples deliberately precede any idle reclamation.
                // Keep those comparable and record one separate settled value.
                QTest::qWait(2500);
                settledMemory("compact_settled_250", window);
            }
        };
        int trip = 0;
        for (int checkpoint : {1, 10, 52, 100, 250}) {
            while (trip < checkpoint) {
                ++trip;
                transition(trip, true, trip == checkpoint);
                transition(trip, false, trip == checkpoint);
            }
        }
        return 0;
    }
    int initialPosition = 0;
    bool interrupted = false;
    QMetaObject::Connection monitor;
    if (playback) {
        audio->watchWindow(window);
        audio->retry();
        if (!QTest::qWaitFor([&] { return audio->ready() && audio->rewindMinutes() == (rewind ? 30 : 0); }, 5000))
            qFatal("Audio service did not start with the expected rewind setting");
        audio->tune("weei-fm");
        auto started = [&] {
            return audio->playing() && (rewind ? audio->positionMs() >= 1000 : audio->durationMs() == 0);
        };
        if (!QTest::qWaitFor(started, 5000))
            qFatal("Local playback failed to start");
        QTest::qWait(500);
        initialPosition = audio->positionMs();
        monitor = QObject::connect(&*audio, &Audio::stateChanged, &loop, [&] {
            if (!audio->playing() || audio->stationId() != "weei-fm" || audio->state() != "playing") {
                if (!interrupted)
                    fprintf(stderr, "Transport changed at %lld ms: state=%s playing=%d station_matches=%d\n",
                            static_cast<long long>(clock.elapsed()), qPrintable(audio->state()), audio->playing(),
                            audio->stationId() == "weei-fm");
                interrupted = true;
            }
        });
    }
    ScorePlayback scores;
    const int seconds = withScores ? app.arguments().value(scoreOption + 1).toInt() : 0;
    const int tripOption = app.arguments().indexOf("--score-trips");
    const int trips = tripOption < 0 ? 24 : app.arguments().value(tripOption + 1).toInt();
    if (tripOption >= 0 && (!withScores || trips < 1 || trips > 24))
        qFatal("Expected --score-seconds and 1–24 measured round trips per layout");
    if (withScores && (!playback || seconds < 20 || seconds > 43200))
        qFatal("Expected --playback and a 20–43200 second score run");
    // Two layouts with a dwell on each side of each timed round trip.
    const int visits = 4 * trips;
    const int dwell = (seconds * 1000 + visits - 1) / visits;
    if (seconds) {
        scores.start(engine, window, &*audio, multiLeague, allLeagues, profile, [&] {
            if (interrupted || !audio->playing())
                qFatal("Audio interrupted during score replay");
            memory(window->property("compact").toBool() ? "compact" : "full");
        });
        QTest::qWait(200);
        if (!visible("onAirNow"))
            qFatal("Missing live Radio listing");
    }
    auto switchPlayer = [&](bool small) {
        QList<double> entering, leaving, populatedFrames;
        const QSize expected(480, small ? 320 : 480);
        window->setProperty("smallSize", expected);
        for (int i = -2; i < trips; ++i) {
            const double enter = click("compactButton", expected, i + 1);
            // Reverse immediately after the first matching swap during
            // warmup, while the previous Wayland configure can still arrive.
            const bool reverseImmediately = i < 0 && app.platformName() == "wayland";
            if (seconds && i >= 0)
                QTest::qWait(dwell);
            else if (!reverseImmediately && app.platformName() == "wayland")
                QTest::qWait(100);
            if (!visible("compactPlayer") || window->size() != expected
                || window->property("tallRadio").toBool() == small)
                qFatal("Compact failed. Use a floating window for this benchmark.");
            if (playback && (interrupted || !audio->playing() || bool(visible("waveform")) != rewind))
                qFatal("Playback or seek track changed in compact mode %d", i);
            const double leave = click("restore", full, i + 1);
            if (seconds && i >= 0)
                QTest::qWait(dwell);
            else if (app.platformName() == "wayland")
                QTest::qWait(100);
            if (window->size() != full || window->property("smallSize").toSize() != expected || !visible("radioPlayer")
                || window->findChild<QObject *>("session") != session)
                qFatal("Restore %d failed: expected %dx%d, got %dx%d, radio=%d, same session=%d", i,
                       full.width(), full.height(), window->width(), window->height(), !!visible("radioPlayer"),
                       window->findChild<QObject *>("session") == session);
            if (playback && (interrupted || !audio->playing() || bool(visible("waveform")) != rewind))
                qFatal("Playback or seek track changed during switch %d", i);
            if (i >= 0) {
                if (seconds && !visible("onAirNow"))
                    qFatal("Radio lost the live game");
                if (seconds && (i == 0 || i == (trips - 1) / 2 || i == trips - 1))
                    memory(small ? "score_short_return" : "score_tall_return");
                entering << enter;
                leaving << leave;
                populatedFrames << lastComplete;
            }
        }
        report(small ? "compact_short" : "compact", entering);
        report(small ? "restore_short" : "restore", leaving);
        report(small ? "restore_short_complete" : "restore_complete", populatedFrames);
    };
    switchPlayer(false);
    switchPlayer(true);
    if (seconds) {
        click("tab1");
        const auto previousScore = scores.score;
        if (!QTest::qWaitFor([&] {
                auto *row = visible("score-nhl:2026020010");
                return scores.score != previousScore && row && row->property("text").toString() == scores.score
                    && visible("playerStrip");
            }, 3000))
            qFatal("Latest score and active player did not reach Scores");
        scores.finish();
        click("tab3");
    }
    memory(trips == 24 ? "after_52_round_trips" : "after_score_trips");
    if (playback) {
        const int advanced = audio->positionMs() - initialPosition;
        if (interrupted || !audio->playing() || (rewind ? advanced <= 0 : audio->durationMs() != 0))
            qFatal("Audio continuity check failed");
        printf("playback rewind=%d advanced_ms=%d\n", audio->rewindMinutes(), advanced);
        // Stop is intentional. Do not report its state change as a dropout.
        QObject::disconnect(monitor);
        audio->stop();
        if (!QTest::qWaitFor([&] { return audio->state() == "idle"; }, 3000))
            qFatal("Audio service did not stop");
    }
    if (app.arguments().contains("--settled"))
        settledRestore();
}

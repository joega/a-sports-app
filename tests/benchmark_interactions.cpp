#include "QuickItems.h"
#include "backend.h"
#include <QFile>
#include <QPointer>
#include <QQuickStyle>
#include <QScreen>
#include <algorithm>
#include <cmath>
#include <cstdio>

static void report(const char *name, QList<double> samples) {
    std::sort(samples.begin(), samples.end());
    auto percentile = [&](double p) { return samples.at(std::ceil(p * samples.size()) - 1); };
    printf("%s n=%lld p50_ms=%.2f p95_ms=%.2f max_ms=%.2f\n", name, qlonglong(samples.size()),
           percentile(.50), percentile(.95), samples.last());
}

// Sample the Linux demo process between runs, outside measured clicks.
// RSS includes shared pages and allocator caches, so compare equal runs.
static void memory(const char *phase) {
    QFile status("/proc/self/status");
    if (!status.open(QIODevice::ReadOnly))
        return;
    for (const auto &line : status.readAll().split('\n')) {
        if (line.startsWith("VmRSS:")) {
            printf("rss_kib phase=%s value=%lld\n", phase, line.simplified().split(' ').value(1).toLongLong());
            break;
        }
    }
}

int main(int argc, char **argv) {
    QGuiApplication app(argc, argv);
    QQuickStyle::setStyle("Basic");
    QQmlApplicationEngine engine;
    loadSportsWindow(engine, "following");
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
    if (!window || window->property("liveMode").toBool())
        qFatal("Expected the in-memory demo");
    window->resize(1120, 896);
    if (!QTest::qWaitForWindowExposed(window))
        qFatal("Demo window unavailable");
    QTest::qWait(500);
    const auto full = window->size();
    setvbuf(stdout, nullptr, _IOLBF, 0);
    const double hz = window->screen()->refreshRate();
    printf("Qt %s %s demo %dx%d, reported refresh %.2f Hz, DPR %.2f\n", qVersion(),
           qPrintable(app.platformName()), full.width(), full.height(), hz, window->devicePixelRatio());
    auto visible = [&](const QString &name) { return QuickItems::visible(window->contentItem(), name); };

    QElapsedTimer clock;
    clock.start();
    QEventLoop loop;
    QTimer timeout;
    timeout.setSingleShot(true);
    QObject::connect(&timeout, &QTimer::timeout, &loop, &QEventLoop::quit);
    qint64 swap = 0;
    QSize targetSize;
    bool targetCompact = false;
    // The basic render loop emits on the GUI thread, sometimes inside mouseClick.
    QObject::connect(window, &QQuickWindow::frameSwapped, &loop, [&] {
        // Wayland can present the old surface once more before acknowledging
        // the resize. Only count a frame at the requested geometry.
        if (!swap && (!targetSize.isValid() || (window->size() == targetSize
            && window->property("compact").toBool() == targetCompact))) {
            swap = clock.nsecsElapsed();
            loop.quit();
        }
    });
    auto click = [&](const QString &name, QSize size = {}) {
        targetSize = size;
        targetCompact = name == "compactButton";
        auto *key = visible(name);
        if (!key || !key->isEnabled())
            qFatal("Missing control %s", qPrintable(name));
        const QPoint center = key->mapToScene(key->boundingRect().center()).toPoint();
        swap = 0;
        const auto start = clock.nsecsElapsed();
        QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, center);
        if (!swap) {
            timeout.start(3000);
            loop.exec();
            timeout.stop();
        }
        if (!swap)
            qFatal("No matching frame after %s, expected %dx%d but got %dx%d",
                   qPrintable(name), size.width(), size.height(), window->width(), window->height());
        return (swap - start) / 1e6;
    };

    memory("initial");
    auto *session = window->findChild<QObject *>("session");
    auto settledRestore = [&] {
        // Rapid toggles reuse the previous surface. Exercise the more typical
        // case of listening for a while before returning to the full player.
        QPointer<QQuickItem> previous = visible("radioPlayer");
        if (!session || !previous)
            qFatal("Missing full player before the settled check");
        const QSize mini(480, 320);
        click("compactButton", mini);
        if (!visible("compactPlayer"))
            qFatal("Missing compact player before the settled check");
        memory("compact_before_expiry");
        QTest::qWait(32000);
        if (previous || !visible("compactPlayer") || window->size() != mini)
            qFatal("The hidden player was retained or the compact player changed");
        memory("compact_after_expiry");
        const double ms = click("restore", full);
        if (!visible("radioPlayer") || window->findChild<QObject *>("session") != session)
            qFatal("Failed to restore Radio with the original session after expiry");
        printf("restore_after_expiry single_ms=%.2f\n", ms);
    };
    if (app.arguments().contains("--first-restore")) {
        click("tab3");
        QTest::qWait(500);
        window->setProperty("smallSize", QSize(480, 320));
        settledRestore();
        return 0;
    }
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
    auto switchPlayer = [&](bool small) {
        QList<double> entering, leaving;
        const QSize expected(480, small ? 320 : 480);
        window->setProperty("smallSize", expected);
        for (int i = -2; i < 24; ++i) {
            const double enter = click("compactButton", expected);
            // Reverse immediately after the first matching swap during
            // warmup, while the previous Wayland configure can still arrive.
            const bool reverseImmediately = i < 0 && app.platformName() == "wayland";
            if (!reverseImmediately && app.platformName() == "wayland")
                QTest::qWait(100);
            if (!visible("compactPlayer") || window->size() != expected
                || window->property("tallRadio").toBool() == small)
                qFatal("Compact failed. Use a floating window for this benchmark.");
            const double leave = click("restore", full);
            if (app.platformName() == "wayland")
                QTest::qWait(100);
            if (window->size() != full || window->property("smallSize").toSize() != expected || !visible("radioPlayer")
                || window->findChild<QObject *>("session") != session)
                qFatal("Restore %d failed: expected %dx%d, got %dx%d, radio=%d, same session=%d", i,
                       full.width(), full.height(), window->width(), window->height(), !!visible("radioPlayer"),
                       window->findChild<QObject *>("session") == session);
            if (i >= 0) {
                entering << enter;
                leaving << leave;
            }
        }
        report(small ? "compact_short" : "compact", entering);
        report(small ? "restore_short" : "restore", leaving);
    };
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
    switchPlayer(false);
    switchPlayer(true);
    memory("after_52_round_trips");
    if (app.arguments().contains("--settled"))
        settledRestore();
}

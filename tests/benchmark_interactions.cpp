#include "QuickItems.h"
#include "backend.h"
#include <QQuickStyle>
#include <algorithm>
#include <cmath>

static void report(const char *name, QList<double> samples) {
    std::sort(samples.begin(), samples.end());
    auto percentile = [&](double p) { return samples.at(std::ceil(p * samples.size()) - 1); };
    printf("%s n=%lld p50_ms=%.2f p95_ms=%.2f max_ms=%.2f\n", name, qlonglong(samples.size()),
           percentile(.50), percentile(.95), samples.last());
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
    printf("Qt %s offscreen software demo %dx%d\n", qVersion(), full.width(), full.height());
    auto visible = [&](const QString &name) { return QuickItems::visible(window->contentItem(), name); };

    QElapsedTimer clock;
    clock.start();
    QEventLoop loop;
    QTimer timeout;
    timeout.setSingleShot(true);
    QObject::connect(&timeout, &QTimer::timeout, &loop, &QEventLoop::quit);
    qint64 swap = 0;
    // The basic software loop emits on the GUI thread, sometimes inside mouseClick.
    QObject::connect(window, &QQuickWindow::frameSwapped, &loop, [&] {
        if (!swap) {
            swap = clock.nsecsElapsed();
            loop.quit();
        }
    });
    auto click = [&](const QString &name) {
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
            qFatal("No frame after %s", qPrintable(name));
        return (swap - start) / 1e6;
    };

    QList<double> tabs, seeks, intervals, compact, restore;
    for (int i = -4; i < 40; ++i) {
        const bool scores = i % 2 == 0;
        const double ms = click(scores ? "tab1" : "tab0");
        if (window->property("page").toInt() != int(scores) || !visible(scores ? "browsePanel" : "heroScore"))
            qFatal("Tab failed to change");
        if (i >= 0)
            tabs << ms;
    }
    click("tab3");
    QTest::qWait(500);
    auto *session = window->findChild<QObject *>("session");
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
    for (int i = -2; i < 24; ++i) {
        const double enter = click("compactButton");
        if (window->size() != QSize(480, 480) || !visible("compactPlayer"))
            qFatal("Compact failed");
        const double leave = click("restore");
        if (window->size() != full || !visible("radioPlayer"))
            qFatal("Restore failed");
        if (i >= 0) {
            compact << enter;
            restore << leave;
        }
    }
    report("following_scores", tabs);
    report("seek", seeks);
    report("seek_frame_interval", intervals);
    report("compact", compact);
    report("restore", restore);
}

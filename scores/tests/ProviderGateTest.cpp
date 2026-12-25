#include "../ProviderGate.h"
#include "../ClubRadio.h"

#include <QProcess>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QtTest>

class ProviderGateTest : public QObject
{
    Q_OBJECT

    using Result = ProviderGate::Result;
    const QString nhl = QStringLiteral("api-web.nhle.com");
    const QString espn = QStringLiteral("site.api.espn.com");
    const QString stats = QStringLiteral("statsapi.mlb.com");
    QTemporaryDir runtime;
    QString root;

private slots:
    void init()
    {
        QVERIFY(runtime.isValid());
        const QString name = QUuid::createUuid().toString(QUuid::Id128);
#ifdef Q_OS_LINUX
        root = runtime.filePath(name);
        QVERIFY(QDir().mkdir(root, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner));
        QVERIFY(qputenv("XDG_RUNTIME_DIR", QFile::encodeName(root)));
#else
        QStandardPaths::setTestModeEnabled(true);
        QCoreApplication::setApplicationName(name);
        root = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
        QVERIFY(root.endsWith(name));
        QVERIFY(!QFile::exists(root));
#endif
    }

#ifndef Q_OS_LINUX
    void cleanup()
    {
        if (!root.isEmpty() && root.endsWith(QCoreApplication::applicationName()))
            QVERIFY(QDir(root).removeRecursively());
    }
#endif

    void clubOrigins()
    {
        for (const auto &host : {"www.nhl.com", "www.patriots.com", "www.therams.com", "www.baltimoreravens.com"}) {
            ProviderGate gate(host);
            QCOMPARE(gate.tryAcquire(), Result::Ready);
            gate.finish(200, 0);
        }
        ProviderGate unknown("www.nhl.com.invalid");
        QCOMPARE(unknown.tryAcquire(), Result::Error);
    }

    void clubScheduleRoutes()
    {
        for (const auto &route : ClubRadio::routes) {
            const QString host = route.host;
            const QString team = route.team;
            const QString league = team.section(':', 0, 0);
            const QString url = "https://" + host + route.path;
            QVERIFY(ClubRadio::allowed(league, team, host, url));
            QVERIFY(!ClubRadio::allowed(league, team, host, url + "?redirect"));
            QVERIFY(!ClubRadio::allowed(league, team, host + ".invalid", url));
            QVERIFY(!ClubRadio::allowed(league, "nfl:999", host, url));
            QVERIFY(!ClubRadio::allowed("nba", team, host, url));
        }
        QVERIFY(ClubRadio::allowed("nfl", "nfl:14", "www.therams.com", "https://www.therams.com/schedule/"));
        QVERIFY(ClubRadio::allowed("nfl", "nfl:33", "www.baltimoreravens.com", "https://www.baltimoreravens.com/schedule/"));
    }

    void contentionAndCompletionGap()
    {
        ProviderGate first(nhl), second(nhl), independent(espn);
        QCOMPARE(first.tryAcquire(), Result::Ready);
        QCOMPARE(second.tryAcquire(), Result::Wait);
        QCOMPARE(second.retryMs(), 250);
        QCOMPARE(independent.tryAcquire(), Result::Ready);
        // Hold the lock past its provisional start deadline. Completion must
        // create a fresh three-second gap, independent of transfer duration.
        QTest::qWait(3010);
        QCOMPARE(second.tryAcquire(), Result::Wait);
        first.finish(200, 0);
        QCOMPARE(second.tryAcquire(), Result::Wait);
        QVERIFY(second.retryMs() > 2000 && second.retryMs() <= 3000);
        QCOMPARE(second.status(), 0);
        QTest::qWait(second.retryMs() + 50);
        QCOMPARE(second.tryAcquire(), Result::Ready);
    }

    void independentMlbCooldowns()
    {
        ProviderGate primary(espn), fallback(stats), next(espn), nextFallback(stats);
        QCOMPARE(primary.tryAcquire(), Result::Ready);
        primary.finish(429, 60000);
        QCOMPARE(fallback.tryAcquire(), Result::Ready);
        QCOMPARE(nextFallback.tryAcquire(), Result::Wait);
        fallback.finish(503, 91000);
        QCOMPARE(nextFallback.tryAcquire(), Result::Paused);
        QCOMPARE(nextFallback.status(), 503);
        QCOMPARE(next.tryAcquire(), Result::Paused);
        QCOMPARE(next.status(), 429);
        ProviderGate unknown(stats + ".invalid");
        QCOMPARE(unknown.tryAcquire(), Result::Error);
    }

    void malformedRecord()
    {
        ProviderGate writer(espn);
        QCOMPARE(writer.tryAcquire(), Result::Ready);
        writer.finish(200, 0);
        QFile file(QDir(root).filePath("sportray-https/" + espn + ".gate"));
        QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
        QCOMPARE(file.write("bad"), 3);
        file.close();
        ProviderGate reader(espn);
        QCOMPARE(reader.tryAcquire(), Result::Error);
        QCOMPARE(file.size(), 3);
    }

    void providerPause_data()
    {
        QTest::addColumn<int>("status");
        QTest::addColumn<int>("pause");
        QTest::newRow("429") << 429 << 60000;
        QTest::newRow("503") << 503 << 91000;
    }

    void providerPause()
    {
        QFETCH(int, status);
        QFETCH(int, pause);
        ProviderGate first(espn), next(espn);
        QCOMPARE(first.tryAcquire(), Result::Ready);
        first.finish(status, pause);
        QCOMPARE(next.tryAcquire(), Result::Paused);
        QCOMPARE(next.status(), status);
        QVERIFY(next.retryMs() > pause - 2000 && next.retryMs() <= pause);
    }

#ifdef Q_OS_LINUX
    void pythonInteroperability()
    {
        const QString helper = QFINDTESTDATA("provider-pacing.py");
        QVERIFY(!helper.isEmpty());
        ProviderGate qt(espn);
        QCOMPARE(qt.tryAcquire(), Result::Ready);
        qt.finish(429, 60000);
        QProcess python;
        python.start("python3", {"-I", "-c", R"(
import runpy, sys
gate = runpy.run_path(sys.argv[1])
try:
    with gate["reserve"]("site.api.espn.com"):
        raise RuntimeError("Qt provider pause was ignored")
except gate["PacingError"] as exc:
    if exc.status != 429 or not 50000 < exc.retry_after_ms <= 60000:
        raise
with gate["reserve"]("api-web.nhle.com") as reservation:
    reservation.pause(503, 91000)
with gate["reserve"]("statsapi.mlb.com") as reservation:
    reservation.pause(429, 75000)
)", helper});
        QVERIFY(python.waitForFinished(5000));
        QCOMPARE(python.exitStatus(), QProcess::NormalExit);
        QVERIFY2(python.exitCode() == 0, python.readAllStandardError().constData());
        ProviderGate fromHelper(nhl);
        QCOMPARE(fromHelper.tryAcquire(), Result::Paused);
        QCOMPARE(fromHelper.status(), 503);
        QVERIFY(fromHelper.retryMs() > 85000 && fromHelper.retryMs() <= 91000);
        ProviderGate fromStats(stats);
        QCOMPARE(fromStats.tryAcquire(), Result::Paused);
        QCOMPARE(fromStats.status(), 429);
        QVERIFY(fromStats.retryMs() > 70000 && fromStats.retryMs() <= 75000);
    }
#endif
};

QTEST_GUILESS_MAIN(ProviderGateTest)
#include "ProviderGateTest.moc"

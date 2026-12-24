#include "appupdater.h"
#include <QDateTime>
#include <QDir>
#include <QDesktopServices>
#include <QUrl>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSettings>
#include <QTemporaryDir>
#include <QtTest>
#include <iostream>

// Run the test binary as the update worker. Check the actual argument boundary,
// including the empty library argument before the desktop releases its profile.
static int worker(const QStringList &args) {
    if (args.size() != 5 || !args.at(4).isEmpty())
        return 2;
    const QString op = args.at(2), expected = args.at(3);
    const QString mode = qEnvironmentVariable("SPORTS_FAKE_UPDATE");
    QFile log("calls");
    if (!log.open(QIODevice::WriteOnly | QIODevice::Append))
        return 3;
    log.write((op + " " + expected + "\n").toUtf8());
    log.close();
    QJsonObject reply{{"kind", mode.startsWith("portable") ? QStringLiteral("portable")
        : mode == "external" ? mode : QStringLiteral("managed")}};
    if (op == "status" && !mode.startsWith("verify-")) {
        reply["state"] = "idle";
    } else if (op == "check") {
        if (mode == "invalid-json") {
            std::cout << "{";
            return 0;
        }
        if (mode == "oversize")
            std::cout << std::string(8193, ' ');
        if (mode == "current" || mode == "error" || mode == "missing") {
            reply["state"] = mode;
        } else {
            reply["state"] = "available";
            reply["version"] = mode == "bad-version" ? "1.2.0/path" : "1.2.0";
            if (mode == "bad-kind")
                reply["kind"] = "unknown";
        }
    } else if (op == "download" && mode == "changed" && expected == "1.2.0") {
        reply["state"] = "available";
        reply["version"] = "1.3.0";
    } else if (op == "verify" && mode == "verify-error") {
        reply["state"] = "error";
    } else if (op == "download" || op == "verify" || op == "status") {
        reply["state"] = "staged";
        reply["version"] = mode == "changed" ? "1.3.0" : "1.2.0";
        reply["folder"] = QDir::currentPath();
        if (op == "verify" && mode == "portable-changed-kind")
            reply["kind"] = "managed";
        if (op == "verify" && mode == "portable-missing")
            reply["folder"] = QDir::current().absoluteFilePath("missing-folder");
        if (op == "verify" && mode == "portable-relative")
            reply["folder"] = "relative";
        if (op == "verify" && (mode == "verify-changed" || mode == "portable-changed"))
            reply["version"] = "1.3.0";
        if (op == "verify" && mode == "verify-relative")
            reply["folder"] = "relative";
    } else {
        return 4;
    }
    std::cout << QJsonDocument(reply).toJson(QJsonDocument::Compact).toStdString() << std::endl;
    return op == "check" && mode == "exit" ? 5 : 0;
}

class FolderReceiver final : public QObject {
    Q_OBJECT
  public:
    QList<QUrl> opened;
  public slots:
    void capture(const QUrl &url) { opened.append(url); }
};

class UpdaterTests : public QObject {
    Q_OBJECT
    const QString helper = QCoreApplication::applicationFilePath();
    const QString original = QDir::currentPath();
    QTemporaryDir root;
    QString preferences;

    static QByteArray calls() {
        QFile file("calls");
        return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray{};
    }

  private slots:
    void init() {
        QVERIFY(root.isValid());
        const QString folder = root.filePath(QString::fromLatin1(QTest::currentTestFunction())
                                             + QString::fromLatin1(QTest::currentDataTag()));
        QVERIFY(QDir().mkpath(folder));
        QVERIFY(QDir::setCurrent(folder));
        preferences = QDir::current().absoluteFilePath("updates.ini");
        qunsetenv("SPORTS_FAKE_UPDATE");
    }
    void cleanup() {
        qunsetenv("SPORTS_FAKE_UPDATE");
        QVERIFY(QDir::setCurrent(original));
    }

    void unconfigured() {
        AppUpdater updater(helper, preferences, false);
        QVERIFY(!updater.configured());
        updater.check();
        updater.download();
        updater.restart();
        QVERIFY(!updater.busy());
        QCOMPARE(updater.state(), "unconfigured");
        QVERIFY(!updater.automatic());
        QVERIFY(calls().isEmpty());
    }
    void explicitRestart() {
        AppUpdater updater(helper, preferences, true);
        QSignalSpy restart(&updater, &AppUpdater::restartRequested);
        QTRY_VERIFY(!updater.busy());
        QVERIFY(!updater.automatic());
        QCOMPARE(updater.installKind(), "managed");
        QCOMPARE(updater.state(), "idle");
        QCOMPARE(calls(), "status \n");
        updater.check();
        QVERIFY(updater.busy());
        updater.check();
        QTRY_COMPARE(updater.state(), "available");
        QCOMPARE(updater.availableVersion(), "1.2.0");
        updater.download();
        QTRY_COMPARE(updater.state(), "staged");
        QCOMPARE(restart.count(), 0);
        updater.restart();
        QTRY_COMPARE(restart.count(), 1);
        QCOMPARE(calls(), "status \ncheck \ndownload 1.2.0\nverify 1.2.0\n");
        const QString reason = "A recording has started.";
        updater.defer(reason);
        QCOMPARE(updater.state(), "staged");
        QVERIFY(!updater.busy());
        QVERIFY(updater.message().contains(reason));
        updater.restart();
        QTRY_COMPARE(restart.count(), 2);
    }
    void changedOfferRequiresAnotherClick() {
        qputenv("SPORTS_FAKE_UPDATE", "changed");
        AppUpdater updater(helper, preferences, true);
        QTRY_VERIFY(!updater.busy());
        updater.check();
        QTRY_COMPARE(updater.state(), "available");
        updater.download();
        QTRY_COMPARE(updater.availableVersion(), "1.3.0");
        QCOMPARE(updater.state(), "available");
        QCOMPARE(calls(), "status \ncheck \ndownload 1.2.0\n");
        updater.download();
        QTRY_COMPARE(updater.state(), "staged");
        QVERIFY(calls().endsWith("download 1.3.0\n"));
    }
    void automaticChecksOnlyWhenDue() {
        {
            AppUpdater updater(helper, preferences, true);
            QTRY_VERIFY(!updater.busy());
            updater.setAutomatic(true);
            QVERIFY(updater.automatic());
        }
        const auto now = QDateTime::currentSecsSinceEpoch();
        {
            QSettings settings(preferences, QSettings::IniFormat);
            QVERIFY(settings.value("daily").toBool());
            settings.setValue("checked", now - 86401);
        }
        {
            AppUpdater updater(helper, preferences, true);
            QSignalSpy restart(&updater, &AppUpdater::restartRequested);
            QVERIFY(updater.automatic());
            QTRY_COMPARE(updater.state(), "available");
            QCOMPARE(restart.count(), 0);
            QCOMPARE(calls(), "status \nstatus \ncheck \n");
        }
        QVERIFY(QSettings(preferences, QSettings::IniFormat).value("checked").toLongLong() >= now);
        AppUpdater next(helper, preferences, true);
        QTRY_VERIFY(!next.busy());
        QTest::qWait(1250);
        QCOMPARE(calls(), "status \nstatus \ncheck \nstatus \n");
        next.setAutomatic(false);
        QVERIFY(!QSettings(preferences, QSettings::IniFormat).value("daily").toBool());
    }
    void unavailableSettings() {
        // A file as the parent directory fails even for a privileged test user.
        QFile file(preferences);
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.close();
        AppUpdater updater(helper, preferences + "/updates.ini", true);
        QTRY_VERIFY(!updater.busy());
        updater.setAutomatic(true);
        QVERIFY(!updater.automatic());
        QVERIFY(!updater.message().isEmpty());
    }
    void checkFailure_data() {
        QTest::addColumn<QByteArray>("mode");
        for (const auto mode : {"invalid-json", "oversize", "bad-version", "bad-kind", "exit", "error", "missing"})
            QTest::newRow(mode) << QByteArray(mode);
    }
    void checkFailure() {
        QFETCH(QByteArray, mode);
        qputenv("SPORTS_FAKE_UPDATE", mode);
        AppUpdater updater(helper, preferences, true);
        QTRY_VERIFY(!updater.busy());
        updater.check();
        QTRY_COMPARE(updater.state(), "error");
        QVERIFY(!updater.message().isEmpty());
        QVERIFY(updater.availableVersion().isEmpty());
        qputenv("SPORTS_FAKE_UPDATE", "current");
        updater.check();
        QTRY_COMPARE(updater.state(), "current");
    }
    void verifyFailure_data() {
        QTest::addColumn<QByteArray>("mode");
        for (const auto mode : {"verify-error", "verify-changed", "verify-relative"})
            QTest::newRow(mode) << QByteArray(mode);
    }
    void verifyFailure() {
        QFETCH(QByteArray, mode);
        qputenv("SPORTS_FAKE_UPDATE", mode);
        AppUpdater updater(helper, preferences, true);
        QSignalSpy restart(&updater, &AppUpdater::restartRequested);
        QTRY_COMPARE(updater.state(), "staged");
        QCOMPARE(restart.count(), 0);
        updater.restart();
        QTRY_COMPARE(updater.state(), "error");
        QCOMPARE(restart.count(), 0);
    }
    void portableHandoff_data() {
        QTest::addColumn<QByteArray>("mode");
        for (const auto *mode : {"portable", "portable-missing", "portable-relative",
                                 "portable-changed", "portable-changed-kind"})
            QTest::newRow(mode) << QByteArray(mode);
    }
    void portableHandoff() {
        QFETCH(QByteArray, mode);
        qputenv("SPORTS_FAKE_UPDATE", mode);
        FolderReceiver receiver;
        QDesktopServices::setUrlHandler("file", &receiver, "capture");
        const auto cleanup = qScopeGuard([] { QDesktopServices::unsetUrlHandler("file"); });
        QVERIFY(QDir().mkdir(QStringLiteral("Montréal #1")));
        QVERIFY(QDir::setCurrent(QStringLiteral("Montréal #1")));
        AppUpdater updater(helper, preferences, true);
        QSignalSpy restart(&updater, &AppUpdater::restartRequested);
        QTRY_COMPARE(updater.state(), "idle");
        updater.check();
        QTRY_COMPARE(updater.state(), "available");
        updater.download();
        QTRY_COMPARE(updater.state(), "staged");
        QVERIFY(receiver.opened.isEmpty());
        updater.openRelease();
        updater.openRelease(); // ignore another click during the worker round trip
        QTRY_VERIFY(!updater.busy());
        QCOMPARE(calls(), "status \ncheck \ndownload 1.2.0\nverify 1.2.0\n");
        QCOMPARE(restart.count(), 0);
        QCOMPARE(updater.installKind(), "portable");
        if (mode == "portable") {
            QCOMPARE(updater.state(), "staged");
            QCOMPARE(receiver.opened, QList<QUrl>{QUrl::fromLocalFile(QDir::currentPath())});
        } else {
            QCOMPARE(updater.state(), "error");
            QVERIFY(receiver.opened.isEmpty());
        }
    }
    void portableHasNoRestart() {
        qputenv("SPORTS_FAKE_UPDATE", "portable");
        AppUpdater updater(helper, preferences, true);
        QSignalSpy restart(&updater, &AppUpdater::restartRequested);
        QTRY_VERIFY(!updater.busy());
        QCOMPARE(updater.installKind(), "portable");
        updater.check();
        QTRY_COMPARE(updater.state(), "available");
        updater.download();
        QTRY_COMPARE(updater.state(), "staged");
        updater.restart();
        QVERIFY(!updater.busy());
        QCOMPARE(restart.count(), 0);
        QCOMPARE(calls(), "status \ncheck \ndownload 1.2.0\n");
    }
    void packageManagerOnly() {
        qputenv("SPORTS_FAKE_UPDATE", "external");
        AppUpdater updater(helper, preferences, true);
        QTRY_VERIFY(!updater.busy());
        QCOMPARE(updater.installKind(), "external");
        updater.check();
        updater.download();
        updater.restart();
        QVERIFY(!updater.busy());
        QCOMPARE(calls(), "status \n");
    }
};

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    if (app.arguments().value(1) == "--app-update")
        return worker(app.arguments());
    UpdaterTests tests;
    return QTest::qExec(&tests, argc, argv);
}
#include "updater.moc"

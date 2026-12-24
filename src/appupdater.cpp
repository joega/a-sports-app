#include "appupdater.h"
#include "sports_build.h"
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QUrl>

QString AppUpdater::revision() const { return QStringLiteral(SPORTS_REVISION); }

AppUpdater::AppUpdater(const QString &helper, const QString &settingsFile, bool configured)
    : executable(helper), trusted(configured), prefs(settingsFile, QSettings::IniFormat) {
    if (!trusted) {
        phase = "unconfigured";
        return;
    }
    autoCheck = prefs.value("daily", false).toBool();
    daily.setSingleShot(true);
    deadline.setSingleShot(true);
    connect(&deadline, &QTimer::timeout, &worker, &QProcess::kill);
    connect(&daily, &QTimer::timeout, this, &AppUpdater::check);
    connect(&worker, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        finish(status == QProcess::NormalExit && code == 0);
    });
    connect(&worker, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
    worker.setStandardErrorFile(QProcess::nullDevice());
    run("status", "checking", tr("Checking this installation…"));
}

AppUpdater::~AppUpdater() {
    worker.disconnect(this);
    if (worker.state() != QProcess::NotRunning) {
        worker.kill();
        worker.waitForFinished(2000);
    }
}

void AppUpdater::show(const QString &next, const QString &info) {
    phase = next;
    description = info;
    emit changed();
}

void AppUpdater::setAutomatic(bool enabled) {
    if (!trusted || kind == "external" || autoCheck == enabled)
        return;
    prefs.setValue("daily", enabled);
    prefs.sync();
    autoCheck = enabled && prefs.status() == QSettings::NoError;
    if (prefs.status() != QSettings::NoError)
        description = tr("Could not save the update preference. Check folder permissions.");
    schedule();
    emit changed();
}

void AppUpdater::schedule() {
    daily.stop();
    if (!autoCheck || !trusted || kind == "external" || busy() || phase == "staged")
        return;
    // Reuse A Weather App's 24-hour cadence across restarts. Recover from
    // clock changes without issuing catch-up requests.
    const auto now = QDateTime::currentSecsSinceEpoch();
    const auto last = prefs.value("checked", 0).toLongLong();
    const qint64 delay = last > 0 && last <= now ? qMax<qint64>(0, 86400 - (now - last)) : 0;
    daily.start(int(delay * 1000) + 1000);
}

void AppUpdater::check() {
    if (!trusted || busy() || phase == "staged" || kind == "external")
        return;
    prefs.setValue("checked", QDateTime::currentSecsSinceEpoch());
    prefs.sync();
    offered.clear();
    run("check", "checking", tr("Checking for a signed release…"));
}

void AppUpdater::download() {
    if (trusted && !busy() && phase == "available" && kind != "external")
        run("download", "downloading", tr("Downloading and verifying the app and recorder…"));
}

void AppUpdater::restart() {
    if (trusted && !busy() && phase == "staged" && kind == "managed")
        run("verify", "restarting", tr("Verifying the download before restarting…"));
}

void AppUpdater::defer(const QString &reason) {
    show("staged", reason);
}

void AppUpdater::openRelease() {
    if (!trusted || busy() || kind != "portable" || offered.isEmpty())
        return;
    if (phase == "staged")
        run("reveal", "checking", tr("Verifying the download…"));
    else if (phase == "available")
        QDesktopServices::openUrl(QUrl("https://github.com/joega/a-sports-app/releases/tag/v" + offered));
}

void AppUpdater::run(const QString &action, const QString &next, const QString &info) {
    daily.stop();
    operation = action;
    show(next, info);
    deadline.start(action == "download" ? 345000 : 60000);
    worker.start(executable, {"--app-update", action == "reveal" ? QString("verify") : action, offered, QString()});
}

void AppUpdater::finish(bool ok) {
    if (operation.isEmpty())
        return;
    deadline.stop();
    const auto action = operation;
    operation.clear();
    const auto data = worker.readAllStandardOutput();
    const auto reply = ok && data.size() <= 8192 ? QJsonDocument::fromJson(data).object() : QJsonObject{};
    const auto answer = reply["state"].toString();
    const auto type = reply["kind"].toString();
    const auto release = reply["version"].toString();
    static const QRegularExpression stable(R"(^[0-9]{1,10}\.[0-9]{1,10}\.[0-9]{1,10}$)");
    const bool validKind = (type == "managed" || type == "portable" || type == "external")
        && (action != "reveal" || type == "portable");
    const auto folder = reply["folder"].toString();
    if (validKind)
        kind = type;
    if (answer == "unconfigured") {
        trusted = autoCheck = false;
        show("unconfigured", {});
    } else if (validKind && answer == "idle" && (action == "status" || type == "external")) {
        show("idle", tr("Choose Check now to look for a new version."));
    } else if (validKind && answer == "current") {
        show("current", tr("You have the latest version."));
    } else if (validKind && answer == "missing") {
        show("error", tr("The latest release has no package for this platform."));
    } else if (validKind && answer == "available" && stable.match(release).hasMatch()) {
        offered = release;
        show("available", action == "download" ? tr("The release changed. Review the new version before downloading.")
                                              : tr("A signed update is available."));
    } else if (validKind && answer == "staged" && stable.match(release).hasMatch()
               && (action == "status" || release == offered) && QDir::isAbsolutePath(folder)
               && !folder.startsWith(':') && (action != "reveal" || QDir(folder).exists())) {
        offered = release;
        if (action == "verify" && kind == "managed") {
            show("restarting", tr("Checking that it’s safe to restart…"));
            emit restartRequested();
            return;
        }
        show("staged", kind == "managed" ? tr("Update verified. Your previous version will be kept for rollback.")
                                         : tr("Update verified. Open the download folder to install the package manually."));
        if (action == "reveal" && !QDesktopServices::openUrl(QUrl::fromLocalFile(folder)))
            show("staged", tr("Could not open the download folder. Try Show download again."));
    } else {
        offered.clear();
        show("error", action == "check" ? tr("Could not verify a release. Check your connection and try again.")
                                        : tr("Could not verify the update. Check again to retry."));
    }
    schedule();
}

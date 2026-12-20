#include "importservice.h"
#include <QCoreApplication>
#include <QJsonDocument>
#include "migration.h"
#include <QDir>
#include <QFile>

ImportService::ImportService(QString workspace, QString program)
    : root(workspace), executable(program.isEmpty() ? QCoreApplication::applicationFilePath() : program) {
    connect(&worker, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        finish(code == 0 && status == QProcess::NormalExit);
    });
    connect(&worker, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            finish(false);
    });
}
ImportService::~ImportService() {
    worker.disconnect(this);
    if (running)
        worker.waitForFinished(-1);
}

QVariantMap ImportService::reviewSports() const {
    return Migration::reviewSports(Migration::Paths::discover(root));
}

void ImportService::run(const QString &action, const QString &sports, const QString &radio,
                        const QString &token) {
    if (running || (action != "preview" && action != "stage"))
        return;
    if (action == "stage" &&
        (token.isEmpty() || token != latest.value("token").toString() || !latest.value("ready").toBool() ||
         sportsChoice != sports || radioChoice != radio))
        return;
    sportsChoice = sports;
    radioChoice = radio;
    // Only consult previous choices when the user first opens the importer.
    if (initial && action == "preview") {
        initial = false;
        const auto paths = Migration::Paths::discover(root);
        QDir copies(paths.imports());
        for (const auto &dir :
             copies.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks, QDir::Time)) {
            if (dir.fileName().size() != 64)
                continue;
            QFile file(dir.absoluteFilePath() + "/ready.json");
            if (!file.open(QIODevice::ReadOnly))
                continue;
            const auto prior = QJsonDocument::fromJson(file.read(8 * 1024 * 1024))
                                   .toVariant()
                                   .toMap()
                                   .value("report")
                                   .toMap();
            const QStringList choices{"desktop", "widget", "current"};
            if (choices.contains(prior["sports"].toString()) &&
                choices.contains(prior["radio"].toString())) {
                sportsChoice = prior["sports"].toString();
                radioChoice = prior["radio"].toString();
                break;
            }
        }
    }
    if (action == "preview")
        latest.clear();
    problem.clear();
    running = true;
    emit changed();
    QStringList args{"--migration", action, "--sports", sportsChoice, "--radio", radioChoice};
    if (!token.isEmpty())
        args << "--token" << token;
    if (!root.isEmpty())
        args << "--workspace" << root;
    worker.start(executable, args);
}

void ImportService::finish(bool success) {
    if (!running)
        return;
    running = false;
    const auto response =
        QJsonDocument::fromJson(success ? worker.readAllStandardOutput() : worker.readAllStandardError())
            .toVariant()
            .toMap();
    if (success && response.contains("token"))
        latest = response;
    else
        problem = response
                      .value("error",
                             tr("Could not finish the import. Check your storage and refresh the preview."))
                      .toString();
    emit changed();
}

bool ImportService::requestSwitch(const QString &action, const QString &token) {
    if (running || !actionOnExit.isEmpty() || token.isEmpty() || token != latest.value("token").toString())
        return false;
    if (action == "rollback" && latest.value("canRollback").toBool())
        tokenOnExit = latest.value("active").toString();
    else if (action == "activate" && latest.value("staged").toBool())
        tokenOnExit = token;
    else
        return false;
    actionOnExit = action;
    return true;
}

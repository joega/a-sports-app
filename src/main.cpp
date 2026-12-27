#include "sports_build.h"
#include "audio.h"
#include "appupdater.h"
#include <QJsonDocument>
#include <QJsonObject>
#include "migration.h"
#include "importservice.h"
#include "backend.h"
#include "profile.h"
#include "desktop.h"
#ifdef Q_OS_LINUX
#include "compactplacement.h"
#endif
#ifdef Q_OS_LINUX
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#endif
#include <QApplication>
#include <QCommandLineParser>
#include <QDir>
#include <QFontInfo>
#include <QFontMetrics>
#include <QIcon>
#include <QImageReader>
#include <QMessageBox>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QStandardPaths>
#include <QTimer>
#include <cstdio>
#include <memory>

namespace {
int report(const QString &message, int code = 1) {
    std::fprintf(stderr, "%s\n", qPrintable(message));
    return code;
}

bool canDecodeLogos() {
    return !QImageReader(":/assets/stations/wscr.webp").read().isNull() &&
           !QImageReader(":/assets/teams/bos.svg").read().isNull();
}

int exerciseArtwork() {
    if (!canDecodeLogos())
        return report("Check WebP and SVG decoder deployment.");

    // A missing decoder returns a transparent pixel from the real provider.
    // The backdrop then silently substitutes another scene or a gradient.
    QStringList ids;
    for (const auto &file : QDir(":/assets/scenes").entryInfoList(QDir::Files))
        ids.append(file.completeBaseName());
    ids.removeDuplicates();
    if (ids.size() < 59)
        return report(QString("Expected at least 59 bundled scenes, found %1.").arg(ids.size()));
    ScenePhotos photos;
    for (const auto &id : ids) {
        // Check the original dimensions independently from the provider.
        // The catalog tests also verify each scene's declared aspect ratio.
        QImageReader source(":/assets/scenes/" + id);
        const auto expected = source.size();
        if (expected.width() < 1200 || expected.height() < 1000)
            return report("Missing or undersized scene resource: " + id);
        const auto request = id + "/soft-dusk";
        const auto image = photos.requestImage(request, nullptr, {});
        if (image.size() != expected || photos.sample(request).size() != QSize(380, 305))
            return report("Scene or glass sample failed to decode: " + id);
    }
    std::fprintf(stdout, "Decoded %lld scenes and glass samples, WebP and SVG.\n",
                 static_cast<long long>(ids.size()));
    return 0;
}

// Exercise the actual packaged helper and its device callback. A successful
// handshake alone does not prove the audio clock or controls work.
void exerciseAudio(Audio &audio) {
    enum Step { Waiting, Running, Pausing, Stopping };
    auto *timer = new QTimer(&audio);
    QObject::connect(timer, &QTimer::timeout, &audio, [&audio, step = Waiting]() mutable {
        if (!audio.error().isEmpty()) {
            QCoreApplication::exit(report(audio.error()));
            return;
        }
        switch (step) {
        case Waiting:
            if (audio.ready() && !audio.peaks().isEmpty() && audio.durationMs() > 0) {
                step = Running;
                // Exercise a native device without broadcasting a surprise test tone.
                if (!audio.nullOutput())
                    audio.setVolume(0);
                audio.play();
            }
            break;
        case Running:
            if (audio.playing() && audio.positionMs() >= 200) {
                step = Pausing;
                audio.pause();
            }
            break;
        case Pausing:
            if (!audio.playing() && audio.positionMs() > 0) {
                step = Stopping;
                audio.stop();
            }
            break;
        case Stopping:
            if (!audio.playing() && audio.positionMs() == 0) {
                std::fprintf(stdout, "Sample decoded, played, paused and stopped (%s).\n",
                             audio.nullOutput() ? "null output" : "muted native device");
                QCoreApplication::exit(0);
            }
        }
    });
    timer->start(25);
    QTimer::singleShot(15000, &audio,
                       [] { QCoreApplication::exit(report("Audio smoke test timed out.")); });
}
} // namespace

struct PendingUpdate {
    QString version;
    QString library;
};

static QString updateWorker(const QString &operation, const PendingUpdate &pending = {}) {
    QProcess worker;
    worker.start(Audio::bundledPath(), {"--app-update", operation, pending.version, pending.library});
    // The installer owns its timeout and may be restoring a selector.
    // Never terminate it just because extraction or rollback is slow.
    if (!worker.waitForFinished(-1) || worker.exitStatus() != QProcess::NormalExit || worker.exitCode())
        return {};
    return QJsonDocument::fromJson(worker.readAllStandardOutput()).object()["state"].toString();
}

static int runWindow(QApplication &app, ImportService &migration, PendingUpdate &pending) {
    app.setApplicationName("a-sports-app");
    app.setApplicationDisplayName("A Sports App");
    app.setDesktopFileName("a-sports-app");
    app.setWindowIcon(QIcon(":/share/a-sports-app.svg"));
    QQuickStyle::setStyle("Basic");
    QCommandLineParser options;
    options.addHelpOption();
    options.addVersionOption();
    options.addOption(
        {"mode", "demo (offline), sample (local MP3) or live (scores and radio)", "mode", "demo"});
    options.addOption(
        {"view", "following, hockey, radio, compact, scores, standings or library", "name"});
    options.addOption({"capture", "Save an image of the rendered window and exit", "file"});
    options.addOption({"size", "Initial size, e.g. 1120x896", "WxH"});
    options.addOption({"widget-first", "Start live mode in the system tray without raising an existing session"});
    options.addOption({"null-output", "Use a silent test device for sample or live radio"});
    options.addOption({"audio-smoke-test", "Play briefly, pause and stop in sample mode, then exit"});
    options.addOption({"artwork-smoke-test", "Decode bundled scenes and artwork, then exit"});
    options.process(app);

    if (options.isSet("artwork-smoke-test"))
        return exerciseArtwork();

    const bool sample = options.value("mode") == "sample";
    const bool live = options.value("mode") == "live";
    const bool smoke = options.isSet("audio-smoke-test");
    const bool capture = options.isSet("capture");
    const bool widgetFirst = options.isSet("widget-first");
    if (widgetFirst && (!live || capture || options.isSet("view") || options.isSet("size")))
        return report("Use --widget-first with --mode live and no window options.", 2);
    if (!sample && !live && options.value("mode") != "demo")
        return report("Unknown mode. Choose demo, sample or live.", 2);
    if ((smoke && (!sample || capture)) || (!live && !sample && options.isSet("null-output")))
        return report(
            "Use --audio-smoke-test only with --mode sample and no capture. Demo has no audio.", 2);
    auto view = options.isSet("view") ? options.value("view") : sample ? "radio" : "following";
    if (!QStringList{"following", "hockey", "radio", "compact", "scores", "standings", "library"}
             .contains(view))
        return report("Unknown view.", 2);

    const auto paths = Migration::Paths::discover();
    QString selected;
    std::unique_ptr<Profile> original, profile;
    std::unique_ptr<Desktop> desktop;
    std::unique_ptr<Audio> audio;
    std::unique_ptr<AppUpdater> updater;
    QVariantMap properties;
    if (capture && !sample && !live)
        properties.insert("demoCapture", true);
    if (sample || live) {
        properties.insert("liveMode", live);
        // Captures and diagnostic runs have no access to personal preferences.
        if (!smoke && !capture) {
            auto path = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
            if (live && !path.isEmpty())
                path += "/live";
            profile = std::make_unique<Profile>(path);
            if (!profile->isOpen()) {
                // A login entry may race a manual launch. The activation socket
                // always raises the window, so leave the running owner alone.
                if (widgetFirst && profile->alreadyRunning())
                    return 0;
                if (live && Desktop::activateExisting(path))
                    return 0;
                return report(profile->error());
            }
            if (live) {
#ifdef SPORTS_UPDATES_CONFIGURED
                constexpr bool configured = true;
#else
                constexpr bool configured = false;
#endif
#if defined(Q_OS_LINUX)
                // The installer holds its lock during a deliberate handoff.
                // Recover only after an interruption, before reading user data.
                const auto root = QDir::homePath() + "/.local/opt/a-sports-app/";
                if (configured && !qEnvironmentVariableIsSet("SPORTS_UPDATE_ACK")
                    && QCoreApplication::applicationFilePath().startsWith(root)
                    && QFileInfo::exists(root + ".update-pending.json")) {
                    const auto result = updateWorker("recover");
                    if (result == "recovered")
                        return 76;
                    if (result != "idle")
                        return report("The interrupted update could not be recovered. Check your installation.");
                }
#endif
                updater = std::make_unique<AppUpdater>(Audio::bundledPath(), path + "/updates.ini", configured);
                properties.insert("appUpdater", QVariant::fromValue(updater.get()));
                // The original lock and activation socket remain stable across
                // switches. Only the selected profile owns settings and a DVR.
                QString problem;
                selected = Migration::active(paths, problem);
                if (!problem.isEmpty())
                    return report(problem);
                if (!selected.isEmpty()) {
                    original = std::move(profile);
                    profile = std::make_unique<Profile>(paths.profile(selected));
                    if (!profile->isOpen())
                        return report(profile->error());
                }
                if (!options.isSet("view")) {
                    view = profile->settings().value("startPage", view).toString();
                    properties.insert("initialCompact", profile->startsCompact());
                    properties.insert("welcome", selected.isEmpty() && view == "following"
                                                   && !profile->startsCompact() && profile->needsWelcome());
                }
                properties.insert("migration", QVariant::fromValue(&migration));
                desktop = std::make_unique<Desktop>();
                desktop->listenForActivation(path);
                properties.insert("desktopService", QVariant::fromValue(desktop.get()));
                // An update handoff requires a visible window for its health check.
                if ((widgetFirst || (profile->launchMode() == "tray" && !options.isSet("view")
                                     && !options.isSet("size"))) && !qEnvironmentVariableIsSet("SPORTS_UPDATE_ACK"))
                    properties.insert("startInTray", true);
#ifdef Q_OS_LINUX
                if (auto *placement = CompactPlacement::create(desktop.get()))
                    properties.insert("compactPlacement", QVariant::fromValue(placement));
#endif
            }
            properties.insert("profile", QVariant::fromValue(profile.get()));
        }
        QStringList arguments;
        if (live)
            arguments << "--live";
        if (live && profile) {
            const auto base = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
            if (!base.isEmpty())
                arguments << "--library" << paths.dvr(selected);
        }
        if (options.isSet("null-output"))
            arguments << "--null-output";
        audio = std::make_unique<Audio>(Audio::bundledPath(), arguments);
        properties.insert("audioService", QVariant::fromValue(audio.get()));
    }

    bool qmlFailed = false;
    QQmlApplicationEngine engine;
    if (capture || smoke)
        QObject::connect(&engine, &QQmlEngine::warnings, &engine, [&qmlFailed] { qmlFailed = true; });
    loadSportsWindow(engine, view, properties);
    if (engine.rootObjects().isEmpty())
        return 1;
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    if (audio && window)
        audio->watchWindow(window);
    if (updater) {
        QObject::connect(updater.get(), &AppUpdater::restartRequested, window, [&, window] {
            // A show can start while the worker verifies the staged files.
            // Recheck in the same GUI event as the quit request.
            QVariant reason;
            if (!QMetaObject::invokeMethod(window, "updateBlockReason", Q_RETURN_ARG(QVariant, reason))
                || reason.metaType().id() != QMetaType::QString || !reason.toString().isEmpty()
                || !migration.pendingAction().isEmpty() || !audio->ready()) {
                updater->defer(reason.toString().isEmpty() ? QObject::tr("Cannot confirm a safe restart.") : reason.toString());
                return;
            }
            if (!QMetaObject::invokeMethod(window, "quitApp", Q_ARG(QVariant, QVariant(true)))
                || !window->property("quitting").toBool()) {
                updater->defer(QObject::tr("Finish the current operation before restarting."));
                return;
            }
            pending = {updater->availableVersion(), paths.dvr(selected)};
        });
    }
    const auto dimensions = options.value("size").split('x');
    if (options.isSet("size")) {
        if (dimensions.size() != 2 || dimensions[0].toInt() < 1 || dimensions[1].toInt() < 1)
            return report("Size must be positive WIDTHxHEIGHT.", 2);
        window->resize(dimensions[0].toInt(), dimensions[1].toInt());
    }
    if (smoke) {
        const QFont face(window->property("typeface").toString());
        const QFontMetrics metrics(face);
        if (!window->property("sampleMode").toBool())
            return report("Audio smoke test requires sample mode.");
        if (QFontInfo(face).family().isEmpty() || !metrics.inFont('A') || !metrics.inFont(QChar(0x2013)))
            return report("Missing sample UI glyphs in " + QFontInfo(face).family());
        if (!canDecodeLogos())
            return report("Check WebP and SVG decoder deployment.");
        exerciseAudio(*audio);
    }
#ifdef Q_OS_LINUX
    if (live && profile && audio && qgetenv("SPORTS_UPDATE_ACK") == "3") {
        qunsetenv("SPORTS_UPDATE_ACK");
        auto *probe = new QTimer(window);
        QObject::connect(probe, &QTimer::timeout, window, [probe, &audio, window] {
            if (!window->isVisible() || !audio->ready() || !audio->library().value("available").toBool())
                return;
            probe->stop();
            constexpr char reply[] = "ready " SPORTS_VERSION "\n";
            const auto written = ::write(3, reply, sizeof(reply) - 1);
            ::close(3);
            if (written != sizeof(reply) - 1)
                QCoreApplication::exit(1);
        });
        probe->start(250);
    }
#endif
    if (audio)
        audio->retry();
    if (capture) {
        auto captureWindow = [&] {
            QTimer::singleShot(live ? 5000 : 650, &app, [&] {
                app.exit(window->grabWindow().save(options.value("capture")) ? 0 : 2);
            });
        };
        if (!audio || audio->ready() || !audio->error().isEmpty())
            captureWindow();
        else
            QObject::connect(audio.get(), &Audio::readyChanged, &app, captureWindow,
                             Qt::SingleShotConnection);
    }
    const int result = app.exec();
    if (result == 0 && profile && profile->restored())
        return 77;
    return qmlFailed ? report("QML warnings during diagnostic run.", 3) : result;
}

int main(int argc, char **argv) {
    QCoreApplication::setApplicationVersion(SPORTS_DISPLAY_VERSION);
    // Package verification also runs without a display or GUI platform plugin.
    if (argc == 2 && (QByteArray(argv[1]) == "--version" || QByteArray(argv[1]) == "-v")) {
        std::puts("a-sports-app " SPORTS_BUILD_ID);
        return 0;
    }
    if (argc > 1 && QByteArray(argv[1]) == "--migration") {
        QCoreApplication command(argc, argv);
        command.setApplicationName("a-sports-app");
        return Migration::command(command.arguments());
    }
#ifdef Q_OS_LINUX
    // Only the upgrade child receives this private acknowledgement pipe.
    // Do not pass it on to audio processes or profile restarts.
    struct stat descriptor {};
    if (qgetenv("SPORTS_UPDATE_ACK") == "3" && fstat(3, &descriptor) == 0 && S_ISFIFO(descriptor.st_mode))
        fcntl(3, F_SETFD, FD_CLOEXEC);
    else
        qunsetenv("SPORTS_UPDATE_ACK");
#endif
    QApplication app(argc, argv);
    ImportService migration;
    PendingUpdate pending;
    int result = runWindow(app, migration, pending);
    // The window, audio helper and profile locks have all been released.
    if (result == 76 && QProcess::startDetached(QDir::homePath() + "/.local/opt/a-sports-app/current/AppRun",
                                                {"--mode", "live"}))
        return 0;
    if (result == 0 && !pending.version.isEmpty()) {
        const auto outcome = updateWorker("apply", pending);
        if (outcome == "started")
            return 0;
        if (outcome == "restored" || outcome == "deferred") {
            const auto message = outcome == "deferred" ? "The recorder is busy. The update can wait."
                                                       : "The update failed. The previous installation is still active.";
            if (QProcess::startDetached(QDir::homePath() + "/.local/bin/a-sports-app", {"--mode", "live"})) {
                QMessageBox::warning(nullptr, "Update postponed", message);
                return 0;
            }
        }
        QMessageBox::warning(nullptr, "Update incomplete", "Cannot confirm which installation is active. Check the installation before reopening.");
        return 1;
    }
    if (result != 77 && (result != 0 || migration.pendingAction().isEmpty()))
        return result;
    // QML, the live helper and both profile locks have been released.
    if (result != 77) {
        const auto reply = Migration::run(Migration::Paths::discover(), migration.pendingAction(),
                                          {}, {}, migration.pendingToken());
        if (reply.contains("error"))
            QMessageBox::warning(nullptr, "Profile unchanged", reply["error"].toString());
    }
#if defined(Q_OS_LINUX)
    // AppRun must keep its mount (or temporary extraction) alive across a
    // profile switch. A detached process could lose its plugins and helper.
    if (qEnvironmentVariableIsSet("SPORTS_APPRUN_RESTART"))
        return 75;
#endif
    if (!QProcess::startDetached(QCoreApplication::applicationFilePath(), {"--mode", "live"}))
        return report("Please reopen A Sports App to load your selected profile.");
    return 0;
}

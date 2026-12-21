#include "migration.h"
#include "audio.h"
#include "profile.h"
#include "radioimport.h"
#include "sportimport.h"
#include "stations.h"
#include <QCommandLineParser>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLockFile>
#include <QProcess>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QTemporaryDir>
#include <algorithm>
#include <cstdio>

namespace Migration {
Paths Paths::discover(const QString &workspace) {
    if (!workspace.isEmpty()) {
        const QString base = QDir::cleanPath(workspace), legacy = base + "/legacy/";
        return {base + "/config",
                base + "/data",
                legacy + "sportray-desktop/profile.json",
                legacy + "sportray-widget/sportray.json",
                legacy + "yakker-desktop",
                legacy + "yakker-widget",
                legacy + "yakker-widget/shell.json",
                legacy + "yakker-widget/stations.json"};
    }
    const auto data = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
    const auto sibling = QFileInfo(data).absolutePath();
    auto config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation);
    auto yakker = sibling;
#ifdef Q_OS_MACOS
    yakker = QDir::homePath() + "/Library/Application Support";
#endif
    return {QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation),
            data,
            sibling + "/Sportray Desktop Prototype/profile.json",
            QDir::homePath() + "/.local/state/omarchy/settings/sportray.json",
            yakker + "/yakker-go",
            yakker + "/yakker",
            config + "/omarchy/shell.json",
            config + "/yakker/stations.json"};
}

namespace {
using Map = QVariantMap;
using List = QVariantList;
constexpr qint64 MiB = 1024 * 1024;
const auto privateFile = QFileDevice::ReadOwner | QFileDevice::WriteOwner;
const QStringList priorities{"desktop", "widget", "current"};
void require(bool ok, const QString &why) {
    if (!ok)
        throw why;
}
bool validId(const QString &id) {
    static const QRegularExpression pattern("\\A[a-f0-9]{64}\\z");
    return pattern.match(id).hasMatch();
}
QString hash(const QByteArray &bytes) {
    return QString::fromLatin1(QCryptographicHash::hash(bytes, QCryptographicHash::Sha256).toHex());
}
QByteArray json(const Map &map) { return QJsonDocument::fromVariant(map).toJson(QJsonDocument::Compact); }
QByteArray read(const QString &path, qint64 limit = 8 * MiB) {
    QFileInfo info(path);
    require(!info.isSymLink(), "A metadata file is a symbolic link. Use a regular file.");
    if (!info.exists())
        return {};
    QFile file(path);
    require(info.isFile() && info.size() <= limit && file.open(QIODevice::ReadOnly),
            "Unreadable or oversized metadata in " + info.fileName() + ".");
    const auto bytes = file.read(limit + 1);
    require(!bytes.isEmpty() && bytes.size() <= limit && file.atEnd() &&
                file.error() == QFileDevice::NoError,
            "Incomplete metadata in " + info.fileName() + ".");
    return bytes;
}
void folder(const QString &path) {
    require(!QFileInfo(path).isSymLink() && (QDir(path).exists() || QDir().mkpath(path))
#ifndef Q_OS_WIN
                && QFile::setPermissions(path, privateFile | QFileDevice::ExeOwner)
#endif
                ,
            "Could not create a private import directory.");
}
void write(const QString &path, const QByteArray &bytes) {
    QSaveFile file(path);
    require(file.open(QIODevice::WriteOnly)
#ifndef Q_OS_WIN
                && file.setPermissions(privateFile)
#endif
                && file.write(bytes) == bytes.size() && file.commit(),
            "Could not save a private import file.");
}
Map object(const QByteArray &bytes) {
    const auto doc = QJsonDocument::fromJson(bytes);
    require(doc.isObject(), "Invalid import metadata.");
    return doc.object().toVariantMap();
}
Map selection(const Paths &paths) {
    require(!paths.data.isEmpty() && !paths.config.isEmpty() && !QFileInfo(paths.imports()).isSymLink(),
            "Application storage is unavailable.");
    const auto b = read(paths.imports() + "/selection.json", 4096);
    if (b.isEmpty())
        return {};
    const auto s = object(b);
    require(s.value("version").toInt() == 1 && s.contains("current") && s.contains("previous"),
            "Invalid profile selection.");
    for (const auto &key : {"current", "previous"}) {
        const QString id = s.value(key).toString();
        require(s.value(key).typeId() == QMetaType::QString && (id.isEmpty() || validId(id)),
                "Invalid profile selection.");
        if (!id.isEmpty()) {
            const auto dir = paths.snapshot(id);
            require(!QFileInfo(dir).isSymLink() && QFileInfo::exists(dir + "/ready.json") &&
                        QFileInfo::exists(dir + "/profile/profile.json") &&
                        QFileInfo::exists(dir + "/dvr/recordings.json"),
                    "An imported profile is incomplete. Its files were left untouched.");
        }
    }
    return s;
}

// Called only by a headless worker. Preview and verification never run a
// scheduler, and the UI never receives custom addresses or filesystem paths.
Map helper(const QStringList &dirs, const QString &action = "preview", Map request = {}) {
    QProcess child;
    child.setStandardErrorFile(QProcess::nullDevice());
    child.start(Audio::bundledPath(), {"--migration"});
    require(child.waitForStarted(), "Install the matching audio helper to import a library.");
    request["dirs"] = dirs;
    request["action"] = action;
    const auto data = json(request);
    require(data.size() < 65536 && child.write(data) == data.size(), "Could not send the library request.");
    child.closeWriteChannel();
    require(
        child.waitForFinished(-1) && child.exitStatus() == QProcess::NormalExit && child.exitCode() == 0,
        action == "preview"
            ? "Cannot read a DVR index. Finish any recordings or recovery and check the source files."
            : "Library verification failed. Check for changed or unreadable files and available space.");
    const auto reply = object(child.readAllStandardOutput());
    require(validId(reply.value("combined").toMap().value("digest").toString()) &&
                reply.value("sources").toList().size() == dirs.size(),
            "Incompatible library report.");
    return reply;
}
QStringList order(const QString &winner) {
    require(priorities.contains(winner), "Choose desktop, widget or current.");
    auto names = priorities;
    names.removeOne(winner);
    names.prepend(winner);
    return names;
}
QString settingDetail(const QString &key, const QVariant &value) {
    static const QMap<QString, QString> names{{"enabledLeagues", "Leagues"},
                                              {"startAlerts", "Game-start alerts"},
                                              {"closeAlerts", "Close-game alerts"},
                                              {"reminders", "Pregame reminders"},
                                              {"tickerPosition", "Ticker position"},
                                              {"tickerSpeed", "Ticker speed"},
                                              {"scoreAlerts", "Score alerts"},
                                              {"finalAlerts", "Final alerts"},
                                              {"showOdds", "Show odds"},
                                              {"ticker", "Ticker"},
                                              {"tickerPaused", "Pause ticker"},
                                              {"background", "Background mode"},
                                              {"motion", "Motion"},
                                              {"spoilerMode", "Spoiler protection"},
                                              {"rewindMinutes", "Rewind minutes"},
                                              {"recordMinutes", "Default recording minutes"},
                                              {"reminderMinutes", "Reminder minutes"},
                                              {"volume", "Volume"},
                                              {"stationId", "Selected station"},
                                              {"quietHours", "Quiet hours"},
                                              {"quietStart", "Quiet hours start"},
                                              {"quietEnd", "Quiet hours end"}};
    QString description;
    if (key == "enabledLeagues")
        description = value.toStringList().join(", ").toUpper();
    else if (key == "volume")
        description = QString::number(qRound(value.toDouble() * 100)) + "%";
    else if (key == "quietStart" || key == "quietEnd")
        description = QTime(value.toInt() / 60, value.toInt() % 60).toString("HH:mm");
    else if (value.metaType().id() == QMetaType::Bool)
        description = value.toBool() ? "on" : "off";
    else
        description = value.toString();
    return names.value(key, key) + " · " + (description.isEmpty() ? "none" : description);
}

struct Input {
    QString name;
    Map settings;
    List stations;
    QString dvr;
    Map library;
    bool present = false;
};
struct Plan {
    Map report, settings;
    List stations;
    QMap<QString, QByteArray> metadata;
    QStringList dirs;
    QString libraryDigest, baseDigest;
    QMap<QString, Input> inputs;
    QStringList conflicts, warnings;
    int duplicates = 0;
    QByteArray load(const QString &id, const QString &file, const QString &path, int max = 8 * MiB) {
        auto bytes = read(path, max);
        if (file == "shell.json" && !bytes.isEmpty()) {
            require(QJsonDocument::fromJson(bytes).isObject(), "Invalid widget settings.");
            bytes = RadioImport::widgetBackup(bytes);
        }
        if (!bytes.isEmpty()) {
            metadata[id + "/" + file] = bytes;
            inputs[id].present = true;
        }
        return bytes;
    }
    void collect(const Paths &p, const QString &current) {
        QString error;
        auto &app = inputs["current"];
        app.name = "A Sports App";
        const QString base = p.profile(current);
        auto bytes = load("current", "profile.json", base + "/profile.json", Profile::maxFileBytes);
        if (!bytes.isEmpty()) {
            auto profile = object(bytes);
            app.settings = profile["settings"].toMap();
            require(profile.size() == 2 && profile["version"].toInt() == 1 &&
                        profile["settings"].typeId() == QMetaType::QVariantMap &&
                        Profile::validSettings(app.settings),
                    "Invalid current preferences.");
            // Older profiles used zero as the off switch. Preserve that choice
            // when current preferences outrank an incoming reminder setting.
            if (app.settings.contains("reminderMinutes") && !app.settings.contains("reminders"))
                app.settings["reminders"] = app.settings.value("reminderMinutes").toInt() != 0;
        }
        bytes = load("current", "stations.json", base + "/stations.json", Stations::maxFileBytes);
        if (!bytes.isEmpty()) {
            const auto data = QJsonDocument::fromJson(bytes);
            require(data.isArray(), "Invalid current station file.");
            app.stations = data.array().toVariantList();
        }
        for (bool widget : {false, true}) {
            const QString kind = widget ? "widget" : "desktop";
            const QString sport = "sportray-" + kind, radio = "yakker-" + kind;
            auto &s = inputs[sport];
            s.name = widget ? "Sportray widget" : "Sportray desktop";
            bytes = load(sport, widget ? "sportray.json" : "profile.json",
                         widget ? p.sportsWidget : p.sportsDesktop);
            if (!bytes.isEmpty()) {
                s.settings = SportImport::convert(bytes, widget, warnings, error);
                require(error.isEmpty(), s.name + " · " + error);
            }
            auto &r = inputs[radio];
            r.name = widget ? "Yakker widget" : "Yakker desktop";
            auto radioFile = [&](QString file, QString path) {
                auto b = load(radio, file, path, 4 * MiB);
                if (b.isEmpty())
                    return;
                const auto result = RadioImport::convert(b, widget, warnings, error);
                require(error.isEmpty(), r.name + " · " + error);
                r.settings.insert(result.value("settings").toMap());
                r.stations += result.value("stations").toList();
            };
            if (widget) {
                radioFile("shell.json", p.shell);
                radioFile("stations.json", p.stations);
            } else
                radioFile("desktop.json", p.radioDesktop + "/desktop.json");
        }
        for (auto id : QStringList{"current", "yakker-desktop", "yakker-widget"}) {
            const auto dir = id == "current"          ? p.dvr(current)
                             : id == "yakker-desktop" ? p.radioDesktop
                                                      : p.radioWidget;
            for (auto file : QStringList{"recordings.json", "library.json"})
                if (!load(id, file, dir + "/" + file).isEmpty())
                    inputs[id].dvr = QDir::toNativeSeparators(dir);
        }
    }

    void merge(const QStringList &ids, bool radio) {
        QSet<QString> seen, custom;
        for (const auto &id : ids) {
            const auto &input = inputs[id];
            for (const auto &entry : input.stations) {
                if (!radio)
                    break;
                const auto row = entry.toMap();
                const auto key = row["id"].toString();
                require(Stations::validEntry(row), "Invalid custom station.");
                if (custom.contains(key)) {
                    auto same = std::find_if(stations.cbegin(), stations.cend(),
                                             [&](auto v) { return v.toMap()["id"] == key; });
                    if (*same == entry)
                        ++duplicates;
                    else
                        conflicts << "Station " + key;
                } else {
                    stations.append(entry);
                    custom.insert(key);
                }
            }
            for (auto it = input.settings.cbegin(); it != input.settings.cend(); ++it) {
                const auto key = it.key();
                const auto value = it.value();
                // Only the winning radio source can supply the pre-mute level.
                if (key == "unmuteVolume")
                    continue;
                if (radio && key == "volume" && !seen.contains(key) && input.settings.contains("unmuteVolume"))
                    settings["unmuteVolume"] = input.settings.value("unmuteVolume");
                const bool station =
                    QStringList{"stationId", "favoriteStations", "rewindMinutes", "recordMinutes", "volume"}.contains(key);
                if (station != radio && key != "background")
                    continue;
                if (key == "background" && radio && id == "current" && settings.contains(key))
                    continue;
                if (key == "alerts" || key == "alertHistory")
                    continue;
                if (key == "favoriteStations" || key == "favoriteTeams" || key == "followedLeagues") {
                    auto next = settings[key].toStringList();
                    for (auto item : value.toStringList()) {
                        if (next.contains(item))
                            ++duplicates;
                        else
                            next << item;
                    }
                    settings[key] = next;
                } else if (key == "teamAlerts") {
                    auto teams = settings[key].toMap();
                    const auto incoming = value.toMap();
                    for (auto team = incoming.cbegin(); team != incoming.cend(); ++team) {
                        if (!teams.contains(team.key()))
                            teams.insert(team.key(), team.value());
                        else if (teams.value(team.key()) != team.value())
                            conflicts << "Team alerts " + team.key();
                        else
                            ++duplicates;
                    }
                    settings[key] = teams;
                } else if (key == "watchedGames") {
                    auto watches = settings[key].toMap();
                    const auto incoming = value.toMap();
                    for (auto w = incoming.cbegin(); w != incoming.cend(); ++w) {
                        if (w.value().toLongLong() <= QDateTime::currentMSecsSinceEpoch())
                            continue;
                        if (watches.contains(w.key())) {
                            if (watches[w.key()] == w.value())
                                ++duplicates;
                            else
                                conflicts << "Watch " + w.key();
                        } else
                            watches.insert(w.key(), w.value());
                    }
                    settings[key] = watches;
                } else if (seen.contains(key) || (key == "background" && settings.contains(key))) {
                    if (settings[key] != value)
                        conflicts << settingDetail(key, settings[key]);
                } else
                    settings[key] = value;
                seen.insert(key);
            }
        }
    }
};

QString profileDigest(const QString &profile, const QString &dvrDigest) {
    return hash(json({{"profile", hash(read(profile + "/profile.json", Profile::maxFileBytes))},
                      {"stations", hash(read(profile + "/stations.json", Stations::maxFileBytes))},
                      {"dvr", dvrDigest}}));
}
QString manifestDigest(const QString &root, const QByteArray &raw) {
    const auto manifest = read(root + "/backup/audio/manifest.json", 64 * MiB);
    require(!manifest.isEmpty(), "The audio backup manifest is missing.");
    return hash(raw + manifest);
}
QString backupDigest(const QString &root) {
    const auto raw = read(root + "/backup/metadata.json");
    const auto metadata = object(raw);
    static const QRegularExpression safeKey(
        R"(^(current|yakker-desktop|yakker-widget|sportray-desktop|sportray-widget)/(profile|stations|desktop|shell|sportray|recordings|library)\.json$)");
    for (auto i = metadata.cbegin(); i != metadata.cend(); ++i) {
        require(safeKey.match(i.key()).hasMatch() &&
                    hash(read(root + "/backup/metadata/" + i.key())) == i.value().toString(),
                "An original metadata backup is missing or changed.");
    }
    return manifestDigest(root, raw);
}
Map readyMarker(const Paths &p, const QString &id) {
    require(validId(id), "Choose a staged copy.");
    const auto root = p.snapshot(id);
    require(!QFileInfo(root).isSymLink(), "Invalid staged directory.");
    auto marker = object(read(root + "/ready.json"));
    require(marker["token"] == id && marker["version"].toInt() == 1,
            "This copy has not finished verification.");
    return marker;
}
Map verify(const Paths &p, const QString &id) {
    const auto marker = readyMarker(p, id);
    const auto root = p.snapshot(id);
    const auto backup = backupDigest(root);
    require(marker.value("backupDigest").toString() == backup, "The backup manifest has changed.");
    const auto report = helper({QDir::toNativeSeparators(p.dvr(id))}, "verify",
                               {{"backup", QDir::toNativeSeparators(root + "/backup/audio")}})["combined"]
                            .toMap();
    const auto digest = profileDigest(p.profile(id), report["digest"].toString());
    require(digest == marker["digest"],
            "The staged profile has changed since verification. Create a new preview.");
    return marker;
}
Plan inspect(const Paths &p, const QString &sports, const QString &radio) {
    const auto selected = selection(p);
    const QString current = selected.value("current").toString();
    Plan plan;
    plan.collect(p, current);
    QStringList sportIds, radioIds, libs;
    for (const auto &name : order(sports))
        sportIds << (name == "current" ? name : "sportray-" + name);
    for (const auto &name : order(radio)) {
        const auto key = name == "current" ? name : "yakker-" + name;
        radioIds << key;
        if (!plan.inputs[key].dvr.isEmpty()) {
            plan.dirs << plan.inputs[key].dvr;
            libs << key;
        }
    }
    plan.merge(sportIds, false);
    plan.merge(radioIds, true);
    plan.settings["alerts"] = false;
    const auto dvr = helper(plan.dirs);
    const auto reports = dvr.value("sources").toList();
    const auto combined = dvr.value("combined").toMap();
    for (int i = 0; i < libs.size(); ++i)
        plan.inputs[libs[i]].library = reports[i].toMap();
    plan.libraryDigest = combined.value("digest").toString();
    plan.duplicates += combined.value("duplicates").toInt();
    plan.conflicts += combined.value("conflictIds").toStringList();
    plan.conflicts.removeDuplicates();
    const auto missing = combined.value("unavailableIds").toStringList();
    for (const auto &id : missing)
        plan.warnings << "Locate the original audio for " + id +
                             " before switching, or reconnect it in Library.";
    bool legacy = false;
    List rows;
    for (const auto &id :
         QStringList{"sportray-desktop", "sportray-widget", "yakker-desktop", "yakker-widget", "current"}) {
        const auto &entry = plan.inputs[id];
        if (id != "current" && entry.present)
            legacy = true;
        Map row{{"id", id},
                {"name", entry.name},
                {"present", entry.present},
                {"teams", entry.settings["favoriteTeams"].toStringList().size()},
                {"favorites", entry.settings["favoriteStations"].toStringList().size()},
                {"watches", entry.settings["watchedGames"].toMap().size()},
                {"stations", entry.stations.size()}};
        for (auto key : {"recordings", "clips", "schedules", "bookmarks", "unavailable"})
            row[key] = entry.library.value(key).toInt();
        rows.append(row);
    }
    if (!legacy)
        plan.warnings << "No supported Yakker or Sportray files found.";
    const auto stationBytes = QJsonDocument::fromVariant(plan.stations).toJson();
    const bool fits = plan.stations.size() <= Stations::maxCustomStations &&
                      stationBytes.size() <= Stations::maxFileBytes &&
                      Profile::validSettings(plan.settings);
    if (!fits)
        plan.warnings << "Merged preferences exceed the app limits. Reduce duplicates or active watches "
                         "before copying.";
    const auto &app = plan.inputs["current"];
    plan.baseDigest = profileDigest(p.profile(current), app.library.value("digest").toString());
    Map signatures;
    qint64 required =
        combined.value("bytes").toLongLong() + combined.value("backupBytes").toLongLong() + MiB;
    for (auto i = plan.metadata.cbegin(); i != plan.metadata.cend(); ++i) {
        required += 2 * i.value().size();
        // The recorder checkpoints its cursor even when the content is unchanged.
        if (!i.key().endsWith("/recordings.json") && !i.key().endsWith("/library.json"))
            signatures[i.key()] = hash(i.value());
    }
    if (!selected.isEmpty())
        signatures["selection"] = hash(json(selected));
    const auto token = hash(json({{"v", 1},
                                  {"sources", signatures},
                                  {"sports", sports},
                                  {"radio", radio},
                                  {"current", current},
                                  {"dvr", plan.libraryDigest},
                                  {"settings", plan.settings},
                                  {"stations", plan.stations}}));
    auto existing = p.data;
    while (!QDir(existing).exists()) {
        auto parent = QFileInfo(existing).absolutePath();
        require(parent != existing, "Cannot find storage for the copy.");
        existing = parent;
    }
    const auto free = QStorageInfo(existing).bytesAvailable();
    const bool cached = QFileInfo::exists(p.snapshot(token) + "/ready.json");
    if (free < required && !cached)
        plan.warnings << "Not enough free space for independent audio and working copies.";
    plan.report = {{"sources", rows},
                   {"duplicates", plan.duplicates},
                   {"conflicts", plan.conflicts},
                   {"unavailable", combined.value("unavailable").toInt()},
                   {"requiredBytes", required},
                   {"freeBytes", free},
                   {"warnings", plan.warnings},
                   {"active", current},
                   {"canRollback", !current.isEmpty() && selected.contains("previous")},
                   {"token", token},
                   {"staged", false},
                   {"reusable", cached},
                   {"ready", legacy && fits && (cached || free >= required)},
                   {"sports", sports},
                   {"radio", radio},
                   {"teams", plan.settings.value("favoriteTeams").toStringList().size()},
                   {"favorites", plan.settings.value("favoriteStations").toStringList().size()},
                   {"stations", plan.stations.size()},
                   {"watches", plan.settings.value("watchedGames").toMap().size()}};
    for (auto field : {"recordings", "clips", "schedules", "bookmarks", "available"})
        plan.report[field] = combined.value(field);
    return plan;
}

Map stage(const Paths &p, Plan &plan, const QString &token) {
    require(plan.report["ready"].toBool() && token == plan.report["token"].toString(),
            "Sources or options changed. Review a fresh preview.");
    const auto root = p.snapshot(token);
    if (!QFileInfo::exists(root)) {
        QTemporaryDir tmp(p.imports() + "/.copy-XXXXXX");
        require(tmp.isValid(), "Could not allocate space for the copy.");
        const auto dir = tmp.path();
        folder(dir + "/profile");
        folder(dir + "/backup");
        folder(dir + "/backup/metadata");
        Map metadataHashes;
        for (auto i = plan.metadata.cbegin(); i != plan.metadata.cend(); ++i) {
            const auto file = dir + "/backup/metadata/" + i.key();
            folder(QFileInfo(file).absolutePath());
            write(file, i.value());
            require(read(file) == i.value(), "Metadata backup verification failed.");
            metadataHashes[i.key()] = hash(i.value());
        }
        write(dir + "/backup/metadata.json", json(metadataHashes));
        write(dir + "/profile/profile.json",
              QJsonDocument::fromVariant(Map{{"version", 1}, {"settings", plan.settings}}).toJson());
        write(dir + "/profile/stations.json", QJsonDocument::fromVariant(plan.stations).toJson());
        {
            Profile profile(dir + "/profile");
            Stations stations(dir + "/profile");
            require(profile.isOpen() && stations.error().isEmpty() &&
                        json(profile.settings()) == json(plan.settings),
                    "Copied preferences could not be reopened.");
        }
        helper(plan.dirs, "stage",
               {{"stage", QDir::toNativeSeparators(dir + "/dvr")},
                {"backup", QDir::toNativeSeparators(dir + "/backup/audio")},
                {"final", QDir::toNativeSeparators(root + "/dvr")},
                {"expected", plan.libraryDigest}});
        const auto reread = inspect(p, plan.report["sports"].toString(), plan.report["radio"].toString());
        require(reread.report["token"] == token, "Sources changed while copying. Review them again.");
        // All paths in the new index refer to the final location. No reader
        // can select it until it passes a fresh decode and gets a ready marker.
        require(QDir().rename(dir, root), "Another copy already exists. Preview again.");
        tmp.setAutoRemove(false);
        try {
            const auto check =
                helper({QDir::toNativeSeparators(root + "/dvr")}, "verify")["combined"].toMap();
            for (auto field : {"recordings", "clips", "schedules", "bookmarks", "available"})
                require(check[field].toInt() == plan.report[field].toInt(),
                        "Copied library counts differ from the preview.");
            const auto digest = profileDigest(root + "/profile", check["digest"].toString());
            write(root + "/ready.json", json({{"version", 1},
                                              {"token", token},
                                              {"digest", digest},
                                              {"backupDigest", backupDigest(root)},
                                              {"baseDigest", plan.baseDigest},
                                              {"base", plan.report["active"]},
                                              {"report", plan.report}}));
        } catch (...) {
            // Preserve failed evidence without blocking a fresh attempt.
            QDir().rename(root, dir + ".failed");
            throw;
        }
    }
    verify(p, token);
    plan.report["staged"] = true;
    return plan.report;
}

Map selectProfile(const Paths &p, const QString &token, bool rollback) {
    require(validId(token), "Choose a reviewed profile.");
    const auto path = p.profile({});
    require(QDir().mkpath(path), "Cannot lock the live profile.");
    QLockFile owner(path + "/profile.json.lock");
    owner.setStaleLockTime(0);
    require(owner.tryLock(0), "Quit A Sports App before switching profiles.");
    const auto selected = selection(p);
    const QString current = selected.value("current").toString();
    // A detached login owner survives the window. Never leave it running
    // schedules behind a different active profile, even from the CLI.
    const auto requireLocal = [&](const QString &id) {
        const QFileInfo marker(p.dvr(id) + "/login-recorder.enabled");
        require(!marker.exists() && !marker.isSymLink(),
                "Turn off the login recorder in Library before switching profiles.");
    };
    requireLocal(current);
    QString target = token;
    if (rollback) {
        require(token == current && selected.contains("previous"),
                "The active profile changed. Refresh the preview.");
        target = selected.value("previous").toString();
    } else {
        const auto marker = verify(p, token);
        require(marker["base"].toString() == current, "The active profile changed. Preview again.");
        QString dvrDigest;
        if (QFileInfo::exists(p.dvr(current) + "/recordings.json"))
            dvrDigest =
                helper({QDir::toNativeSeparators(p.dvr(current))})["combined"].toMap()["digest"].toString();
        require(profileDigest(p.profile(current), dvrDigest) == marker["baseDigest"].toString(),
                "The live library or preferences changed. Review a fresh copy before switching.");
    }
    requireLocal(target);
    write(p.imports() + "/selection.json",
          json({{"version", 1}, {"current", target}, {"previous", current}}));
    return {{"active", target}, {"previous", current}};
}
} // namespace

QString active(const Paths &paths, QString &error) {
    try {
        return selection(paths).value("current").toString();
    } catch (const QString &message) {
        error = message;
        return {};
    }
}

QVariantMap reviewSports(const Paths &p) {
    Map result{{"source", QString()}, {"settings", Map{}}, {"error", QString()}};
    try {
        const auto id = selection(p).value("current").toString();
        if (id.isEmpty())
            return result;
        const auto marker = readyMarker(p, id);
        const auto report = marker.value("report").toMap();
        require(report.value("token") == id, "Invalid import report.");
        const auto root = p.snapshot(id);
        const auto backup = root + "/backup";
        require(!QFileInfo(backup).isSymLink() && !QFileInfo(backup + "/metadata").isSymLink() &&
                    !QFileInfo(backup + "/audio").isSymLink(), "Invalid backup directory.");
        // The active profile and recordings can legitimately change after activation.
        // Check the original manifests and the exact bytes we convert, without decoding audio.
        const auto raw = read(backup + "/metadata.json");
        require(manifestDigest(root, raw) == marker.value("backupDigest").toString(),
                "The backup manifest has changed.");
        const auto metadata = object(raw);
        for (const auto &choice : order(report.value("sports").toString())) {
            const bool widget = choice == "widget";
            const auto dir = choice == "current" ? choice : "sportray-" + choice;
            const auto key = dir + (widget ? "/sportray.json" : "/profile.json");
            if (!metadata.contains(key))
                continue;
            if (choice == "current")
                break;
            require(!QFileInfo(backup + "/metadata/" + dir).isSymLink(), "Invalid backup directory.");
            const auto bytes = read(backup + "/metadata/" + key);
            require(!bytes.isEmpty() && hash(bytes) == metadata.value(key).toString(),
                    "The original Sportray backup is missing or changed.");
            QStringList warnings;
            QString error;
            const auto settings = SportImport::convert(bytes, widget, warnings, error);
            require(error.isEmpty(), error);
            Map advanced;
            for (auto field : {"tickerPosition", "tickerSpeed", "startAlerts", "closeAlerts", "teamAlerts"})
                if (settings.contains(field))
                    advanced[field] = settings.value(field);
            if (settings.value("reminderMinutes").toInt() == 60)
                advanced["reminderMinutes"] = 60;
            result["source"] = widget ? "Sportray widget" : "Sportray desktop";
            result["settings"] = advanced;
            break;
        }
    } catch (const QString &error) {
        result["error"] = error;
    }
    return result;
}

QVariantMap run(const Paths &p, const QString &action, const QString &sports, const QString &radio,
                const QString &token) {
    try {
        require(!p.config.isEmpty() && !p.data.isEmpty(), "Missing storage directory.");
        if (action == "preview")
            return inspect(p, sports, radio).report;
        if (action == "verify") {
            auto report = verify(p, token)["report"].toMap();
            report["staged"] = true;
            report["verified"] = true;
            return report;
        }
        require(action == "stage" || action == "activate" || action == "rollback",
                "Unknown migration action.");
        folder(p.imports());
        QLockFile lock(p.imports() + "/import.lock");
        lock.setStaleLockTime(0);
        require(lock.tryLock(0), "Another import is already running.");
        if (action == "stage") {
            auto plan = inspect(p, sports, radio);
            return stage(p, plan, token);
        }
        return selectProfile(p, token, action == "rollback");
    } catch (const QString &error) {
        return {{"error", error}};
    }
}

int command(const QStringList &args) {
    QCommandLineParser parser;
    parser.addOptions({{"migration", "preview, stage, verify, activate or rollback", "action"},
                       {"sports", "Sportray precedence", "source", "desktop"},
                       {"radio", "Yakker precedence", "source", "desktop"},
                       {"token", "Reviewed copy ID", "id"},
                       {"workspace", "Use an isolated migration workspace", "path"}});
    parser.process(args);
    const QString workspace = parser.value("workspace");
    if (parser.isSet("workspace") && !QDir::isAbsolutePath(workspace)) {
        std::fprintf(stderr, "An absolute workspace directory is required.\n");
        return 2;
    }
    const auto result = run(Paths::discover(workspace), parser.value("migration"), parser.value("sports"),
                            parser.value("radio"), parser.value("token"));
    const auto bytes = json(result);
    const bool failed = result.contains("error");
    std::fprintf(failed ? stderr : stdout, "%s\n", bytes.constData());
    return failed ? 1 : 0;
}
} // namespace Migration

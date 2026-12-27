#include "profile.h"
#include "stations.h"
#include <QCryptographicHash>
#include <QDateTime>
#include <QTemporaryDir>
#include <utility>
#include "scenetreatment.h"
#include <QDate>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>

namespace {
constexpr int cacheLimit = 4 * 1024 * 1024;
constexpr int version = 1;

// Empty bytes mean a fresh profile. An existing empty file is a failed read,
// as are links (including dangling ones) and non-regular files such as FIFOs.
bool readProfile(const QString &path, QByteArray &bytes, int limit = Profile::maxFileBytes) {
    const QFileInfo info(path);
    if (info.isSymLink())
        return false;
    if (!info.exists()) {
        bytes.clear();
        return true;
    }
    QFile file(path);
    if (!info.isFile() || !file.open(QIODevice::ReadOnly))
        return false;
    const auto size = file.size();
    if (size <= 0 || size > limit)
        return false;
    bytes = file.read(limit + 1);
    return file.error() == QFile::NoError && bytes.size() == size;
}

bool identifier(const QString &id) {
    static const QRegularExpression pattern(QStringLiteral("\\A[A-Za-z0-9][A-Za-z0-9._:-]{0,127}\\z"));
    return pattern.match(id).hasMatch();
}

bool validDelay(QJsonValue v) {
    const int ms = v.toInt(-1);
    return ms >= 0 && ms <= 30000 && ms % 100 == 0;
}

bool validOutputs(QJsonValue v) {
    static const QRegularExpression opaque(R"(\A(?:(?:cast|sonos|airplay)-)?[a-f0-9]{32}\z)");
    if (!v.isArray() || v.toArray().size() > 12)
        return false;
    QSet<QString> seen;
    for (const auto entry : v.toArray()) {
        const auto row = entry.toObject();
        const auto id = row["id"].toString();
        const auto name = row["name"].toString();
        if (!opaque.match(id).hasMatch() || seen.contains(id) || !validDelay(row["delayMs"]) ||
            row.size() != (row.contains("paired") ? 4 : 3) ||
            (row.contains("paired") && (!id.startsWith("airplay-") || !row["paired"].isBool())) ||
            name.isEmpty() || name != name.trimmed() || name.toUtf8().size() > 128 || !name.isValidUtf16())
            return false;
        for (const auto c : name) {
            if (c.category() == QChar::Other_Control || c.category() == QChar::Other_Format ||
                c == QChar::LineSeparator || c == QChar::ParagraphSeparator)
                return false;
        }
        seen.insert(id);
    }
    return true;
}

// A profile contains preferences and opaque IDs only. Unknown IDs can become
// available again when a catalog changes. Never store URLs or audio here.
bool valid(const QJsonObject &data) {
    for (auto i = data.begin(); i != data.end(); ++i) {
        const auto key = i.key();
        const QJsonValue v = i.value();
        if (key == "rememberedOutputs") {
            if (!validOutputs(v))
                return false;
        } else if (key == "defaultDelayMs") {
            if (!validDelay(v))
                return false;
        } else if (key == "volume" || key == "unmuteVolume") {
            if (!v.isDouble() || v.toDouble() < 0 || v.toDouble() > 1 || (key == "unmuteVolume" && v.toDouble() == 0))
                return false;
        } else if (key == "startPage") {
            if (v != "following" && v != "scores" && v != "standings" && v != "radio" && v != "library")
                return false;
        } else if (key == "scoreDensity") {
            if (v != "standard" && v != "compact" && v != "comfortable")
                return false;
        } else if (key == "sceneTreatment") {
            if (!sceneTreatment(v.toString()))
                return false;
        } else if (key == "background") {
            // Preserve the original true (always) / false (exit) values.
            if (!v.isBool() && v != "busy")
                return false;
        } else if (key == "hideGameContext" || key == "omarchyAccent" || key == "highContrast" || key == "motion" || key == "spoilerMode"
                   || key == "favoriteOrder" || key == "showOdds" || key == "ticker" || key == "checkFavoriteStations"
                   || key == "alerts" || key == "scoreAlerts" || key == "finalAlerts"
                   || key == "startAlerts" || key == "closeAlerts" || key == "desktopAlerts"
                   || key == "reminders" || key == "quietHours" || key == "tickerPaused") {
            if (!v.isBool())
                return false;
        } else if (key == "recordMinutes") {
            if (v.toInt() < 1 || v.toInt() > 720)
                return false;
        } else if (key == "rewindMinutes" || key == "reminderMinutes") {
            const auto minutes = v.toInt(-1);
            if (minutes != 0 && minutes != 5 && minutes != 15 && minutes != 30
                && !(key == "reminderMinutes" && minutes == 60))
                return false;
        } else if (key == "tickerPosition") {
            if (v != "top" && v != "bottom")
                return false;
        } else if (key == "tickerSpeed") {
            if (v != "slow" && v != "normal" && v != "fast")
                return false;
        } else if (key == "snoozedUntilMs") {
            if (v.toInteger(-1) < 0 || v.toInteger(-1) > 253402300799999LL)
                return false;
        } else if (key == "teamRecordings" || key == "teamRecordSkips") {
            const bool skips = key == "teamRecordSkips";
            const auto items = v.toObject();
            static const QRegularExpression id(
                R"(\A(?:nhl|mlb|nfl|nba|college-football|mens-college-basketball|eng\.1|usa\.1):[1-9][0-9]{0,19}\z)");
            if (!v.isObject() || items.size() > (skips ? 128 : 16))
                return false;
            for (auto entry = items.begin(); entry != items.end(); ++entry) {
                if (!id.match(entry.key()).hasMatch())
                    return false;
                if (skips) {
                    const auto until = entry.value().toInteger(-1);
                    if (until <= 0 || until > 253402300799999LL)
                        return false;
                    continue;
                }
                const auto rule = entry.value().toObject();
                const int minutes = rule["durationMinutes"].toInt(-1);
                if (rule.size() != (rule.contains("autoExtend") ? 5 : 4)
                    || (rule.contains("autoExtend") && !rule["autoExtend"].isBool())
                    || !rule["allowUsual"].isBool() || minutes < 30 || minutes > 480)
                    return false;
                for (const auto name : {"preRollSeconds", "postRollSeconds"}) {
                    const int seconds = rule[name].toInt(-1);
                    if (seconds < 0 || seconds > 7200 || seconds % 60)
                        return false;
                }
            }
        } else if (key == "teamAlerts") {
            const auto teams = v.toObject();
            if (!v.isObject() || teams.size() > 512)
                return false;
            for (auto team = teams.begin(); team != teams.end(); ++team) {
                const auto options = team.value().toObject();
                if (!identifier(team.key()) || team.key().count(':') != 1 || team.key().endsWith(':')
                    || options.size() != (options.contains("reminderMinutes") ? 6 : 5))
                    return false;
                if (options.contains("reminderMinutes")) {
                    const int lead = options["reminderMinutes"].toInt(-1);
                    if (lead != 5 && lead != 15 && lead != 30 && lead != 60)
                        return false;
                }
                for (const auto name : {"startAlerts", "scoreAlerts", "finalAlerts", "closeAlerts", "reminders"})
                    if (!options[name].isBool())
                        return false;
            }
        } else if (key == "quietStart" || key == "quietEnd") {
            if (v.toInt(-1) < 0 || v.toInt(-1) >= 1440)
                return false;
        } else if (key == "gameId" || key == "stationId") {
            if (!identifier(v.toString()))
                return false;
        } else if (key == "favoriteStations" || key == "favoriteTeams" ||
                   key == "enabledLeagues" || key == "followedLeagues" || key == "protectedGames") {
            if (!v.isArray() || v.toArray().size() > 512)
                return false;
            QSet<QString> ids;
            for (const QJsonValue entry : v.toArray()) {
                const auto id = entry.toString();
                if (!identifier(id) || ids.contains(id))
                    return false;
                if ((key == "enabledLeagues" || key == "followedLeagues") &&
                    !QStringList{"nhl", "mlb", "nfl", "nba", "college-football",
                                 "mens-college-basketball", "eng.1", "usa.1"}.contains(id))
                    return false;
                ids.insert(id);
            }
        } else if (key == "alertHistory") {
            const auto history = v.toObject();
            const auto entries = history["fingerprints"];
            if (history.size() != 2 || history["schemaVersion"].toInt() != 1 ||
                !entries.isArray() || entries.toArray().size() > 128)
                return false;
            for (const QJsonValue entry : entries.toArray()) {
                const auto item = entry.toObject();
                const auto fingerprint = item["fingerprint"].toString();
                const auto seenAt = item["seenAt"].toInteger(-1);
                if (item.size() != 2 || fingerprint.trimmed().isEmpty() || fingerprint.size() > 192 ||
                    seenAt < 0 || seenAt > 253402300799999LL)
                    return false;
                for (const QChar c : fingerprint)
                    if (c.unicode() < 32 || c.unicode() == 127)
                        return false;
            }
        } else if (key == "watchedGames") {
            // Store only a stable game ID and its UTC expiry in milliseconds.
            const auto watches = v.toObject();
            if (!v.isObject() || watches.size() > 32)
                return false;
            for (auto watch = watches.begin(); watch != watches.end(); ++watch) {
                const auto expiry = watch.value().toInteger(-1);
                if (!identifier(watch.key()) || expiry <= 0 || expiry > 253402300799999LL)
                    return false;
            }
        } else if (key == "gameStations" || key == "teamStations") {
            const auto links = v.toObject();
            if (!v.isObject() || links.size() > 512)
                return false;
            for (auto link = links.begin(); link != links.end(); ++link)
                if (!identifier(link.key()) || !identifier(link.value().toString()))
                    return false;
        } else {
            return false;
        }
    }
    return true;
}
} // namespace

bool Profile::validSettings(const QVariantMap &settings) {
    const auto data = QJsonObject::fromVariantMap(settings);
    return valid(data) &&
           QJsonDocument(QJsonObject{{"version", version}, {"settings", data}}).toJson().size() <= maxFileBytes;
}

namespace {
constexpr int keepBackups = 8;

bool writePrivate(const QString &path, const QByteArray &data) {
    QSaveFile file(path);
    file.setDirectWriteFallback(false);
    return file.open(QIODevice::WriteOnly)
#ifndef Q_OS_WIN
        && file.setPermissions(QFile::ReadOwner | QFile::WriteOwner)
#endif
        && file.write(data) == data.size() && file.commit();
}

// Each directory is published with a single rename. Its name binds both files
// and the timestamp so a changed snapshot cannot pass a previous preview.
struct Snapshot {
    QByteArray profile, stations;

    QString id(qint64 time) const {
        const auto prefix = QByteArray::number(time);
        const auto sum = QCryptographicHash::hash(prefix + ':' + profile + '\0' + stations,
                                                 QCryptographicHash::Sha256);
        return QString::fromLatin1(prefix + '-' + sum.toHex());
    }

    QJsonObject settings() const {
        return QJsonDocument::fromJson(profile).object()["settings"].toObject();
    }

    bool read(const QDir &dir) {
        if (QFileInfo(dir.path()).isSymLink()
            || !readProfile(dir.filePath("profile.json"), profile)
            || !readProfile(dir.filePath("stations.json"), stations, Stations::maxFileBytes))
            return false;
        return validate();
    }

    bool validate() {
        if (profile.isEmpty())
            profile = R"({"version":1,"settings":{}})";
        if (stations.isEmpty())
            stations = "[]";
        const auto doc = QJsonDocument::fromJson(profile).object();
        return doc.size() == 2 && doc["version"].toInt(-1) == version && doc["settings"].isObject()
            && valid(doc["settings"].toObject()) && Stations::validFile(stations);
    }

    bool load(const QDir &root, const QString &name) {
        static const QRegularExpression pattern(R"(\A[0-9]{13}-[a-f0-9]{64}\z)");
        return pattern.match(name).hasMatch() && !QFileInfo(root.path()).isSymLink()
            && !QFileInfo(root.filePath(name)).isSymLink() && QFileInfo(root.filePath(name)).isDir()
            && QFileInfo::exists(root.filePath(name + "/profile.json"))
            && QFileInfo::exists(root.filePath(name + "/stations.json"))
            && read(QDir(root.filePath(name))) && id(name.left(13).toLongLong()) == name;
    }
};

QDir backupRoot(const QString &directory) {
    return QDir(QDir(directory).filePath("profile-backups"));
}

// Give the viewer categories only. Never expose private URLs, station names
// or individual preference values through the backup list.
QStringList differences(QJsonObject current, QJsonObject saved, const QByteArray &stations,
                        const QByteArray &custom) {
    QStringList result;
    auto group = [&](const QString &label, std::initializer_list<const char *> keys) {
        bool changed = false;
        for (const auto key : keys)
            changed |= current.take(key) != saved.take(key);
        if (changed)
            result.append(label);
    };
    for (const auto key : {"teamRecordings", "teamRecordSkips", "alertHistory"}) {
        current.remove(key);
        saved.remove(key);
    }
    group(Profile::tr("Favorites"), {"favoriteTeams", "favoriteStations", "favoriteOrder", "followedLeagues"});
    group(Profile::tr("Appearance"), {"motion", "highContrast", "sceneTreatment", "omarchyAccent", "startPage"});
    group(Profile::tr("Scores"), {"enabledLeagues", "hideGameContext", "scoreDensity", "protectedGames", "gameId"});
    group(Profile::tr("Radio"), {"volume", "unmuteVolume", "stationId", "gameStations", "teamStations",
                                 "rememberedOutputs", "defaultDelayMs", "checkFavoriteStations"});
    if (QJsonDocument::fromJson(stations).array() != QJsonDocument::fromJson(custom).array())
        result.append(Profile::tr("Custom stations"));
    if (current != saved)
        result.append(Profile::tr("Other settings"));
    return result;
}
} // namespace

bool Profile::backupFailed(const QString &message) {
    backupProblem = message;
    return false;
}

void Profile::enableBackups(Stations *stations) {
    if (!opened || backingUp || !stations)
        return;
    backingUp = true;
    const auto captureStations = [this] {
        if (!readProfile(QDir(directory()).filePath("stations.json"), stationBytes, Stations::maxFileBytes)) {
            backupFailed(tr("Custom stations could not be read safely."));
            return;
        }
        backupNow();
    };
    connect(stations, &Stations::changed, this, captureStations);
    connect(this, &Profile::settingsChanged, this, [this, previous = preferences]() mutable {
        // Frequent playback and alert updates must not evict favorite edits.
        auto next = preferences;
        for (const auto key : {"volume", "unmuteVolume", "stationId", "gameId", "alertHistory"}) {
            next.remove(key);
            previous.remove(key);
        }
        if (next != previous) {
            previous = next;
            backupNow();
        }
    });
    captureStations();
}

QVariantList Profile::backups() const {
    bool overflow = false;
    return verifiedBackups(overflow, true);
}

QVariantList Profile::verifiedBackups(bool &overflow, bool includePreview) const {
    QVariantList result;
    const auto root = backupRoot(directory());
    if (!backingUp || !opened || QFileInfo(root.path()).isSymLink())
        return result;
    // Bound disk work even if the directory has been repurposed. Do not
    // rotate anything until the full set of candidates is known.
    QStringList names;
    QDirIterator it(root.path(), QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System);
    while (it.hasNext()) {
        if (names.size() >= 2 * keepBackups) {
            overflow = true;
            return {};
        }
        it.next();
        names.append(it.fileName());
    }
    names.sort();
    const auto current = includePreview ? QJsonObject::fromVariantMap(preferences) : QJsonObject{};
    for (auto it = names.crbegin(); it != names.crend(); ++it) {
        const auto &name = *it;
        Snapshot item;
        if (!item.load(root, name))
            continue;
        if (!includePreview) {
            const bool newest = result.isEmpty();
            result.append(QVariantMap{{"id", name}, {"time", name.left(13).toLongLong()}});
            // An unchanged launch only needs the newest verified copy.
            // backupNow checks its digest before doing any rotation.
            if (newest && item.profile == savedBytes
                && (item.stations == stationBytes || (stationBytes.isEmpty() && item.stations == "[]")))
                break;
            continue;
        }
        const auto data = item.settings();
        const auto changes = differences(current, data, stationBytes, item.stations);
        result.append(QVariantMap{{"id", name}, {"time", name.left(13).toLongLong()},
            {"current", changes.isEmpty()}, {"changes", changes.join(", ")},
            {"teams", data["favoriteTeams"].toArray().size()},
            {"favorites", data["favoriteStations"].toArray().size()},
            {"custom", QJsonDocument::fromJson(item.stations).array().size()}});
    }
    return result;
}

bool Profile::backupNow() {
    if (!opened || !backingUp || restart)
        return false;
    const auto root = backupRoot(directory());
    Snapshot item;
    if (!readProfile(path, item.profile) || item.profile != savedBytes
        || !readProfile(QDir(directory()).filePath("stations.json"), item.stations, Stations::maxFileBytes)
        || item.stations != stationBytes || !item.validate())
        return backupFailed(tr("Profile or stations changed or are unreadable. Reopen before backing up."));
    const auto failure = tr("Could not save a private profile backup. Check disk space and permissions.");
    if (QFileInfo(root.path()).isSymLink() || !QDir().mkpath(root.path())
#ifndef Q_OS_WIN
        || !QFile::setPermissions(root.path(), QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner)
#endif
        )
        return backupFailed(failure);
    backupProblem.clear();
    bool overflow = false;
    const auto rows = verifiedBackups(overflow, false);
    if (overflow)
        return backupFailed(tr("Too many entries in profile-backups. Check the folder before backing up."));
    qint64 time = QDateTime::currentMSecsSinceEpoch();
    if (!rows.isEmpty()) {
        const auto newest = rows.first().toMap();
        const auto last = newest["time"].toLongLong();
        if (item.id(last) == newest["id"].toString())
            return true;
        time = qMax(time, last + 1);
    }
    QTemporaryDir stage(root.filePath(".saving-XXXXXX"));
    const auto name = item.id(time);
    Snapshot verified;
    if (!stage.isValid() || !writePrivate(stage.filePath("profile.json"), item.profile)
        || !writePrivate(stage.filePath("stations.json"), item.stations)
        || !verified.read(QDir(stage.path())) || verified.id(time) != name
        || !QDir().rename(stage.path(), root.filePath(name)))
        return backupFailed(failure);
    stage.setAutoRemove(false);
    // Remove only our known files, never unrelated contents or linked trees.
    for (int i = keepBackups - 1; i < rows.size(); ++i) {
        const auto old = rows.at(i).toMap()["id"].toString();
        const QDir dir(root.filePath(old));
        if (!verified.load(root, old) || !QFile::remove(dir.filePath("profile.json"))
            || !QFile::remove(dir.filePath("stations.json")) || !QDir().rmdir(dir.path()))
            return backupFailed(tr("Could not rotate an older profile backup."));
    }
    return true;
}

bool Profile::previewBackup(const QString &id) {
    previewId.clear();
    Snapshot item;
    if (!opened || !backingUp || restart || !item.load(backupRoot(directory()), id))
        return backupFailed(tr("Backup missing or damaged. Choose another copy."));
    previewId = id;
    previewProfile = savedBytes;
    previewStations = stationBytes;
    backupProblem.clear();
    return true;
}

bool Profile::restoreBackup(const QString &id) {
    Snapshot item;
    if (id.isEmpty() || id != std::exchange(previewId, {}) || savedBytes != previewProfile
        || stationBytes != previewStations || !item.load(backupRoot(directory()), id))
        return backupFailed(tr("The backup or current profile changed. Preview it again."));
    // Never reactivate an old recording rule or replay notifications.
    auto data = item.settings();
    for (const auto key : {"teamRecordings", "teamRecordSkips", "alertHistory"}) {
        data.remove(key);
        if (preferences.contains(key))
            data.insert(key, QJsonValue::fromVariant(preferences.value(key)));
    }
    const auto next = QJsonDocument(QJsonObject{{"version", version}, {"settings", data}}).toJson(QJsonDocument::Compact);
    if (next.size() > maxFileBytes || !valid(data))
        return backupFailed(tr("Restored settings would exceed the profile limit."));
    if (!backupNow())
        return false;
    const auto customPath = QDir(directory()).filePath("stations.json");
    QByteArray current, stations;
    if (!readProfile(path, current) || current != savedBytes
        || !readProfile(customPath, stations, Stations::maxFileBytes) || stations != stationBytes)
        return backupFailed(tr("Profile changed. Reopen before restoring."));
    if (!writePrivate(customPath, item.stations))
        return backupFailed(tr("Could not restore custom stations. No settings changed."));
    if (!writePrivate(path, next)) {
        if (!readProfile(customPath, stations, Stations::maxFileBytes) || stations != item.stations
            || !(stationBytes.isEmpty() ? QFile::remove(customPath) : writePrivate(customPath, stationBytes)))
            return backupFailed(tr("Station rollback failed. Reopen and restore your previous backup."));
        return backupFailed(tr("Could not restore settings. Your previous profile is intact."));
    }
    restart = true;
    return true;
}

// Recent listening is local to this profile. Never save station metadata,
// stream URLs or timestamps, or change the portable profile's schema.
static bool validRecents(const QStringList &ids) {
    if (ids.size() > 10)
        return false;
    QSet<QString> seen;
    for (const auto &id : ids) {
        if (!identifier(id) || seen.contains(id))
            return false;
        seen.insert(id);
    }
    return true;
}

QStringList Profile::recentStations() const {
    QByteArray bytes;
    if (!opened || !readProfile(QDir(directory()).filePath("recent-stations.json"), bytes))
        return {};
    const auto entries = QJsonDocument::fromJson(bytes).array();
    QStringList ids;
    for (const auto &entry : entries)
        ids.append(entry.toString());
    return validRecents(ids) ? ids : QStringList{};
}

bool Profile::saveRecentStations(const QStringList &ids) const {
    if (!opened || restart || !validRecents(ids))
        return false;
    const QFileInfo info(QDir(directory()).filePath("recent-stations.json"));
    if (info.isSymLink() || (info.exists() && !info.isFile()))
        return false;
    QSaveFile file(info.filePath());
    const auto bytes = QJsonDocument(QJsonArray::fromStringList(ids)).toJson(QJsonDocument::Compact);
    if (!file.open(QIODevice::WriteOnly) || !file.setPermissions(QFile::ReadOwner | QFile::WriteOwner))
        return false;
    return file.write(bytes) == bytes.size() && file.commit();
}

// This local journal is independent of both portable settings and the alert
// deduplication ledger. Never accept arbitrary message text, paths or URLs.
static bool validNotices(const QJsonObject &history) {
    static const QSet<QString> gameTypes{"game-start", "game-final", "close-game", "score-change", "pregame-reminder"};
    static const QSet<QString> outcomes{"complete", "partial", "error", "missed", "missing"};
    static const QRegularExpression recording(R"(\A[a-f0-9]{32}\z)");
    static const QRegularExpression game(R"(\A(?:nhl|mlb|nba|nfl|college-football|mens-college-basketball|eng\.1|usa\.1):[A-Za-z0-9_-]{1,64}\z)");
    constexpr qint64 latest = 253402300799999LL;
    const auto cleared = history["cleared"].toInteger(-1);
    const auto rows = history["rows"].toArray();
    if (history.size() != 2 || cleared < 0 || cleared > latest || !history["rows"].isArray() || rows.size() > 100)
        return false;
    for (const auto value : rows) {
        const auto row = value.toObject();
        const auto at = row["at"].toInteger(-1);
        const auto id = row["id"].toString(), type = row["type"].toString();
        if (at <= 0 || at > latest)
            return false;
        if (outcomes.contains(type)) {
            if (row.size() != 3 || !recording.match(id).hasMatch())
                return false;
        } else if (!gameTypes.contains(type) || row.size() != 6 || !game.match(id).hasMatch()
                   || !game.match(row["away"].toString()).hasMatch() || !game.match(row["home"].toString()).hasMatch()
                   || !QDate::fromString(row["day"].toString(), "yyyyMMdd").isValid()) {
            return false;
        }
    }
    return true;
}

// Short-lived listening feedback stays outside portable preferences. Never
// persist stream URLs, program text, location or any free-form report.
static bool validBroadcastFlags(const QJsonArray &flags) {
    if (flags.size() > 64)
        return false;
    for (const auto value : flags) {
        const auto row = value.toObject();
        const auto reason = row["reason"].toString();
        const auto expires = row["expires"].toInteger(-1);
        if (row.size() != 4 || !identifier(row["game"].toString()) || !identifier(row["station"].toString())
            || (reason != "program" && reason != "region") || expires <= 0 || expires > 8640000000000000LL)
            return false;
    }
    return true;
}

QVariantList Profile::broadcastFlags() const {
    QByteArray bytes;
    if (!opened || !readProfile(QDir(directory()).filePath("broadcast-flags.json"), bytes))
        return {};
    const auto flags = QJsonDocument::fromJson(bytes).array();
    return validBroadcastFlags(flags) ? flags.toVariantList() : QVariantList{};
}

bool Profile::saveBroadcastFlags(const QVariantList &flags) const {
    const auto data = QJsonArray::fromVariantList(flags);
    const QFileInfo info(QDir(directory()), "broadcast-flags.json");
    if (!opened || restart || !validBroadcastFlags(data) || info.isSymLink() || (info.exists() && !info.isFile()))
        return false;
    const auto bytes = QJsonDocument(data).toJson(QJsonDocument::Compact);
    QSaveFile file(info.filePath());
    return bytes.size() <= maxFileBytes && file.open(QIODevice::WriteOnly)
        && file.setPermissions(QFile::ReadOwner | QFile::WriteOwner)
        && file.write(bytes) == bytes.size() && file.commit();
}

QVariantMap Profile::noticeHistory() const {
    QByteArray bytes;
    if (!opened || !readProfile(QDir(directory()).filePath("notifications.json"), bytes))
        return {};
    const auto data = QJsonDocument::fromJson(bytes).object();
    return validNotices(data) ? data.toVariantMap() : QVariantMap{};
}

bool Profile::saveNoticeHistory(const QVariantMap &history) const {
    const auto data = QJsonObject::fromVariantMap(history);
    const QFileInfo info(QDir(directory()), "notifications.json");
    if (!opened || restart || !validNotices(data) || info.isSymLink() || (info.exists() && !info.isFile()))
        return false;
    const auto bytes = QJsonDocument(data).toJson(QJsonDocument::Compact);
    QSaveFile file(info.filePath());
    return bytes.size() <= maxFileBytes && file.open(QIODevice::WriteOnly)
        && file.setPermissions(QFile::ReadOwner | QFile::WriteOwner)
        && file.write(bytes) == bytes.size() && file.commit();
}

static bool validLaunchMode(const QString &mode) {
    return mode == "full" || mode == "compact" || mode == "last" || mode == "tray";
}

Profile::Profile(const QString &directory)
    : path(QDir(directory).filePath("profile.json")), lock(path + ".lock") {
    lock.setStaleLockTime(0);
    if (directory.isEmpty() || !QDir().mkpath(directory)) {
        setError(tr("The profile directory is unavailable."));
        return;
    }
    if (!lock.tryLock(0)) {
        setError(lock.error() == QLockFile::LockFailedError
                     ? tr("A Sports App is already using this profile. Close the other window "
                          "and try again.")
                     : tr("Could not lock the profile directory."));
        return;
    }
    if (!readProfile(path, savedBytes)) {
        setError(tr("Could not read the profile safely. The file was left untouched."));
        return;
    }
    if (!savedBytes.isEmpty()) {
        const auto doc = QJsonDocument::fromJson(savedBytes).object();
        if (doc.size() != 2 ||
            doc["version"].toInt(-1) != version || !doc["settings"].isObject() ||
            !valid(doc["settings"].toObject())) {
            setError(tr("Invalid or unsupported profile. The file was left untouched."));
            return;
        }
        preferences = doc["settings"].toObject().toVariantMap();
    }
    opened = true;
    loadRetention();

    // Window preferences are local, like compact-size.json. A broken sidecar
    // must never prevent the recorder or the main app from opening a profile.
    QByteArray bytes;
    if (readProfile(QDir(directory).filePath("window.json"), bytes) && !bytes.isEmpty()) {
        const auto data = QJsonDocument::fromJson(bytes).object();
        if (data.size() == 3 && validLaunchMode(data["launchMode"].toString())
            && data["compactOnTop"].isBool() && data["lastCompact"].isBool()) {
            mode = data["launchMode"].toString();
            onTop = data["compactOnTop"].toBool();
            lastCompact = data["lastCompact"].toBool();
        }
    }
}

bool Profile::saveWindowPreferences(const QString &launch, bool top, bool compact) {
    if (!opened || restart || !validLaunchMode(launch))
        return false;
    const bool rememberCompact = launch == "last" && compact;
    if (mode == launch && onTop == top && lastCompact == rememberCompact)
        return true;
    const QFileInfo info(QDir(directory()).filePath("window.json"));
    if (info.isSymLink() || (info.exists() && !info.isFile()))
        return false;
    QSaveFile file(info.filePath());
    const auto bytes = QJsonDocument(QJsonObject{{"launchMode", launch}, {"compactOnTop", top},
                                                 {"lastCompact", rememberCompact}}).toJson();
    if (!file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() || !file.commit())
        return false;
    mode = launch;
    onTop = top;
    lastCompact = rememberCompact;
    emit windowPreferencesChanged();
    return true;
}

bool Profile::setError(const QString &message) {
    if (message != errorText) {
        errorText = message;
        emit errorChanged();
    }
    return false;
}

bool Profile::needsWelcome() const {
    if (!opened || !savedBytes.isEmpty())
        return false;
    const QDir root(directory());
    // A listener may have used only radio or window preferences on an older build.
    for (const auto file : {"stations.json", "window.json", "compact-size.json", "recent-stations.json", "profile-backups"})
        if (root.exists(file))
            return false;
    return true;
}

bool Profile::finishWelcome() {
    // An empty versioned profile acknowledges the defaults without adding
    // a setting older readers would reject or creating any favorites.
    return saveSettings({}, true);
}

bool Profile::save(const QVariantMap &changes) {
    return saveSettings(changes, false);
}

bool Profile::saveSettings(const QVariantMap &changes, bool initialize) {
    if (!opened || restart)
        return false;
    auto next = QJsonObject::fromVariantMap(preferences);
    const auto patch = QJsonObject::fromVariantMap(changes);
    for (auto i = patch.begin(); i != patch.end(); ++i)
        next.insert(i.key(), i.value());
    // Removing optional settings when reset to their defaults lets
    // earlier clients with a strict settings list read the profile again.
    for (const auto key : {"omarchyAccent", "checkFavoriteStations", "favoriteOrder", "hideGameContext"})
        if (patch.value(key) == QJsonValue(false))
            next.remove(key);
    if (patch.value("startPage") == "following")
        next.remove("startPage");
    if (patch.value("scoreDensity") == "standard")
        next.remove("scoreDensity");
    // No recording keys remain when the last opt-in and exceptions are removed.
    for (const auto key : {"teamRecordings", "teamRecordSkips"})
        if (patch[key].isObject() && patch[key].toObject().isEmpty())
            next.remove(key);
    if (!valid(next))
        return setError(tr("Unsupported profile setting."));
    // The session lock covers other app instances. A restore or manual edit
    // outside the app may still replace the file while this window is open.
    QByteArray current;
    if (!readProfile(path, current) || current != savedBytes)
        return setError(tr("The profile changed or became unreadable. Reopen the app before saving."));
    if ((!initialize || !savedBytes.isEmpty()) && next == QJsonObject::fromVariantMap(preferences)) {
        setError({});
        return true;
    }
    const auto bytes = QJsonDocument(QJsonObject{{"version", version}, {"settings", next}}).toJson();
    QSaveFile file(path);
    file.setDirectWriteFallback(false);
    if (bytes.size() > maxFileBytes || !file.open(QIODevice::WriteOnly) || file.write(bytes) != bytes.size() ||
        !file.commit())
        return setError(tr("Could not save settings. The last saved profile is intact."));
    savedBytes = bytes;
    preferences = next.toVariantMap();
    setError({});
    emit settingsChanged();
    return true;
}

// Keep local window geometry out of the portable, strictly validated profile.
// Older installations and the standalone recorder can still open the profile.
static bool usableCompactSize(QSize size) {
    return size.width() >= 360 && size.height() >= 240
        && size.width() <= 16384 && size.height() <= 16384;
}

QSize Profile::compactSize() const {
    const QSize fallback(480, 480);
    if (!opened)
        return fallback;
    QFile file(QDir(directory()).filePath("compact-size.json"));
    const QFileInfo info(file);
    if (info.isSymLink() || !info.isFile() || info.size() > 128 || !file.open(QIODevice::ReadOnly))
        return fallback;
    const auto values = QJsonDocument::fromJson(file.read(129)).array();
    const QSize size(values.at(0).toInt(), values.at(1).toInt());
    return values.size() == 2 && usableCompactSize(size) ? size : fallback;
}

bool Profile::saveCompactSize(QSize size) {
    if (!opened || restart || !usableCompactSize(size))
        return false;
    const auto path = QDir(directory()).filePath("compact-size.json");
    const QFileInfo info(path);
    if (info.isSymLink() || (info.exists() && !info.isFile()))
        return false;
    if (size == compactSize())
        return true;
    QSaveFile file(path);
    const auto bytes = QJsonDocument(QJsonArray{size.width(), size.height()}).toJson(QJsonDocument::Compact);
    return file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size() && file.commit();
}

// Disposable provider data is separate from preferences and migration backups.
// Only the current owner can replace this file. Failures leave the old cache
// intact and must never prevent a profile from opening.
QString Profile::readScheduleCache() const {
    if (!opened)
        return {};
    const QFileInfo info(QDir(directory()), "schedule-cache.json");
    if (info.isSymLink() || !info.isFile() || info.size() > cacheLimit)
        return {};
    QFile file(info.filePath());
    if (!file.open(QIODevice::ReadOnly))
        return {};
    const auto data = file.read(cacheLimit + 1);
    if (file.error() != QFile::NoError || data.size() > cacheLimit)
        return {};
    return QString::fromUtf8(data);
}

bool Profile::writeScheduleCache(const QString &json) const {
    if (!opened || restart || json.isEmpty() || json.size() > cacheLimit)
        return false;
    const QFileInfo info(QDir(directory()), "schedule-cache.json");
    const auto bytes = json.toUtf8();
    if (info.isSymLink() || (info.exists() && !info.isFile()) || bytes.size() > cacheLimit)
        return false;
    QSaveFile file(info.filePath());
    file.setDirectWriteFallback(false);
    return file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size() && file.commit();
}

// Keep recording IDs local to the library. A damaged or externally changed
// file disables cleanup until the profile is reopened with valid preferences.
// Match the recorder's 4096 rows and 96-character IDs, including imports.
static constexpr int retentionLimit = 4096 * (96 + 3) + 64;
static bool validRetention(const QJsonObject &obj) {
    static const QRegularExpression recording(R"(\A[A-Za-z0-9][A-Za-z0-9_-]{0,95}\z)");
    const int days = obj["days"].toInt(-1);
    if (obj.size() != 2 || (days != 0 && days != 7 && days != 30 && days != 90)
        || !obj["keep"].isArray() || obj["keep"].toArray().size() > 4096)
        return false;
    QSet<QString> ids;
    for (const auto id : obj["keep"].toArray()) {
        const QString key = id.toString();
        if (!recording.match(key).hasMatch() || ids.contains(key))
            return false;
        ids.insert(key);
    }
    return true;
}

void Profile::loadRetention() {
    if (!readProfile(QDir(directory()).filePath("retention.json"), retentionBytes, retentionLimit))
        return;
    if (retentionBytes.isEmpty()) {
        retentionSettings = {{"days", 0}, {"keep", QVariantList{}}};
        return;
    }
    const auto obj = QJsonDocument::fromJson(retentionBytes).object();
    if (validRetention(obj))
        retentionSettings = obj.toVariantMap();
}

bool Profile::retentionCurrent() const {
    QByteArray bytes;
    return opened && !restart && !retentionSettings.isEmpty()
        && readProfile(QDir(directory()).filePath("retention.json"), bytes, retentionLimit)
        && bytes == retentionBytes;
}

bool Profile::saveRetention(int days, const QStringList &keep) {
    const QJsonObject obj{{"days", days}, {"keep", QJsonArray::fromStringList(keep)}};
    if (!validRetention(obj) || !retentionCurrent())
        return false;
    QSaveFile file(QDir(directory()).filePath("retention.json"));
    const auto bytes = QJsonDocument(obj).toJson(QJsonDocument::Compact);
    if (!file.open(QIODevice::WriteOnly) || !file.setPermissions(QFile::ReadOwner | QFile::WriteOwner)
        || file.write(bytes) != bytes.size() || !file.commit())
        return false;
    retentionBytes = bytes;
    retentionSettings = obj.toVariantMap();
    emit retentionChanged();
    return true;
}

// The strict preferences schema is also read by earlier app versions. Keep
// this optional, rebuildable index separate so rollback can still open it.
namespace {
constexpr int catchUpLimit = 256 * 1024;
bool validCatchUp(const QJsonObject &data) {
    if (data.size() != 3 || !data["recordingNotifications"].isBool()
        || !data["protectTeamGames"].isBool() || !data["matchups"].isObject())
        return false;
    const auto map = data["matchups"].toObject();
    if (map.size() > 1024)
        return false;
    for (auto it = map.begin(); it != map.end(); ++it) {
        const auto row = it.value().toObject();
        const auto league = row["league"].toString();
        const auto a = row["a"].toString(), b = row["b"].toString();
        if (row.size() != 3 || !identifier(league) || league.contains(':') || !identifier(it.key())
            || !it.key().startsWith(league + ":") || !identifier(a) || !identifier(b) || a == b
            || !a.startsWith(league + ":") || !b.startsWith(league + ":"))
            return false;
    }
    return true;
}
} // namespace

QVariantMap Profile::catchUpSettings() const {
    QByteArray data;
    if (!opened || !readProfile(QDir(directory()).filePath("catch-up.json"), data, catchUpLimit))
        return {};
    const auto obj = QJsonDocument::fromJson(data).object();
    return validCatchUp(obj) ? obj.toVariantMap() : QVariantMap{};
}

bool Profile::saveCatchUpSettings(const QVariantMap &settings) const {
    const auto obj = QJsonObject::fromVariantMap(settings);
    if (!opened || restart || !validCatchUp(obj))
        return false;
    const auto path = QDir(directory()).filePath("catch-up.json");
    QByteArray previous;
    if (!readProfile(path, previous, catchUpLimit)
        || (!previous.isEmpty() && !validCatchUp(QJsonDocument::fromJson(previous).object())))
        return false;
    const auto bytes = QJsonDocument(obj).toJson(QJsonDocument::Compact);
    return bytes.size() <= catchUpLimit && writePrivate(path, bytes);
}

// Pins do not watch a game or opt the user into alerts. Store only identifiers
// and the main window's layout, outside the portable preferences schema.
namespace {
constexpr int scoreboardLimit = 8192;
bool validScoreboard(const QJsonObject &data) {
    if (data.size() != 2 || !data["grid"].isBool() || !data["pins"].isArray())
        return false;
    const auto ids = data["pins"].toArray();
    if (ids.size() > 32)
        return false;
    QSet<QString> seen;
    for (const auto &value : ids) {
        const auto id = value.toString();
        if (!identifier(id) || !id.contains(':') || id.endsWith(':') || seen.contains(id))
            return false;
        seen.insert(id);
    }
    return true;
}
} // namespace

QVariantMap Profile::scoreboardSettings() const {
    QByteArray bytes;
    if (!opened || !readProfile(QDir(directory()).filePath("scoreboard.json"), bytes, scoreboardLimit))
        return {};
    const auto data = QJsonDocument::fromJson(bytes).object();
    return validScoreboard(data) ? data.toVariantMap() : QVariantMap{};
}

bool Profile::saveScoreboardSettings(const QVariantMap &settings) const {
    const auto data = QJsonObject::fromVariantMap(settings);
    if (!opened || restart || !validScoreboard(data))
        return false;
    const auto path = QDir(directory()).filePath("scoreboard.json");
    QByteArray previous;
    if (!readProfile(path, previous, scoreboardLimit)
        || (!previous.isEmpty() && !validScoreboard(QJsonDocument::fromJson(previous).object())))
        return false;
    return writePrivate(path, QJsonDocument(data).toJson(QJsonDocument::Compact));
}

#include "profile.h"
#include "scenetreatment.h"
#include <QDate>
#include <QDir>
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
bool readProfile(const QString &path, QByteArray &bytes) {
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
    if (size <= 0 || size > Profile::maxFileBytes)
        return false;
    bytes = file.read(Profile::maxFileBytes + 1);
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
    if (!opened || !validRecents(ids))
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
    if (!opened || !validBroadcastFlags(data) || info.isSymLink() || (info.exists() && !info.isFile()))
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
    if (!opened || !validNotices(data) || info.isSymLink() || (info.exists() && !info.isFile()))
        return false;
    const auto bytes = QJsonDocument(data).toJson(QJsonDocument::Compact);
    QSaveFile file(info.filePath());
    return bytes.size() <= maxFileBytes && file.open(QIODevice::WriteOnly)
        && file.setPermissions(QFile::ReadOwner | QFile::WriteOwner)
        && file.write(bytes) == bytes.size() && file.commit();
}

static bool validLaunchMode(const QString &mode) {
    return mode == "full" || mode == "compact" || mode == "last";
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
    if (!opened || !validLaunchMode(launch))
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

bool Profile::save(const QVariantMap &changes) {
    if (!opened)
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
    if (next == QJsonObject::fromVariantMap(preferences)) {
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
    if (!opened || !usableCompactSize(size))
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
    if (!opened || json.isEmpty() || json.size() > cacheLimit)
        return false;
    const QFileInfo info(QDir(directory()), "schedule-cache.json");
    const auto bytes = json.toUtf8();
    if (info.isSymLink() || (info.exists() && !info.isFile()) || bytes.size() > cacheLimit)
        return false;
    QSaveFile file(info.filePath());
    file.setDirectWriteFallback(false);
    return file.open(QIODevice::WriteOnly) && file.write(bytes) == bytes.size() && file.commit();
}

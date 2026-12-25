#include "profile.h"
#include "stations.h"
#include <QtTest>

class ProfileTests : public QObject {
    Q_OBJECT
  private slots:
    void scoreboard() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QVariantMap prefs{{"grid", true}, {"pins", QVariantList{"nhl:12", "mlb:12"}}};
        {
            Profile p(dir.path());
            QVERIFY(p.save({{"motion", true}}));
            QVERIFY(p.scoreboardSettings().isEmpty());
            QVERIFY(p.saveScoreboardSettings(prefs));
            QVERIFY(!p.settings().contains("pins"));
            auto invalid = prefs;
            invalid["score"] = "1-0";
            QVERIFY(!p.saveScoreboardSettings(invalid));
            for (const auto &ids : {QStringList{"mlb:12", "mlb:12"}, QStringList{"missing"},
                                    QStringList{"https://invalid.example"}, QStringList{"nhl:"}}) {
                QVERIFY(!p.saveScoreboardSettings({{"grid", false}, {"pins", ids}}));
            }
            QStringList pins;
            for (int i = 0; i < 33; ++i)
                pins.append(QStringLiteral("mlb:%1").arg(i));
            QVERIFY(!p.saveScoreboardSettings({{"grid", true}, {"pins", pins}}));
        }
        Profile reopened(dir.path());
        QCOMPARE(reopened.scoreboardSettings(), prefs);
        QVERIFY(reopened.saveScoreboardSettings({{"grid", false}, {"pins", QVariantList{}}}));
        QFile file(dir.filePath("scoreboard.json"));
        QVERIFY(file.open(QIODevice::WriteOnly | QIODevice::Truncate));
        file.write("damaged");
        file.close();
        QVERIFY(reopened.scoreboardSettings().isEmpty());
        QVERIFY(!reopened.saveScoreboardSettings(prefs));
        QVERIFY(reopened.save({{"motion", false}}));
    }

    void recordingMatchups() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QVariantMap teams{{"league", "nba"}, {"a", "nba:1"}, {"b", "nba:2"}};
        const QVariantMap settings{{"matchups", QVariantMap{{"nba:16", teams}}},
                                   {"recordingNotifications", true}, {"protectTeamGames", false}};
        {
            Profile p(dir.path());
            QVERIFY(p.save({{"motion", true}}));
            QVERIFY(p.saveCatchUpSettings(settings));
            auto invalid = settings;
            invalid["matchups"] = QVariantMap{{"mlb:16", teams}};
            QVERIFY(!p.saveCatchUpSettings(invalid));
            invalid["matchups"] = QVariantMap{{"nba:16", QVariantMap{{"streamUrl", "private"}}}};
            QVERIFY(!p.saveCatchUpSettings(invalid));
            QVERIFY(!p.settings().contains("matchups"));
        }
        Profile p(dir.path());
        QCOMPARE(p.catchUpSettings(), settings);
        QFile damaged(dir.filePath("catch-up.json"));
        QVERIFY(damaged.open(QIODevice::WriteOnly | QIODevice::Truncate));
        damaged.write("broken");
        damaged.close();
        QVERIFY(p.catchUpSettings().isEmpty());
        QVERIFY(!p.saveCatchUpSettings(settings));
        QVERIFY(p.save({{"motion", false}}));
    }

    void newListener() {
        QTemporaryDir dir;
        {
            Profile p(dir.path());
            QVERIFY(p.needsWelcome());
            QVERIFY(p.save({}));
            QVERIFY(p.needsWelcome());
            QVERIFY(p.finishWelcome());
            QVERIFY(!p.needsWelcome());
            QVERIFY(p.settings().isEmpty());
        }
        Profile p(dir.path());
        QVERIFY(p.isOpen());
        QVERIFY(!p.needsWelcome());
        QVERIFY(p.settings().isEmpty());
        QTemporaryDir existing;
        Profile listener(existing.path());
        QVERIFY(listener.saveWindowPreferences("compact", false, true));
        QVERIFY(!listener.needsWelcome());
        QVERIFY(listener.save({{"volume", 0.41}}));
        QVERIFY(listener.finishWelcome());
        QCOMPARE(listener.settings()["volume"].toDouble(), 0.41);
    }

    void rotatePrivateSnapshots() {
        QTemporaryDir dir;
        Profile p(dir.path());
        Stations stations(dir.path());
        p.enableBackups(&stations);
        QVERIFY(p.backupNow());
        QCOMPARE(p.backups().size(), 1);
        for (int i = 1; i <= 12; ++i)
            QVERIFY(p.save({{"favoriteTeams", QStringList{"nhl:" + QString::number(i)}}}));
        const auto rows = p.backups();
        QCOMPARE(rows.size(), 8);
        QVERIFY(p.save({{"volume", .25}}));
        QCOMPARE(p.backups().first().toMap()["id"], rows.first().toMap()["id"]);
        QVERIFY(rows.first().toMap()["current"].toBool());
        QCOMPARE(p.backups().first().toMap()["changes"].toString(), "Radio");
        const QDir root(dir.filePath("profile-backups"));
        QCOMPARE(root.entryList(QDir::Dirs | QDir::NoDotAndDotDot).size(), 8);
        for (const auto &row : rows) {
            const QDir copy(root.filePath(row.toMap()["id"].toString()));
            QCOMPARE(copy.entryList(QDir::Files), QStringList({"profile.json", "stations.json"}));
#ifndef Q_OS_WIN
            for (const auto &file : {root.path(), copy.path(), copy.filePath("profile.json"), copy.filePath("stations.json")})
                QVERIFY(!(QFile::permissions(file) & (QFile::ReadGroup | QFile::ReadOther | QFile::WriteGroup | QFile::WriteOther)));
#endif
        }
    }

    void restoreWithFreshConfirmation() {
        QTemporaryDir dir;
        QString custom;
        {
            Profile p(dir.path());
            Stations stations(dir.path());
            p.enableBackups(&stations);
            custom = stations.store({}, "Private", "Home", "https://example.org/stream");
            QVERIFY(!custom.isEmpty());
            QVERIFY(p.save({{"favoriteStations", QStringList{custom}}, {"volume", .5}}));
            const auto row = p.backups().first().toMap();
            const auto id = row["id"].toString();
            QCOMPARE(row["custom"].toInt(), 1);
            QCOMPARE(row["favorites"].toInt(), 1);
            QVERIFY(!row.values().contains("https://example.org/stream"));
            QVERIFY(!p.restoreBackup(id));
            QVERIFY(!p.previewBackup("../profile.json"));
            QVERIFY(p.previewBackup(id));
            QVERIFY(stations.remove(custom));
            QCOMPARE(p.backups().at(1).toMap()["changes"].toString(), "Custom stations");
            QVERIFY(!p.restoreBackup(id));
            QVERIFY(p.previewBackup(id));
            QVERIFY(p.save({{"volume", .8}}));
            QVERIFY(!p.restoreBackup(id));
            QVERIFY(p.previewBackup(id));
            QVERIFY(p.restoreBackup(id));
            QVERIFY(p.restored());
            QVERIFY(!p.save({{"volume", .9}}));
            const QDir saved(dir.filePath("profile-backups/" + p.backups().first().toMap()["id"].toString()));
            QCOMPARE(Profile(saved.path()).settings()["volume"].toDouble(), .8);
        }
        Profile p(dir.path());
        QCOMPARE(p.settings()["volume"].toDouble(), .5);
        QCOMPARE(Stations(dir.path()).url(custom), "https://example.org/stream");
    }

    void rejectDamagedAndStaleSnapshots() {
        QTemporaryDir dir;
        Profile p(dir.path());
        Stations stations(dir.path());
        p.enableBackups(&stations);
        const auto id = p.backups().first().toMap()["id"].toString();
        QVERIFY(p.previewBackup(id));
        QFile copy(dir.filePath("profile-backups/" + id + "/stations.json"));
        QVERIFY(copy.open(QIODevice::WriteOnly));
        copy.write("[ ]");
        copy.close();
        QVERIFY(!p.restoreBackup(id));
        QVERIFY(p.backups().isEmpty());
        QVERIFY(p.save({{"volume", .5}}));
        QVERIFY(p.backupNow());
        const auto next = p.backups().first().toMap()["id"].toString();
        QVERIFY(p.previewBackup(next));
        QFile newer(dir.filePath("stations.json"));
        QVERIFY(newer.open(QIODevice::WriteOnly));
        newer.write("[ ]");
        newer.close();
        QVERIFY(!p.restoreBackup(next));
        QVERIFY(stations.store({}, "Stale", {}, "https://example.org/stream").isEmpty());
        QVERIFY(newer.open(QIODevice::ReadOnly));
        QCOMPARE(newer.readAll(), "[ ]");
    }

    void oversizedBackupDirectory() {
        QTemporaryDir dir;
        Profile p(dir.path());
        Stations stations(dir.path());
        p.enableBackups(&stations);
        const QDir root(dir.filePath("profile-backups"));
        for (int i = 0; i < 20; ++i)
            QVERIFY(root.mkdir(QString::number(i)));
        QVERIFY(!p.backupNow());
        QVERIFY(!p.backupError().isEmpty());
        QVERIFY(p.backups().isEmpty());
        QCOMPARE(root.entryList(QDir::Dirs | QDir::NoDotAndDotDot).size(), 21);
    }

#ifndef Q_OS_WIN
    void rejectLinkedBackupRoot() {
        QTemporaryDir dir, other;
        QVERIFY(QFile::link(other.path(), dir.filePath("profile-backups")));
        Profile p(dir.path());
        Stations stations(dir.path());
        p.enableBackups(&stations);
        QVERIFY(!p.backupNow());
        QVERIFY(!p.backupError().isEmpty());
        QVERIFY(p.save({{"motion", false}}));
        QVERIFY(QDir(other.path()).isEmpty());
    }
#endif

    void privateBroadcastFlags() {
        QTemporaryDir dir;
        QVariantMap row{{"game","mlb:32"},{"station","weei-fm"},{"reason","region"},{"expires",1800000000000LL}};
        {
            Profile profile(dir.path());
            QVERIFY(profile.saveBroadcastFlags({row}));
            QVERIFY(profile.settings().isEmpty());
            QVERIFY(!Profile(dir.path()).saveBroadcastFlags({}));
            QVERIFY(!profile.saveBroadcastFlags(QVariantList(65, row)));
            for (const auto key : {"game","station","reason","expires","extra"}) {
                auto bad = row;
                bad[key] = "https://example.invalid";
                QVERIFY(!profile.saveBroadcastFlags({bad}));
            }
        }
        Profile next(dir.path());
        QCOMPARE(next.broadcastFlags(), QVariantList{row});
        QVERIFY(next.saveBroadcastFlags({}));
        QVERIFY(next.broadcastFlags().isEmpty());
    }

    void recordingRetention() {
        QTemporaryDir dir;
        const QString id(32, 'a');
        {
            Profile p(dir.path());
            QVERIFY(p.retentionCurrent());
            QCOMPARE(p.retention()["days"].toInt(), 0);
            QVERIFY(!p.saveRetention(1, {}));
            QVERIFY(!p.saveRetention(7, {"bad/id"}));
            QVERIFY(!p.saveRetention(7, {QString(97, 'x')}));
            QVERIFY(p.saveRetention(7, {"imported_1-a"}));
            QVERIFY(!p.saveRetention(7, {id, id}));
            QVERIFY(p.saveRetention(30, {id}));
            QVERIFY(p.settings().isEmpty());
        }
        {
            Profile p(dir.path());
            QCOMPARE(p.retention()["days"].toInt(), 30);
            QCOMPARE(p.retention()["keep"].toStringList(), QStringList{id});
            QFile file(dir.filePath("retention.json"));
            QVERIFY(file.open(QIODevice::WriteOnly));
            QVERIFY(file.write("{}") == 2);
            file.close();
            QVERIFY(!p.retentionCurrent());
            QVERIFY(!p.saveRetention(0, {}));
        }
        Profile p(dir.path());
        QVERIFY(p.isOpen());
        QVERIFY(p.retention().isEmpty());
        QVERIFY(!p.saveRetention(30, {}));
    }

    void noticeHistory() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        QVariantMap event{{"id", "nhl:12"}, {"day", "20260601"}, {"type", "pregame-reminder"},
                          {"at", 1234567890123LL}, {"away", "nhl:6"}, {"home", "nhl:10"}};
        const QVariantMap capture{{"id", QString(32, 'a')}, {"type", "missed"}, {"at", 1234567890124LL}};
        QVariantMap history{{"cleared", 0}, {"rows", QVariantList{event, capture}}};
        {
            Profile owner(dir.path());
            QVERIFY(owner.noticeHistory().isEmpty());
            QVERIFY(owner.saveNoticeHistory(history));
            QVERIFY(owner.settings().isEmpty());
            QVERIFY(!Profile(dir.path()).saveNoticeHistory(history));
            auto invalid = history;
            invalid["rows"] = QVariantList(101, event);
            QVERIFY(!owner.saveNoticeHistory(invalid));
            for (const auto field : {"id", "label", "type", "away", "day"}) {
                auto bad = event;
                bad[field] = "https://example.org/private";
                invalid["rows"] = QVariantList{bad};
                QVERIFY(!owner.saveNoticeHistory(invalid));
            }
        }
        Profile copy(dir.path());
        QCOMPARE(copy.noticeHistory(), history);
        history["rows"] = QVariantList{};
        history["cleared"] = 1234567890125LL;
        QVERIFY(copy.saveNoticeHistory(history));
        QCOMPARE(copy.noticeHistory(), history);
        QFile file(dir.filePath("notifications.json"));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(R"({"cleared":0,"rows":[{"id":"secret"}]})");
        file.close();
        QVERIFY(copy.noticeHistory().isEmpty());
    }

    void recentStations() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QStringList ids{"wbz-fm", "custom-123", "weei-fm"};
        {
            Profile owner(dir.path());
            QVERIFY(owner.recentStations().isEmpty());
            QVERIFY(owner.saveRecentStations(ids));
            QVERIFY(!owner.saveRecentStations({"wbz-fm", "wbz-fm"}));
            QVERIFY(!owner.saveRecentStations({"https://example.com/live"}));
            QStringList tooMany;
            for (int i = 0; i < 11; ++i)
                tooMany.append(QString::number(i));
            QVERIFY(!owner.saveRecentStations(tooMany));
            QVERIFY(!Profile(dir.path()).saveRecentStations({}));
            QVERIFY(owner.settings().isEmpty());
        }
        Profile copy(dir.path());
        QCOMPARE(copy.recentStations(), ids);
        QVERIFY(copy.saveRecentStations({}));
        QVERIFY(copy.recentStations().isEmpty());
        QFile file(dir.filePath("recent-stations.json"));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(R"(["wbz-fm",3])");
        file.close();
        QVERIFY(copy.recentStations().isEmpty());
    }

    void windowPreferences() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        {
            Profile owner(dir.path());
            QCOMPARE(owner.launchMode(), "full");
            QVERIFY(!owner.startsCompact() && !owner.compactOnTop());
            QVERIFY(!owner.saveWindowPreferences("other", true, true));
            QVERIFY(owner.saveWindowPreferences("compact", true, false));
            QVERIFY(owner.startsCompact());
            QVERIFY(!Profile(dir.path()).saveWindowPreferences("full", false, false));
        }
        {
            Profile next(dir.path());
            QVERIFY(next.startsCompact() && next.compactOnTop());
            QVERIFY(next.saveWindowPreferences("last", false, false));
            QVERIFY(!next.startsCompact());
            QVERIFY(next.saveWindowPreferences("last", false, true));
            QVERIFY(!QFile::exists(dir.filePath("profile.json")));
        }
        QVERIFY(Profile(dir.path()).startsCompact());
        QFile file(dir.filePath("window.json"));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write(R"({"launchMode":"last","lastCompact":"true","compactOnTop":true})");
        file.close();
        Profile fallback(dir.path());
        QVERIFY(fallback.isOpen() && !fallback.startsCompact() && !fallback.compactOnTop());
        QVERIFY(file.remove());
        QVERIFY(QDir().mkdir(file.fileName()));
        QVERIFY(!fallback.saveWindowPreferences("compact", true, false));
        QCOMPARE(fallback.launchMode(), "full");
    }

    void compactWindowSize() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        {
            Profile owner(dir.path());
            QCOMPARE(owner.compactSize(), QSize(480, 480));
            QVERIFY(owner.saveCompactSize({480, 320}));
            QVERIFY(!owner.saveCompactSize({359, 320}));
            QVERIFY(!owner.saveCompactSize({480, 239}));
            QVERIFY(!owner.saveCompactSize({480, 20000}));
            QVERIFY(owner.settings().isEmpty());
        }
        Profile next(dir.path());
        QCOMPARE(next.compactSize(), QSize(480, 320));
        QFile file(dir.filePath("compact-size.json"));
        QVERIFY(file.open(QIODevice::WriteOnly));
        file.write("[500, -1]");
        file.close();
        QCOMPARE(next.compactSize(), QSize(480, 480));
        QVERIFY(next.saveCompactSize({360, 240}));
        QCOMPARE(next.compactSize(), QSize(360, 240));
    }

    void displayPreferences() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QVariantMap prefs{{"startPage", "library"}, {"scoreDensity", "comfortable"},
                                {"favoriteOrder", true}, {"motion", false}};
        {
            Profile owner(dir.path());
            for (const auto page : {"following", "scores", "standings", "radio", "library"})
                QVERIFY(owner.save({{"startPage", page}}));
            QVERIFY(owner.save({{"scoreDensity", "compact"}}));
            QVERIFY(owner.save(prefs));
            QVERIFY(!owner.save({{"startPage", "Scores"}, {"favoriteOrder", false}}));
            QVERIFY(!owner.save({{"startPage", 1}}));
            QVERIFY(!owner.save({{"scoreDensity", "dense"}}));
            QVERIFY(!owner.save({{"scoreDensity", false}}));
            QVERIFY(!owner.save({{"favoriteOrder", 0}}));
            QVERIFY(!owner.save({{"favoriteOrder", "true"}}));
            QCOMPARE(owner.settings(), prefs);
        }
        {
            Profile next(dir.path());
            QCOMPARE(next.settings(), prefs);
            QVERIFY(next.save({{"startPage", "following"}, {"scoreDensity", "standard"}, {"favoriteOrder", false}}));
        }
        const QVariantMap expected{{"motion", false}};
        QCOMPARE(Profile(dir.path()).settings(), expected);
    }
    void stationChecksOptIn() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        {
            Profile owner(dir.path());
            QVERIFY(!owner.settings().contains("checkFavoriteStations"));
            QVERIFY(owner.save({{"checkFavoriteStations", true}}));
        }
        {
            Profile next(dir.path());
            QCOMPARE(next.settings()["checkFavoriteStations"], QVariant(true));
            QVERIFY(!next.save({{"checkFavoriteStations", "true"}}));
            QVERIFY(!next.save({{"stationHealth", QVariantMap{{"wbz-fm", "ok"}}}}));
            QVERIFY(next.save({{"checkFavoriteStations", false}}));
        }
        QVERIFY(Profile(dir.path()).settings().isEmpty());
    }
    void desktopAccentOptIn() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        {
            Profile owner(dir.path());
            QVERIFY(owner.save({{"motion", false}, {"omarchyAccent", true}}));
        }
        {
            Profile next(dir.path());
            QCOMPARE(next.settings()["omarchyAccent"], QVariant(true));
            QVERIFY(!next.save({{"omarchyAccent", 0}}));
            QVERIFY(next.save({{"omarchyAccent", false}}));
        }
        const QVariantMap expected{{"motion", false}};
        QCOMPARE(Profile(dir.path()).settings(), expected);
    }
    void rememberedOutputs() {
        QTemporaryDir dir;
        QVariantMap speaker{{"id", "airplay-0123456789abcdef0123456789abcdef"},
                            {"name", "TV"}, {"delayMs", 30000}, {"paired", true}};
        const QVariantList saved{speaker};
        {
            Profile p(dir.path());
            QVERIFY(p.save({{"rememberedOutputs", saved}, {"defaultDelayMs", 100}}));
            for (int bad : {-100, 11, 30100})
                QVERIFY(!p.save({{"defaultDelayMs", bad}}));
            QVERIFY(!p.save({{"rememberedOutputs", QVariantList{speaker, speaker}}}));
            for (const auto &[key, value] : QVariantMap{{"credentials", "secret"}, {"pin", "1234"},
                        {"id", "192.168.1.9"}, {"name", "Bad\nname"}, {"delayMs", 200.5}}.asKeyValueRange()) {
                auto invalid = speaker;
                invalid[key] = value;
                QVERIFY(!p.save({{"rememberedOutputs", QVariantList{invalid}}}));
            }
        }
        Profile next(dir.path());
        QCOMPARE(next.settings()["rememberedOutputs"].toList(), saved);
        QCOMPARE(next.settings()["defaultDelayMs"].toInt(), 100);
        QVERIFY(next.save({{"rememberedOutputs", QVariantList{}}}));
    }

    void scheduleCache() {
        QTemporaryDir dir;
        const QString data = R"({"version":1,"entries":[]})";
        {
            Profile owner(dir.path());
            QVERIFY(owner.readScheduleCache().isEmpty());
            QVERIFY(owner.writeScheduleCache(data));
            Profile other(dir.path());
            QVERIFY(!other.writeScheduleCache("{}"));
            QVERIFY(other.readScheduleCache().isEmpty());
            QVERIFY(!owner.writeScheduleCache(QString(2200000, QChar(0x00e9))));
            QCOMPARE(owner.readScheduleCache(), data);
            QVERIFY(owner.settings().isEmpty());
        }
        Profile next(dir.path());
        QCOMPARE(next.readScheduleCache(), data);
        QFile file(dir.filePath("schedule-cache.json"));
        QVERIFY(file.resize(4 * 1024 * 1024 + 1));
        QVERIFY(next.readScheduleCache().isEmpty());
        QVERIFY(next.writeScheduleCache("{}"));
        QCOMPARE(next.readScheduleCache(), "{}");
    }

    void customStations() {
        QTemporaryDir dir;
        Stations stations(dir.path());
        QCOMPARE(stations.entries().size(), 121);
        QSet<QString> ids;
        for (const auto &entry : stations.entries()) {
            const auto row = entry.toMap();
            ids.insert(row.value("id").toString());
            QVERIFY(!row.contains("streamUrl"));
            QVERIFY(!row.value("website").toString().isEmpty());
            QVERIFY(QFile::exists(":/assets/stations/" + QFileInfo(row.value("artwork").toString()).fileName()));
        }
        QCOMPARE(ids.size(), 121);
        const auto address = QStringLiteral("https://radio.example/live?channel=1");
        for (const auto &bad : {"file:///tmp/test", "ftp://example.org", "http://a:b@example.org/",
                                "http://localhost/#foo", "https://", "not a URL"})
            QVERIFY(stations.store({}, "Name", {}, bad).isEmpty());
        const auto id = stations.store({}, "My station", "Home", address);
        QVERIFY(!id.isEmpty());
        QCOMPARE(stations.entries().size(), 122);
        QVERIFY(!stations.entries().last().toMap().contains("url"));
        Stations reopened(dir.path());
        QCOMPARE(reopened.url(id), address);
        QCOMPARE(reopened.store(id, "Edited", {}, address), id);
        QVERIFY(!reopened.remove("weei-fm"));
        QVERIFY(reopened.remove(id));
        QCOMPARE(Stations(dir.path()).entries().size(), 121);
        QFile corrupt(dir.filePath("stations.json"));
        QVERIFY(corrupt.open(QIODevice::WriteOnly));
        corrupt.write("broken");
        corrupt.close();
        Stations safe(dir.path());
        QVERIFY(!safe.error().isEmpty());
        QVERIFY(safe.store({}, "Test", {}, address).isEmpty());
        QVERIFY(corrupt.open(QIODevice::ReadOnly));
        QCOMPARE(corrupt.readAll(), "broken");
    }
    void fullCustomCatalog() {
        QTemporaryDir dir;
        const QString address = "https://radio.example/live";
        QJsonArray entries;
        for (int i = 0; i < 64; ++i)
            entries.append(QJsonObject{{"id", QString("custom-%1").arg(i)}, {"name", "Station"},
                                       {"city", ""}, {"url", address}});
        QFile file(dir.filePath("stations.json"));
        QVERIFY(file.open(QIODevice::WriteOnly));
        const auto bytes = QJsonDocument(entries).toJson();
        QCOMPARE(file.write(bytes), bytes.size());
        file.close();

        Stations stations(dir.path());
        QVERIFY(stations.error().isEmpty());
        QVERIFY(stations.store({}, "Extra", {}, address).isEmpty());
        QVERIFY(!stations.error().isEmpty());
        QCOMPARE(stations.store("custom-63", "Edited", {}, address), QString("custom-63"));
        Stations reopened(dir.path());
        QVERIFY(reopened.error().isEmpty());
        QCOMPARE(reopened.entries().last().toMap().value("name").toString(), QString("Edited"));
    }
    void alertHistory() {
        QTemporaryDir dir;
        const QVariantMap entry{{"fingerprint", "nhl:912:score:1:2"}, {"seenAt", 1750000000000LL}};
        auto history = [](QVariantList entries) {
            return QVariantMap{{"alertHistory", QVariantMap{{"schemaVersion", 1}, {"fingerprints", entries}}}};
        };
        {
            Profile profile(dir.path());
            QVERIFY(profile.save(history({entry})));
            QVERIFY(!profile.save(history({QVariantMap{{"fingerprint", "abc"}, {"seenAt", -1}}})));
            QVERIFY(!profile.save(history({QVariantMap{{"fingerprint", "a\nb"}, {"seenAt", 123}}})));
            QVERIFY(!profile.save(history(QVariantList(129, entry))));
            QVERIFY(!profile.save({{"alertHistory", 2}}));
        }
        Profile reopened(dir.path());
        QCOMPARE(reopened.settings(), history({entry}));
    }
    void dailyPreferences() {
        QTemporaryDir dir;
        Profile p(dir.path());
        const QStringList all{"nhl", "mlb", "nba", "nfl", "college-football",
                              "mens-college-basketball", "eng.1", "usa.1"};
        QVERIFY(p.save({{"enabledLeagues", all}, {"followedLeagues", all}, {"rewindMinutes", 0},
                        {"showOdds", false}, {"background", false}, {"ticker", true},
                        {"alerts", true}, {"reminderMinutes", 15}, {"quietStart", 1320}, {"quietEnd", 420}}));
        QVERIFY(!p.save({{"rewindMinutes", 1}}));
        QVERIFY(!p.save({{"quietEnd", 1440}}));
        QVERIFY(!p.save({{"quietStart", 15.5}}));
        QVERIFY(!p.save({{"showOdds", 1}}));
        QVERIFY(!p.save({{"reminderMinutes", -1}}));
        QCOMPARE(p.settings()["enabledLeagues"].toStringList(), all);
    }
    void advancedPreferences() {
        QTemporaryDir dir;
        const QVariantMap options{{"startAlerts", true}, {"scoreAlerts", false}, {"closeAlerts", true},
                                  {"finalAlerts", false}, {"reminders", true}};
        const QVariantMap prefs{{"startAlerts", false}, {"closeAlerts", true}, {"desktopAlerts", false},
                                {"reminders", false}, {"reminderMinutes", 60}, {"tickerPosition", "top"},
                                {"tickerSpeed", "fast"}, {"snoozedUntilMs", 1780000000000LL},
                                {"teamAlerts", QVariantMap{{"eng.1:349", options}}}};
        {
            Profile profile(dir.path());
            QVERIFY(profile.save(prefs));
            QVERIFY(!profile.save({{"rewindMinutes", 60}}));
            QVERIFY(!profile.save({{"tickerPosition", "center"}}));
            QVERIFY(!profile.save({{"tickerSpeed", 3}}));
            QVERIFY(!profile.save({{"snoozedUntilMs", -1}}));
            QVERIFY(!profile.save({{"snoozedUntilMs", 1.2}}));
            QVERIFY(!profile.save({{"teamAlerts", QVariantMap{{"bad id", options}}}}));
            auto invalid = options;
            invalid["reminders"] = 1;
            QVERIFY(!profile.save({{"teamAlerts", QVariantMap{{"nhl:6", invalid}}}}));
            invalid.remove("reminders");
            QVERIFY(!profile.save({{"teamAlerts", QVariantMap{{"nhl:6", invalid}}}}));
        }
        QCOMPARE(QJsonObject::fromVariantMap(Profile(dir.path()).settings()), QJsonObject::fromVariantMap(prefs));
    }
    void teamReminderLead() {
        QTemporaryDir dir;
        QVariantMap options{{"startAlerts", true}, {"scoreAlerts", false}, {"closeAlerts", true},
                            {"finalAlerts", false}, {"reminders", true}};
        const auto prefs = [&] { return QVariantMap{{"teamAlerts", QVariantMap{{"nhl:6", options}}}}; };
        {
            Profile profile(dir.path());
            for (int lead : {5, 15, 30, 60}) {
                options["reminderMinutes"] = lead;
                QVERIFY(profile.save(prefs()));
            }
            for (const auto &lead : QVariantList{0, 10, -5, 30.5, "60", true}) {
                options["reminderMinutes"] = lead;
                QVERIFY(!profile.save(prefs()));
            }
        }
        options["reminderMinutes"] = 60;
        Profile reopened(dir.path());
        QCOMPARE(QJsonObject::fromVariantMap(reopened.settings()), QJsonObject::fromVariantMap(prefs()));
        options.remove("reminderMinutes");
        QVERIFY(reopened.save(prefs()));
    }
    void teamRecordings() {
        QTemporaryDir dir;
        const QVariantMap rule{{"durationMinutes", 180}, {"preRollSeconds", 300},
                               {"postRollSeconds", 1800}, {"allowUsual", false}};
        auto overtime = rule;
        overtime.insert("autoExtend", true);
        const QVariantMap prefs{{"teamRecordings", QVariantMap{{"nhl:29", overtime}, {"usa.1:189", rule}}},
                                {"teamRecordSkips", QVariantMap{{"nhl:2026020594", 1800000000000LL}}}};
        {
            Profile profile(dir.path());
            QVERIFY(profile.save(prefs));
            for (const auto id : {"nhl:", "mlb:0", "nhl:1:1", "bad:2", "engx1:2"})
                QVERIFY(!profile.save({{"teamRecordings", QVariantMap{{id, rule}}}}));
            auto invalid = rule;
            for (const auto &[key, value] : QVariantMap{{"durationMinutes", 481}, {"preRollSeconds", 30},
                    {"postRollSeconds", -60}, {"allowUsual", 1}, {"autoExtend", 1}, {"extra", true}}.asKeyValueRange()) {
                invalid = rule;
                invalid[key] = value;
                QVERIFY(!profile.save({{"teamRecordings", QVariantMap{{"nhl:29", invalid}}}}));
            }
            QVERIFY(!profile.save({{"teamRecordSkips", QVariantMap{{"nhl:1", -1}}}}));
            QVariantMap many;
            for (int i = 1; i <= 17; ++i)
                many.insert(QString("nfl:%1").arg(i), rule);
            QVERIFY(!profile.save({{"teamRecordings", many}}));
        }
        Profile reopened(dir.path());
        QCOMPARE(QJsonObject::fromVariantMap(reopened.settings()), QJsonObject::fromVariantMap(prefs));
        QVERIFY(reopened.save({{"teamRecordings", QVariantMap{}}, {"teamRecordSkips", QVariantMap{}}}));
        QVERIFY(reopened.settings().isEmpty());
    }

    void listeningPreferences() {
        QTemporaryDir dir;
        const QVariantMap prefs{
            {"spoilerMode", true},
            {"protectedGames", QStringList{"nhl:123", "mlb:789"}},
            {"teamStations", QVariantMap{{"nhl:6", "wbz-fm"}}},
            {"gameStations", QVariantMap{{"nhl:123", "weei-fm"}}}};
        {
            Profile profile(dir.path());
            QVERIFY(profile.save(prefs));
            QVERIFY(!profile.save({{"spoilerMode", 1}}));
            QVERIFY(!profile.save({{"protectedGames", QStringList{"nhl:1", "nhl:1"}}}));
            QVERIFY(!profile.save({{"protectedGames", QStringList{"bad id"}}}));
            QVERIFY(!profile.save({{"teamStations", QVariantMap{{"nhl:6", "https://example.org"}}}}));
            QVERIFY(!profile.save({{"teamStations", true}, {"spoilerMode", false}}));
        }
        Profile restored(dir.path());
        QCOMPARE(QJsonObject::fromVariantMap(restored.settings()), QJsonObject::fromVariantMap(prefs));
        QVERIFY(restored.save({{"protectedGames", QStringList{}}, {"teamStations", QVariantMap{}}}));
    }
    void ownershipAndRestart() {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const auto path = dir.filePath("space in path");
        {
            Profile first(path);
            QVERIFY(first.isOpen());
            QVERIFY(first.save({{"stationId", "weei-fm"},
                                {"gameId", "nhl-bru-tor"},
                                {"favoriteStations", QStringList{"wbz-fm", "weei-fm"}},
                                {"favoriteTeams", QStringList{"bru", "bos"}},
                                {"gameStations", QVariantMap{{"nhl-bru-tor", "wbz-fm"}}}}));
            QVERIFY(first.save({{"motion", false}, {"volume", 0.42}, {"highContrast", true}}));
            Profile other(path);
            QVERIFY(!other.isOpen());
            QVERIFY(!other.save({{"motion", true}}));
        }
        Profile reopened(path);
        QVERIFY(reopened.isOpen());
        const auto prefs = reopened.settings();
        QCOMPARE(prefs["volume"].toDouble(), 0.42);
        QCOMPARE(prefs["stationId"].toString(), "weei-fm");
        QCOMPARE(prefs["favoriteStations"].toStringList(), QStringList({"wbz-fm", "weei-fm"}));
        QCOMPARE(prefs["gameStations"].toMap()["nhl-bru-tor"].toString(), "wbz-fm");
        QVERIFY(!prefs["motion"].toBool());
        QVERIFY(prefs["highContrast"].toBool());
    }
    void followingPreferences() {
        QTemporaryDir dir;
        const QVariantMap following{
            {"enabledLeagues", QStringList{"nhl", "mlb"}},
            {"followedLeagues", QStringList{"nhl"}},
            {"favoriteTeams", QStringList{"mlb:2", "nhl:6"}},
            {"watchedGames", QVariantMap{{"nhl:123", 1800000000000LL}}}};
        {
            Profile profile(dir.path());
            QVERIFY(profile.save(following));
            QVERIFY(!profile.save({{"enabledLeagues", QStringList{"nhl", "nhl"}}}));
            QVERIFY(!profile.save({{"followedLeagues", QStringList{"bad"}}}));
            QVERIFY(!profile.save({{"watchedGames", QVariantMap{{"nhl:123", -1}}}}));
            QVERIFY(!profile.save({{"watchedGames", QVariantMap{{"mlb:1", "never"}}}}));
            QVariantMap tooMany;
            for (int i = 0; i < 33; ++i)
                tooMany.insert(QString::number(i), 1800000000000LL);
            QVERIFY(!profile.save({{"watchedGames", tooMany}}));
        }
        Profile reopened(dir.path());
        QVERIFY(reopened.isOpen());
        QCOMPARE(QJsonObject::fromVariantMap(reopened.settings()), QJsonObject::fromVariantMap(following));
        QVERIFY(reopened.save({{"enabledLeagues", QStringList{}}, {"watchedGames", QVariantMap{}}}));
    }
    void invalidInputsLeaveFileAlone() {
        QTemporaryDir dir;
        Profile p(dir.path());
        QVERIFY(p.save({{"motion", true}}));
        QFile file(dir.filePath("profile.json"));
        QVERIFY(file.open(QIODevice::ReadOnly));
        const auto original = file.readAll();
        file.close();
        for (const auto &patch :
             QList<QVariantMap>{{{"volume", 1.5}},
                                {{"unmuteVolume", 1.01}},
                                {{"unmuteVolume", 0}},
                                {{"unmuteVolume", false}},
                                {{"volume", "0.7"}},
                                {{"favoriteTeams", QStringList{"bos", "bos"}}},
                                {{"gameStations", QVariantMap{{"foo", "file:///etc"}}}},
                                {{"stationId", "https://example.com"}},
                                {{"unknown", true}},
                                {{"motion", 1}}}) {
            QVERIFY(!p.save(patch));
            QVERIFY(!p.error().isEmpty());
        }
        QVERIFY(file.open(QIODevice::ReadOnly));
        QCOMPARE(file.readAll(), original);
        QCOMPARE(p.settings().size(), 1);
    }
    void unknownProfileCannotBeOverwritten() {
        QTemporaryDir dir;
        for (const auto &bytes :
             QList<QByteArray>{"", "{", R"({"version":1})", R"({"version":1,"settings":{"volume":0.5})",
                               R"({"version":2,"settings":{}})", R"({"version":1,"settings":{"future":true}})",
                               R"({"version":1,"settings":{"volume":true}})", QByteArray(65537, ' ')}) {
            QFile file(dir.filePath("profile.json"));
            QVERIFY(file.open(QIODevice::WriteOnly));
            QCOMPARE(file.write(bytes), bytes.size());
            file.close();
            Profile p(dir.path());
            QVERIFY(!p.isOpen());
            QVERIFY(!p.save({{"volume", 0.3}}));
            QVERIFY(file.open(QIODevice::ReadOnly));
            QCOMPARE(file.readAll(), bytes);
        }
    }
    void oldProfileSurvivesInterruptedWrite() {
        QTemporaryDir dir;
        QFile file(dir.filePath("profile.json"));
        const QByteArray old = R"({"version":1,"settings":{"stationId":"retired-id","background":false}})";
        QVERIFY(file.open(QIODevice::WriteOnly));
        QCOMPARE(file.write(old), old.size());
        file.close();
        {
            QSaveFile interrupted(file.fileName());
            QVERIFY(interrupted.open(QIODevice::WriteOnly));
            QCOMPARE(interrupted.write("{"), 1);
            // Destruction before commit must leave the last version readable.
        }
        {
            Profile profile(dir.path());
            QVERIFY(profile.isOpen());
            QVERIFY(profile.save({{"background", false}}));
            QVERIFY(file.open(QIODevice::ReadOnly));
            QCOMPARE(file.readAll(), old);
            file.close();
            QVERIFY(profile.save({{"motion", true}}));
        }
        Profile reopened(dir.path());
        QVERIFY(reopened.isOpen());
        QCOMPARE(reopened.settings()["stationId"], QVariant("retired-id"));
        QCOMPARE(reopened.settings()["background"], QVariant(false));
        QCOMPARE(reopened.settings()["motion"], QVariant(true));
    }
    void externalChangesSurviveSave() {
        QTemporaryDir dir;
        QFile file(dir.filePath("profile.json"));
        Profile profile(dir.path());
        QVERIFY(profile.save({{"motion", true}}));
        const auto before = profile.settings();
        QSignalSpy changed(&profile, &Profile::settingsChanged);
        QVERIFY(file.remove());
        QVERIFY(!profile.save({{"motion", false}}));
        QVERIFY(!file.exists());
        for (const auto &bytes : QList<QByteArray>{"", "{", R"({"version":2,"settings":{}})",
                                                  R"({"version":1,"settings":{"volume":0.9}})"}) {
            QVERIFY(file.open(QIODevice::WriteOnly));
            QCOMPARE(file.write(bytes), bytes.size());
            file.close();
            QVERIFY(!profile.save({{"motion", false}}));
            QVERIFY(!profile.error().isEmpty());
            QVERIFY(file.open(QIODevice::ReadOnly));
            QCOMPARE(file.readAll(), bytes);
            file.close();
        }
        QCOMPARE(profile.settings(), before);
        QCOMPARE(changed.count(), 0);
    }
#ifdef Q_OS_UNIX
    void linkedProfileIsNeverWritten() {
        QTemporaryDir dir;
        QFile target(dir.filePath("target.json"));
        const auto path = dir.filePath("profile.json");
        {
            Profile owner(dir.path());
            QVERIFY(owner.isOpen());
            QVERIFY(target.link(path));
            QVERIFY(!owner.save({{"motion", false}}));
            QVERIFY(!target.exists());
        }
        QVERIFY(!Profile(dir.path()).isOpen());
        QVERIFY(target.open(QIODevice::WriteOnly));
        const QByteArray original = R"({"version":1,"settings":{}})";
        QCOMPARE(target.write(original), original.size());
        target.close();
        Profile profile(dir.path());
        QVERIFY(!profile.isOpen());
        QVERIFY(!profile.save({{"motion", false}}));
        QVERIFY(QFileInfo(path).isSymLink());
        QVERIFY(target.open(QIODevice::ReadOnly));
        QCOMPARE(target.readAll(), original);
    }
#endif
    void failedCommitLeavesMemoryAlone() {
        QTemporaryDir dir;
        Profile p(dir.path());
        QVERIFY(p.isOpen());
        QVERIFY(QDir().mkdir(dir.filePath("profile.json")));
        QVERIFY(!p.save({{"motion", false}}));
        QVERIFY(p.settings().isEmpty());
        QVERIFY(!p.error().isEmpty());
    }
};
QTEST_GUILESS_MAIN(ProfileTests)
#include "profile.moc"

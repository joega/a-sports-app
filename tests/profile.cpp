#include "profile.h"
#include <QtTest>

class ProfileTests : public QObject {
    Q_OBJECT
  private slots:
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
             QList<QByteArray>{"{", R"({"version":2,"settings":{}})",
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

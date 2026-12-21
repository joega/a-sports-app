#include "profile.h"
#include "radioimport.h"
#include "stations.h"
#include <QtTest>

class RadioImportTests : public QObject {
    Q_OBJECT
  private slots:
    void desktop();
    void widget();
    void invalid();
};

void RadioImportTests::desktop() {
    const auto data = R"({
        "Listening":{"Station":"custom-a","Volume":37,"Muted":false,"Theme":2},
        "Favorites":{"custom-a":true,"weei-fm":true,"wbz-fm":true,"wscr":false,"custom-b":true},
        "Buffer":-1,"Minutes":85,"Background":"always","AnnounceStarts":true,
        "Custom":[{"ID":"custom-b","Name":"B","StreamURL":"https://example.org/b"},
                  {"ID":"custom-a","Name":"A","StreamURL":"https://example.org/a?secret=123"}],
        "Details":{"custom-a":{"City":"Boston","Country":"US","Website":"https://example.org"}}
    })";
    QStringList warnings;
    QString error;
    const auto result = RadioImport::convert(data, false, warnings, error);
    QVERIFY(error.isEmpty());
    QVERIFY(warnings.isEmpty());
    const auto settings = result["settings"].toMap();
    QVERIFY(Profile::validSettings(settings));
    QCOMPARE(settings["favoriteStations"].toStringList(),
             QStringList({"wbz-fm", "weei-fm", "custom-b", "custom-a"}));
    QCOMPARE(settings["stationId"], "custom-a");
    QCOMPARE(settings["volume"].toDouble(), .37);
    const auto muted = RadioImport::convert(QByteArray(data).replace("false", "true"), false, warnings, error);
    QCOMPARE(muted["settings"].toMap()["volume"], 0.0);
    QCOMPARE(muted["settings"].toMap()["unmuteVolume"], 0.37);
    QCOMPARE(settings["rewindMinutes"].toInt(), 0);
    QCOMPARE(settings["background"], true);
    QCOMPARE(settings["recordMinutes"].toInt(), 85);
    for (int minutes : {1, 720})
        QVERIFY(Profile::validSettings({{"recordMinutes", minutes}}));
    for (double minutes : {0., 2.5, 721.})
        QVERIFY(!Profile::validSettings({{"recordMinutes", minutes}}));
    QStringList invalidWarnings;
    const auto invalid = RadioImport::convert(R"({"Buffer":5,"Minutes":721})", false, invalidWarnings, error);
    QVERIFY(!invalid["settings"].toMap().contains("recordMinutes"));
    QVERIFY(!invalidWarnings.isEmpty());
    const auto busy = RadioImport::convert(QByteArray(data).replace("always", "busy"), false, warnings, error);
    QCOMPARE(busy["settings"].toMap()["background"].toString(), "busy");
    QVERIFY(Profile::validSettings(busy["settings"].toMap()));
    QVERIFY(!Profile::validSettings({{"background", "unknown"}}));
    QVERIFY(!settings.contains("alerts"));
    QVERIFY(!QJsonDocument::fromVariant(settings).toJson().contains("secret"));
    const auto rows = result["stations"].toList();
    QCOMPARE(rows.size(), 2);
    QVERIFY(Stations::validEntry(rows.last().toMap()));
    QCOMPARE(rows.last().toMap()["city"], "Boston");
    QCOMPARE(rows.last().toMap()["url"], "https://example.org/a?secret=123");
}

void RadioImportTests::widget() {
    const auto shell = R"({"bar":{"right":[
      {"id":"other","favorites":["private"]},
      {"id":"io.github.joega.yakker","muted":true,"volume":81,"bufferMinutes":15,
       "stationId":"user-0123456789abcdef0123456789abcdef","private":"secret",
       "favorites":["weei-fm","user-0123456789abcdef0123456789abcdef","weei-fm"]},
      {"id":"io.github.joega.yakker","favorites":["wbz-fm","weei-fm"]}]}})";
    const auto backup = RadioImport::widgetBackup(shell);
    QVERIFY(!backup.contains("private"));
    QVERIFY(!backup.contains("secret"));
    QVERIFY(RadioImport::widgetBackup(R"({"id":"other"})").isEmpty());
    QString error;
    QStringList warnings;
    const auto plan = RadioImport::convert(shell, true, warnings, error);
    QCOMPARE(RadioImport::convert(backup, true, warnings, error), plan);
    const auto settings = plan["settings"].toMap();
    const auto id = QStringLiteral("custom-user-0123456789abcdef0123456789abcdef");
    QVERIFY(Profile::validSettings(settings));
    QCOMPARE(settings["favoriteStations"].toStringList(), QStringList({"weei-fm", id, "wbz-fm"}));
    QCOMPARE(settings["stationId"], id);
    QCOMPARE(settings["volume"], 0.0);
    QCOMPARE(settings["unmuteVolume"], 0.81);
    QCOMPARE(settings["rewindMinutes"], 15);
    const auto stations = RadioImport::convert(R"([{"id":"user-0123456789abcdef0123456789abcdef",
        "name":"A","city":"Boston","streamUrl":"https://example.org/a"}])", true, warnings, error);
    const auto migrated = RadioImport::convert(R"({"Custom":[{"ID":"user-0123456789abcdef0123456789abcdef",
        "Name":"A","StreamURL":"https://example.org/a"}],
        "Details":{"user-0123456789abcdef0123456789abcdef":{"City":"Boston"}}})", false, warnings, error);
    QVERIFY(error.isEmpty());
    QVERIFY(warnings.isEmpty());
    QCOMPARE(stations, migrated);
    QCOMPARE(stations["stations"].toList().value(0).toMap()["id"], id);
}

void RadioImportTests::invalid() {
    QString error;
    QStringList warnings;
    for (const auto data : {"{", "[]", "{}", R"({"Custom":{}})", R"({"Favorites":[]})"}) {
        QVERIFY(RadioImport::convert(data, false, warnings, error).isEmpty());
        QVERIFY(!error.isEmpty());
    }
    const auto result = RadioImport::convert(R"({
      "Custom":[{"ID":"custom-x","Name":"X","StreamURL":"https://login:secret@example.org/live"}],
      "Listening":{"Volume":101,"Station":"https://example.org/secret"},"Buffer":7,
      "Favorites":{"https://example.org/secret":true,"wbz-fm":true}
    })", false, warnings, error);
    QVERIFY(error.isEmpty());
    QVERIFY(!warnings.isEmpty());
    QVERIFY(!warnings.join(' ').contains("secret"));
    QVERIFY(result["stations"].toList().isEmpty());
    QCOMPARE(result["settings"].toMap().size(), 1);
    QCOMPARE(result["settings"].toMap()["favoriteStations"].toStringList(), QStringList{"wbz-fm"});
}

QTEST_GUILESS_MAIN(RadioImportTests)
#include "radioimport.moc"

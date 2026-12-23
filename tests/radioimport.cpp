#include "profile.h"
#include "radioimport.h"
#include "stations.h"
#include <QtTest>

class RadioImportTests : public QObject {
    Q_OBJECT
  private slots:
    void desktop();
    void widget();
    void oversizedCity();
    void yakkerLimits();
    void invalid();
    void customDirectory();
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
    QCOMPARE(rows.last().toMap()["country"], "US");
    QCOMPARE(rows.last().toMap()["website"], "https://example.org");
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
        "name":"A","city":"Boston","country":"US","website":"https://example.org","streamUrl":"https://example.org/a"}])", true, warnings, error);
    const auto migrated = RadioImport::convert(R"({"Custom":[{"ID":"user-0123456789abcdef0123456789abcdef",
        "Name":"A","StreamURL":"https://example.org/a"}],
        "Details":{"user-0123456789abcdef0123456789abcdef":{"City":"Boston","Country":"US","Website":"https://example.org"}}})", false, warnings, error);
    QVERIFY(error.isEmpty());
    QVERIFY(warnings.isEmpty());
    QCOMPARE(stations, migrated);
    QCOMPARE(stations["stations"].toList().value(0).toMap()["id"], id);
}

void RadioImportTests::yakkerLimits() {
    const auto name = QString(128, QChar(0x00e9));
    const auto city = QString(128, 'C');
    const auto url = QStringLiteral("https://example.org/station/").leftJustified(4096, 'x');
    const QJsonObject station{{"ID", "custom-a"}, {"Name", name}, {"StreamURL", url}};
    const QJsonObject details{{"custom-a", QJsonObject{{"City", city}}}};
    const QJsonObject source{{"Custom", QJsonArray{station}}, {"Details", details}};
    QString error;
    QStringList warnings;
    const auto result = RadioImport::convert(QJsonDocument(source).toJson(), false, warnings, error);
    QVERIFY(error.isEmpty());
    QVERIFY(warnings.isEmpty());
    const auto row = result["stations"].toList().value(0).toMap();
    QCOMPARE(row["name"], name);
    QCOMPARE(row["city"], city);
    QCOMPARE(row["url"], url);
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    Stations store(dir.path());
    const auto id = store.store({}, name, city, url);
    QVERIFY(!id.isEmpty());
    QVERIFY(store.store(id, name + 'x', city, url).isEmpty());
    QVERIFY(store.store(id, name, city + 'x', url).isEmpty());
    QVERIFY(store.store(id, name, city, url + 'x').isEmpty());
    Stations reopened(dir.path());
    QCOMPARE(reopened.url(id), url);
    QCOMPARE(reopened.entries().last().toMap()["name"], name);
    QVERIFY(!reopened.entries().last().toMap().contains("url"));
}

void RadioImportTests::oversizedCity() {
    for (bool widget : {false, true}) {
        QByteArray input = widget
            ? R"([{"id":"custom-x","name":"X","streamUrl":"https://example.org/live","city":"CITY","country":"US"}])"
            : R"({"Custom":[{"ID":"custom-x","Name":"X","StreamURL":"https://example.org/live"}],
                 "Details":{"custom-x":{"City":"CITY","Country":"US"}},"Favorites":{"custom-x":true}})";
        QString error;
        QStringList warnings;
        const auto result = RadioImport::convert(input.replace("CITY", QByteArray(129, 'x')), widget, warnings, error);
        QVERIFY(error.isEmpty());
        QCOMPARE(warnings, QStringList{"Ignored an invalid custom station city."});
        const auto rows = result["stations"].toList();
        QCOMPARE(rows.size(), 1);
        const auto row = rows.first().toMap();
        QVERIFY(Stations::validEntry(row));
        QCOMPARE(row["city"].toString(), QString());
        QCOMPARE(row["country"], "US");
        QCOMPARE(row["url"], "https://example.org/live");
        if (!widget)
            QCOMPARE(result["settings"].toMap()["favoriteStations"].toStringList(), QStringList{"custom-x"});
    }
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

void RadioImportTests::customDirectory() {
    QTemporaryDir dir;
    QVERIFY(dir.isValid());
    const auto address = QStringLiteral("https://stream.invalid/live?private=1");
    Stations store(dir.path());
    const auto legacy = store.store({}, "Original", {}, address);
    QVERIFY(!legacy.isEmpty());
    const auto id = store.store({}, "Local radio", "Kingston", address, " Canada ", " https://radio.invalid/guide ");
    QVERIFY(!id.isEmpty());
    Stations reopened(dir.path());
    QCOMPARE(reopened.url(legacy), address);
    QCOMPARE(reopened.url(id), address);
    const auto row = reopened.entries().last().toMap();
    QCOMPARE(row["country"], "Canada");
    QCOMPARE(row["website"], "https://radio.invalid/guide");
    QVERIFY(!QJsonDocument::fromVariant(reopened.entries()).toJson().contains("private"));
    for (const auto &bad : QStringList{"ftp://example.org", "https://", "https://name:private@example.org",
                                       address, address + "#player", "https://stream.invalid:443/live?private=1",
                                       "https://stream.invalid/folder/../live?private=1#top", "https://example.org/" + QString(4096, 'x')}) {
        QVERIFY(reopened.store(id, "Edited", {}, address, "Canada", bad).isEmpty());
        QVERIFY(!reopened.error().contains("private"));
    }
    QVERIFY(reopened.store(id, "Edited", {}, address, QString(129, 'x')).isEmpty());
    QCOMPARE(Stations(dir.path()).entries().last().toMap(), row);
    QCOMPARE(reopened.store(id, "Edited", {}, address, "GB", {}), id);
    const auto edited = Stations(dir.path()).entries().last().toMap();
    QCOMPARE(edited["country"], "GB");
    QVERIFY(!edited.contains("website"));
    auto invalid = edited;
    invalid.insert("url", address);
    QVERIFY(Stations::validEntry(invalid));
    invalid.insert("website", 42);
    QVERIFY(!Stations::validEntry(invalid));
    invalid.remove("website");
    invalid.insert("streamUrl", address);
    QVERIFY(!Stations::validEntry(invalid));

    QString error;
    QStringList warnings;
    const auto imported = RadioImport::convert(R"([{"id":"custom-local","name":"Local","country":"CA",
        "website":"https://name:private@example.org","streamUrl":"https://stream.invalid/live"}])",
        true, warnings, error);
    QVERIFY(error.isEmpty());
    QVERIFY(!warnings.isEmpty());
    QVERIFY(!warnings.join(' ').contains("private"));
    const auto kept = imported["stations"].toList().value(0).toMap();
    QCOMPARE(kept["country"], "CA");
    QVERIFY(!kept.contains("website"));
}

QTEST_GUILESS_MAIN(RadioImportTests)
#include "radioimport.moc"

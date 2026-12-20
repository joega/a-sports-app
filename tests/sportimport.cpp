#include "sportimport.h"
#include <QDateTime>
#include <QDebug>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

#define CHECK(condition)                                                                                     \
    do {                                                                                                     \
        if (!(condition)) {                                                                                  \
            qCritical() << __LINE__ << #condition;                                                           \
            return 1;                                                                                        \
        }                                                                                                    \
    } while (false)

int main() {
    const auto now = QDateTime::currentDateTimeUtc();
    const auto iso = [&](int days) { return now.addDays(days).toString(Qt::ISODateWithMs); };
    const auto watch = [&](QString provider, int days) {
        return QJsonObject{{"gameId", "NHL:" + provider}, {"league", "nhl"},
                           {"providerGameId", provider},  {"startTime", iso(1)},
                           {"createdAt", iso(-1)},        {"expiresAt", iso(days)}};
    };
    auto expired = watch("4", 7);
    expired["status"] = "expired";
    auto malformed = watch("5", 2);
    malformed["league"] = "nba";
    const QJsonArray watches{watch("1", 1), watch("2", -1), watch("3", 90),
                             expired,       malformed,      watch("1", 1)};
    const QJsonObject quiet{{"enabled", true}, {"startMinutes", 1320}, {"endMinutes", 420}};
    QJsonObject desktop{{"schemaVersion", 1},
                        {"alertsEnabled", true},
                        {"liveMode", false},
                        {"favoriteTeamIds", QJsonArray{"NBA:19", "mlb:3", "nba:19", "../bad"}},
                        {"enabledLeagues", QJsonArray{"nba", "nhl", "unknown", "mlb"}},
                        {"followedLeagueIds", QJsonArray{"nhl", "nba"}},
                        {"background", true},
                        {"tickerEnabled", true},
                        {"tickerReducedMotion", true},
                        {"tickerPaused", true},
                        {"watchedGames", QJsonArray{watch("99", 1)}},
                        {"dedupe", QJsonObject{}},
                        {"otherSession", QJsonObject{{"watchedGames", watches}}},
                        {"quietHours", quiet},
                        {"scoreChange", false},
                        {"gameFinal", true},
                        {"pregameReminder", true},
                        {"pregameReminderLeadMinutes", 15},
                        {"spoilerMode", true},
                        {"showOdds", false}};
    QStringList warnings;
    QString error;
    const auto convert = [&](const QJsonObject &source, bool widget) {
        warnings.clear();
        return SportImport::convert(QJsonDocument(source).toJson(), widget, warnings, error);
    };
    auto result = convert(desktop, false);
    CHECK(error.isEmpty() && warnings.join(" ").contains("duplicate"));
    CHECK(result["favoriteTeams"].toStringList() == QStringList({"nba:19", "mlb:3"}));
    CHECK(result["enabledLeagues"].toStringList() == QStringList({"nba", "nhl", "mlb"}));
    CHECK(result["followedLeagues"].toStringList() == QStringList({"nhl", "nba"}));
    CHECK(result["watchedGames"].toMap().size() == 2);
    CHECK(result["watchedGames"].toMap()["nhl:1"].toLongLong() == now.addDays(1).toMSecsSinceEpoch());
    CHECK(result["watchedGames"].toMap()["nhl:3"].toLongLong() == now.addDays(29).toMSecsSinceEpoch());
    CHECK(!result.contains("alertHistory") && !result.contains("dedupe"));
    for (const auto key :
         {"background", "ticker", "tickerPaused", "spoilerMode", "finalAlerts", "quietHours"})
        CHECK(result.value(key).toBool());
    for (const auto key : {"alerts", "scoreAlerts", "showOdds", "motion"})
        CHECK(result.contains(key) && !result.value(key).toBool());
    CHECK(result["reminderMinutes"] == 15 && result["quietStart"] == 1320 && result["quietEnd"] == 420);
    desktop["liveMode"] = true;
    CHECK(convert(desktop, false)["watchedGames"].toMap().keys() == QStringList{"nhl:99"});
    CHECK(convert(desktop, true).isEmpty() && !error.isEmpty());

    const QJsonObject alerts{{"enabled", true},
                             {"gameFinal", true},
                             {"quietHours", quiet},
                             {"pregameReminder", true},
                             {"pregameReminderLeadMinutes", 60}};
    QJsonObject widget{{"schemaVersion", 3},
                       {"favoriteTeamIds", QJsonArray{"mlb:3", "nhl:4"}},
                       {"notifications", alerts},
                       {"ticker", QJsonObject{{"enabled", false}}},
                       {"hideBettingOdds", true},
                       {"watchedGames", watches},
                       {"transitionDedupe", QJsonObject{{"schemaVersion", 1}}}};
    result = convert(widget, true);
    CHECK(error.isEmpty() && !warnings.isEmpty());
    CHECK(result["favoriteTeams"].toStringList() == QStringList({"mlb:3", "nhl:4"}));
    CHECK(!result["ticker"].toBool() && !result["showOdds"].toBool());
    CHECK(result["quietHours"].toBool() && result["finalAlerts"].toBool());
    CHECK(!result["alerts"].toBool() && result["reminderMinutes"] == 0);
    CHECK(!result.contains("transitionDedupe") && result["watchedGames"].toMap().size() == 2);
    widget["schemaVersion"] = 2;
    CHECK(convert(widget, true)["favoriteTeams"].toStringList() == QStringList{"nhl:4"});
    CHECK(warnings.join(" ").contains("mlb:3"));
    widget["schemaVersion"] = 4;
    CHECK(convert(widget, true).isEmpty() && !error.isEmpty());
    CHECK(SportImport::convert("invalid", false, warnings, error).isEmpty() && !error.isEmpty());
    return 0;
}

#include "sportimport.h"
#include <QDateTime>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>

namespace {
const QStringList leagues{"nhl",   "mlb",  "nfl", "nba", "college-football", "mens-college-basketball",
                          "eng.1", "usa.1"};

// Sportray FavoriteIdentity.js. Before widget schema 3 these picker IDs and
// score-provider IDs referred to different teams. Never guess which was meant.
bool ambiguous(const QString &id) {
    static const QRegularExpression legacy(
        R"(^(nfl:(3|4|5|6|7|14|19|20|21|24|25|26|27)|mlb:(3|6|8|9|15|22|24|26|28|30)|nba:(18|19|20))$)");
    return legacy.match(id).hasMatch();
}

QStringList orderedIds(const QJsonArray &items, bool teams, bool legacy, QStringList &warnings) {
    static const QRegularExpression team(R"(^[a-z0-9.-]{1,24}:[a-z0-9-]{1,32}$)");
    QStringList result;
    int invalid = 0, duplicates = 0;
    for (const auto item : items) {
        const auto id = item.toString().trimmed().toLower();
        if (!leagues.contains(teams ? id.section(':', 0, 0) : id) || (teams && !team.match(id).hasMatch())) {
            ++invalid;
        } else if (teams && legacy && ambiguous(id)) {
            warnings << QString("Review ambiguous favorite %1 in Sportray before importing.").arg(id);
        } else if (result.contains(id)) {
            ++duplicates;
        } else {
            result << id;
        }
    }
    if (invalid)
        warnings << QString("Skipped %1 unsupported team or league IDs.").arg(invalid);
    if (duplicates)
        warnings << QString("Removed %1 duplicate team or league IDs.").arg(duplicates);
    return result;
}

QVariantMap teamAlerts(const QJsonObject &source, const QStringList &favorites, bool widget,
                       QStringList &warnings) {
    // Sportray SettingsModel accepts only complete overrides for canonical favorites.
    const auto overrides = source["teamNotifications"].toObject();
    QVariantMap teams;
    if (!widget || source["schemaVersion"].toInt() == 3) {
        for (const auto &id : favorites) {
            const auto flags = overrides[id].toObject();
            if (flags["gameStart"].isBool() && flags["scoreChange"].isBool() &&
                flags["gameFinal"].isBool() && flags["closeGame"].isBool() &&
                flags["pregameReminder"].isBool()) {
                teams[id] = QVariantMap{{"startAlerts", flags["gameStart"].toBool()},
                                        {"scoreAlerts", flags["scoreChange"].toBool()},
                                        {"finalAlerts", flags["gameFinal"].toBool()},
                                        {"closeAlerts", flags["closeGame"].toBool()},
                                        {"reminders", flags["pregameReminder"].toBool()}};
            }
        }
    }
    if (teams.size() != overrides.size() ||
        (source.contains("teamNotifications") && !source["teamNotifications"].isObject()))
        warnings << "Skipped invalid or unmatched team notification overrides.";
    return teams;
}

QVariantMap liveWatches(const QJsonArray &items, QStringList &warnings) {
    static const QRegularExpression game(R"(^[a-z0-9][a-z0-9._:-]{0,127}$)");
    constexpr qint64 maxAge = 30LL * 24 * 60 * 60 * 1000;
    const auto now = QDateTime::currentMSecsSinceEpoch();
    QMap<QString, qint64> created;
    QVariantMap result;
    int duplicates = 0;
    for (const auto item : items) {
        const auto watch = item.toObject();
        const auto id = watch["gameId"].toString().trimmed().toLower();
        const auto league = watch["league"].toString().trimmed().toLower();
        const auto provider = watch["providerGameId"].toString().trimmed().toLower();
        const auto gameTime = QDateTime::fromString(watch["startTime"].toString(), Qt::ISODateWithMs);
        const auto start = QDateTime::fromString(watch["createdAt"].toString(), Qt::ISODateWithMs);
        const auto end = QDateTime::fromString(watch["expiresAt"].toString(), Qt::ISODateWithMs);
        if (!game.match(id).hasMatch() || !leagues.contains(league) || provider.isEmpty() ||
            id != league + ":" + provider || !start.isValid() || !end.isValid() ||
            !gameTime.isValid() || start.toMSecsSinceEpoch() > now)
            continue;
        const auto timestamp = start.toMSecsSinceEpoch();
        if (created.contains(id)) {
            ++duplicates;
            if (created.value(id) >= timestamp)
                continue;
        }
        created.insert(id, timestamp);
        const auto expiry = qMin(end.toMSecsSinceEpoch(), timestamp + maxAge);
        if (expiry > now && watch["status"] != "expired" && !watch["expired"].toBool())
            result.insert(id, expiry);
        else
            result.remove(id);
    }
    if (duplicates)
        warnings << QString("Removed %1 duplicate watches.").arg(duplicates);
    const auto skipped = items.size() - result.size() - duplicates;
    if (skipped)
        warnings << QString("Skipped %1 expired or invalid watches.").arg(skipped);
    return result;
}
} // namespace

QVariantMap SportImport::convert(const QByteArray &data, bool widget, QStringList &warnings, QString &error) {
    error.clear();
    const auto source = QJsonDocument::fromJson(data).object();
    const int version = source["schemaVersion"].toInt();
    if (version < 1 || version > (widget ? 3 : 1) || !source["favoriteTeamIds"].isArray() ||
        (widget ? !source["notifications"].isObject() : !source["alertsEnabled"].isBool()) ||
        (source.contains("enabledLeagues") && !source["enabledLeagues"].isArray()) ||
        (source.contains("followedLeagueIds") && !source["followedLeagueIds"].isArray()) ||
        (!widget && source.contains("liveMode") && !source["liveMode"].isBool())) {
        error = widget ? "Invalid or unsupported Sportray widget settings."
                       : "Invalid or unsupported Sportray desktop profile.";
        return {};
    }
    const auto session = widget || source["liveMode"].toBool() ? source : source["otherSession"].toObject();
    if ((session.contains("watchedGames") && !session["watchedGames"].isArray()) ||
        session["watchedGames"].toArray().size() > 32 || source["favoriteTeamIds"].toArray().size() > 512) {
        error = "Invalid or oversized Sportray watch or favorite list.";
        return {};
    }
    QVariantMap result;
    result["favoriteTeams"] =
        orderedIds(source["favoriteTeamIds"].toArray(), true, widget && version < 3, warnings);
    if (widget && !source["favoriteTeamReviewIds"].toArray().isEmpty())
        warnings << QString("Resolve %1 pending favorites in Sportray before importing.")
                        .arg(source["favoriteTeamReviewIds"].toArray().size());
    result["enabledLeagues"] = source.contains("enabledLeagues")
                                   ? orderedIds(source["enabledLeagues"].toArray(), false, false, warnings)
                               : widget ? QStringList{"nhl"}
                                        : leagues;
    result["followedLeagues"] = orderedIds(source["followedLeagueIds"].toArray(), false, false, warnings);
    result["watchedGames"] = liveWatches(session["watchedGames"].toArray(), warnings);
    result["spoilerMode"] = source["spoilerMode"].toBool();
    result["showOdds"] = widget ? !source["hideBettingOdds"].toBool() : source["showOdds"].toBool(true);
    result["ticker"] =
        widget ? source["ticker"].toObject()["enabled"].toBool(true) : source["tickerEnabled"].toBool();
    const auto ticker = source["ticker"].toObject();
    const auto position = widget ? ticker["position"] : source["tickerPosition"];
    const auto speed = widget ? ticker["speed"] : source["tickerSpeed"];
    if (position == "top" || position == "bottom")
        result["tickerPosition"] = position.toString();
    else if (!position.isUndefined())
        warnings << "Skipped invalid ticker position.";
    if (speed == "slow" || speed == "normal" || speed == "fast")
        result["tickerSpeed"] = speed.toString();
    else if (!speed.isUndefined())
        warnings << "Skipped invalid ticker speed.";
    if (!widget) {
        result["background"] = source["background"].toBool();
        result["tickerPaused"] = source["tickerPaused"].toBool();
        if (source["tickerReducedMotion"].isBool())
            result["motion"] = !source["tickerReducedMotion"].toBool();
    }

    const auto alerts = widget ? source["notifications"].toObject() : source;
    result["alerts"] = false;
    result["scoreAlerts"] = alerts["scoreChange"].toBool(!widget);
    result["finalAlerts"] = alerts["gameFinal"].toBool();
    if (alerts["gameStart"].isBool())
        result["startAlerts"] = alerts["gameStart"].toBool();
    if (alerts["closeGame"].isBool())
        result["closeAlerts"] = alerts["closeGame"].toBool();
    auto teams = teamAlerts(source, result["favoriteTeams"].toStringList(), widget, warnings);
    // Team reminders use the same lead even when global reminders are disabled.
    const auto minutes = alerts["pregameReminderLeadMinutes"];
    int lead = minutes.isUndefined() ? 30 : minutes.toInt(-1);
    bool reminders = alerts["pregameReminder"].toBool();
    if (lead != 5 && lead != 15 && lead != 30 && lead != 60) {
        warnings << "Unsupported reminder lead time. Reminders were left off.";
        reminders = false;
        lead = 30;
        for (auto &team : teams) {
            auto flags = team.toMap();
            flags["reminders"] = false;
            team = flags;
        }
    }
    result["reminders"] = reminders;
    result["reminderMinutes"] = lead;
    if (!teams.isEmpty())
        result["teamAlerts"] = teams;
    const auto quiet = alerts["quietHours"].toObject();
    const auto start = quiet["startMinutes"].toInt(-1), end = quiet["endMinutes"].toInt(-1);
    if (start >= 0 && start < 1440 && end >= 0 && end < 1440 && start != end) {
        result["quietHours"] = quiet["enabled"].toBool();
        result["quietStart"] = start;
        result["quietEnd"] = end;
    } else if (!quiet.isEmpty()) {
        warnings << "Skipped invalid quiet hours.";
    }
    return result;
}

#pragma once
#include <QHash>
#include <QRegularExpression>

// The preview uses short names. Live IDs are league-qualified, including
// opponents which appear only in schedules and never enter the team picker.
inline QString markName(const QString &key) {
    static const QHash<QString, QString> originals{
        {"nhl-6", "bru"}, {"nhl-10", "tor"}, {"mlb-2", "bos"}, {"mlb-10", "nyy"},
        {"mlb-16", "chc"}, {"mlb-24", "stl"}, {"mlb-25", "sd"}, {"mlb-19", "lad"},
        {"nba-2", "cel"}, {"nba-8", "det"}, {"nfl-17", "ne"}, {"nfl-2", "buf"}};
    static const QRegularExpression team(
        R"(^(nhl|mlb|nfl|nba|eng\.1|usa\.1|college-football|mens-college-basketball)-([0-9]{1,8})$)");
    const auto match = team.match(key);
    if (!match.hasMatch())
        return originals.values().contains(key) ? key : QString();
    const auto league = match.captured(1);
    if (league == "college-football" || league == "mens-college-basketball")
        return "ncaa-" + match.captured(2);
    if (league == "eng.1" || league == "usa.1")
        return "soccer-" + match.captured(2);
    return originals.value(key, key);
}

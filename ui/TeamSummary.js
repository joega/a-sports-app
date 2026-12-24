.pragma library
.import "../scores/model/GameOutcomePresentation.js" as Outcomes
.import "ListeningProgress.js" as Progress

// Only a complete, current standings snapshot can supply the season record.
// The schedule covers a much shorter window and may include exhibition games.
function record(team, standings) {
    if (!standings?.hasData || standings.stale || standings.errorCode)
        return "";
    const row = standings.rows.find(r => r.team.id === team);
    if (!row)
        return "";
    const league = team.split(":")[0];
    const values = ["eng.1", "usa.1"].includes(league) ? [row.wins, row.draws, row.losses]
        : ["nhl", "nfl"].includes(league) ? [row.wins, row.losses, row.ties] : [row.wins, row.losses];
    return values.every(n => Number.isInteger(n) && n >= 0) ? values.join("-") : "";
}

function summary(team, table, standings, today, teams) {
    if (!team || table?.teamId !== team)
        return "";
    const parts = [];
    const season = record(team, standings);
    if (season)
        parts.push(qsTr("Season %1").arg(season));
    // Ordered by ScheduleCache.merge. Keep missing or tied scores explicit.
    const games = table.games.filter(g => g.isValid && (g.awayTeam.id === team || g.homeTeam.id === team));
    const results = games.filter(g => g.status === "final" && g.dateKey <= today).slice(-5)
        .map(g => Outcomes.forTeam(g, team)?.shortLabel ?? "–");
    if (results.some(r => r !== "–"))
        parts.push(qsTr("Recent %1").arg(results.join(" ")));
    const upcoming = games.filter(g => g.status === "scheduled" && g.dateKey >= today).slice(0, 3)
        .map(g => {
            const away = g.awayTeam.id === team;
            const side = away ? g.homeTeam : g.awayTeam;
            return (away ? "@ " : "vs ") + (teams[side.id]?.code || side.abbreviation || side.name || side.id);
        });
    if (upcoming.length)
        parts.push(qsTr("Upcoming %1").arg(upcoming.join(", ")));
    return parts.join("    ·    ");
}

// Library lists newest first. A recovered show with mixed game IDs is ambiguous.
function recording(team, dvr) {
    if (!team || dvr.masked || !dvr.matchups)
        return "";
    for (const parts of Progress.index(dvr.recordings).groups.values()) {
        const ids = new Set(parts.map(p => p.gameId).filter(Boolean));
        if (ids.size !== 1)
            continue;
        const id = Array.from(ids)[0];
        const pair = dvr.matchups[id];
        if (pair?.a && pair.b && pair.league === team.split(":")[0] && [pair.a, pair.b].includes(team)) {
            const row = parts.find(p => p.gameId === id && (p.playable || p.status === "recording"));
            if (row)
                return row.id;
        }
    }
    return "";
}

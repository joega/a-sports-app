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
        return null;
    // ScheduleCache.merge orders games chronologically. Keep missing or tied
    // scores explicit and skip live and postponed games when finding the next start.
    const results = [];
    const opponents = [];
    let latest = null;
    let next = null;
    for (const game of table.games) {
        if (!game.isValid || (game.awayTeam.id !== team && game.homeTeam.id !== team))
            continue;
        if (game.status === "final" && game.dateKey <= today) {
            latest = game;
            results.push(Outcomes.forTeam(game, team)?.shortLabel ?? "–");
        } else if (game.status === "scheduled" && game.dateKey >= today && opponents.length < 3) {
            if (!next)
                next = game;
            const away = game.awayTeam.id === team;
            const side = away ? game.homeTeam : game.awayTeam;
            opponents.push((away ? "@ " : "vs ") + (teams[side.id]?.code || side.abbreviation || side.name || side.id));
        }
    }
    return {season: record(team, standings), form: results.slice(-5).reverse().join(" "),
        latest, next, opponents};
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

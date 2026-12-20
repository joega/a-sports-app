.import "DateModel.js" as Dates
.import "GameOutcomePresentation.js" as Outcomes

// Adapted from Sportray model/RecentForm.js. The schedule service exposes
// one current window per team. Only use dates covered up to today, without
// inferring a result from a gap or an unpublished NBA season phase.
function project(game, record, now, freshMs) {
    if (!game?.isValid || game.status !== "scheduled" || !["nhl", "nba"].includes(game.league)
            || game.timeKnown === false || !(Date.parse(game.startTime) > now)
            || !record || record.failed || !Number.isFinite(record.updated)
            || record.updated > now || !(now - record.updated < freshMs)
            || (game.awayTeam?.id !== record.id && game.homeTeam?.id !== record.id))
        return null;

    const today = Dates.localDateKey(now);
    let games;
    let start;
    if (game.league === "nba") {
        const phase = record.regularSeasonForm?.find(window =>
            window.scheduledIds.includes(game.id) && window.startDate <= today && today <= window.endDate);
        if (!phase)
            return null;
        start = phase.startDate;
        games = phase.entries.map(entry => Object.assign({}, entry.game,
            {timeKnown: entry.timeKnown, dateKey: entry.dateKey}));
    } else {
        if (!record.covered?.includes(today))
            return null;
        start = today;
        while (start > record.startDate && record.covered.includes(Dates.addDays(start, -1)))
            start = Dates.addDays(start, -1);
        games = record.games;
    }

    const previous = [];
    for (const row of games) {
        if (row.dateKey < start || row.dateKey > today || row.id === game.id
                || row.status === "postponed" || row.status === "canceled")
            continue;
        const time = row.timeKnown ? Date.parse(row.startTime) : NaN;
        if (time >= now && row.status === "scheduled")
            continue;
        previous.push({row, time});
    }
    previous.sort((a, b) => b.row.dateKey.localeCompare(a.row.dateKey) || b.time - a.time);
    const results = [];
    const seen = new Set();
    let latest = now;
    for (const {row, time} of previous) {
        if (!row.isValid || row.league !== game.league || !row.id || seen.has(row.id)
                || !(time < latest))
            return null;
        const outcome = Outcomes.forTeam(row, record.id);
        if (!outcome)
            return null;
        results.push(outcome.shortLabel);
        seen.add(row.id);
        latest = time;
        if (results.length === 5)
            return results;
    }
    return null;
}

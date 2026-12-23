.pragma library
// Adapted from Sportray's NotificationModel (see scores/Sportray-LICENSE.txt).
// Watches are keyed by game ID and store their expiry in milliseconds here.

var EVENT_PREFERENCES = {
    "game-start": "startAlerts",
    "score-change": "scoreAlerts",
    "game-final": "finalAlerts",
    "pregame-reminder": "reminders",
    "close-game": "closeAlerts"
};

function isAdmittedGame(game, favorites, watches, now) {
    return watches[game.id] > now || favorites.includes(game.awayTeam.id)
        || favorites.includes(game.homeTeam.id);
}

// Send one reminder at the earliest requested time. A watch contributes
// the default lead independently of either team's preference. Keep the
// ordinary deadline for muted games so deduplication still consumes them.
function reminderLead(game, favorites, watches, daily, now) {
    const fallback = daily.reminderMinutes;
    const enabled = daily.reminders ?? true;
    let lead = enabled && watches[game.id] > now ? fallback : 0;
    for (const id of [game.awayTeam.id, game.homeTeam.id]) {
        if (!favorites.includes(id))
            continue;
        const options = daily.prefs.teamAlerts?.[id];
        if (options?.reminders ?? enabled)
            lead = Math.max(lead, options?.reminderMinutes ?? fallback);
    }
    return lead || fallback;
}

function gameEventEnabled(type, game, favorites, watches, daily, now) {
    const key = EVENT_PREFERENCES[type];
    if (!key || !daily.alerts || daily.prefs.snoozedUntilMs > now || daily.quietAt(now))
        return false;
    if (key === "reminders" && !daily.reminderMinutes)
        return false;
    const enabled = key === "reminders" ? (daily.reminders ?? true) : (daily[key] ?? daily.prefs[key]) === true;
    if (enabled && watches[game.id] > now)
        return true;
    // Each favorite can admit the matchup independently. Emit only once even
    // if both teams are favorites and the game is also watched.
    return [game.awayTeam.id, game.homeTeam.id].some(id => {
        if (!favorites.includes(id))
            return false;
        const override = daily.prefs.teamAlerts?.[id]?.[key];
        return typeof override === "boolean" ? override : enabled;
    });
}

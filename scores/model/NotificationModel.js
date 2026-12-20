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

function gameEventEnabled(type, game, favorites, watches, daily, now) {
    const key = EVENT_PREFERENCES[type];
    if (!key || !daily.alerts || daily.prefs.snoozedUntilMs > now || daily.quietAt(now))
        return false;
    // Team reminders share the lead time but can be enabled independently.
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

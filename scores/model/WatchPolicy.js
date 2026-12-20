.pragma library

// Adapted from Sportray 546a494, model/WatchPolicy.js and desktop/ScoreService.qml.
// The desktop profile already keys entries by game ID. Persist just the deadline.
var MAX_WATCHES = 32;
var HARD_MAX_AGE_MS = 30 * 24 * 60 * 60 * 1000;
var TERMINAL_RECOVERY_MS = 6 * 60 * 60 * 1000;

function terminal(game) {
    return game && (game.status === "final" || game.status === "canceled");
}

function canWatch(game, watches) {
    return !!game && (!!watches[game.id] || (!terminal(game) && Object.keys(watches).length < MAX_WATCHES));
}

// Keep a final for late corrections, without extending the deadline on each poll.
function normalizeWatches(watches, now, games) {
    const next = {};
    let changed = false;
    for (const id of Object.keys(watches)) {
        const limit = terminal(games[id]) ? TERMINAL_RECOVERY_MS : HARD_MAX_AGE_MS;
        const expiry = Math.min(watches[id], now + limit);
        if (expiry > now)
            next[id] = expiry;
        changed = changed || next[id] !== watches[id];
    }
    return changed ? next : watches;
}

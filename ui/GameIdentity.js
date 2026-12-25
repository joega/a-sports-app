.pragma library

// A published MLB id can survive a feed change in LiveScores, but the raw
// provider id is what we'll see after a restart. Keep both alongside the
// canonical teams and the provider's slate date (including overnight games).
function matchup(game) {
    return [game.a, game.b, game.gameDay].join(".");
}

function key(id, games) {
    const game = games[id];
    if (!game || !id.startsWith("mlb:"))
        return id;
    const group = matchup(game);
    const multiple = Object.values(games).some(other => other.id !== id && matchup(other) === group);
    // Do not carry an ambiguous time match into a future, possibly partial slate.
    const saved = [id, game.providerId || id, group, multiple ? 0 : game.start || 0].join(".");
    return saved.length <= 128 && validKey(saved) ? saved : id;
}

function validKey(saved) {
    return /^mlb:[\w-]+\.mlb:[\w-]+\.mlb:[\w-]+\.mlb:[\w-]+\.\d{8}\.\d+$/.test(saved);
}

function matchingKeys(id, games, keys, protect = false) {
    // Skip the MLB doubleheader scan when no saved matchup needs resolving.
    if (keys.length === 0)
        return [];
    const game = games[id];
    if (!game || !id.startsWith("mlb:"))
        return keys.filter(saved => saved === id);

    const rows = Object.values(games);
    const group = matchup(game);
    const exact = [], fallback = [];
    for (const saved of keys) {
        if (saved === id || saved === game.providerId) {
            exact.push(saved);
            continue;
        }
        if (!validKey(saved))
            continue;
        const [published, raw, away, home, day, start] = saved.split(".");
        const matches = row => row.id === published || row.id === raw
            || row.providerId === published || row.providerId === raw;
        if (matches(game))
            exact.push(saved);
        else if (group === [away, home, day].join(".") && !rows.some(matches)) {
            // On uncertain provider changes shield all plausible games. An
            // override needs one unambiguous game on both sides and a known time.
            if (protect || (game.start && game.start === Number(start)
                    && !rows.some(other => other.id !== id && matchup(other) === group)))
                fallback.push(saved);
        }
    }
    if (protect)
        return exact.concat(fallback);
    return exact.length ? exact : fallback.length === 1 ? fallback : [];
}

// Use the same unambiguous matchup rules as a saved station. Flags are
// local to a single game, never a verdict about the station itself.
function broadcastFlags(game, games, rows, now) {
    const result = {};
    if (!game || !rows?.length)
        return result;
    const active = rows.filter(row => row.expires > now);
    const keys = matchingKeys(game.id, games, [...new Set(active.map(row => row.game))]);
    for (const row of active) {
        if (keys.includes(row.game) || row.game === game.key)
            result[row.station] = row.reason;
    }
    return result;
}

function afterReveal(id, games, keys) {
    const removed = matchingKeys(id, games, keys, true);
    const kept = keys.filter(saved => !removed.includes(saved));
    // A single uncertain protection may have covered both halves of a
    // doubleheader. Keep the sibling shielded under its own current id.
    for (const other of Object.keys(games)) {
        if (other !== id && matchingKeys(other, games, removed, true).length
                && !matchingKeys(other, games, kept, true).length)
            kept.push(key(other, games));
    }
    return kept;
}

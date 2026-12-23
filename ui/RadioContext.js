.pragma library

// A station selected directly is never a pairing. Only show it against
// a unique, fresh, published listing. Never infer what the stream is airing.
function listed(games, station, resolve) {
    let candidate = null
    for (const game of Object.values(games)) {
        if (!game.live || game.masked || game.stale || game.state === "Partial")
            continue
        const listing = resolve(game.id)
        const feed = listing.feeds.find(f => f.station === station)
        if (!feed || feed.issue || !["MLB listing", "Club schedule", "Game listing", "Team listing"].includes(feed.reason))
            continue
        if (candidate || listing.shared.includes(station) || listing.conflicts.includes(station))
            return null
        candidate = game
    }
    return candidate
}

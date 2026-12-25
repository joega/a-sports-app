.pragma library

// Evidence describes the assignment, never what a web stream is carrying.
function confidence(feed) {
    if (!feed) return ""
    if (feed.issue) return qsTr("Flagged")
    if (feed.failed) return qsTr("Unavailable")
    if (feed.review) return qsTr("Check listing")
    switch (feed.reason) {
    case "Game listing":
    case "Club schedule":
    case "MLB listing":
    case "Team listing": return qsTr("Listed")
    case "Saved for this game":
    case "Saved for team": return qsTr("Saved choice")
    case "Team radio": return qsTr("Usual station")
    default: return qsTr("Unconfirmed")
    }
}

function usable(feed) {
    return !!feed && !feed.failed && !feed.review && !feed.issue
}

function live(game) {
    return !!game && !game.masked && game.live && !game.stale && game.state !== "Partial"
}

function discover(rows, resolve, pins) {
    const result = []
    for (const game of Object.values(rows)) {
        // Only the projected public row can qualify a game for discovery.
        if (!live(game)) continue
        const feeds = resolve(game.id).feeds.filter(usable)
        if (feeds.length)
            result.push({id: game.id, game, feeds})
    }
    return result.sort((a, b) => Number(pins.includes(b.id)) - Number(pins.includes(a.id))
        || a.game.start - b.game.start || a.id.localeCompare(b.id))
}

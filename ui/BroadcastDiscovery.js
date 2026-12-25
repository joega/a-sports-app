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

// A withheld fallback is not a failed stream. Avoid showing labels or
// inferring a game's status from raw listings when its score is hidden.
function explainGap(game, result) {
    const hasFeed = result.feeds.length > 0
    const sides = {home: qsTr("Home"), away: qsTr("Away"), national: qsTr("National")}
    const messages = result.missing.map(row => {
        const label = !game.masked && typeof row.label === "string" && /^[A-Za-z0-9 .&'()-]{1,42}$/.test(row.label)
            ? " (" + row.label + ")" : ""
        return qsTr("%1 broadcast unavailable in this player%2.").arg(sides[row.side]).arg(label)
    })
    if (game.masked && !messages.length && !hasFeed)
        return qsTr("No matching station. You can choose one manually.")
    if (!game.masked && !hasFeed && result.overlap)
        messages.push(qsTr("Another game overlaps on the usual station. Check the station before listening."))
    if (messages.length || hasFeed)
        return messages.join(" ")
    if (game.stale || game.state === "Partial")
        return qsTr("Game information is incomplete. Check again after the next refresh.")
    return qsTr("No radio listing or usual station found for this matchup.")
}

// Each importing window gets its own last featured venue. A partial score
// update may omit the venue, but an explicit change always replaces it.
let lastGameId = ""
let lastVenue = ""

function resolve(game, station, page, compact) {
    const id = game?.id || ""
    const venue = (game?.venue || "").trim()
    if (!id || id !== lastGameId || venue)
        lastVenue = venue
    lastGameId = id

    if ((!compact && (page === 3 || page === 4)) || !game?.league)
        return /^Boston(?:,\s*MA)?$/i.test((station?.city || "").trim()) ? "boston" : "neutral"
    if (game.league === "NHL")
        return "arena"
    if (game.league === "MLB" && /^Fenway Park(?:\s*·|,|$)/i.test(lastVenue))
        return "fenway"
    return "neutral"
}

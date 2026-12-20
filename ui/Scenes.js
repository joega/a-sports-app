// Each importing window gets its own last featured venue. A partial score
// update may omit the venue, but an explicit change always replaces it.
let lastGameId = ""
let lastVenue = ""

const sportScene = {
    "NHL": "arena",
    "MLB": "baseball",
    "NFL": "football",
    "COLLEGE-FOOTBALL": "football",
    "NBA": "basketball",
    "MENS-COLLEGE-BASKETBALL": "basketball",
    "ENG.1": "soccer",
    "USA.1": "soccer"
}

function resolve(game, station, page, compact, browseLeague) {
    const id = game?.id || ""
    const venue = (game?.venue || "").trim()
    if (!id || id !== lastGameId || venue)
        lastVenue = venue
    lastGameId = id

    const browsing = !compact && (page === 1 || page === 2) && browseLeague
    const league = (browsing || game?.league || "").toUpperCase()
    if ((!compact && (page === 3 || page === 4)) || !league)
        return /^Boston(?:,\s*MA)?$/i.test((station?.city || "").trim()) ? "boston" : "neutral"
    // Only use a named venue for a specific game. League filters can show
    // an entirely different sport while that game stays selected.
    if (!browsing && league === "MLB" && /^Fenway Park(?:\s*·|,|$)/i.test(lastVenue))
        return "fenway"
    return sportScene[league] || "neutral"
}

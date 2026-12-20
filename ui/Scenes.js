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

const us = ["us", "usa", "united states", "united states of america"]
const markets = [
    {scene: "boston", countries: us, cities: ["boston", "boston ma", "boston massachusetts"]},
    {scene: "chicago", countries: us, cities: ["chicago", "chicago il", "chicago illinois"]},
    {scene: "manhattan", countries: us, cities: ["new york", "new york ny", "new york city",
        "new york city ny", "new york new york", "nyc", "manhattan", "manhattan ny"]}
]

// IDs come from the MLB StatsAPI daily-mlb and mlb-nyy-march-window fixtures.
// An ID only has meaning inside its own provider's namespace.
const unitedCenter = {names: ["united center"], ids: {}, locations: ["chicago", "chicago il", "chicago illinois"]}
const venues = [
    Object.assign({scene: "united-ice", league: "NHL"}, unitedCenter),
    Object.assign({scene: "united-court", league: "NBA"}, unitedCenter),
    {scene: "fenway", league: "MLB", names: ["fenway park"], ids: {"mlb-stats": "3"},
        locations: ["boston", "boston ma", "boston massachusetts"]},
    {scene: "yankee", league: "MLB", names: ["yankee stadium"], ids: {"mlb-stats": "3313"},
        locations: ["bronx", "bronx ny", "the bronx", "the bronx ny", "new york", "new york ny"]}
]

function key(value) {
    if (typeof value !== "string")
        return ""
    return value.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f.]/g, "")
        .replace(/[\s,–—-]+/g, " ").trim()
}

function stationScene(station) {
    const country = key(station?.country)
    const city = key(station?.city)
    return markets.find(m => (!country || m.countries.includes(country))
        && m.cities.includes(city))?.scene || "neutral"
}

function venueScene(game, league) {
    const label = typeof game.venue === "string" ? game.venue.trim() : ""
    const id = String(game.venueId ?? "").trim()
    if (!label && !id)
        return null

    const parts = label.split(/[·,]/)
    const name = key(parts.shift())
    const location = key(parts.join(" "))
    const matches = venues.filter(v => {
        if (v.league !== league)
            return false
        const expected = v.ids[game.venueProvider]
        if (id && expected && expected !== id)
            return false
        if (!label)
            return expected === id
        return v.names.includes(name) && (!location || v.locations.includes(location))
    })
    return matches.length === 1 ? matches[0].scene : ""
}

// Only the same featured game may inherit missing fields on a partial refresh.
// An explicit move to an unknown venue clears the previous scene immediately.
let lastGameId = ""
let lastLeague = ""
let lastVenue = ""
let neutralSite = false

function resolve(game, station, page, compact, browseLeague) {
    const id = game?.id || ""
    const league = (game?.league || "").toUpperCase()
    if (!id || id !== lastGameId || league !== lastLeague) {
        lastVenue = ""
        neutralSite = false
    }
    lastGameId = id
    lastLeague = league
    if (typeof game?.neutralSite === "boolean")
        neutralSite = game.neutralSite
    if (game)
        lastVenue = venueScene(game, league) ?? lastVenue

    if (!compact && (page === 1 || page === 2) && browseLeague)
        return sportScene[browseLeague.toUpperCase()] || "neutral"
    if ((!compact && (page === 3 || page === 4)) || !league)
        return stationScene(station)
    return (!neutralSite && lastVenue) || sportScene[league] || "neutral"
}

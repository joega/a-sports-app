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

function sportFor(league) {
    return sportScene[(league || "").toUpperCase()] || "neutral"
}

const us = ["us", "usa", "united states", "united states of america"]
const uk = ["gb", "gbr", "uk", "eng", "england", "united kingdom", "great britain"]
const boston = {scene: "boston", countries: us, states: ["ma", "massachusetts"], cities: ["boston"]}
const chicago = {scene: "chicago", countries: us, states: ["il", "illinois"], cities: ["chicago"]}
const ny = {scene: "manhattan", countries: us, states: ["ny", "new york"],
    cities: ["new york", "new york city", "nyc", "manhattan"]}
const la = {scene: "los-angeles", countries: us, states: ["ca", "california"], cities: ["los angeles", "la"]}
const london = {scene: "london", countries: uk, states: ["england", "greater london", "eng"],
    cities: ["london", "greater london"]}
const markets = [boston, chicago, ny, la, london]

// Suburbs only identify a market in the context of a game. Keep the actual
// state for each site, including New York teams playing in New Jersey.
function suburb(market, cities, states = market.states) {
    return {scene: market.scene, countries: market.countries, states, cities}
}
const bronx = suburb(ny, ["bronx", "the bronx"])
const queens = suburb(ny, ["flushing", "queens", "flushing queens"])
const meadowlands = suburb(ny, ["east rutherford"], ["nj", "new jersey"])
const foxborough = suburb(boston, ["foxborough", "foxboro"])
const inglewood = suburb(la, ["inglewood"])
const pasadena = suburb(la, ["pasadena"])
const carson = suburb(la, ["carson"])
const sites = markets.concat([bronx, queens, meadowlands, foxborough, inglewood, pasadena, carson])

// Exact names are also usable when the provider omits its address. A named
// venue constrains all supplied location fields and any known provider ID.
// MLB StatsAPI /api/v1/venues?venueIds=17,3289,22,3,3313,4&hydrate=location
const venues = [
    {site: boston, names: ["fenway park"], mlbId: "3", scenes: {MLB: "fenway"}},
    {site: bronx, names: ["yankee stadium"], mlbId: "3313", scenes: {MLB: "yankee"}},
    {site: chicago, names: ["united center"], scenes: {NHL: "united-ice", NBA: "united-court"}},
    {site: chicago, names: ["rate field", "guaranteed rate field", "us cellular field"], mlbId: "4"},
    {site: chicago, names: ["wrigley field"], mlbId: "17"},
    {site: chicago, names: ["soldier field"]},
    {site: boston, names: ["td garden"]},
    {site: foxborough, names: ["gillette stadium"]},
    {site: queens, names: ["citi field"], mlbId: "3289"},
    {site: ny, names: ["madison square garden"]},
    {site: meadowlands, names: ["metlife stadium", "met life stadium"]},
    {site: inglewood, names: ["sofi stadium", "so fi stadium", "intuit dome"]},
    {site: la, names: ["dodger stadium", "uniqlo field at dodger stadium"], mlbId: "22"},
    {site: la, names: ["cryptocom arena", "staples center", "bmo stadium",
        "banc of california stadium", "los angeles memorial coliseum", "la memorial coliseum"]},
    {site: pasadena, names: ["rose bowl", "rose bowl stadium"]},
    {site: carson, names: ["dignity health sports park"]},
    {site: london, names: ["emirates stadium", "arsenal stadium", "stamford bridge", "london stadium",
        "tottenham hotspur stadium", "craven cottage", "selhurst park", "wembley stadium"]}
]

function key(value) {
    if (typeof value !== "string")
        return ""
    return value.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f.]/g, "")
        .replace(/[\s,–—-]+/g, " ").trim()
}

function matchesCity(site, city, qualified) {
    return site.cities.some(alias => {
        if (city === alias)
            return qualified
        if (!city.startsWith(alias + " "))
            return false
        const suffix = city.slice(alias.length + 1)
        return site.states.includes(suffix) || site.countries.includes(suffix)
            || site.states.some(state => site.countries.some(country => suffix === state + " " + country))
    })
}

function stationScene(station) {
    const country = key(station?.country)
    const city = key(station?.city)
    return markets.find(m => (!country || m.countries.includes(country))
        && matchesCity(m, city, !!country || (city !== "london" && city !== "la")))?.scene || "neutral"
}

function venueScene(game, league) {
    const label = typeof game.venue === "string" ? game.venue.trim() : ""
    const id = String(game.venueId ?? "").trim()
    const city = key(game.venueCity)
    const state = key(game.venueState)
    const country = key(game.venueCountry)
    if (!label && !id && !city && !state && !country)
        return null

    const parts = label.split(/[·,]/)
    const name = key(parts.shift())
    const location = key(parts.join(" "))
    const mlbId = league === "MLB" && game.venueProvider === "mlb-stats" ? id : ""
    const byId = mlbId ? venues.find(v => v.mlbId === mlbId) : null
    const venue = name ? venues.find(v => v.names.includes(name)) : byId
    if ((byId && byId !== venue) || (mlbId && venue?.mlbId && venue.mlbId !== mlbId))
        return ""

    const candidates = venue ? [venue.site] : sites
    const site = candidates.find(s => {
        if ((country && !s.countries.includes(country)) || (state && !s.states.includes(state)))
            return false
        // Providers may use NYC instead of the specific borough.
        function matches(value) {
            return matchesCity(s, value, !!(venue || state || country))
                || (venue && (s === bronx || s === queens) && matchesCity(ny, value, true))
        }
        return (!city || matches(city)) && (!location || matches(location))
    })
    if (!site || (!venue && !city && !location))
        return ""
    return venue?.scenes?.[league] || site.scene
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
    if (game && sportScene[league])
        lastVenue = venueScene(game, league) ?? lastVenue

    return viewScene(league, station, page, compact, browseLeague, !neutralSite && lastVenue)
}

function viewScene(league, station, page, compact, browseLeague, gameScene) {
    if (!compact && (page === 1 || page === 2) && browseLeague)
        return sportFor(browseLeague)
    if ((!compact && (page === 3 || page === 4)) || !league)
        return stationScene(station)
    return gameScene || sportFor(league)
}

// The original demo fixtures have fixed art independent of live venue coverage.
function resolveDemo(game, station, page, compact, browseLeague) {
    return viewScene(game?.league, station, page, compact, browseLeague, game?.scene)
}

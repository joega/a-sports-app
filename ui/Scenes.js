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
const canada = ["ca", "can", "canada"]
const uk = ["gb", "gbr", "uk", "eng", "england", "united kingdom", "great britain"]
const boston = {scene: "boston", countries: us, states: ["ma", "massachusetts"], cities: ["boston"]}
const chicago = {scene: "chicago", countries: us, states: ["il", "illinois"], cities: ["chicago"]}
const ny = {scene: "manhattan", countries: us, states: ["ny", "new york"],
    cities: ["new york", "new york city", "nyc", "manhattan"]}
const la = {scene: "los-angeles", countries: us, states: ["ca", "california"], cities: ["los angeles", "la"]}
const london = {scene: "london", countries: uk, states: ["england", "greater london", "eng"],
    cities: ["london", "greater london"]}
const dallas = {scene: "dallas", countries: us, states: ["tx", "texas"],
    cities: ["dallas", "dallas fort worth", "dallas ft worth", "dallas/fort worth", "dfw"]}
const fortWorth = {scene: "dallas", countries: us, states: dallas.states, cities: ["fort worth", "ft worth"]}
const toronto = {scene: "toronto", countries: canada, states: ["on", "ontario"], cities: ["toronto"]}
const atlanta = {scene: "atlanta", countries: us, states: ["ga", "georgia"], cities: ["atlanta"]}
const philadelphia = {scene: "philadelphia", countries: us, states: ["pa", "pennsylvania"], cities: ["philadelphia", "philly"]}
const montreal = {scene: "montreal", countries: canada, states: ["qc", "quebec"], cities: ["montreal"]}
const detroit = {scene: "detroit", countries: us, states: ["mi", "michigan"], cities: ["detroit"]}
const seattle = {scene: "seattle", countries: us, states: ["wa", "washington"], cities: ["seattle"]}
const minneapolis = {scene: "minneapolis", countries: us, states: ["mn", "minnesota"],
    cities: ["minneapolis", "twin cities", "minneapolis st paul", "minneapolis saint paul"]}
const sanDiego = {scene: "san-diego", countries: us, states: ["ca", "california"], cities: ["san diego"]}
const denver = {scene: "denver", countries: us, states: ["co", "colorado"], cities: ["denver"]}
const pittsburgh = {scene: "pittsburgh", countries: us, states: ["pa", "pennsylvania"], cities: ["pittsburgh"]}
const columbus = {scene: "columbus", countries: us, states: ["oh", "ohio"], cities: ["columbus"]}
const cincinnati = {scene: "cincinnati", countries: us, states: ["oh", "ohio"], cities: ["cincinnati"]}
const cleveland = {scene: "cleveland", countries: us, states: ["oh", "ohio"], cities: ["cleveland"]}
const washington = {scene: "washington", countries: us, states: ["dc", "district of columbia"],
    cities: ["washington", "washington dc", "district of columbia"]}
const dublin = {scene: "dublin", countries: ["ie", "irl", "ireland", "republic of ireland"],
    states: ["dublin", "county dublin", "co dublin", "leinster"], cities: ["dublin", "baile atha cliath"]}
const bay = {scene: "san-francisco", countries: us, states: la.states, cities: ["san francisco", "san francisco bay area"]}
const miami = {scene: "miami", countries: us, states: ["fl", "florida"], cities: ["miami"]}
const houston = {scene: "houston", countries: us, states: dallas.states, cities: ["houston"]}
const phoenix = {scene: "phoenix", countries: us, states: ["az", "arizona"], cities: ["phoenix"]}
const tampa = {scene: "tampa", countries: us, states: miami.states, cities: ["tampa", "tampa bay"]}
const saltLake = {scene: "salt-lake-city", countries: us, states: ["ut", "utah"], cities: ["salt lake city", "salt lake"]}
const baltimore = {scene: "baltimore", countries: us, states: ["md", "maryland"], cities: ["baltimore"]}
const charlotte = {scene: "charlotte", countries: us, states: ["nc", "north carolina"], cities: ["charlotte"]}
// The two Kansas Cities share scenery. Keep their states separate for venues.
const kansasCity = {scene: "kansas-city", countries: us, states: ["mo", "missouri"], cities: ["kansas city"]}
const kansasCityKS = {scene: "kansas-city", countries: us, states: ["ks", "kansas"], cities: ["kansas city"]}
const milwaukee = {scene: "milwaukee", countries: us, states: ["wi", "wisconsin"], cities: ["milwaukee"]}
const stLouis = {scene: "st-louis", countries: us, states: kansasCity.states, cities: ["st louis", "saint louis"]}
const buffalo = {scene: "buffalo", countries: us, states: ny.states, cities: ["buffalo"]}
const indianapolis = {scene: "indianapolis", countries: us, states: ["in", "indiana"], cities: ["indianapolis"]}
const nashville = {scene: "nashville", countries: us, states: ["tn", "tennessee"], cities: ["nashville"]}
const lasVegas = {scene: "las-vegas", countries: us, states: ["nv", "nevada"], cities: ["las vegas"]}
const newOrleans = {scene: "new-orleans", countries: us, states: ["la", "louisiana"], cities: ["new orleans"]}
const jacksonville = {scene: "jacksonville", countries: us, states: miami.states, cities: ["jacksonville"]}
// MLB's venue feed lists Sacramento for the West Sacramento ballpark.
const sacramento = {scene: "sacramento", countries: us, states: la.states, cities: ["sacramento", "west sacramento"]}
const calgary = {scene: "calgary", countries: canada, states: ["ab", "alberta"], cities: ["calgary"]}
const vancouver = {scene: "vancouver", countries: canada, states: ["bc", "british columbia"], cities: ["vancouver"]}
const ottawa = {scene: "ottawa", countries: canada, states: toronto.states, cities: ["ottawa"]}
const memphis = {scene: "memphis", countries: us, states: nashville.states, cities: ["memphis"]}
const winnipeg = {scene: "winnipeg", countries: canada, states: ["mb", "manitoba"], cities: ["winnipeg"]}
const edmonton = {scene: "edmonton", countries: canada, states: calgary.states, cities: ["edmonton"]}
const sanAntonio = {scene: "san-antonio", countries: us, states: dallas.states, cities: ["san antonio"]}
const orlando = {scene: "orlando", countries: us, states: miami.states, cities: ["orlando"]}
const portland = {scene: "portland", countries: us, states: ["or", "oregon"], cities: ["portland"]}
const oklahomaCity = {scene: "oklahoma-city", countries: us, states: ["ok", "oklahoma"], cities: ["oklahoma city"]}
const raleigh = {scene: "raleigh", countries: us, states: charlotte.states, cities: ["raleigh"]}
const markets = [boston, chicago, ny, la, london, dallas, fortWorth, toronto, atlanta, philadelphia,
    montreal, detroit, seattle, minneapolis, sanDiego, denver, pittsburgh, columbus, cincinnati, cleveland, dublin, washington,
    bay, miami, houston, phoenix, tampa, saltLake, baltimore, charlotte, kansasCity, kansasCityKS,
    milwaukee, stLouis, buffalo, indianapolis, nashville, lasVegas, newOrleans, jacksonville, sacramento,
    calgary, vancouver, ottawa, memphis, winnipeg, edmonton, sanAntonio, orlando, portland, oklahomaCity, raleigh]

// Keep the actual city and state for each site, including New York teams
// playing in New Jersey. Most suburbs only identify a market for games.
function suburb(market, cities, states = market.states) {
    return {scene: market.scene, countries: market.countries, states, cities}
}
function district(market, cities) {
    return Object.assign(suburb(market, cities), {parent: market})
}
const bronx = district(ny, ["bronx", "the bronx"])
const queens = district(ny, ["flushing", "queens", "flushing queens"])
const brooklyn = district(ny, ["brooklyn"])
const elmont = suburb(ny, ["elmont"])
const longIsland = suburb(ny, ["long island"])
const meadowlands = suburb(ny, ["east rutherford"], ["nj", "new jersey"])
const newark = suburb(ny, ["newark"], meadowlands.states)
const harrison = suburb(ny, ["harrison"], meadowlands.states)
const foxborough = suburb(boston, ["foxborough", "foxboro"])
const inglewood = suburb(la, ["inglewood"])
const pasadena = suburb(la, ["pasadena"])
const carson = suburb(la, ["carson"])
const anaheim = suburb(la, ["anaheim"])
// Football feeds can give the district or simply London for the same ground.
const brentford = district(london, ["brentford", "brentford london"])
const tottenham = district(london, ["tottenham", "tottenham london"])
const wembley = district(london, ["wembley", "wembley london"])
const arlington = suburb(dallas, ["arlington"])
const frisco = suburb(dallas, ["frisco"])
const chester = suburb(philadelphia, ["chester"])
const villanova = suburb(philadelphia, ["villanova"])
const saintPaul = suburb(minneapolis, ["st paul", "saint paul"])
const laJolla = district(sanDiego, ["la jolla"])
const commerceCity = suburb(denver, ["commerce city"])
const boulder = suburb(denver, ["boulder"])
const landover = suburb(washington, ["landover", "greater landover", "summerfield"], ["md", "maryland"])
const santaClara = suburb(bay, ["santa clara"])
const sanJose = suburb(bay, ["san jose"])
const berkeley = suburb(bay, ["berkeley"])
const stanford = suburb(bay, ["stanford"])
const miamiGardens = suburb(miami, ["miami gardens"])
const sunrise = suburb(miami, ["sunrise"])
const fortLauderdale = suburb(miami, ["fort lauderdale", "ft lauderdale"])
const glendale = suburb(phoenix, ["glendale"])
const tempe = suburb(phoenix, ["tempe"])
const stPetersburg = suburb(tampa, ["st petersburg", "saint petersburg"])
const sandy = suburb(saltLake, ["sandy"])
const orchardPark = suburb(buffalo, ["orchard park"])
// Both the resort corridor address and the Las Vegas postal city are used.
const paradise = district(lasVegas, ["paradise"])
const kanata = district(ottawa, ["kanata"])
const sites = markets.concat([kanata, bronx, queens, brooklyn, elmont, meadowlands, newark, harrison,
    foxborough, inglewood, pasadena, carson,
    anaheim, brentford, tottenham, wembley, arlington, frisco, chester, villanova, saintPaul,
    laJolla, commerceCity, boulder, landover, santaClara, sanJose, berkeley, stanford,
    miamiGardens, sunrise, fortLauderdale, glendale, tempe, stPetersburg, sandy, orchardPark, paradise])

// Exact names are also usable when the provider omits its address. A named
// venue constrains all supplied location fields and any known provider ID.
// MLB StatsAPI /api/v1/venues?venueIds=1,2529,17,3289,22,3,3313,4,5325,14,4705,2681,24,5209,2394,680,3312,2680,19,31,5,3309,2395,4169,2392,15,12,2,7,32,2889&hydrate=location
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
    {site: brooklyn, names: ["barclays center"]},
    {site: elmont, names: ["ubs arena"]},
    {site: newark, names: ["prudential center"]},
    {site: harrison, names: ["sports illustrated stadium"]},
    {site: ny, names: ["madison square garden"]},
    {site: meadowlands, names: ["metlife stadium", "met life stadium"]},
    {site: inglewood, names: ["sofi stadium", "so fi stadium", "intuit dome"]},
    {site: la, names: ["dodger stadium", "uniqlo field at dodger stadium"], mlbId: "22"},
    {site: la, names: ["cryptocom arena", "staples center", "bmo stadium",
        "banc of california stadium", "los angeles memorial coliseum", "la memorial coliseum",
        "pauley pavilion", "pauley pavilion presented by wescom", "pauley pavilion presented by wescom financial"]},
    {site: pasadena, names: ["rose bowl", "rose bowl stadium"]},
    {site: carson, names: ["dignity health sports park"]},
    {site: anaheim, names: ["angel stadium", "angel stadium of anaheim"], mlbId: "1"},
    {site: anaheim, names: ["honda center"]},
    {site: brentford, names: ["gtech community stadium", "brentford community stadium"]},
    {site: tottenham, names: ["tottenham hotspur stadium"]},
    {site: wembley, names: ["wembley stadium"]},
    {site: london, names: ["emirates stadium", "arsenal stadium", "stamford bridge", "london stadium",
        "craven cottage", "selhurst park"]},
    {site: dallas, names: ["american airlines center", "gerald j ford stadium"]},
    {site: fortWorth, names: ["amon g carter stadium", "schollmaier arena", "ed and rae schollmaier arena"]},
    {site: arlington, names: ["at&t stadium", "cowboys stadium"]},
    {site: arlington, names: ["globe life field"], mlbId: "5325"},
    {site: frisco, names: ["toyota stadium"]},
    {site: toronto, names: ["rogers centre", "rogers center", "skydome"], mlbId: "14"},
    {site: toronto, names: ["bmo field", "scotiabank arena", "air canada centre", "air canada center"]},
    {site: atlanta, names: ["truist park", "suntrust park"], mlbId: "4705"},
    {site: atlanta, names: ["mercedes benz stadium", "state farm arena", "philips arena",
        "bobby dodd stadium", "bobby dodd stadium at hyundai field", "mccamish pavilion"]},
    {site: philadelphia, names: ["citizens bank park"], mlbId: "2681"},
    {site: philadelphia, names: ["lincoln financial field", "xfinity mobile arena", "wells fargo center",
        "liacouras center"]},
    {site: chester, names: ["subaru park", "talen energy stadium", "ppl park"]},
    {site: villanova, names: ["finneran pavilion"]},
    {site: montreal, names: ["centre bell", "bell centre", "bell center", "centre molson", "molson centre",
        "stade saputo", "saputo stadium"]},
    // MLB lists several Olympic Stadiums. Only accept the short name with an ID or address.
    {site: montreal, names: ["montreal olympic stadium", "stade olympique de montreal"],
        idNames: ["olympic stadium", "stade olympique"], mlbId: "24"},
    {site: detroit, names: [], idNames: ["olympic stadium"], mlbId: "5209"},
    {site: detroit, names: ["comerica park"], mlbId: "2394"},
    {site: detroit, names: ["ford field", "little caesars arena", "joe louis arena"]},
    {site: seattle, names: ["t mobile park", "safeco field"], mlbId: "680"},
    {site: seattle, names: ["climate pledge arena", "keyarena", "key arena", "lumen field", "centurylink field",
        "qwest field", "alaska airlines field at husky stadium", "alaska airlines arena",
        "alaska airlines arena at hec edmundson pavilion", "hec edmundson pavilion"]},
    {site: minneapolis, names: ["target field"], mlbId: "3312"},
    {site: minneapolis, names: ["target center", "us bank stadium", "huntington bank stadium",
        "tcf bank stadium", "williams arena", "the barn by blue cross and blue shield of minnesota"]},
    {site: saintPaul, names: ["grand casino arena", "xcel energy center", "allianz field"]},
    {site: sanDiego, names: ["petco park"], mlbId: "2680"},
    {site: sanDiego, names: ["snapdragon stadium", "qualcomm stadium", "sdccu stadium", "jack murphy stadium",
        "viejas arena", "viejas arena at aztec bowl", "jenny craig pavilion"]},
    {site: laJolla, names: ["liontree arena", "rimac arena"]},
    {site: denver, names: ["coors field"], mlbId: "19"},
    {site: denver, names: ["ball arena", "pepsi center", "empower field at mile high", "mile high stadium",
        "sports authority field at mile high", "invesco field at mile high", "broncos stadium at mile high",
        "magness arena"]},
    {site: commerceCity, names: ["dick's sporting goods park", "dicks sporting goods park"]},
    {site: boulder, names: ["folsom field", "cu events center", "coors events center"]},
    {site: pittsburgh, names: ["pnc park"], mlbId: "31"},
    {site: pittsburgh, names: ["acrisure stadium", "heinz field", "ppg paints arena", "consol energy center",
        "petersen events center", "upmc cooper fieldhouse"]},
    {site: columbus, names: ["nationwide arena", "scottsmiracle gro field", "lowercom field",
        "historic crew stadium", "columbus crew stadium", "mapfre stadium", "ohio stadium",
        "value city arena", "value city arena at the schottenstein center",
        "value city arena at the jerome schottenstein center", "schottenstein center", "jerome schottenstein center"]},
    {site: cincinnati, names: ["great american ball park", "great american ballpark", "paycor stadium",
        "paul brown stadium", "tql stadium", "nippert stadium", "fifth third arena", "cintas center"]},
    {site: cleveland, names: ["progressive field", "jacobs field"], mlbId: "5"},
    {site: cleveland, names: ["huntington bank field", "cleveland browns stadium",
        "rocket arena", "rocket mortgage fieldhouse", "quicken loans arena", "gund arena", "wolstein center"]},
    {site: washington, names: ["nationals park"], mlbId: "3309"},
    {site: washington, names: ["capital one arena", "audi field", "rfk stadium", "robert f kennedy memorial stadium"]},
    {site: landover, names: ["northwest stadium", "fedexfield", "fedex field", "commanders field"]},
    {site: bay, names: ["oracle park", "at&t park", "sbc park", "pacific bell park"], mlbId: "2395"},
    {site: bay, names: ["chase center"]},
    {site: santaClara, names: ["levi's stadium", "levis stadium"]},
    {site: sanJose, names: ["sap center", "sap center at san jose", "paypal park", "avaya stadium",
        "provident credit union event center"]},
    {site: berkeley, names: ["haas pavilion", "california memorial stadium"]},
    {site: stanford, names: ["maples pavilion", "stanford stadium"]},
    {site: miami, names: ["loandepot park", "marlins park"], mlbId: "4169"},
    {site: miami, names: ["kaseya center", "ftx arena", "miami dade arena", "nu stadium",
        "nu stadium at miami freedom park"]},
    {site: miamiGardens, names: ["hard rock stadium", "sun life stadium", "dolphin stadium"]},
    {site: sunrise, names: ["amerant bank arena", "fla live arena", "bb&t center"]},
    {site: fortLauderdale, names: ["chase stadium", "drv pnk stadium"]},
    {site: houston, names: ["daikin park", "minute maid park", "enron field"], mlbId: "2392"},
    {site: houston, names: ["reliant stadium", "nrg stadium", "toyota center", "shell energy stadium",
        "pnc stadium", "bbva compass stadium", "fertitta center", "tdecu stadium"]},
    {site: phoenix, names: ["chase field", "bank one ballpark"], mlbId: "15"},
    {site: phoenix, names: ["mortgage matchup center", "phx arena", "footprint center", "talking stick resort arena"]},
    {site: glendale, names: ["state farm stadium", "university of phoenix stadium"]},
    {site: tempe, names: ["desert financial arena", "wells fargo arena tempe"]},
    {site: tampa, names: ["raymond james stadium", "benchmark international arena", "amalie arena", "yuengling center"]},
    {site: stPetersburg, names: ["tropicana field"], mlbId: "12"},
    {site: saltLake, names: ["delta center", "vivint arena", "vivint smart home arena", "rice eccles stadium",
        "jon m huntsman center", "huntsman center"]},
    {site: sandy, names: ["america first field", "rio tinto stadium"]},
    {site: baltimore, names: ["oriole park at camden yards", "camden yards"], mlbId: "2"},
    {site: baltimore, names: ["m&t bank stadium", "m & t bank stadium", "m and t bank stadium"]},
    {site: charlotte, names: ["bank of america stadium", "spectrum center", "time warner cable arena"]},
    {site: kansasCity, names: ["kauffman stadium", "royals stadium"], mlbId: "7"},
    {site: kansasCity, names: ["arrowhead stadium", "geha field at arrowhead stadium", "t mobile center"]},
    {site: kansasCityKS, names: ["sporting park", "children's mercy park", "childrens mercy park"]},
    {site: milwaukee, names: ["american family field", "miller park"], mlbId: "32"},
    {site: milwaukee, names: ["fiserv forum", "fiservforum"]},
    {site: stLouis, names: ["busch stadium"], mlbId: "2889"},
    {site: stLouis, names: ["enterprise center", "scottrade center", "energizer park", "citypark"]},
    {site: buffalo, names: ["keybank center", "key bank center", "sahlen field"]},
    {site: orchardPark, names: ["highmark stadium", "new highmark stadium", "bills stadium", "ralph wilson stadium"]},
    {site: indianapolis, names: ["lucas oil stadium", "gainbridge fieldhouse", "bankers life fieldhouse",
        "conseco fieldhouse", "hinkle fieldhouse"]},
    {site: nashville, names: ["bridgestone arena", "nissan stadium", "geodis park", "firstbank stadium"]},
    {site: paradise, names: ["allegiant stadium", "t mobile arena", "thomas & mack center", "thomas and mack center"]},
    {site: newOrleans, names: ["smoothie king center", "new orleans arena", "caesars superdome",
        "mercedes benz superdome", "louisiana superdome", "yulman stadium"]},
    {site: jacksonville, names: ["everbank stadium", "everbank field", "tiaa bank field", "jacksonville municipal stadium"]},
    {site: sacramento, names: ["golden 1 center", "golden one center"]},
    {site: sacramento, names: ["sutter health park", "raley field"], mlbId: "2529"},
    {site: calgary, names: ["scotiabank saddledome", "pengrowth saddledome", "olympic saddledome"]},
    {site: vancouver, names: ["rogers arena", "general motors place", "bc place", "bc place stadium"]},
    {site: kanata, names: ["canadian tire centre", "canadian tire center", "centre canadian tire", "scotiabank place"]},
    {site: memphis, names: ["fedexforum", "fedex forum", "simmons bank liberty stadium", "liberty bowl memorial stadium"]},
    {site: winnipeg, names: ["canada life centre", "canada life center", "bell mts place", "mts centre"]},
    {site: edmonton, names: ["rogers place", "rexall place"]},
    {site: sanAntonio, names: ["frost bank center", "at&t center", "at & t center", "alamodome"]},
    {site: orlando, names: ["kia center", "amway center", "camping world stadium", "inter&co stadium", "exploria stadium"]},
    {site: portland, names: ["moda center", "moda center at the rose quarter", "rose garden arena", "providence park"]},
    {site: oklahomaCity, names: ["paycom center", "chesapeake energy arena"]},
    {site: raleigh, names: ["lenovo center", "pnc arena", "rbc center", "carter finley stadium"]},
    {site: dublin, names: ["aviva stadium", "croke park"]}
]

function key(value) {
    if (typeof value !== "string")
        return ""
    return value.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f.]/g, "")
        .replace(/[‘’]/g, "'")
        .replace(/[\s,\u2010-\u2014-]+/g, " ").trim()
}

// A country alone cannot distinguish Brooklyn, NY from Brooklyn, MI.
function countryLocatesSite(site) {
    return (markets.includes(site) && ![columbus, cleveland, washington, buffalo, nashville, stLouis, lasVegas,
        jacksonville, memphis, portland, raleigh].includes(site))
        || (site.parent && site !== brooklyn && site !== paradise)
}

function matchesCity(site, city, qualified) {
    return site.cities.some(alias => {
        if (city === alias)
            return qualified || (site === washington && city !== "washington")
        if (!city.startsWith(alias + " "))
            return false
        const suffix = city.slice(alias.length + 1)
        return site.states.includes(suffix)
            || ((qualified || countryLocatesSite(site)) && site.countries.includes(suffix))
            || site.states.some(state => site.countries.some(country => suffix === state + " " + country))
    })
}

function stationScene(station) {
    const country = key(station?.country)
    const city = key(station?.city)
    // Shared metro skylines. Require a state for ambiguous station labels.
    if (!country || us.includes(country)) {
        for (const site of [saintPaul, longIsland, sanJose, anaheim]) {
            if (matchesCity(site, city, site === anaheim && !!country))
                return site.scene
        }
    }
    // Both Maine and Oregon have a Portland. Require the state even for US stations.
    const qualified = city !== "washington"
        && (!!country || !["london", "la", "columbus", "cleveland", "dublin", "jacksonville", "vancouver", "ottawa"].includes(city))
    return markets.find(m => (!country || m.countries.includes(country))
        && matchesCity(m, city, qualified && m !== portland))?.scene || "neutral"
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
    const venue = name ? venues.find(v => v.names.includes(name) || (v === byId && v.idNames?.includes(name))) : byId
    if ((byId && byId !== venue) || (mlbId && venue?.mlbId && venue.mlbId !== mlbId))
        return ""

    const candidates = venue ? [venue.site] : sites
    const site = candidates.find(s => {
        if ((country && !s.countries.includes(country)) || (state && !s.states.includes(state)))
            return false
        // A borough and its parent city are both valid for a named venue.
        // For an unknown US suburb, country alone cannot distinguish e.g.
        // Pasadena, California from Pasadena, Texas.
        function matches(value) {
            const qualified = !!(venue || state || (country && countryLocatesSite(s)))
            return matchesCity(s, value, qualified)
                || (venue && s.parent && matchesCity(s.parent, value, true))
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
    if (compact || page === 3 || page === 4 || !league)
        return stationScene(station)
    return gameScene || sportFor(league)
}

// The original demo fixtures have fixed art independent of live venue coverage.
function resolveDemo(game, station, page, compact, browseLeague) {
    return viewScene(game?.league, station, page, compact, browseLeague, game?.scene)
}

import QtQuick
import QtTest
import "../providers/NhlProvider.js" as Nhl
import "../providers/EspnProvider.js" as Espn
import "../providers/MlbStatsProvider.js" as Stats
import "../model/SpoilerPresentation.js" as Spoilers
import "../model/GameDetailModel.js" as Details
import "../../ui/Scenes.js" as Scenes
import "../../ui/Fixtures.js" as Data

TestCase {
    name: "Scenes"
    readonly property var boston: Data.stations["weei-fm"]
    readonly property var chicago: Data.stations["wscr"]

    function init() {
        failOnWarning(/.*/)
        Scenes.resolve(null, null, 0, false)
    }

    function test_views() {
        const baseball = Data.games["mlb-bos-nyy"]
        const hockey = Data.games["nhl-bru-tor"]
        compare(Scenes.resolve(baseball, chicago, 0, false), "fenway")
        compare(Scenes.resolve(hockey, boston, 3, false), "boston")
        compare(Scenes.resolve(baseball, chicago, 3, false), "chicago")
        compare(Scenes.resolve(hockey, chicago, 3, true), "boston")
        compare(Scenes.resolveDemo(hockey, chicago, 3, true), "arena")
        compare(Scenes.resolveDemo(baseball, chicago, 0, false), "fenway")
        compare(Scenes.resolveDemo(Data.games["mlb-chc-stl"], chicago, 0, false), "baseball")
        compare(Scenes.resolveDemo(hockey, chicago, 3, false), "chicago")
        compare(Scenes.resolve({}, boston, 0, false), "boston")
        compare(Scenes.resolve({}, chicago, 0, false), "chicago")
        compare(Scenes.resolve({}, null, 3, false), "neutral")
    }

    function test_sportDefaults() {
        const scenes = {"NHL": "arena", "MLB": "baseball", "NFL": "football",
            "COLLEGE-FOOTBALL": "football", "NBA": "basketball",
            "MENS-COLLEGE-BASKETBALL": "basketball", "ENG.1": "soccer", "USA.1": "soccer"}
        for (const league of Object.keys(scenes)) {
            const game = {id: league + ":321", league}
            compare(Scenes.resolve(game, boston, 0, false), scenes[league])
            compare(Scenes.resolve(game, boston, 3, true), scenes[league])
            compare(Scenes.resolve(game, boston, 4, false), "boston")
            compare(Scenes.resolve({}, boston, 1, false, league.toLowerCase()), scenes[league])
            compare(Scenes.resolve(Data.games["mlb-bos-nyy"], chicago, 2, false,
                                   league.toLowerCase()), scenes[league])
        }
        compare(Scenes.resolve({league: "OTHER"}, boston, 0, false), "neutral")
    }

    function test_venueUpdates() {
        const game = {id: "mlb:1", league: "MLB", venue: "Fenway Park"}
        compare(Scenes.resolve(game, boston, 0, false), "fenway")
        game.score = "2 – 1"
        game.venue = ""
        compare(Scenes.resolve(game, boston, 0, true), "fenway")
        game.venue = "Yankee Stadium"
        compare(Scenes.resolve(game, boston, 0, false), "yankee")
        game.venue = "Citi Field"
        compare(Scenes.resolve(game, boston, 0, false), "manhattan")
        game.venue = "Unknown park"
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        game.venue = ""
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        game.venue = "Fenway Park"
        compare(Scenes.resolve(game, boston, 0, false), "fenway")
        game.id = "mlb:2"
        game.venue = null
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
    }

    function test_markets() {
        const game = Data.games["mlb-bos-nyy"]
        for (const city of ["New York", "New York, NY", "N.Y.C.", "  New-Yórk City ", "Manhattan"]) {
            const station = {city, country: "U.S.A."}
            compare(Scenes.resolve(game, station, 3, false), "manhattan")
            compare(Scenes.resolve(game, station, 4, false), "manhattan")
            compare(Scenes.resolve(game, station, 4, true), "fenway")
        }
        compare(Scenes.resolve(null, {city: "New York"}, 3, false), "manhattan")
        compare(Scenes.resolve(null, {city: "Boston", country: "United States"}, 3, false), "boston")
        for (const station of [{city: "Boston", country: "GB"}, {city: "New York", country: "CA"},
                              {city: "New York, TX"}, {city: "York"}, {city: "Denver"}, {name: "Boston Radio"}])
            compare(Scenes.resolve(null, station, 4, false), "neutral")
    }

    function test_stationCountries() {
        const game = {id: "nfl:1", league: "NFL", venue: "SoFi Stadium"}
        for (const station of [{city: "Los Angeles", country: "US"}, {city: "L.A.", country: "USA"},
                              {city: "Los Ángeles, CA"}, {city: "Los Angeles, California"}])
            compare(Scenes.resolve(game, station, 3, false), "los-angeles")
        for (const station of [{city: "London", country: "GB"}, {city: "London, England"},
                              {city: "Greater London", country: "United Kingdom"}, {city: "London, U.K."}]) {
            compare(Scenes.resolve(game, station, 4, false), "london")
            compare(Scenes.resolve(game, station, 4, true), "los-angeles")
        }
        for (const station of [{city: "London"}, {city: "London", country: "Canada"},
                              {city: "London, ON", country: "GB"}, {city: "LA"},
                              {city: "Los Angeles", country: "MX"}, {city: "Los Angeles, TX"}])
            compare(Scenes.resolve(game, station, 3, false), "neutral")
    }

    function test_gameMarkets_data() {
        return [
            ["NFL", "SoFi Stadium · Inglewood, CA", "los-angeles"],
            ["NFL", "So-Fi Stadium", "los-angeles"],
            ["NFL", "Gillette Stadium, Foxboro, Massachusetts", "boston"],
            ["NFL", "MetLife Stadium · East Rutherford, NJ", "manhattan"],
            ["ENG.1", "Emirates Stadium, London, England", "london"],
            ["ENG.1", "Gtech Community Stadium, Brentford, England", "london"],
            ["ENG.1", "Gtech Community Stadium, London", "london"],
            ["ENG.1", "Gtech Community Stadium, Tottenham", "soccer"],
            ["ENG.1", "Tottenham Hotspur Stadium · Tottenham, London", "london"],
            ["ENG.1", "Wembley Stadium, Wembley, England", "london"],
            ["ENG.1", "Stamford Bridge", "london"],
            ["USA.1", "BMO Stadium", "los-angeles"],
            ["USA.1", "Dignity Health Sports Park · Carson, CA", "los-angeles"],
            ["MLB", "Citi Field, Flushing, NY", "manhattan"],
            ["MLB", "Wrigley Field", "chicago"],
            ["MLB", "Guaranteed Rate Field", "chicago"],
            ["MLB", "UNIQLO Field at Dodger Stadium", "los-angeles"],
            ["NBA", "Intuit Dome", "los-angeles"],
            ["NHL", "Crypto.com Arena", "los-angeles"],
            ["MLB", "Angel Stadium · Anaheim, CA", "los-angeles"],
            ["NHL", "Honda Center", "los-angeles"],
            ["NHL", "TD Garden", "boston"],
            ["COLLEGE-FOOTBALL", "Rose Bowl · Pasadena, CA", "los-angeles"],
            ["MENS-COLLEGE-BASKETBALL", "Madison Square Garden", "manhattan"],
            ["MLB", "Citi Field, Bronx, NY", "baseball"],
            ["NFL", "SoFi Stadium, Pasadena, CA", "football"],
            ["ENG.1", "Emirates Stadium · London, ON", "soccer"],
            ["NFL", "MetLife Stadium, New York, NY", "football"],
            ["NBA", "United Center Annex", "basketball"]
        ].map(row => ({tag: row[1], league: row[0], venue: row[1], expected: row[2]}))
    }

    function test_gameMarkets(data) {
        const game = {id: "1", league: data.league, venue: data.venue}
        compare(Scenes.resolve(game, boston, 0, false), data.expected)
        compare(Scenes.resolve(game, chicago, 3, true), data.expected)
        game.neutralSite = true
        compare(Scenes.resolve(game, chicago, 0, true), Scenes.sportFor(game.league))
    }

    function test_addressContext() {
        compare(Scenes.resolve({id: "2", league: "NFL", venueCity: "Pasadena", venueCountry: "US"},
                               boston, 0, false), "football")
        const game = {id: "1", league: "NFL", venueCity: "Inglewood", venueState: "CA", venueCountry: "USA"}
        compare(Scenes.resolve(game, boston, 0, false), "los-angeles")
        compare(Scenes.resolve({id: "1", league: "NFL"}, chicago, 0, true), "los-angeles")
        game.venue = "SoFi Stadium"
        game.venueState = "IL"
        compare(Scenes.resolve(game, boston, 0, false), "football")
        game.venueState = "CA"
        game.venueCountry = "Canada"
        compare(Scenes.resolve(game, boston, 0, false), "football")
        game.venueCountry = "USA"
        game.venueCity = "Chicago"
        compare(Scenes.resolve(game, boston, 0, false), "football")
        game.venueCity = "Los Angeles, California"
        game.venue = "New stadium"
        compare(Scenes.resolve(game, boston, 0, false), "los-angeles")
        game.venueCity = "London"
        game.venueCountry = ""
        game.venueState = null
        compare(Scenes.resolve(game, boston, 0, false), "football")
        game.venueCountry = "GB"
        compare(Scenes.resolve(game, boston, 0, false), "london")
        game.venue = "Gillette Stadium"
        compare(Scenes.resolve(game, boston, 0, false), "football")
    }

    function test_aliasesAndConflicts() {
        const game = {id: "mlb:27", league: "mlb", b: "mlb:10"}
        for (const venue of ["Yankee Stadium · Bronx, NY", "YÁNKEE-STADIUM", "Yankee Stadium, New York, NY"])
            compare(Scenes.resolve(Object.assign({}, game, {venue}), boston, 0, false), "yankee")
        for (const venue of ["Yankee Stadium · Boston, MA", "Yankee Stadium Annex", "Stadium",
                            "Fenway Park, London", "Yankee Stadium, Fenway Park"])
            compare(Scenes.resolve(Object.assign({}, game, {venue}), boston, 0, false), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {league: "usa.1", venue: "Yankee Stadium"}), boston, 0, false), "manhattan")
        compare(Scenes.resolve(Object.assign({}, game, {league: "mlb"}), boston, 0, false), "baseball")
    }

    function test_sharedArena() {
        const event = JSON.parse(localServer.fixture("nhl/live")).games[0]
        event.venue.default = "United Center · Chicago, IL"
        event.venueId = "fixture-ice"
        event.neutralSite = false
        const ice = Spoilers.matchup(Nhl.parseGame(event))
        compare(ice.venueProvider, "nhl")
        compare(ice.venueId, "fixture-ice")
        compare(ice.neutralSite, false)
        const nba = JSON.parse(localServer.fixture("espn/nba-final")).events[0]
        const court = Espn.parseGame(nba, "nba")
        for (const compact of [true, false]) {
            compare(Scenes.resolve(ice, boston, 0, compact), "united-ice")
            compare(Scenes.resolve(court, boston, 0, compact), "united-court")
        }
        compare(Scenes.resolve(ice, chicago, 1, false, "nhl"), "arena")
        compare(Scenes.resolve(court, chicago, 2, false, "nba"), "basketball")
        event.neutralSite = true
        compare(Scenes.resolve(Nhl.parseGame(event), chicago, 0, false), "arena")
        court.venue = "United Center, London"
        compare(Scenes.resolve(court, chicago, 0, false), "basketball")
        court.venue = "United Center"
        court.league = "mens-college-basketball"
        compare(Scenes.resolve(court, chicago, 0, false), "chicago")
        for (const city of ["Chicago", "Chicago, IL", "Chicago, Illinois"]) {
            compare(Scenes.resolve(ice, {city, country: "US"}, 4, false), "chicago")
            compare(Scenes.resolve(ice, {city, country: "CA"}, 3, false), "neutral")
        }
    }

    function test_providerIdentity() {
        const game = {id: "mlb:72", league: "MLB", venueProvider: "mlb-stats", venueId: 3313}
        compare(Scenes.resolve(game, boston, 0, false), "yankee")
        compare(Scenes.resolve(Object.assign({}, game, {venueId: "3"}), boston, 0, false), "fenway")
        compare(Scenes.resolve(Object.assign({}, game, {venue: "Fenway Park"}), boston, 0, false), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {venue: "Citi Field"}), boston, 0, false), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {venueProvider: "espn"}), boston, 0, false), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {venueProvider: "espn", venue: "Fenway Park"}), boston, 0, false), "fenway")
        compare(Scenes.resolve(Object.assign({}, game, {venueId: "unknown"}), boston, 0, false), "baseball")
    }

    function test_marketIds() {
        const game = {id: "mlb:72", league: "MLB", venueProvider: "mlb-stats"}
        for (const [venueId, scene] of [["4", "chicago"], ["17", "chicago"], ["22", "los-angeles"], ["3289", "manhattan"]]) {
            game.venueId = venueId
            compare(Scenes.resolve(game, boston, 0, false), scene)
        }
        game.venueCity = "Bronx"
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        game.venueCity = "Flushing"
        game.venue = "Yankee Stadium"
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
    }

    function test_protectedMarket() {
        const event = JSON.parse(localServer.fixture("espn/epl-scheduled")).events[0]
        const venue = event.competitions[0].venue
        venue.address = {city: "London", country: "England"}
        const masked = Spoilers.matchup(Espn.parseGame(event, "eng.1"))
        compare(Scenes.resolve(masked, boston, 0, true), "london")
        venue.address.country = "Canada"
        compare(Scenes.resolve(Spoilers.matchup(Espn.parseGame(event, "eng.1")), boston, 0, true), "soccer")
    }

    function test_neutralRefresh() {
        const game = {id: "mlb:55", league: "mlb"}
        compare(Scenes.resolve(Object.assign({}, game, {venue: "Fenway Park"}), boston, 0, false), "fenway")
        compare(Scenes.resolve(Object.assign({}, game, {neutralSite: true}), boston, 0, false), "baseball")
        compare(Scenes.resolve(game, boston, 0, true), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {venue: "Yankee Stadium"}), boston, 0, true), "baseball")
        compare(Scenes.resolve(Object.assign({}, game, {neutralSite: false}), boston, 0, true), "yankee")
        compare(Scenes.resolve(null, boston, 0, false), "boston")
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
    }

    function test_feedToProtectedMatchup() {
        const stats = JSON.parse(localServer.fixture("upcoming/mlb-nyy-march-window"))
        const row = stats.dates.reduce((rows, day) => rows.concat(day.games), []).find(g => g.venue?.name === "Yankee Stadium")
        const game = Stats.parseGame(row)
        compare(game.venueProvider, "mlb-stats")
        compare(game.venueId, "3313")
        compare(Details.normalizeDetail(game).venueId, "3313")
        const masked = Spoilers.matchup(game)
        compare(masked.venueProvider, "mlb-stats")
        compare(masked.venueId, "3313")
        compare(Scenes.resolve(masked, boston, 0, true), "yankee")

        const event = JSON.parse(localServer.fixture("mlb/mlb-scheduled")).events[0]
        event.competitions[0].venue.id = "fixture-id"
        event.competitions[0].neutralSite = true
        const espn = Spoilers.matchup(Espn.parseGame(event, "mlb"))
        compare(espn.venueProvider, "espn")
        compare(espn.venueId, "fixture-id")
        compare(espn.neutralSite, true)
        compare(Scenes.resolve(espn, boston, 0, false), "baseball")
        event.competitions[0].neutralSite = false
        compare(Scenes.resolve(Espn.parseGame(event, "mlb"), boston, 0, false), "fenway")
    }
}

import QtQuick
import QtTest
import "../../ui/Scenes.js" as Scenes
import "../../ui/Fixtures.js" as Data

TestCase {
    name: "Scenes"
    readonly property var boston: Data.stations["weei-fm"]
    readonly property var chicago: Data.stations["wscr"]

    function test_views() {
        const baseball = Data.games["mlb-bos-nyy"]
        const hockey = Data.games["nhl-bru-tor"]
        compare(Scenes.resolve(baseball, chicago, 0, false), "fenway")
        compare(Scenes.resolve(hockey, boston, 3, false), "boston")
        compare(Scenes.resolve(baseball, chicago, 3, false), "neutral")
        compare(Scenes.resolve(hockey, chicago, 3, true), "arena")
        compare(Scenes.resolve({}, boston, 0, false), "boston")
        compare(Scenes.resolve({}, chicago, 0, false), "neutral")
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
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
        game.venue = "Fenway Park"
        compare(Scenes.resolve(game, boston, 0, false), "fenway")
        game.id = "mlb:2"
        game.venue = null
        compare(Scenes.resolve(game, boston, 0, false), "baseball")
    }
}

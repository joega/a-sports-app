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

    function test_venueUpdates() {
        const game = {id: "mlb:1", league: "MLB", venue: "Fenway Park"}
        compare(Scenes.resolve(game, boston, 0, false), "fenway")
        game.score = "2 – 1"
        game.venue = ""
        compare(Scenes.resolve(game, boston, 0, true), "fenway")
        game.venue = "Yankee Stadium"
        compare(Scenes.resolve(game, boston, 0, false), "neutral")
        game.venue = "Fenway Park"
        compare(Scenes.resolve(game, boston, 0, false), "fenway")
        game.id = "mlb:2"
        game.venue = null
        compare(Scenes.resolve(game, boston, 0, false), "neutral")
    }
}

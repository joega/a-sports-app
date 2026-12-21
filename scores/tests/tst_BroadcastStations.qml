import QtQuick
import QtTest
import "../../ui/BroadcastStations.js" as Broadcasts

TestCase {
    name: "BroadcastStations"
    readonly property var game: ({id:"mlb:1", league:"MLB", a:"mlb:2", b:"mlb:10",
                                  start:Date.UTC(2026, 5, 19, 21)})
    readonly property var stations: ["weei-fm", "wfan", "wbz-fm", "talksport", "bbc-radio-5-live"]
    function choices(g, others = [], schedule = [], favorites = [], prefs = {}, override = "") {
        return Broadcasts.choices(g, [g].concat(others), schedule, stations, favorites, prefs, override)
    }

    function test_priorities() {
        compare(choices(game), [{station:"wfan", side:"home", reason:"Team radio"},
                                {station:"weei-fm", side:"away", reason:"Team radio"}])
        const favorite = ["mlb:2"]
        compare(choices(game, [], [], favorite)[0].station, "weei-fm")
        const saved = {"mlb:10":"wbz-fm"}
        compare(choices(game, [], [], favorite, saved)[0].station, "wbz-fm")
        compare(choices(game, [], [], favorite, saved, "weei-fm"),
                [{station:"weei-fm", side:"", reason:"Saved for this game"}])
        compare(Broadcasts.choices(game, [], [], ["wfan"], [], saved, "missing").length, 1)
        compare(Broadcasts.choices(game, [], [], [], [], saved, "weei-fm"), [])
    }

    function test_doubleheader() {
        const g = Object.assign({}, game, {radio:{home:["WFAN-AM"], away:["unavailable"]}})
        const first = Object.assign({}, game, {start:game.start - 14400000, radio:{away:["WBZ-FM"]}})
        const second = Object.assign({}, game, {radio:{away:["WEEI 93.7"], home:[]}})
        compare(choices(g, [], [first, second]), [
            {station:"wfan", side:"home", reason:"Game listing"},
            {station:"weei-fm", side:"away", reason:"Game listing"}])
        compare(choices(g, [], [first]).length, 1)
        compare(choices(g, [], [second, second]).length, 1)
        compare(choices(g, [], [Object.assign({}, second, {b:"mlb:1"})]).length, 1)
    }

    function test_station_identity() {
        compare(Broadcasts.listed(["The Fan", "97.1", "WXYT", "WXYT-AM", "KDKA"], ["wxyt-fm","kdka-fm"]), "")
        compare(Broadcasts.listed(["WXYT-FM"], ["wxyt-fm"]), "wxyt-fm")
        compare(Broadcasts.listed(["SN590"], ["sportsnet-590"]), "sportsnet-590")
        const none = {a:"nba:11", b:"nba:13", tv:"WBZ-FM"}
        compare(choices(none), [])
        compare(choices(Object.assign({}, none, {radio:{national:["WBZ-FM"]}}))[0].station, "wbz-fm")
    }

    function test_shared_flagship() {
        const bruins = {id:"nhl:1", a:"nhl:6", b:"nhl:10", live:true, start:game.start}
        const celtics = {id:"nba:1", a:"nba:2", b:"nba:13", live:true, start:game.start}
        compare(choices(bruins, [celtics]), [])
        compare(choices(Object.assign({}, bruins, {radio:{away:["WBZ-FM"]}}), [celtics]).length, 1)
        compare(choices(bruins, [Object.assign({}, celtics, {live:false, finished:true})]).length, 1)
    }

    function test_uk_slots() {
        const g = {id:"eng.1:1", league:"ENG.1", a:"eng.1:362", b:"eng.1:363", start:Date.UTC(2026, 11, 21, 20)}
        compare(choices(g)[0].station, "talksport")
        compare(choices(g, [Object.assign({}, g, {id:"eng.1:2"})]), [])
        g.start = Date.UTC(2026, 7, 22, 11, 30)
        compare(choices(g)[0].station, "talksport")
        g.start = Date.UTC(2026, 7, 22, 14)
        compare(choices(g), [])
        g.start = Date.UTC(2026, 7, 22, 16, 30)
        compare(choices(g)[0].station, "bbc-radio-5-live")
        g.radio = {national:["BBC Radio 5 Sports Extra"]}
        compare(choices(g), [])
        g.radio = {}
        g.start = Date.UTC(2029, 7, 25, 16, 30)
        compare(choices(g), [])
    }
}

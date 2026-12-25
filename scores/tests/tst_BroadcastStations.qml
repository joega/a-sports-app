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

    function test_sharedIndex() {
        const other = Object.assign({}, game, {id:"mlb:2", a:"mlb:3", b:"mlb:4",
            radio:{home:["WFAN"], away:["Unknown"]}})
        const slate = [game, other]
        const index = Broadcasts.competition(slate, [], stations)
        verify(index(game, "wfan", false))
        verify(!index(other, "wfan", false)) // Exclude self and unlisted claims.
        verify(index(other, "wfan", true))   // The Yankees usually use WFAN.
        verify(!index(other, "wbz-fm", true))
        const chosen = Broadcasts.resolve(game, slate, [], stations, [], {}, "wfan", [], () => false, index)
        compare(chosen.shared, ["wfan"])
        const later = Object.assign({}, other, {start:game.start + 4 * 3600000})
        verify(!Broadcasts.competition([game, later], [], stations)(game, "wfan", false))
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

    function test_failedTeamPreference() {
        const prefs = {[game.b]:"wbz-fm"}
        function resolve(slate) {
            return Broadcasts.resolve(game, slate, [], stations, [], prefs, "", [],
                                      station => station === "wbz-fm").feeds.map(row => row.station)
        }
        compare(resolve([game]), ["wbz-fm", "wfan", "weei-fm"])
        const rival = {id:"nba:1", league:"NBA", a:"nba:17", b:"nba:1", start:game.start}
        compare(resolve([game, rival]), ["wbz-fm", "weei-fm"])
        compare(prefs[game.b], "wbz-fm")
    }

    function test_doubleheader() {
        const g = Object.assign({}, game, {radio:{home:["WFAN-AM"], away:["unavailable"]}})
        const first = Object.assign({}, game, {start:game.start - 14400000, radio:{away:["WBZ-FM"]}})
        const second = Object.assign({}, game, {radio:{away:["WEEI 93.7"], home:[]}})
        compare(choices(g, [], [first, second]), [
            {station:"wfan", side:"home", reason:"Game listing"},
            {station:"weei-fm", side:"away", reason:"MLB listing"}])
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

    function test_real_labels_and_alternates() {
        const ids = ["kiro-am", "klac", "espn-new-york", "tsn-1050"]
        compare(Broadcasts.listedStations(["KIRO 710AM", "Seattle Sports (710 AM)",
            "KLAC AM570", "Dodgers Radio AM570"], ids), ["kiro-am", "klac"])
        compare(Broadcasts.listedStations(["1050 AM", "ESPN 1050 AM", "ESPN Radio", "Seattle"], ids), [])
        const g = Object.assign({}, game, {radio:{home:["WFAN", "WFAN-FM", "WBZ-FM"],
            away:["WEEI 93.7"], national:["BBC Radio 5 Live", "WBZ-FM"]}})
        compare(choices(g, [], [], [g.a]).map(row => row.station),
            ["weei-fm", "wfan", "wbz-fm", "bbc-radio-5-live"])
        compare(choices(g)[3].side, "national")
        compare(choices(g, [], [], [], {[g.b]:"wbz-fm"})[0].reason, "Saved for team")
    }

    function test_unavailable_and_saved() {
        const g = Object.assign({}, game, {radio:{away:["Unknown"], home:["WBZ-FM"]}})
        const report = Broadcasts.resolve(g, [g], [], stations, [], {[g.b]:"wfan"}, "")
        compare(report.missing, [{side:"away", label:"Unknown"}])
        compare(report.conflicts, ["wfan"])
        compare(report.feeds.map(row => row.station), ["wfan", "wbz-fm"])
        const saved = Broadcasts.resolve(g, [g], [], stations, [], {}, "weei-fm")
        compare(saved.feeds, [{station:"weei-fm", side:"", reason:"Saved for this game"},
                              {station:"wbz-fm", side:"home", reason:"Game listing"}])
        compare(saved.conflicts, ["weei-fm"])
        verify(Broadcasts.restriction(g, "weei-fm").includes("Fairfield"))
        compare(Broadcasts.restriction(g, "wscr"), "")
        compare(Broadcasts.restriction({a:"nba:17"}, "wfan"), "")
    }

    function test_split_rights() {
        const tor = {id:"nhl:2026020544", league:"NHL", a:"nhl:10", b:"nhl:30",
                     start:Date.UTC(2026, 11, 16, 1)}
        const ids = ["tsn-1050", "kfan", "espn-new-york", "sportsnet-590"]
        function report(g) { return Broadcasts.resolve(g, [g], [], ids, [], {}, "") }
        compare(report(tor).feeds, [{station:"kfan", side:"home", reason:"Team listing"},
                                    {station:"tsn-1050", side:"away", reason:"Team listing"}])
        for (const change of [{id:"nhl:0"}, {a:"nhl:1"}, {b:"nhl:1"}, {start:tor.start + 60000}])
            verify(!report(Object.assign({}, tor, change)).feeds.some(row => row.reason === "Team listing"))
        tor.radio = {away:["Sportsnet 590"]}
        compare(report(tor).feeds[1].station, "sportsnet-590")
        const nyr = {id:"nhl:2026020614", league:"NHL", a:"nhl:3", b:"nhl:19",
                     start:Date.UTC(2026, 11, 27, 22)}
        compare(report(nyr).feeds, [])
        compare(report(nyr).missing, [{side:"away", label:"ESPN 1050 AM"}])
        const saved = Broadcasts.resolve(nyr, [nyr], [], ids, [], {}, "espn-new-york")
        compare(saved.conflicts, ["espn-new-york"])
        compare(saved.feeds[0].reason, "Saved for this game")
    }

    function test_published_club_schedules() {
        const ids = ["wbns-fm", "espn-new-york", "tsn-690"]
        function report(id, a, b, time) {
            const g = {id:"nhl:" + id, league:"NHL", a:"nhl:" + a, b:"nhl:" + b, start:Date.parse(time)}
            return Broadcasts.resolve(g, [g], [], ids, [], {}, "")
        }
        const both = report(2026020528, 29, 3, "2026-12-13T23:00Z")
        compare(both.feeds, [{station:"espn-new-york", side:"home", reason:"Team listing"},
                             {station:"wbns-fm", side:"away", reason:"Team listing"}])
        const tonight = report(2026020587, 29, 4, "2026-12-22T00:00Z")
        compare(tonight.feeds, [{station:"wbns-fm", side:"away", reason:"Team listing"}])
        const alternate = report(2026020594, 8, 29, "2026-12-23T00:00Z")
        compare(alternate.feeds, [{station:"tsn-690", side:"away", reason:"Team radio"}])
        compare(alternate.missing, [{side:"home", label:"93.3 The Bus"}])
    }

    function test_alternateStations() {
        const ids = ["wbns-fm", "wodc-fm", "espn-new-york", "wepn-am", "tsn-1050"]
        const jackets = {id:"nhl:2026020594", league:"NHL", a:"nhl:8", b:"nhl:29", start:Date.UTC(2026,11,23)}
        const rangers = {id:"nhl:2026020547", league:"NHL", a:"nhl:3", b:"nhl:4", start:Date.UTC(2026,11,17,0,30)}
        compare(Broadcasts.choices(jackets, [jackets], [], ids, [], {}, "").map(f => f.station), ["wodc-fm"])
        compare(Broadcasts.choices(rangers, [rangers], [], ids, [], {}, "").map(f => f.station), ["wepn-am"])
        compare(Broadcasts.listedStations(["TSN 1050", "WEPN-AM", "ESPN 880 AM"], ids),
                ["tsn-1050", "wepn-am", "espn-new-york"])
        compare(Broadcasts.listedStations(["1050 AM", "93.3", "ESPN 1050 AM"], ids), [])
    }

    function test_shared_assignment_keeps_both_sides_and_alternates() {
        const gameOne = Object.assign({}, game, {radio:{home:["WFAN","WBZ-FM"], away:["WEEI"]}})
        const gameTwo = {id:"nba:2", a:"nba:7", b:"nba:22", start:game.start, radio:{national:["WFAN"]}}
        const result = Broadcasts.resolve(gameOne, [gameOne, gameTwo], [], stations, [], {}, "wfan")
        compare(result.shared, ["wfan"])
        compare(result.feeds.map(f => f.station), ["wbz-fm","weei-fm","wfan"])
        compare(result.feeds.map(f => f.side), ["home","away",""])
        gameTwo.status = "postponed"
        compare(choices(gameOne, [gameTwo], [], [], {}, "wfan").length, 1)
    }

    function test_shared_flagship() {
        const bruins = {id:"nhl:1", a:"nhl:6", b:"nhl:10", live:true, start:game.start}
        const celtics = {id:"nba:1", a:"nba:2", b:"nba:13", live:true, start:game.start}
        compare(choices(bruins, [celtics]), [])
        compare(choices(bruins, [Object.assign({}, celtics, {radio:{away:["98.5 FM"]}})]), [])
        compare(choices(bruins, [Object.assign({}, celtics, {radio:{away:["WEEI"]}})]).length, 1)
        compare(choices(bruins, [Object.assign({}, celtics, {a:"nba:99", radio:{home:["WBZ-FM"]}})]), [])
        compare(choices(bruins, [Object.assign({}, celtics, {status:"postponed"})]).length, 1)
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
        g.radio = {home:["Unknown"]}
        compare(choices(g), [])
        g.radio = {}
        g.start = Date.UTC(2029, 7, 25, 16, 30)
        compare(choices(g), [])
    }
}

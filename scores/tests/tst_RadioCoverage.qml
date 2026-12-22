import QtQuick
import QtTest
import "../../ui/BroadcastStations.js" as Radio

TestCase {
    name: "RadioCoverage"
    readonly property var catalog: ["espn-new-york", "kiro-am", "kfan", "tsn-690", "wbns-fm",
                                    "wxyt-fm", "wwj-am", "wkrk-fm", "wzgc-fm", "wbz-fm", "talksport-2",
                                    "wjfk-fm", "koa-am"]

    function feeds(game, others = []) {
        return Radio.choices(game, [game].concat(others), [], catalog, [], {}, "")
    }

    function test_usualStation_data() {
        return [
            {tag:"Nationals", team:"mlb:20", station:"wjfk-fm"},
            {tag:"Capitals", team:"nhl:15", station:"wjfk-fm"},
            {tag:"Virginia Tech football", team:"college-football:259", station:"wjfk-fm"},
            {tag:"Virginia Tech basketball", team:"mens-college-basketball:259", station:"wjfk-fm"},
            {tag:"Rockies", team:"mlb:27", station:"koa-am"},
            {tag:"Broncos", team:"nfl:7", station:"koa-am"},
            {tag:"Mets", team:"mlb:21", station:"espn-new-york"},
            {tag:"Montréal", team:"usa.1:9720", station:"tsn-690"},
            {tag:"Minnesota football", team:"college-football:135", station:"kfan"},
            {tag:"WSU football", team:"college-football:265", station:"kiro-am"},
            {tag:"WSU basketball", team:"mens-college-basketball:265", station:"kiro-am"}
        ]
    }

    function test_usualStation(data) {
        const game = {id:"test", a:data.team, b:"opponent"}
        compare(feeds(game), [{station:data.station, side:"away", reason:"Team radio"}])
        game.radio = {away:["Unknown alternate"]}
        compare(feeds(game), [])
    }

    function test_mlbListing() {
        const game = {league:"MLB", a:"mlb:15", b:"mlb:21", start:Date.UTC(2026, 5, 12, 23)}
        const labels = ["WHSQ 880AM", "Audacy Mets Radio WHSQ 880AM"]
        for (const label of labels)
            compare(Radio.listed([label], catalog), "espn-new-york")
        const exact = Object.assign({}, game, {radio:{home:labels}})
        compare(Radio.choices(game, [game], [exact], catalog, [], {}, ""),
                [{station:"espn-new-york", side:"home", reason:"MLB listing"}])
    }

    function test_detroitAlternates() {
        for (const team of ["nba:8", "nhl:17"]) {
            const g = {b:team, a:"opponent", radio:{home:["WWJ Newsradio 950", "WWJ-AM 950", "WWJ 950 AM"]}}
            compare(feeds(g), [{station:"wwj-am", side:"home", reason:"Game listing"}])
            compare(Radio.choices(g, [g], [], ["wxyt-fm"], [], {}, ""), [])
        }
    }

    function test_expandedMarkets() {
        const ids = ["wmvp-am", "wpen-fm", "kgb-am", "kjr-fm"]
        for (const [station, teams] of Object.entries({
                "wmvp-am":["nfl:3","mlb:4"], "wpen-fm":["nba:20","nhl:4","usa.1:10739"],
                "kgb-am":["usa.1:22529","college-football:21","mens-college-basketball:21"],
                "kjr-fm":["nhl:55","college-football:264"]})) {
            for (const team of teams)
                compare(Radio.choices({a:team, b:"other"}, [], [], ids, [], {}, "")[0].station, station)
        }
        compare(Radio.listedStations(["ESPN Chicago (English)", "WMVP", "97.5 The Fanatic",
            "San Diego Sports 760", "93.3 KJR-FM"], ids), ids)
        compare(Radio.listedStations(["KJR", "KJR-AM", "KGB-FM", "93.3", "The Fanatic", "ESPN Radio"], ids), [])
        const sixers = {id:"sixers", a:"nba:20", b:"other", live:true}
        const flyers = {id:"flyers", a:"nhl:4", b:"other", live:true}
        compare(Radio.choices(sixers, [sixers, flyers], [], ids, [], {}, ""), [])
    }

    function test_washingtonAndDenver() {
        for (const label of ["WJFK-FM", "WJFK 106.7 FM", "WJFK 106.7 The Fan", "106.7 The Fan"])
            compare(Radio.listed([label], catalog), "wjfk-fm")
        for (const label of ["KOA", "KOA-AM", "KOA 850 AM", "KOA 850 AM/94.1 FM "])
            compare(Radio.listed([label], catalog), "koa-am")
        compare(Radio.listedStations(["106.7 FM", "WJFK", "WJFK-AM", "The Fan", "850 AM", "94.1 FM",
                                      "KOA-FM", "KHOW 630 AM", "WFED 1500 AM"], catalog), [])

        const caps = {id:"nhl:2026020585", league:"NHL", a:"nhl:15", b:"nhl:10",
                      start:Date.UTC(2026, 11, 21, 19)}
        const hokies = {id:"vt", a:"mens-college-basketball:259", b:"other", start:caps.start}
        compare(feeds(caps, [hokies]), [{station:"wjfk-fm", side:"away", reason:"Team listing"}])
        compare(feeds(hokies, [caps]), [])
        caps.radio = {away:["WFED 1500 AM"]}
        compare(feeds(caps), [])

        const rockies = {id:"col", a:"mlb:27", b:"other", live:true}
        const broncos = {id:"den", a:"nfl:7", b:"other", live:true, radio:{away:["KOA"]}}
        compare(feeds(rockies, [broncos]), [])
        rockies.radio = {away:["KHOW 630 AM"]}
        compare(feeds(rockies), [])
        verify(Radio.restriction(broncos, "koa-am").includes("100 miles"))
        compare(Radio.restriction(rockies, "koa-am"), "")
    }

    function test_stationIdentity() {
        compare(Radio.listedStations(["97.1 The Fan", "97.1 The Ticket", "92.3 The Fan WKRK",
                "92.9 The Game", "KFAN FM 100.3", "710 KIRO-AM"], catalog),
                ["wbns-fm", "wxyt-fm", "wkrk-fm", "wzgc-fm", "kfan", "kiro-am"])
        compare(Radio.listedStations(["97.1", "950 AM", "The Fan", "KFAN+", "KFAN Plus 96.7",
                "ESPN Radio", "880 AM", "KIRO-FM", "TSN"], catalog), [])
        compare(Radio.listed(["98.5 FM The Sports Hub"], catalog), "wbz-fm")
    }

    function test_sharedFlagship() {
        const cougars = {id:"wsu", a:"college-football:265", b:"other", live:true}
        const mariners = {id:"sea", a:"mlb:12", b:"opponent", live:true}
        compare(feeds(cougars, [mariners]), [])
        compare(feeds(mariners, [cougars]), [])
    }

    function test_splitRights() {
        compare(feeds({a:"mens-college-basketball:135", b:"nba:16"}), [])
        const game = {league:"ENG.1", a:"eng.1:359", b:"eng.1:364", start:Date.UTC(2026, 11, 19, 15)}
        compare(feeds(game), [])
        game.radio = {national:["talkSPORT 2"]}
        compare(feeds(game), [{station:"talksport-2", side:"national", reason:"Game listing"}])
    }
}

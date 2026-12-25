import QtQuick
import QtTest
import "../../ui/BroadcastStations.js" as Radio

TestCase {
    name: "RadioCoverage"
    readonly property var catalog: ["kilt-am", "kgmz-fm", "wqam-am", "wcco-am", "wtem-am",
                                    "espn-new-york", "kiro-am", "kfan", "tsn-690", "wbns-fm",
                                    "wxyt-fm", "wwj-am", "wkrk-fm", "wzgc-fm", "wbz-fm", "talksport-2",
                                    "wjfk-fm", "koa-am", "wtam-am", "wlw-am", "wcky-am", "kjr-am",
                                    "kjr-fm", "kabc-am", "wcsx-fm", "kbme-am", "kprc-am", "ktrh-am",
                                    "knbr-am", "kall-am", "wdve-fm", "wxdx-fm", "wbgg-fm", "winz-am",
                                    "waxq-fm", "wdae-fm", "wxtb-fm", "webn-fm", "wmms-fm", "wfan"]

    function feeds(game, others = []) {
        return Radio.choices(game, [game].concat(others), [], catalog, [], {}, "")
    }

    function test_usualStation_data() {
        return [
            {tag:"Rutgers football", team:"college-football:164", station:"wfan"},
            {tag:"Rutgers basketball", team:"mens-college-basketball:164", station:"wfan"},
            {tag:"Maryland football", team:"college-football:120", station:"wtem-am"},
            {tag:"Maryland basketball", team:"mens-college-basketball:120", station:"wtem-am"},
            {tag:"Heat", team:"nba:14", station:"wqam-am"},
            {tag:"Miami football", team:"college-football:2390", station:"wqam-am"},
            {tag:"Miami basketball", team:"mens-college-basketball:2390", station:"wqam-am"},
            {tag:"Colorado football", team:"college-football:38", station:"koa-am"},
            {tag:"Colorado basketball", team:"mens-college-basketball:38", station:"koa-am"},
            {tag:"Georgetown basketball", team:"mens-college-basketball:46", station:"wtem-am"},
            {tag:"Twins", team:"mlb:9", station:"wcco-am"},
            {tag:"Marlins", team:"mlb:28", station:"wqam-am"},
            {tag:"Texans", team:"nfl:34", station:"kilt-am"},
            {tag:"Warriors", team:"nba:9", station:"kgmz-fm"},
            {tag:"Panthers", team:"nhl:13", station:"wqam-am"},
            {tag:"Astros", team:"mlb:18", station:"kbme-am"},
            {tag:"Rockets", team:"nba:10", station:"kbme-am"},
            {tag:"Houston football", team:"college-football:248", station:"kprc-am"},
            {tag:"Houston basketball", team:"mens-college-basketball:248", station:"kprc-am"},
            {tag:"Utah football", team:"college-football:254", station:"kall-am"},
            {tag:"Utah basketball", team:"mens-college-basketball:254", station:"kall-am"},
            {tag:"Giants baseball", team:"mlb:26", station:"knbr-am"},
            {tag:"49ers", team:"nfl:25", station:"knbr-am"},
            {tag:"Rays", team:"mlb:30", station:"wdae-fm"},
            {tag:"Buccaneers", team:"nfl:27", station:"wxtb-fm"},
            {tag:"Dolphins", team:"nfl:15", station:"wbgg-fm"},
            {tag:"Jets", team:"nfl:20", station:"waxq-fm"},
            {tag:"Steelers", team:"nfl:23", station:"wdve-fm"},
            {tag:"Penguins", team:"nhl:5", station:"wxdx-fm"},
            {tag:"Michigan football", team:"college-football:130", station:"wcsx-fm"},
            {tag:"Michigan basketball", team:"mens-college-basketball:130", station:"wcsx-fm"},
            {tag:"UCLA football", team:"college-football:26", station:"kabc-am"},
            {tag:"UCLA basketball", team:"mens-college-basketball:26", station:"kabc-am"},
            {tag:"Washington basketball", team:"mens-college-basketball:264", station:"kjr-am"},
            {tag:"Reds", team:"mlb:17", station:"wlw-am"},
            {tag:"Bearcats football", team:"college-football:2132", station:"wlw-am"},
            {tag:"Bearcats basketball", team:"mens-college-basketball:2132", station:"wlw-am"},
            {tag:"Bengals", team:"nfl:4", station:"wcky-am"},
            {tag:"FC Cincinnati", team:"usa.1:18267", station:"wcky-am"},
            {tag:"Guardians", team:"mlb:5", station:"wtam-am"},
            {tag:"Cavaliers", team:"nba:5", station:"wtam-am"},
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

    function test_sharedFrequenciesAndSplitRights() {
        compare(Radio.listedStations(["WCCO 830", "WQAM 104.3", "560 WQAM-AM",
            "KILT-AM", "95.7 The Game", "The Team 980 AM"], catalog),
            ["wcco-am", "wqam-am", "kilt-am", "kgmz-fm", "wtem-am"])
        compare(Radio.listedStations(["KILT", "KILT-FM", "95.7", "104.3", "The Game",
            "980 AM", "WCCO-TV", "95.7 The Fan"], catalog), [])
        const game = {id:"split", a:"nba:27", b:"other"}
        compare(feeds(game), [])
        game.radio = {away:["The Team 980"]}
        compare(feeds(game).map(row => row.station), ["wtem-am"])
    }

    function test_regionalListings() {
        compare(Radio.listedStations(["WFAN 101.9-FM/660-AM", "WFAN 660 AM", "WFAN 660", "Team 980 AM"], catalog),
                ["wfan", "wtem-am"])
        compare(Radio.listedStations(["660 AM", "980 AM", "KJR", "TSN Radio", "WFAN 2"], catalog), [])
        // Neither side of a split agreement can be inferred from the team.
        for (const [team, label, station] of [
                ["nba:28", "TSN Radio 1050", "tsn-1050"],
                ["nba:28", "Sportsnet 590", "sportsnet-590"],
                ["usa.1:9726", "950 KJR AM", "kjr-am"],
                ["usa.1:9726", "93.3 KJR FM", "kjr-fm"]]) {
            const game = {id:"split", a:"opponent", b:team}
            const available = catalog.concat(["tsn-1050", "sportsnet-590"])
            const choices = () => Radio.choices(game, [game], [], available, [], {}, "")
            compare(choices(), [])
            game.radio = {home:[label]}
            compare(choices(), [{station, side:"home", reason:"Game listing"}])
        }
        const rutgers = {id:"rutgers", a:"college-football:164", b:"other", live:true}
        const giants = {id:"giants", a:"nfl:19", b:"other", live:true}
        compare(feeds(rutgers, [giants]), [])
        rutgers.radio = {away:["WFAN 660 AM"]}
        compare(feeds(rutgers, [giants]).map(row => row.station), ["wfan"])
    }

    function test_raptorsSplitSchedule() {
        const available = ["tsn-1050", "sportsnet-590"]
        const choices = game => Radio.choices(game, [game], [], available, [], {}, "")
        const away = {id:"nba:401910191", league:"NBA", a:"nba:28", b:"nba:19", start:Date.UTC(2026, 11, 27)}
        const home = {id:"nba:401910207", league:"NBA", a:"nba:3", b:"nba:28", start:Date.UTC(2026, 11, 29, 0, 30)}
        compare(choices(away), [{station:"tsn-1050", side:"away", reason:"Team listing"}])
        compare(choices(home), [{station:"sportsnet-590", side:"home", reason:"Team listing"}])
        for (const change of [{id:home.id}, {start:away.start + 60000}, {b:"nba:2"},
                              {a:away.b, b:away.a}, {league:"NHL"}])
            compare(choices(Object.assign({}, away, change)), [])
        compare(Radio.choices(away, [away], [], ["sportsnet-590"], [], {}, ""), [])
        away.radio = {away:["Sportsnet 590"]}
        compare(choices(away), [{station:"sportsnet-590", side:"away", reason:"Game listing"}])
        home.radio = {home:["Unknown replacement"]}
        compare(choices(home), [])
    }

    function test_flagshipLabels() {
        compare(Radio.listedStations(["KBME 790 AM/94.5 FM HD-2", "KNBR 680", "WDAE 95.7 FM",
            "WXTB 97.9 FM (98ROCK)", "WAXQ-FM", "WDVE 102.5 FM", "105.9 The X",
            "950 AM KPRC", "ESPN 700/92.1 KALL"], catalog),
            ["kbme-am", "knbr-am", "wdae-fm", "wxtb-fm", "waxq-fm", "wdve-fm", "wxdx-fm",
             "kprc-am", "kall-am"])
        compare(Radio.listedStations(["KPRC", "KPRC-TV", "KPRC-FM", "WBGG", "WBGG-AM",
            "105.9", "104.3 FM", "98 Rock", "The X", "950 AM", "KNBR 1050"], catalog), [])
    }

    function test_listedAlternates() {
        for (const [team, labels, ids] of [
                ["mlb:5", ["WTAM", "WMMS", "WMMS 100.7"], ["wtam-am", "wmms-fm"]],
                ["college-football:2132", ["102.7 WEBN (FM)"], ["webn-fm"]],
                ["nfl:15", ["BIG 105.9 FM (WBGG)", "WINZ 940 – AM"], ["wbgg-fm", "winz-am"]],
                ["mlb:18", ["KTRH 740"], ["ktrh-am"]]]) {
            const game = {id:"listed", a:team, b:"other", radio:{away:labels}}
            compare(feeds(game).map(row => row.station), ids)
        }
    }

    function test_compoundRadioLabels() {
        for (const [label, ids] of [
                ["WTAM 1100 / 100.7 WMMS / S: La Mega 1300", ["wtam-am", "wmms-fm"]],
                ["700 WLW, 1530 WCKY and 102.7 WEBN", ["wlw-am", "wcky-am", "webn-fm"]],
                ["BIG 105.9 FM (WBGG), WINZ 940 – AM", ["wbgg-fm", "winz-am"]],
                ["FM 104.3 WQAM / S: WAQI 710", ["wqam-am"]],
                ["850 AM KOA / 94.1 FM", ["koa-am"]],
                ["Team 980", ["wtem-am"]]]) {
            compare(Radio.listedStations([label, label], catalog), ids)
            compare(Radio.listedStations([label], ids.slice(1)), ids.slice(1))
        }
        compare(Radio.listedStations(["WBGG 970 AM / 98ROCK", "KNBR 1050 / 680 AM",
            "KFAN+ / 100.3", "KILT-FM, WCCO-TV", "The Fan / 93.3", "WQAM HD2 / 104.3"], catalog), [])
        compare(Radio.listedStations(["WEEI / 850 AM", "98 Rock 97.9 FM"], ["weei-fm", "wxtb-fm"]), [])
        const bucs = {id:"bucs", league:"NFL", a:"nfl:27", b:"other", radio:{away:["98ROCK"]}}
        compare(feeds(bucs), [])
    }

    function test_competingSimulcast() {
        const heat = {id:"heat", a:"nba:14", b:"other", live:true}
        const panthers = {id:"panthers", a:"nhl:13", b:"other", live:true}
        compare(feeds(heat, [panthers]), [])
        heat.radio = {away:["FM 104.3 WQAM / S: WAQI 710"]}
        compare(feeds(heat, [panthers]), [{station:"wqam-am", side:"away", reason:"Game listing"}])
        compare(feeds(panthers, [heat]), [])

        const cavs = {id:"cavs", a:"nba:5", b:"other", live:true, radio:{away:["WTAM 1100 / 100.7 WMMS"]}}
        const guards = {id:"guards", a:"mlb:5", b:"other", live:true, radio:{away:["WTAM"]}}
        const report = Radio.resolve(cavs, [cavs, guards], [], catalog, [], {}, "wtam-am")
        compare(report.shared, ["wtam-am"])
        compare(report.feeds.map(row => row.station), ["wmms-fm", "wtam-am"])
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

    function test_seattleAndCollegeListings() {
        const game = {id:"sea", a:"usa.1:9726", b:"other"}
        compare(feeds(game), [])
        game.radio = {away:["950 KJR AM"]}
        compare(feeds(game), [{station:"kjr-am", side:"away", reason:"Game listing"}])
        game.radio = {away:["Sports Radio 93.3 KJR FM"]}
        compare(feeds(game), [{station:"kjr-fm", side:"away", reason:"Game listing"}])
        compare(Radio.listedStations(["KJR", "950 AM", "93.3", "KABC", "KABC-TV", "790 AM",
                "WCSX-AM", "94.7", "1530", "700 AM", "1100 AM", "ESPN Radio"], catalog), [])
        compare(Radio.listedStations(["KJR-AM", "950 KJR-AM", "790 KABC", "KABC-AM 790",
                "94.7 WCSX-FM", "WCSX"], catalog), ["kjr-am", "kabc-am", "wcsx-fm"])
    }

    function test_ohioCoverageAndConflicts() {
        compare(Radio.listedStations(["WLW 700", "700 WLW", "WTAM 1100", "WTAM", "ESPN 1530",
                "iHeart Media ESPN 1530"], catalog), ["wlw-am", "wtam-am", "wcky-am"])
        const reds = {id:"reds", a:"mlb:17", b:"other", live:true, radio:{away:["WLW 700"]}}
        const bearcats = {id:"uc", a:"college-football:2132", b:"other", live:true}
        compare(feeds(bearcats, [reds]), [])
        const bengals = {id:"cin", a:"nfl:4", b:"other", live:true}
        compare(feeds(bengals, [reds]), [{station:"wcky-am", side:"away", reason:"Team radio"}])
        bengals.radio = {away:["700 WLW"]}
        compare(feeds(bengals), [{station:"wlw-am", side:"away", reason:"Game listing"}])
        const cavs = {id:"cavs", a:"nba:5", b:"other", live:true}
        const guardians = {id:"cle", a:"mlb:5", b:"other", live:true, radio:{away:["WTAM"]}}
        compare(feeds(cavs, [guardians]), [])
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
        compare(feeds({a:"mens-college-basketball:135", b:"nba:28"}), [])
        compare(feeds({a:"nba:16", b:"nba:28"}), [{station:"wcco-am", side:"away", reason:"Team radio"}])
        const game = {league:"ENG.1", a:"eng.1:359", b:"eng.1:364", start:Date.UTC(2026, 11, 19, 15)}
        compare(feeds(game), [])
        game.radio = {national:["talkSPORT 2"]}
        compare(feeds(game), [{station:"talksport-2", side:"national", reason:"Game listing"}])
    }
}

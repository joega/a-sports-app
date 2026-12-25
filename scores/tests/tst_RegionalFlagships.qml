import QtQuick
import QtTest
import "../../ui/BroadcastStations.js" as Radio

TestCase {
    name: "RegionalFlagships"
    readonly property var catalog: ["wgr-am", "wgrf-fm", "wrfx-fm", "wfnz-fm", "wibc-hd2",
                                    "kfnz-fm", "krlv-am", "komp-fm", "kvgs-fm", "koas-fm",
                                    "wgfx-fm", "wprt-fm", "kmvp-fm", "wxos-fm", "kmox-am",
                                    "ktlk-am", "wdch-fm"]

    function test_usualAndListed() {
        const rows = [
            ["mlb:7", "KFNZ 96.5", "kfnz-fm"],
            ["mlb:24", "KMOX 1120 AM/104.1 FM", "kmox-am"],
            ["mlb:29", "Arizona Sports 98.7 FM", "kmvp-fm"],
            ["nfl:2", "97 Rock WGRF-FM", "wgrf-fm"],
            ["nfl:10", "104.5 The Zone", "wgfx-fm"],
            ["nfl:11", "WIBC HD 2", "wibc-hd2"],
            ["nfl:12", "96.5 The Fan", "kfnz-fm"],
            ["nfl:13", "Raider Nation Radio 920 AM", "krlv-am"],
            ["nfl:22", "KMVP-FM", "kmvp-fm"],
            ["nfl:29", "99.7 FM The Fox", "wrfx-fm"],
            ["nba:11", "93.5/107.5 The Fan", "wibc-hd2"],
            ["nba:21", "AZ Sports 98.7 FM", "kmvp-fm"],
            ["nba:30", "92.7 FM WFNZ", "wfnz-fm"],
            ["nhl:7", "WGR 550", "wgr-am"],
            ["nhl:18", "102.5 The Game", "wprt-fm"],
            ["nhl:19", "101 ESPN", "wxos-fm"],
            ["nhl:54", "X 107.9", "kvgs-fm"]
        ]
        for (const [team, label, station] of rows) {
            compare(Radio.usualStation(team), station, team)
            compare(Radio.listed([label], catalog), station, label)
        }
        compare(Radio.listedStations(["The Fan", "The Game", "97 Rock", "98.7 FM", "WIBC",
                                      "KFNZ-AM", "KTLK-FM", "WGR-TV", "KMOX-TV"], catalog), [])
        compare(Radio.listedStations(["KTLK (103.5FM & AM 1130)", "Bloomberg 99.1"], catalog),
                ["ktlk-am", "wdch-fm"])
    }

    function test_distinctBuffaloStations() {
        const bills = {league:"NFL", id:"nfl:1", a:"nfl:2", b:"nfl:1", live:true, radio:{away:["97 Rock"]}}
        const sabres = {league:"NHL", id:"nhl:1", a:"nhl:7", b:"nhl:1", live:true}
        const slate = [bills, sabres]
        compare(Radio.choices(bills, slate, [], catalog, [], {}, ""),
                [{station:"wgrf-fm", side:"away", reason:"Game listing"}])
        compare(Radio.choices(sabres, slate, [], catalog, [], {}, ""),
                [{station:"wgr-am", side:"away", reason:"Team radio"}])
    }

    function test_explicitVegasAlternatives() {
        const raiders = {league:"NFL", id:"nfl:3", a:"nfl:1", b:"nfl:13",
                         radio:{home:["KOMP 92.3FM and Raider Nation Radio 920AM"]}}
        compare(Radio.choices(raiders, [raiders], [], catalog, [], {}, "").map(row => row.station),
                ["komp-fm", "krlv-am"])
        const knights = {league:"NHL", id:"nhl:3", a:"nhl:54", b:"nhl:1",
                         radio:{away:["105.7 Máxima"]}}
        compare(Radio.choices(knights, [knights], [], catalog, [], {}, ""),
                [{station:"koas-fm", side:"away", reason:"Game listing"}])
    }

    function test_sharedPhoenixFeed() {
        const suns = {league:"NBA", id:"nba:2", a:"nba:1", b:"nba:21", live:true}
        const cards = {league:"NFL", id:"nfl:2", a:"nfl:1", b:"nfl:22", live:true}
        const slate = [suns, cards]
        compare(Radio.choices(suns, slate, [], catalog, [], {}, ""), [])
        cards.radio = {home:["Arizona Sports 98.7 FM"]}
        compare(Radio.choices(suns, slate, [], catalog, [], {}, ""), [])
        compare(Radio.choices(cards, slate, [], catalog, [], {}, ""),
                [{station:"kmvp-fm", side:"home", reason:"Game listing"}])
    }
}

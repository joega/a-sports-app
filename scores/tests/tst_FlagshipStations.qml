import QtQuick
import QtTest
import "../../ui/BroadcastStations.js" as Radio

TestCase {
    name: "FlagshipStations"
    readonly property var stations: ["wbal-am", "wiyy-fm", "wgn-am", "kspn-am", "wtmj-am", "wxtb-fm"]

    function test_usualAndListed() {
        const rows = [
            ["mlb:1", "WBAL 1090 AM", "wbal-am"],
            ["nfl:33", "WBAL (1090 AM)", "wbal-am"],
            ["nhl:16", "WGN Radio 720", "wgn-am"],
            ["nba:13", "ESPN LA 710", "kspn-am"],
            ["nfl:14", "ESPN LA 710 AM", "kspn-am"],
            ["mlb:8", "WTMJ 620", "wtmj-am"],
            ["nba:15", "620 WTMJ", "wtmj-am"]
        ]
        for (const [team, label, station] of rows) {
            compare(Radio.usualStation(team), station, team)
            compare(Radio.listed([label], stations), station, label)
        }
        compare(Radio.listedStations(["WGN-TV", "WTMJ-TV", "WBAL-TV", "ESPN", "710 AM",
                                      "98 Rock", "98 Rock 97.9 FM", "97.9 FM"], stations), [])
    }

    function test_baltimoreSimulcast() {
        const game = {id:"mlb:823936", league:"MLB", a:"mlb:1", b:"mlb:19", start:1781921400000}
        const listing = Object.assign({}, game, {radio:{
            away:["98 Rock", "98 Rock 97.9 FM", "WBAL 1090", "WBAL 1090 AM"]}})
        compare(Radio.choices(game, [game], [listing], stations, [], {}, ""), [
            {station:"wiyy-fm", side:"away", reason:"MLB listing"},
            {station:"wbal-am", side:"away", reason:"MLB listing"}])
    }

    function test_sharedFlagship() {
        const lakers = {id:"nba:1", league:"NBA", a:"nba:13", b:"nba:11", live:true}
        const rams = {id:"nfl:1", league:"NFL", a:"nfl:14", b:"nfl:11", live:true}
        const slate = [lakers, rams]
        compare(Radio.choices(lakers, slate, [], stations, [], {}, ""), [])
        rams.radio = {away:["ESPN LA 710 AM"]}
        compare(Radio.choices(rams, slate, [], stations, [], {}, ""),
                [{station:"kspn-am", side:"away", reason:"Game listing"}])
        compare(Radio.choices(lakers, slate, [], stations, [], {}, ""), [])
    }
}

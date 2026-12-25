import QtQuick
import QtTest
import "../../ui/BroadcastStations.js" as Radio

TestCase {
    name: "WinterMarkets"

    function test_usualAndListed() {
        const rows = [
            ["nhl:2", "103.9 LI News Radio", "wrcn-fm"],
            ["nhl:9", "TSN 1200", "tsn-1200"],
            ["nhl:12", "99.9 The Fan", "wcmc-fm"],
            ["nhl:14", "102.5 The Bone", "whpt-fm"],
            ["nhl:20", "QR Calgary 770AM", "chqr-am"],
            ["nhl:21", "Altitude Sports Radio (92.5 FM)", "kkse-fm"],
            ["nhl:22", "880 CHED", "ched-am"],
            ["nhl:23", "KiSS West Coast", "ckks-fm"],
            ["nhl:24", "Ducks Stream", "ducks-stream"],
            ["nhl:25", "KTCK-AM", "ktck-am"],
            ["nhl:28", "San Jose Sharks Audio Network", "sharks-audio"],
            ["nhl:52", "680 CJOB", "cjob-am"],
            ["nhl:68", "KSL Sports Zone (97.5 FM)", "kzns-fm"],
            ["nba:3", "WWL 870 AM", "wwl-am"],
            ["nba:7", "KKSE-FM", "kkse-fm"],
            ["nba:16", "830 WCCO", "wcco-am"],
            ["nba:19", "96.9 FM The Game", "wygm-am"],
            ["nba:22", "Rip City Radio 620", "kpoj-am"],
            ["nba:23", "Sactown Sports 1140", "khtk-am"],
            ["nba:24", "NewsRadio 1200 WOAI", "woai-am"],
            ["nba:25", "WWLS 98.1FM OKC", "wwls-fm"],
            ["nba:26", "KSL 97.5 FM", "kzns-fm"],
            ["nba:29", "92.9 FM ESPN", "wmfs-fm"]
        ]
        const catalog = rows.map(row => row[2])
        for (const [team, label, station] of rows) {
            compare(Radio.usualStation(team), station, team)
            compare(Radio.listed([label], catalog), station, label)
            compare(Radio.listed([label], []), "", label)
        }
        compare(Radio.listedStations(["The Ticket", "Kings Radio", "The Fan", "The Game", "KSL",
                                      "97.5 FM", "KKSE-AM", "WCMC-AM", "WOAI-TV", "WWL-TV"], catalog), [])
    }

    function test_simultaneousGames_data() {
        return [
            {tag:"Denver", hockey:"nhl:21", basketball:"nba:7", station:"kkse-fm", label:"KKSE-FM"},
            {tag:"Utah", hockey:"nhl:68", basketball:"nba:26", station:"kzns-fm", label:"KSL 97.5 FM"}
        ]
    }

    function test_simultaneousGames(data) {
        const hockey = {league:"NHL", id:"nhl:100", a:data.hockey, b:"nhl:6", live:true}
        const basketball = {league:"NBA", id:"nba:100", a:"nba:2", b:data.basketball, live:true}
        const slate = [hockey, basketball]
        const choices = game => Radio.choices(game, slate, [], [data.station], [], {}, "")
        compare(choices(hockey), [])
        compare(choices(basketball), [])
        basketball.radio = {home:[data.label]}
        compare(choices(hockey), [])
        compare(choices(basketball), [{station:data.station, side:"home", reason:"Game listing"}])
    }
}

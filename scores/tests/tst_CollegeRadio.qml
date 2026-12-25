import QtQuick
import QtTest
import "../../ui/BroadcastStations.js" as Radio
import "../../ui/CollegeRadio.js" as College

TestCase {
    name: "CollegeRadio"
    readonly property var stations: ["kfan", "wtem-am", "wjfk-fm", "koa-am", "kprc-am"]

    function fixture(id, away, home, tip) {
        const prefix = "mens-college-basketball:"
        return {league:"MENS-COLLEGE-BASKETBALL", id:prefix + id, a:prefix + away,
                b:prefix + home, start:Date.parse(tip)}
    }

    function test_reviewedGames_data() {
        return [
            {tag:"Minnesota", game:fixture(401916312, 2636, 135, "2026-12-30T01:00Z"), side:"home", station:"kfan"},
            {tag:"Georgetown alternate", game:fixture(401920639, 46, 2752, "2027-02-10T00:00Z"), side:"away", station:"wjfk-fm"},
            {tag:"Colorado", game:fixture(401922749, 9, 38, "2027-02-27T20:00Z"), side:"home", station:"koa-am"},
            {tag:"Houston", game:fixture(401922756, 248, 2132, "2027-03-03T00:00Z"), side:"away", station:"kprc-am"}
        ]
    }

    function test_reviewedGames(data) {
        const game = data.game
        compare(Radio.choices(game, [game], [], stations, [], {}, ""),
                [{station:data.station, side:data.side, reason:"Team listing"}])
        for (const change of [{a:game.b, b:game.a}, {start:game.start + 60000}, {id:game.id + "1"}])
            compare(College.lookup(Object.assign({}, game, change)), {})
        const fresh = Object.assign({}, game, {radio:{[data.side]:["Other network"]}})
        compare(Radio.choices(fresh, [fresh], [], stations, [], {}, ""), [])
    }

    function test_newAlternates() {
        const full = stations.concat(["wdch-fm", "ktlk-am"])
        const rows = Object.entries(College.schedule).filter(([, row]) => /^(KTLK|Bloomberg)/.test(row[4]))
        compare(rows.length, 6)
        for (const [id, row] of rows) {
            const game = fixture(id.split(":")[1], row[0], row[1], row[2])
            const station = row[4].startsWith("KTLK") ? "ktlk-am" : "wdch-fm"
            const side = row[3] === row[0] ? "away" : "home"
            compare(Radio.choices(game, [game], [], full, [], {}, ""),
                    [{station, side, reason:"Team listing"}])
        }
    }

    function test_flagships() {
        const full = ["kabc-am", "kspn-am", "wjr-am"]
        for (const sport of ["college-football", "mens-college-basketball"]) {
            compare(Radio.usualStation(sport + ":26"), "kabc-am")
            compare(Radio.usualStation(sport + ":30"), "kspn-am")
            compare(Radio.usualStation(sport + ":127"), "wjr-am")
        }
        compare(Radio.listedStations(["WJR 760 AM", "760 WJR", "760 AM WJR"], full), ["wjr-am"])
        compare(Radio.listedStations(["760 AM", "710 AM", "KABC-TV"], full), [])
        const usc = fixture(123, 30, 23, "2027-01-16T20:00Z")
        const lakers = {id:"nba:other", league:"NBA", a:"nba:13", b:"nba:9", start:usc.start}
        compare(Radio.choices(usc, [usc, lakers], [], full, [], {}, ""), [])
    }

    function test_unavailableAlternate() {
        const game = fixture(401920619, 41, 46, "2027-01-27T01:00Z")
        const result = Radio.resolve(game, [game], [], stations, [], {}, "")
        compare(result.feeds, [])
        compare(result.missing, [{side:"home", label:"Bloomberg 99.1"}])
        const saved = Radio.resolve(game, [game], [], stations, [], {[game.b]:"wtem-am"}, "")
        compare(saved.conflicts, ["wtem-am"])
    }

    function test_sharedStation() {
        const gophers = fixture(401916312, 2636, 135, "2026-12-30T01:00Z")
        const wild = {id:"nhl:other", league:"NHL", a:"nhl:30", b:"nhl:10", start:gophers.start}
        const slate = [wild, gophers]
        compare(Radio.choices(wild, slate, [], stations, [], {}, ""), [])
        wild.radio = {away:["KFAN"]}
        compare(Radio.resolve(gophers, slate, [], stations, [], {}, "").shared, ["kfan"])
        const alternate = fixture(401921925, 2509, 135, "2027-01-17T19:00Z")
        const other = Object.assign({}, wild, {start:alternate.start, radio:{}})
        compare(Radio.choices(other, [other, alternate], [], stations, [], {}, ""),
                [{station:"kfan", side:"away", reason:"Team radio"}])
    }
}

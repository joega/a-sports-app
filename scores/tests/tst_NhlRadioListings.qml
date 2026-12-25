import QtQuick
import QtTest
import "../../ui/BroadcastStations.js" as Radio

TestCase {
    name: "NhlRadioListings"
    readonly property var stations: ["kfan", "wjfk-fm", "wbns-fm", "wodc-fm"]

    function game(id, away, home, utc) {
        return {id: "nhl:" + id, league: "NHL", a: "nhl:" + away, b: "nhl:" + home, start: Date.parse(utc)};
    }
    function report(g) {
        return Radio.resolve(g, [g], [], stations, [], {}, "");
    }
    function test_wildAlternate() {
        const jets = game(2026020608, 52, 30, "2026-12-27T00:00Z");
        compare(report(jets).missing, [{side:"home", label:"KFAN PLUS FM 96.7"}]);
        compare(report(jets).feeds, []);
        const full = stations.concat("kfan-plus");
        compare(Radio.resolve(jets, [jets], [], full, [], {}, "").feeds,
                [{side:"home", station:"kfan-plus", reason:"Team listing"}]);
        compare(Radio.listedStations(["KFAN Plus 96.7 FM", "KFAN Plus"], full), ["kfan-plus"]);
        compare(Radio.listedStations(["96.7 FM"], full), []);
        // A fresh game listing supersedes even the reviewed alternate.
        jets.radio = {home:["KFAN 100.3"]};
        compare(report(jets).feeds, [{side:"home", station:"kfan", reason:"Game listing"}]);
    }
    function test_reviewedSides_data() {
        return [
            {tag:"Jackets at Capitals", g:game(2026020605, 29, 15, "2026-12-27T01:00Z"),
                feeds:[["home","wjfk-fm"], ["away","wbns-fm"]]},
            {tag:"Oilers at Capitals", g:game(2026020622, 22, 15, "2026-12-29T00:00Z"), feeds:[["home","wjfk-fm"]]},
            {tag:"Vegas at Wild", g:game(2026020619, 54, 30, "2026-12-28T19:00Z"), feeds:[["home","kfan"]]},
            {tag:"Wild at Penguins", g:game(2026020654, 30, 5, "2027-01-01T23:00Z"), feeds:[["away","kfan"]]}
        ];
    }
    function test_reviewedSides(data) {
        const g = data.g;
        compare(report(g).feeds, data.feeds.map(pair => ({side:pair[0], station:pair[1], reason:"Team listing"})));
        for (const change of [{a:g.b, b:g.a}, {id:"nhl:0"}, {start:g.start + 60000}])
            compare(Radio.assignments(Object.assign({}, g, change), []), {});
    }
    function test_liveClubUpdate() {
        const g = game(2026020605, 29, 15, "2026-12-27T01:00Z");
        const update = Object.assign({}, g, {radio:{away:["93.3 The Bus"]}});
        const result = Radio.resolve(g, [g], [update], stations, [], {}, "", ["nhl:29"]);
        compare(result.feeds, [{side:"home", station:"wjfk-fm", reason:"Team listing"},
                               {side:"away", station:"wodc-fm", reason:"Club schedule"}]);
    }
}

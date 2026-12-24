import QtQuick
import QtTest
import "qrc:/scores/providers/EspnProvider.js" as Espn
import "qrc:/scores/providers/NhlProvider.js" as Nhl
import "qrc:/scores/providers/MlbStatsProvider.js" as Stats
import "qrc:/scores/model/SpoilerPresentation.js" as Spoilers

TestCase {
    name: "LiveDetail"

    function event() {
        return JSON.parse(localServer.fixture("espn/game-detail-situation")).events[0];
    }

    function test_baseball() {
        const raw = event();
        const game = Espn.parseGame(raw, "mlb");
        compare(game.liveDetail, "1 out · On 1st & 3rd");
        verify(!("liveDetail" in Spoilers.matchup(game)));
        const c = raw.competitions[0];
        c.situation = {outs: 0, onFirst: false, onSecond: false, onThird: false};
        compare(Espn.parseGame(raw, "mlb").liveDetail, "0 outs · Bases empty");
        c.situation = {outs: 4, onFirst: "true"};
        compare(Espn.parseGame(raw, "mlb").liveDetail, "");
        const stats = JSON.parse(localServer.fixture("stats/live")).dates[0].games[0];
        compare(Stats.parseGame(stats).liveDetail, "");
        stats.linescore.outs = 2;
        stats.linescore.offense = {second: {id: 19}};
        compare(Stats.parseGame(stats).liveDetail, "2 outs · On 2nd");
    }

    function test_football() {
        const raw = event();
        const c = raw.competitions[0];
        c.situation = {possession: "17", down: 3, distance: 7};
        compare(Espn.parseGame(raw, "nfl").liveDetail, "SUM ball · 3rd & 7");
        c.situation = {possession: 2, down: 1, isGoalToGo: true};
        compare(Espn.parseGame(raw, "college-football").liveDetail, "HAR ball · 1st & Goal");
        c.situation = {possession: 55, down: 5};
        compare(Espn.parseGame(raw, "nfl").liveDetail, "");
        c.situation = {possession: 2};
        c.status.type.state = "post";
        compare(Espn.parseGame(raw, "nfl").liveDetail, "");
    }

    function test_hockey() {
        const raw = JSON.parse(localServer.fixture("nhl/live")).games[0];
        compare(Nhl.parseGame(raw).liveDetail, "");
        raw.situation = {homeTeam: {situationDescriptions: ["PP"]}};
        compare(Nhl.parseGame(raw).liveDetail, "BOS power play");
        raw.situation.awayTeam = {situationDescriptions: ["PP"]};
        compare(Nhl.parseGame(raw).liveDetail, "");
    }

    function test_basketball() {
        const raw = event();
        const status = raw.competitions[0].status;
        status.displayClock = "1:23";
        compare(Espn.parseGame(raw, "nba").liveDetail, "Q4 · 1:23");
        status.period = 2;
        compare(Espn.parseGame(raw, "mens-college-basketball").liveDetail, "2H · 1:23");
        status.period = 3;
        status.displayClock = "bad";
        compare(Espn.parseGame(raw, "mens-college-basketball").liveDetail, "OT");
    }
}

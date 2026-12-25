import QtQuick
import QtTest
import "../../ui/TeamSummary.js" as Summary

TestCase {
    name: "TeamSummary"
    readonly property string team: "nhl:6"
    readonly property string today: "2026-12-22"
    function test_overview() {
        const awayTeam = {id: team}, homeTeam = {id: "nhl:10", abbreviation: "TOR"};
        const game = {isValid: true, awayTeam, homeTeam, dateKey: today,
            status: "final", awayScore: 3, homeScore: 1};
        const table = {teamId: team, games: [game, Object.assign({}, game, {awayScore: 1}),
            Object.assign({}, game, {awayTeam: homeTeam, homeTeam: awayTeam}), Object.assign({}, game, {status: "live"}),
            Object.assign({}, game, {status: "scheduled"}), Object.assign({}, game, {status: "postponed"})]};
        const standings = {hasData: true, rows: [{team: awayTeam, wins: 20, losses: 9, ties: 2}]};
        const overview = () => Summary.summary(team, table, standings, today, {});
        compare(overview().season, "20-9-2");
        compare(overview().form, "W – L");
        compare(overview().opponents, ["@ TOR"]);
        compare(overview().latest, table.games[2]);
        compare(overview().next, table.games[4]);
        standings.stale = true;
        compare(overview().season, "");
        standings.stale = false;
        standings.errorCode = "partial-data";
        compare(overview().season, "");
        table.games = [table.games[3], table.games[5]];
        compare(overview().next, null);
        compare(overview().latest, null);
        table.teamId = "";
        compare(overview(), null);
        compare(Summary.summary(team, null, standings, today, {}), null);
    }
    function test_library() {
        const pair = {league: "nhl", a: team, b: "nhl:10"};
        const part = {id: "part1", gameId: "nhl:1", showId: "show", playable: true};
        const dvr = {matchups: {"nhl:1": pair}, recordings: [part]};
        compare(Summary.recording(team, dvr), "part1");
        compare(Summary.recording("nhl:9", dvr), "");
        dvr.masked = true;
        compare(Summary.recording(team, dvr), "");
        dvr.masked = false;
        dvr.recordings.push(Object.assign({}, part, {id: "part2", gameId: "nhl:2"}));
        compare(Summary.recording(team, dvr), "");
        dvr.recordings = [Object.assign({}, part, {playable: false})];
        compare(Summary.recording(team, dvr), "");
        dvr.recordings[0].status = "recording";
        compare(Summary.recording(team, dvr), "part1");
    }
}

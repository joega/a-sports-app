import QtQuick
import QtTest
import "../providers/LeagueGameReport.js" as Report

TestCase {
    name: "LeagueGameReport"

    readonly property var nhl: ({league: "nhl", providerGameId: "2024020001",
        awayTeam: {providerTeamId: "1"}, homeTeam: {providerTeamId: "7"}})
    readonly property var mlb: ({league: "mlb", id: "mlb:401234567", venueProvider: "mlb-stats",
        providerGameId: "745444", awayTeam: {providerTeamId: "19"}, homeTeam: {providerTeamId: "25"}})

    function test_urls() {
        compare(Report.url(nhl, "box"), "https://api-web.nhle.com/v1/gamecenter/2024020001/boxscore")
        verify(Report.url(nhl, "plays").endsWith("/play-by-play"))
        verify(Report.url(mlb, "box").startsWith("https://statsapi.mlb.com/api/v1.1/game/745444/feed/live?fields="))
        compare(Report.url(mlb, "box"), Report.url(mlb, "plays"))
        compare(Report.url(Object.assign({}, mlb, {venueProvider: "espn"}), "box"), "")
        compare(Report.url(Object.assign({}, nhl, {providerGameId: "1/../2"}), "box"), "")
        compare(Report.url(nhl, "other"), "")
    }

    function test_hockey() {
        const data = {id: 2024020001, awayTeam: {id: 1, sog: 0}, homeTeam: {id: 7, sog: 1},
            playerByGameStats: {awayTeam: {forwards: [{name: {default: "A. Wing"}, goals: 0, hits: 2}],
                defense: [{name: {default: "B. Blue"}, hits: 1, plusMinus: -1}]}}}
        const box = Report.parse(nhl, data, "box")
        compare(box.stats[0], {label: "Shots on goal", away: "0", home: "1"})
        compare(box.stats[1].away, "3")
        compare(box.players[1].rows[0].values[3], "-1")
        data.rosterSpots = [{playerId: 9, lastName: {default: "Skater"}}]
        data.plays = [{periodDescriptor: {number: 1}, timeInPeriod: "04:10", typeDescKey: "goal",
            details: {eventOwnerTeamId: 7, homeScore: 1, awayScore: 0, scoringPlayerId: 9}}]
        for (let i = 0; i < 90; ++i)
            data.plays.push({periodDescriptor: {number: 2}, typeDescKey: "faceoff"})
        const plays = Report.parse(nhl, data, "plays")
        compare(plays.plays.length, 80)
        compare(plays.chapters, [])
        compare(plays.scoring[0], {period: "P1", chapter: "P1", time: "04:10", side: "home", text: "Goal · Skater", score: "0–1", scoring: true})
        compare(Report.parse(nhl, Object.assign({}, data, {id: 1}), "box"), null)
        compare(Report.parse(nhl, Object.assign({}, data, {plays: [null, {}]}), "plays"), null)
    }

    function test_baseball() {
        const away = {team: {id: 119}, teamStats: {batting: {hits: 1}}, batters: [8, 9],
            players: {ID8: {person: {id: 8, fullName: "Hitter"}, stats: {batting: {hits: 1}}}}}
        const teams = {away, home: {team: {id: 135}}}
        const allPlays = [{about: {inning: 1, halfInning: "top", isScoringPlay: true},
            result: {description: "Hitter homers.", awayScore: 1, homeScore: 0}},
            {about: {inning: 1, halfInning: "bottom"}, result: {description: "Batter walks."}}]
        const data = {gamePk: 745444, liveData: {boxscore: {teams}, plays: {allPlays}}}
        const report = Report.parse(mlb, data, "box")
        compare(report.players[0].rows.length, 1)
        compare(report.players[0].rows[0].values[2], "1")
        compare(report.plays[0].side, "home")
        compare(report.scoring[0].score, "1–0")
        compare(Report.parse(mlb, Object.assign({}, data, {gamePk: 123}), "plays"), null)
        away.team.id = 111
        compare(Report.parse(mlb, data, "box"), null)
        for (const bad of [null, [], {}, {gamePk: 745444, liveData: {}}])
            compare(Report.parse(mlb, bad, "plays"), null)
    }

    function test_baseballTiming() {
        verify(Report.url(mlb, "plays").includes("atBatIndex,startTime,endTime"))
        const teams = {away:{team:{id:119}}, home:{team:{id:135}}}
        const about = {inning:1,halfInning:"top",atBatIndex:0,isScoringPlay:true,
            startTime:"2024-03-20T10:07:55.805Z",endTime:"2024-03-20T10:09:44.762Z"}
        const play = {about,result:{description:"Result"}}
        const data = {gamePk:745444,liveData:{boxscore:{teams},plays:{allPlays:[play,play]}}}
        const report = Report.parse(mlb,data,"plays")
        compare(report.chapters,[{chapter:"Top 1",atMs:Date.UTC(2024,2,20,10,7,55,805)}])
        compare(report.plays.length,1)
        compare(report.scoring.length,1)
        compare(report.plays[0].atMs,Date.UTC(2024,2,20,10,9,44,762))
        compare(report.scoring[0].atMs,report.plays[0].atMs)
        about.endTime = "2024-03-20T09:59:00Z"
        verify(!("atMs" in Report.parse(mlb,data,"plays").plays[0]))
        delete about.endTime
        compare(Report.parse(mlb,data,"plays").plays[0].atMs,report.chapters[0].atMs)
    }
}

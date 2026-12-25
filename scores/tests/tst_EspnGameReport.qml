import QtQuick
import QtTest
import "../providers/EspnGameReport.js" as Report

TestCase {
    name: "EspnGameReport"

    function game(league) {
        return {league, id: league + ":101", providerGameId: "101", venueProvider: "espn",
                awayTeam: {providerTeamId: "2"}, homeTeam: {providerTeamId: "3"}}
    }

    function summary(league) {
        return {header: {id: "101", league: {slug: league}, competitions: [{id: 101, competitors: [
                    {homeAway: "home", team: {id: 3}}, {homeAway: "away", team: {id: "2"}}
                ]}]}}
    }

    function test_urls() {
        for (const path of ["football/nfl", "football/college-football", "basketball/nba",
                            "basketball/mens-college-basketball", "soccer/eng.1", "soccer/usa.1", "baseball/mlb"])
            compare(Report.url(game(path.split("/")[1])),
                    "https://site.api.espn.com/apis/site/v2/sports/" + path + "/summary?event=101")
        for (const league of ["nhl", "constructor", "../nba", "nba/", "NBA"]) compare(Report.url(game(league)), "")
        for (const value of ["01", "1&x", null, {}, ["101"], 1.2, "1234567890123456"])
            compare(Report.url({league:"nba", providerGameId:value}), "")
        compare(Report.url(Object.assign(game("mlb"), {venueProvider:"mlb-stats"})), "")
    }

    function test_identity() {
        const g = game("nba")
        for (const invalid of [null, [], {}, summary("nfl"), summary("nba"), {header:{id:"101"}}])
            compare(Report.parse(g, invalid), null)
        for (const change of [h => h.id = "202", h => h.competitions[0].id = "202",
                              h => h.competitions[0].competitors.reverse()[0].team.id = "3",
                              h => h.competitions[0].competitors[0].homeAway = "away",
                              h => h.competitions[0].competitors[0].id = "9"])
        {
            const payload = summary("nba")
            change(payload.header)
            compare(Report.parse(g, payload), null)
        }
    }

    function test_basketball() {
        const data = summary("nba")
        data.boxscore = {
            teams: [{team:{id:3}, statistics:[{name:"extra"}, {name:"ast", displayValue:"5"}]},
                    {team:{id:2}, statistics:[{name:"ast", label:"Assists", displayValue:0}]}],
            players: [{team:{id:2}, statistics:[{labels:["PTS","FG","REB","AST","STL","BLK","MIN"],
                athletes:[null, {athlete:{displayName:"Player"}, stats:[13,"5-7",4,2,0,1,22]}]}]}]
        }
        data.plays = []
        for (let i = 0; i < 100; ++i)
            data.plays.push({text:"Shot " + i, period:{number:4}, scoringPlay:true, homeScore:i, awayScore:0})
        const result = Report.parse(game("nba"), data)
        compare(result.stats, [{label:"Assists", away:"0", home:"5"}])
        compare(result.players[0].headers, ["MIN","PTS","REB","AST","STL","BLK"])
        compare(result.players[0].rows, [{name:"Player", values:["22","13","4","2","0","1"]}])
        compare(result.plays.length, 80)
        compare(result.scoring.length, 50)
        compare(result.scoring[0].score, "0–99")
        compare(result.plays[79].text, "Shot 20")
        verify(result.plays[0].scoring)
        // An unchanged running score alone is not a scoring event.
        data.plays.push({text:"Timeout", period:{number:4}, homeScore:99, awayScore:0})
        const timeout = Report.parse(game("nba"), data).plays[0]
        compare(timeout.score, "0–99")
        verify(!timeout.scoring)
    }

    function test_football() {
        const data = summary("college-football")
        data.drives = {previous:[{id:"1", plays:[{text:"Kick"}]}, {id:"2", plays:[{text:"Stale"}]}],
                       current:{id:"2", team:{id:3}, plays:[{text:"Run", clock:{displayValue:"1:10"}}]}}
        data.scoringPlays = [{period:{number:3}, team:{id:2}, text:"Touchdown"}]
        const result = Report.parse(game("college-football"), data)
        compare(result.plays.map(p => p.text), ["Run", "Kick"])
        compare(result.plays[0].side, "home")
        compare(result.scoring[0].period, "Q3")
        compare(result.scoring[0].side, "away")
    }

    function test_soccer() {
        const data = summary("eng.1")
        data.rosters = [{team:{id:3}, roster:[{starter:true, athlete:{displayName:"Forward"},
                        stats:[{name:"totalGoals", displayValue:"1"}]}]}]
        data.keyEvents = [{text:"Card"}, {text:"Goal", scoringPlay:true, period:{number:2}}]
        data.commentary = [{time:{displayValue:"90'+3'"}, text:"Late chance", play:{team:{id:2}}}]
        const result = Report.parse(game("eng.1"), data)
        compare(result.players[0].rows[0].values[0], "1")
        compare(result.scoring.length, 1)
        compare(result.scoring[0].period, "H2")
        compare(result.plays[0].side, "away")
        compare(result.plays[0].time, "90'+3'")
    }

    function test_baseball() {
        const data = summary("mlb")
        data.plays = [{period:{type:"Top", number:5}, text:"Double", scoringPlay:true}]
        data.boxscore = {teams:[2,3].map(i => ({team:{id:i}, statistics:[{name:"batting",
            stats:[{name:"hits", displayName:"Hits", displayValue:i}]}]}))}
        const switched = Object.assign(game("mlb"), {id:"mlb:987"})
        verify(Report.url(switched).endsWith("?event=101"))
        const result = Report.parse(switched, data)
        compare(result.stats, [{label:"Hits", away:"2", home:"3"}])
        compare(result.scoring[0].period, "Top 5")
        data.plays[0].wallclock = "2025-11-01T01:26:40Z"
        for (const type of ["Mid", "End", "Grand Slam"])
            data.plays.push({period:{type,number:5}, text:"Notice", wallclock:"2025-11-01T01:30:10Z"})
        const timed = Report.parse(switched, data)
        compare(timed.chapters, [{chapter:"Top 5", atMs:Date.UTC(2025,10,1,1,26,40)}])
        verify(!("chapter" in timed.plays[0]))
    }

    function test_timingBeforeDisplayLimit() {
        for (const league of ["nba", "mens-college-basketball"]) {
            const data = summary(league)
            const stamp = "2025-04-08T01:02:03.045Z"
            data.plays = [{text:"First", period:{number:1}, wallclock:stamp}]
            for (let i = 0; i < 81; ++i)
                data.plays.push({text:"Play " + i, period:{number:2}, wallclock:"2025-04-08T02:01:00Z"})
            data.plays.push({text:"Shot", scoringPlay:true, period:{number:2}, wallclock:"2025-04-08T02:00:00Z"})
            const report = Report.parse(game(league), data)
            const prefix = league === "nba" ? "Q" : "H"
            compare(report.plays.length, 80)
            compare(report.chapters, [{chapter:prefix+"1", atMs:Date.UTC(2025,3,8,1,2,3,45)},
                                      {chapter:prefix+"2", atMs:Date.UTC(2025,3,8,2)}])
            compare(report.scoring[0].atMs, report.plays[0].atMs)
            compare(report.scoring[0].chapter, prefix+"2")
        }
    }

    function test_invalidTiming() {
        const data = summary("nba")
        const invalid = [null, true, 1700000000000, "2025-02-29T01:00:00Z", "2025-04-08T02:00:00",
                         "2025-04-08T02:00Z", "2025-04-08T24:00:00Z", "00:14", {}, ["2025-04-08T02:00:00Z"]]
        data.plays = invalid.map((wallclock,i) => ({text:"Play " + i, clock:{displayValue:"2:00"},
            wallclock, period:{number:1}, scoringPlay:true}))
        const report = Report.parse(Object.assign(game("nba"), {startTime:"2025-04-08T01:00:00Z"}), data)
        compare(report.plays.length, invalid.length)
        compare(report.chapters, [])
        for (const event of report.scoring.concat(report.plays)) verify(!("atMs" in event))
    }

    function test_footballScoreJoin() {
        for (const league of ["nfl", "college-football"]) {
            const data = summary(league)
            const key = "401677192103875301"
            const play = {id:key, text:"Run", period:{number:1}, wallclock:"2025-01-21T01:00:44Z"}
            const timeout = {text:"Timeout", period:{number:1}, wallclock:"2025-01-21T02:00:00Z"}
            data.drives = {previous:[{plays:[play,play,timeout,Object.assign({},timeout,{period:{number:2}})]}]}
            data.scoringPlays = [{id:key,text:"Score",period:{number:1}},
                                 {id:"401677192103875302",text:"Other"}]
            const report = Report.parse(game(league), data)
            compare(report.plays.length, 3)
            compare(report.scoring[1].atMs, Date.UTC(2025,0,21,1,0,44))
            verify(!("atMs" in report.scoring[0]))
            verify(!("atMs" in report.plays[0]))
            compare(report.chapters.length, 1)
            data.drives.previous[0].plays.push(Object.assign({}, play, {wallclock:"2025-01-21T01:05:00Z"}))
            compare(Report.parse(game(league), data).chapters, [])
        }
    }

    function test_soccerTimes() {
        for (const league of ["eng.1", "usa.1"]) {
            const data = summary(league)
            const play = {id:"198", period:{number:2}, wallclock:"2025-05-25T16:32:34Z"}
            data.commentary = [{text:"Foul",play},{text:"Free kick",play},{text:"Free kick",play}]
            data.keyEvents = [Object.assign({},play,{text:"Goal",scoringPlay:true})]
            const report = Report.parse(game(league),data)
            compare(report.plays.length, 2)
            compare(report.plays[0].atMs, Date.UTC(2025,4,25,16,32,34))
            compare(report.scoring[0].atMs, report.plays[0].atMs)
            compare(report.chapters.length, 1)
            compare(report.chapters[0].chapter, "H2")
        }
    }
}

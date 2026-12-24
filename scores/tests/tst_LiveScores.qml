import QtQuick
import QtTest
import "qrc:/scores/model/GameDetailModel.js" as Detail
import "qrc:/scores/model/SpoilerPresentation.js" as Spoilers
import "qrc:/scores/providers/EspnProvider.js" as Espn
import "qrc:/scores/providers/LeagueCatalog.js" as Catalog
import "qrc:/scores" as Scores
import "qrc:/scores/providers/MlbStatsProvider.js" as Stats
import "qrc:/scores/model/DateModel.js" as Dates

TestCase {
    name: "LiveScores"
    readonly property double start: new Date(2026, 8, 29, 23, 59, 50).getTime()

    Component {
        id: service
        Scores.LiveScores {
            id: scores
            property var calls: []
            jitter: 0
            transport: ({
                request(route, done) {
                    scores.calls.push({route, done})
                }
            })
            function reply(index, body, code = 0) {
                calls[index].done({exitCode: code, body, completedAt: nowMs})
            }
        }
    }

    function init() {
        failOnWarning(/.*/)
        localServer.reset()
    }

    function make(leagues = ["nhl", "mlb"]) {
        const scores = createTemporaryObject(service, this, {leagues})
        scores.enabled = true
        scores.poll(start)
        return scores
    }

    function test_returnToInflightDate() {
        const scores = make(["nhl"])
        scores.dateKey = "20260928"
        scores.dateKey = ""
        verify(scores.statusByLeague.nhl.refreshing)
        scores.reply(0, localServer.fixture("nhl/live"))
        scores.poll(start + 3000)
        compare(scores.calls.length, 1)
        compare(scores.games[0].status, "live")
    }

    function test_offlineBackoffAndRecovery() {
        const scores = make(["nhl"])
        scores.dateKey = "20260929"
        scores.reply(0, localServer.fixture("nhl/live"))
        let time = start + 20000
        for (const [i, delay] of [60, 120, 240, 480, 960, 1800, 1800].entries()) {
            scores.poll(time)
            scores.poll(time, true)
            compare(scores.calls.length, i + 2)
            scores.reply(i + 1, JSON.stringify({sportrayTransport: 1, code: "offline", status: 0}), 4)
            time += delay * 1000
            const state = scores.statusByLeague.nhl
            compare(state.state, "stale")
            compare(state.errorCode, "offline")
            compare(state.updatedAt, start)
            compare(state.retryAt, time)
            compare(scores.games[0].homeScore, 2)
            scores.poll(time - 1)
            compare(scores.calls.length, i + 2)
        }
        // Resume after a missed deadline without replaying missed polls.
        time += 3600000
        scores.poll(time)
        scores.poll(time)
        compare(scores.calls.length, 9)
        scores.reply(8, localServer.fixture("nhl/live"))
        compare(scores.statusByLeague.nhl.state, "fresh")
        compare(scores.statusByLeague.nhl.failures, 0)
        compare(scores.statusByLeague.nhl.updatedAt, time)
        compare(scores.statusByLeague.nhl.retryAt, time + 20000)
    }

    function test_detachedSlatesShareOneQueue() {
        const scores = make(["nhl"])
        scores.keepLive = true
        scores.windowViews = ["20260929", "20260927", "20260927", "invalid"].map(date => ({date}))
        scores.reply(0, localServer.fixture("nhl/live"))
        scores.poll(start + 2999)
        compare(scores.calls.length, 1)
        scores.poll(start + 3000)
        compare(scores.calls.length, 2)
        compare(scores.calls[1].route.date, "20260927")
        scores.dateKey = "20260927"
        scores.reply(1, localServer.fixture("nhl/final"))
        compare(scores.games[0].status, "final")
        compare(scores.liveGames[0].status, "live")
        scores.dateKey = ""
        scores.windowViews = [{date:"20260926"}]
        scores.poll(start + 6000)
        compare(scores.calls[2].route.date, "20260926")
        scores.windowViews = []
        scores.reply(2, localServer.fixture("nhl/final"))
        verify(!scores.cache["nhl:20260926"])
        compare(scores.games[0].status, "live")
    }

    function test_detachedLeagueDemand() {
        const scores = make(["nhl", "mlb"])
        scores.windowViews = [{date:"20260928", league:"mlb"}]
        verify(!scores.wanted("nhl", "20260928"))
        verify(scores.wanted("mlb", "20260928"))
        scores.reply(0, localServer.fixture("nhl/live"))
        scores.reply(1, localServer.fixture("mlb/mlb-live"))
        scores.poll(start + 3000)
        compare(scores.calls.length, 3)
        compare(scores.calls[2].route.league, "mlb")
        scores.windowViews = scores.windowViews.concat([{date:"20260928", league:"nhl"}])
        scores.poll(start + 3100)
        compare(scores.calls.length, 4)
        compare(scores.calls[3].route.league, "nhl")
        compare(scores.extraDates, ["20260928"])
    }

    function test_providerFixtures() {
        const scores = createTemporaryObject(service, this)
        compare(scores.teamCatalog.length, 269)
        compare(new Set(scores.teamCatalog.map(t => t.id)).size, 269)
        compare(Stats.TEAM_IDS_BY_STATS_ID, JSON.parse(localServer.fixture("stats/translation")).pairs)
        for (const state of ["scheduled", "live", "intermission", "final", "postponed", "canceled", "unknown"]) {
            const parsed = scores.parse("nhl", localServer.fixture("nhl/" + state))
            compare(parsed.games[0].status, state)
        }
        for (const state of ["scheduled", "live", "final"]) {
            compare(scores.parse("espn", localServer.fixture("mlb/mlb-" + state)).games[0].status, state)
            compare(scores.parse("mlb-stats", localServer.fixture("stats/" + state)).games[0].status, state)
        }
        compare(scores.parse("nhl", localServer.fixture("nhl/missing-optional")).games[0].startTime, null)
        compare(scores.parse("nhl", localServer.fixture("nhl/goal-summary")).games[0].status, "final")
        const mixed = scores.parse("espn", localServer.fixture("mlb/mlb-mixed"))
        compare(mixed.games.length, 1)
        compare(mixed.errors.length, 1)
        const variants = scores.parse("mlb-stats", localServer.fixture("stats/status-variants"))
        compare(variants.games.map(g => g.status), ["postponed", "canceled", "final"])
        compare(variants.games[0].awayTeam.id, "mlb:2")
        compare(scores.parse("mlb-stats", localServer.fixture("stats/empty")).games.length, 0)
        verify(scores.parse("mlb-stats", localServer.fixture("stats/malformed")).errors.length > 0)
        verify(scores.parse("nhl", localServer.fixture("nhl/malformed")).errors.length > 0)
        compare(scores.parse("nhl", "x".repeat(700000)), null)
        compare(scores.parse("espn", JSON.stringify({events: Array(257).fill({})})).errors[0].code, "too-many-events")
    }

    function test_leagues() {
        const scores = createTemporaryObject(service, this)
        const aliases = {"college-football": "ncaaf", "mens-college-basketball": "ncaab",
            "eng.1": "epl", "usa.1": "mls", nba: "nba", nfl: "nfl"}
        compare(Catalog.defaultLeagueIds(), ["nhl", "mlb"])
        for (const id of Object.keys(aliases)) {
            verify(scores.teamCatalog.some(team => team.league === id))
            verify(localServer.allowed(scores.routeFor(id)))
            const prefix = "espn/" + aliases[id] + "-"
            for (const state of ["scheduled", "live", "final", "mixed"]) {
                const parsed = scores.parse("espn", localServer.fixture(prefix + state), id)
                compare(parsed.games[0].league, id)
                if (state === "mixed")
                    verify(parsed.errors.length > 0)
                else
                    compare(parsed.games[0].status, state)
            }
        }
        for (const id of ["constructor", "__proto__", "bad"])
            compare(scores.routeFor(id), null)
    }

    function test_sharedEspnHost() {
        const scores = make(["mlb", "nba", "nfl", "nba"])
        scores.dateKey = "20260929"
        compare(scores.calls.length, 1)
        scores.reply(0, localServer.fixture("mlb/mlb-live"))
        scores.mlbHealth = {espn: {consecutiveFailures: 3, lastFailureAtMs: start}}
        scores.poll(start + 2999)
        compare(scores.calls.length, 1)
        scores.poll(start + 3000)
        compare(scores.calls[1].route.league, "nba")
        scores.poll(start + 4000)
        compare(scores.calls.length, 2)
        scores.reply(1, JSON.stringify({sportrayTransport: 1, code: "server", status: 503,
            retryAfterMs: 65000}), 4)
        compare(scores.statusByLeague.nfl.state, "paused")
        scores.poll(start + 68999)
        compare(scores.calls.length, 3)
        compare(scores.calls[2].route.league, "mlb")
        scores.poll(start + 69000)
        compare(scores.calls[3].route.league, "nfl")
        scores.reply(3, localServer.fixture("espn/nfl-live"))
        compare(scores.games[1].league, "nfl")
    }

    function test_refreshWhileAnotherDateIsPending() {
        const scores = make(["nhl"])
        scores.keepLive = true
        scores.dateKey = "20260928"
        scores.reply(0, localServer.fixture("nhl/live"))
        scores.poll(start + 3000)
        scores.reply(1, localServer.fixture("nhl/final"))
        scores.poll(start + 20000)
        compare(scores.calls[2].route.date, "20260929")
        scores.poll(start + 20000, true)
        scores.reply(2, localServer.fixture("nhl/live"))
        scores.poll(start + 22999)
        compare(scores.calls.length, 3)
        scores.poll(start + 23000)
        compare(scores.calls.length, 4)
        compare(scores.calls[3].route.date, "20260928")
    }

    function test_refreshQueuesAllLeagues() {
        const scores = make(["nba", "nfl", "mlb"])
        scores.dateKey = "20260929"
        for (let i = 0; i < 6; ++i) {
            scores.poll(start + i * 3000, i === 3)
            compare(scores.calls.length, i + 1)
            compare(scores.calls[i].route.league, scores.selected[i % 3])
            scores.reply(i, '{"events":[]}')
        }
        scores.poll(start + 20000)
        compare(scores.calls.length, 6)
    }

    function test_fallbackDetails() {
        const raw = JSON.parse(localServer.fixture("stats/live"))
        const box = raw.dates[0].games[0].linescore
        box.innings = [{num: 1, away: {runs: 1}, home: {runs: 2}}, {num: 2, away: {runs: 0}}]
        box.teams = {away: {hits: 6, errors: 0}, home: {hits: 4, errors: 1}}
        const game = Stats.parseScoreResponse(raw).games[0]
        compare(game.lines.home, [{period: 1, value: 2}])
        compare(game.stats.away[1], {key: "errors", label: "Errors", value: 0})
        box.innings = Array(257).fill(box.innings[0])
        verify(!Stats.parseScoreResponse(raw).games[0].lines)
    }

    function test_gameDetails() {
        const scores = createTemporaryObject(service, this)
        function sample(key, league) {
            return Detail.normalizeDetail(scores.parse("espn",
                localServer.fixture("espn/game-detail-" + key), league).games[0])
        }
        compare(sample("lines", "nfl").lines.home[1], {period: 2, value: 3})
        compare(sample("stats", "mlb").stats.away[0].value, 5)
        compare(sample("odds", "nfl").odds.overUnder, 48.5)
        verify(sample("situation", "mlb").situation !== null)
        const finished = scores.parse("espn", localServer.fixture("espn/nba-points-leaders"), "nba").games[0]
        compare(finished.stats.home[0].value, 35)
        verify(finished.pointsLeaders.length > 0)
        verify(finished.assistsLeaders.length > 0)
        const hockey = scores.parse("nhl", localServer.fixture("nhl/goal-summary")).games[0]
        verify(hockey.goalSummary.goals.length > 0)
    }

    function test_broadcastListings() {
        const scores = createTemporaryObject(service, this)
        const nhl = JSON.parse(localServer.fixture("nhl/scheduled"))
        nhl.games[0].tvBroadcasts = [{network: " NESN "}, {network: "nesn"}, {network: "TNT"}]
        compare(scores.parse("nhl", JSON.stringify(nhl)).games[0].broadcasts, ["NESN", "TNT"])
        const mlb = JSON.parse(localServer.fixture("mlb/mlb-live"))
        const match = mlb.events[0].competitions[0]
        match.geoBroadcasts = [{type: {id: "5"}, media: {shortName: "WEEI"}},
            {type: {id: "1"}, media: {shortName: "NESN"}}]
        match.broadcasts = [{names: ["WEEI", "NESN"]}]
        const coverage = scores.parse("espn", JSON.stringify(mlb)).games[0]
        compare(coverage.broadcasts, ["NESN"])
        compare(coverage.radio.national, ["WEEI"])
        const stats = JSON.parse(localServer.fixture("stats/live"))
        stats.dates[0].games[0].broadcasts = [
            {type:"AM", homeAway:"home", callSign:"KIRO", name:"Seattle Sports"},
            {type:"FM", homeAway:"away", callSign:"WEEI", name:"WEEI 93.7"},
            {type:"TV", homeAway:"home", name:"NESN"},
            {type:"AM", homeAway:"home", name:"Postgame", postGameShow:true}]
        const game = scores.parse("mlb-stats", JSON.stringify(stats)).games[0]
        compare(game.radio.home, ["KIRO", "Seattle Sports"])
        compare(game.radio.away, ["WEEI", "WEEI 93.7"])
        compare(game.broadcasts, [])
    }

    function test_espnRadioMarkets() {
        const mlb = JSON.parse(localServer.fixture("mlb/mlb-live"))
        const match = mlb.events[0].competitions[0]
        match.geoBroadcasts = [
            {type:{id:5}, market:{type:"Home"}, media:{shortName:"WFAN"}},
            {type:{shortName:"Radio"}, market:{type:"Away"}, media:{callSign:"WEEI"}},
            {type:{id:"5"}, market:{type:"National"}, media:{name:"ESPN Radio"}},
            {type:{id:"1"}, market:{type:"Away"}, media:{shortName:"NESN"}},
            {type:{id:"1", shortName:"Radio"}, media:{shortName:"Conflicting TV"}},
            {type:{id:"5", shortName:"TV"}, media:{shortName:"Conflicting radio"}}]
        match.broadcasts = [{type:{id:"5"}, market:"away", names:["weei", "Alternate"]},
                            {market:"home", names:["Untyped"]}]
        const game = Espn.parseScoreboardResponse(mlb, "mlb").games[0]
        compare(game.broadcasts, ["NESN"])
        compare(game.radio, {home:["WFAN"], away:["WEEI", "Alternate"], national:["ESPN Radio"]})
    }

    function test_mlbNationalSimulcast() {
        const stats = JSON.parse(localServer.fixture("stats/live"))
        // Broadcast rows from MLB gamePk 813024, November 1, 2025.
        stats.dates[0].games[0].broadcasts = [
            {type:"AM", homeAway:"away", callSign:"KLAC AM570", name:"Dodgers Radio AM570"},
            {type:"AM", homeAway:"home", callSign:"SN590", name:"SN590 THE FAN"},
            {type:"AM", homeAway:"home", language:"es", callSign:"TUDN"},
            {type:"AM", homeAway:"away", isNational:true, callSign:"ESPN", name:"ESPN Radio"},
            {type:"AM", homeAway:"home", isNational:true, callSign:"ESPN", name:"ESPN Radio"}]
        compare(Stats.parseScoreResponse(stats).games[0].radio,
            {home:["SN590", "SN590 THE FAN"], away:["KLAC AM570", "Dodgers Radio AM570"],
             national:["ESPN", "ESPN Radio"]})
    }

    function test_mlbRadioQueue() {
        const scores = make(["mlb"])
        const day = scores.day("mlb")
        scores.requestRadio(day)
        scores.requestRadio(day)
        compare(scores.browse.pending.length, 1)
        scores.browse.advance()
        const job = scores.calls.find(c => c.route.kind === "mlb-radio")
        verify(!!job)
        compare(job.route.url, Stats.buildScoreUrl(scores.iso(day)) + ",broadcasts")
        const stats = JSON.parse(localServer.fixture("stats/live"))
        stats.dates[0].date = scores.iso(day)
        stats.dates[0].games[0].broadcasts = [{type:"FM", homeAway:"away", callSign:"WEEI"}]
        job.done({exitCode:0, body: JSON.stringify(stats), completedAt:scores.nowMs})
        compare(scores.mlbRadio[0].radio.away, ["WEEI"])
        compare(scores.games.length, 0)
        scores.requestRadio(day)
        compare(scores.browse.pending.length, 0)
        scores.dateKey = day
        scores.radioDemand = day
        scores.poll(start + 15 * 60000)
        compare(scores.mlbRadio, [])
        const retry = scores.calls.filter(c => c.route.kind === "mlb-radio")
        compare(retry.length, 2)
        retry[1].done({exitCode:0, body:localServer.fixture("stats/live"), completedAt:scores.nowMs})
        compare(scores.mlbRadio, [])
        compare(scores.nextRadioCheck, scores.nowMs + 60000)
        scores.radioDemand = ""
        scores.poll(start + 16 * 60000)
        compare(scores.calls.filter(c => c.route.kind === "mlb-radio").length, 2)
        scores.radioDemand = day
        compare(scores.browse.pending.length, 1)
    }

    function test_mlbRadioNavigation() {
        const scores = make(["mlb"])
        scores.dateKey = "20260825"
        scores.requestRadio(scores.dateKey)
        scores.browse.advance()
        const job = scores.calls.find(c => c.route.kind === "mlb-radio")
        scores.dateKey = "20260826"
        job.done({exitCode:0, body:localServer.fixture("stats/live"), completedAt:scores.nowMs})
        compare(scores.radioDay, "")
        compare(scores.mlbRadio, [])
        scores.requestRadio(scores.dateKey)
        compare(scores.browse.pending.length, 1)
        scores.enabled = false
        compare(scores.browse.pending.length, 0)
        compare(scores.radioDay, "")
    }

    function test_gameIdentityOnFallback() {
        const scores = make(["mlb"])
        const espn = localServer.fixture("mlb/mlb-live")
        const stats = JSON.parse(localServer.fixture("stats/live"))
        const match = stats.dates[0].games[0]
        match.gameDate = JSON.parse(espn).events[0].date
        match.teams.home.team.id = 119
        match.teams.away.team.id = 135
        scores.reply(0, espn)
        const original = scores.games[0].id
        scores.mlbHealth = {espn: {consecutiveFailures: 3, lastFailureAtMs: start}}
        for (let i = 1; i <= 2; ++i) {
            scores.poll(start + i * 20000)
            scores.reply(i, JSON.stringify(stats))
            compare(scores.games[0].id, original)
            compare(scores.games[0].providerGameId, "824233")
        }
        scores.poll(start + 900000)
        scores.reply(3, espn)
        compare(scores.games[0].id, original)
    }

    function test_fixtureClockAndFreshness() {
        const scores = createTemporaryObject(service, this, {leagues: ["nhl"]})
        scores.applyFixture("nhl", [], start)
        const snapshot = scores.statusByLeague
        scores.roll(start + 1000)
        verify(scores.statusByLeague === snapshot)
        scores.dateKey = "20260929"
        const due = scores.statusByLeague.nhl.retryAt
        verify(due > start + 1800001)
        scores.roll(due)
        compare(scores.statusByLeague.nhl.state, "fresh")
        scores.roll(due + 300001)
        compare(scores.statusByLeague.nhl.state, "stale")
        scores.applyFixture("nhl", [], due + 300002)
        compare(scores.statusByLeague.nhl.state, "fresh")
        scores.applyFixture("nhl", [], due + 300003, "offline")
        compare(scores.statusByLeague.nhl.state, "stale")
        compare(scores.statusByLeague.nhl.updatedAt, due + 300002)
        scores.applyFixture("nhl", [], due + 300004)
        compare(scores.statusByLeague.nhl.state, "fresh")
        compare(scores.calls.length, 0)
    }

    function test_routes() {
        const scores = make()
        compare(scores.calls.length, 2)
        scores.mlbHealth = {espn: {consecutiveFailures: 3, lastFailureAtMs: start}}
        for (const route of [scores.calls[0].route, scores.calls[1].route, scores.routeFor("mlb")]) {
            verify(localServer.allowed(route), route.url)
            for (const change of [{dateKey: "2026-02-30"}, {league: "nba"}, {host: "example.com"},
                    {url: route.url + "#foo"}, {url: route.url.replace("https:", "http:")},
                    {url: route.url + "&extra=true"}, {kind: "standings"}])
                verify(!localServer.allowed(Object.assign({}, route, change)))
        }
        scores.dateKey = "20260230"
        compare(scores.routeFor("nhl"), null)
        compare(scores.statusByLeague.nhl.state, "error")
    }

    function test_venueAddress() {
        const soccer = JSON.parse(localServer.fixture("globalcalendar/daily-epl")).events[0]
        const match = Espn.parseGame(soccer, "eng.1")
        compare(match.venue, "Elland Road")
        compare(match.venueCity, "Leeds")
        compare(match.venueState, null)
        compare(match.venueCountry, "England")

        const baseball = JSON.parse(localServer.fixture("stats/scheduled")).dates[0].games[0]
        baseball.venue.location = {city: "Detroit", state: "Michigan", stateAbbrev: "MI", country: "USA"}
        const game = Stats.parseGame(baseball)
        compare(game.venueCity, "Detroit")
        compare(game.venueState, "MI")
        compare(game.venueCountry, "USA")
        delete baseball.venue.location.stateAbbrev
        compare(Stats.parseGame(baseball).venueState, "Michigan")
    }

    function test_venueRefresh() {
        const scores = make(["mlb"])
        const raw = JSON.parse(localServer.fixture("mlb/mlb-live"))
        const competition = raw.events[0].competitions[0]
        competition.venue.address = {city: " Los Angeles ", state: "CA", country: "USA"}
        scores.reply(0, JSON.stringify(raw))
        const game = scores.games[0]
        for (const row of [game, Detail.normalizeDetail(game), Spoilers.matchup(game)]) {
            compare(row.venue, "Dodger Stadium")
            compare(row.venueCity, "Los Angeles")
            compare(row.venueState, "CA")
            compare(row.venueCountry, "USA")
        }
        scores.poll(start + 20000)
        competition.venue = {fullName: "London Stadium", address: {city: "London", country: "England"}}
        scores.reply(1, JSON.stringify(raw))
        compare(scores.games[0].id, game.id)
        compare(scores.games[0].venueCity, "London")
        compare(scores.games[0].venueState, null)
        compare(scores.games[0].venueCountry, "England")
        competition.venue.address = {city: ["London"], state: 0, country: " "}
        const invalid = Espn.parseGame(raw.events[0], "mlb")
        compare(invalid.venueCity, null)
        compare(invalid.venueState, null)
        compare(invalid.venueCountry, null)
    }

    function test_correctionAndPartial() {
        const scores = make(["nhl"])
        const raw = JSON.parse(localServer.fixture("nhl/live"))
        raw.games[0].venueLocation = {default: "Boston"}
        scores.reply(0, JSON.stringify(raw))
        compare(scores.games[0].venueCity, "Boston")
        compare(scores.games[0].homeScore, 2)
        compare(scores.statusByLeague.nhl.updatedAt, start)
        scores.poll(start + 19999)
        compare(scores.calls.length, 1)
        scores.poll(start + 20000)
        scores.poll(start + 20000)
        compare(scores.calls.length, 2)
        raw.games[0].homeTeam.score = 1
        delete raw.games[0].venueLocation
        scores.reply(1, JSON.stringify(raw))
        scores.reply(0, localServer.fixture("nhl/live"))
        compare(scores.games[0].homeScore, 1)
        compare(scores.games[0].venueCity, null)
        scores.poll(start + 40000)
        scores.reply(2, localServer.fixture("nhl/mixed"))
        compare(scores.statusByLeague.nhl.state, "stale")
        compare(scores.statusByLeague.nhl.updatedAt, start + 20000)
        compare(scores.games[0].homeScore, 1)
        scores.poll(start + 100000)
        scores.reply(3, '{"games":[]}')
        compare(scores.statusByLeague.nhl.state, "fresh")
        compare(scores.games.length, 0)
    }

    function test_pauseOtherLeagueContinues() {
        const scores = make()
        scores.dateKey = "20260929"
        scores.reply(0, localServer.fixture("nhl/live"))
        scores.reply(1, localServer.fixture("mlb/mlb-live"))
        scores.poll(start + 20000)
        scores.reply(2, JSON.stringify({sportrayTransport: 1, code: "rate-limited",
            status: 429, retryAfterMs: 95000}), 4)
        scores.reply(3, localServer.fixture("mlb/mlb-live"))
        compare(scores.statusByLeague.nhl.state, "paused")
        compare(scores.statusByLeague.nhl.updatedAt, start)
        compare(scores.statusByLeague.nhl.retryAt, start + 115000)
        verify(scores.statusByLeague.nhl.sharedPause)
        compare(scores.statusByLeague.nhl.failures, 1)
        scores.poll(start + 114999, true)
        compare(scores.calls.length, 5)
        compare(scores.calls[4].route.league, "mlb")
        scores.reply(4, localServer.fixture("mlb/mlb-final"))
        compare(scores.games[1].status, "final")
        scores.poll(start + 115000)
        compare(scores.calls.length, 6)
        scores.reply(5, localServer.fixture("nhl/final"))
        compare(scores.statusByLeague.nhl.state, "fresh")
    }

    function test_fallbackAndRecovery() {
        const scores = make(["mlb"])
        scores.dateKey = "20260929"
        scores.reply(0, localServer.fixture("mlb/mlb-live"))
        for (const [index, offset] of [20000, 80000, 200000].entries()) {
            scores.poll(start + offset)
            compare(scores.calls[index + 1].route.provider, "espn")
            scores.reply(index + 1, "bad")
            compare(scores.games[0].id, "mlb:401810002")
        }
        compare(scores.statusByLeague.mlb.nextProvider, "mlb-stats")
        compare(scores.statusByLeague.mlb.lastProvider, "espn")
        compare(scores.statusByLeague.mlb.failures, 3)
        scores.poll(start + 440000)
        compare(scores.calls[4].route.provider, "mlb-stats")
        scores.reply(4, localServer.fixture("stats/live"))
        compare(scores.games[0].awayTeam.id, "mlb:30")
        compare(scores.statusByLeague.mlb.state, "fresh")
        scores.poll(start + 1100000)
        compare(scores.calls[5].route.provider, "espn")
        scores.reply(5, localServer.fixture("mlb/mlb-live"))
        compare(scores.statusByLeague.mlb.provider, "espn")
    }

    function test_keepsLiveWhileBrowsing() {
        const scores = make(["nhl"])
        scores.keepLive = true
        scores.dateKey = "20261001"
        // An already running live read survives the change of date.
        scores.reply(0, localServer.fixture("nhl/live"))
        compare(scores.liveGames[0].status, "live")
        compare(scores.games.length, 0)
        scores.poll(start + 2999)
        compare(scores.calls.length, 1)
        scores.poll(start + 3000)
        compare(scores.calls[1].route.date, "20261001")
        scores.reply(1, localServer.fixture("nhl/scheduled"))
        compare(scores.games[0].status, "scheduled")
        scores.poll(start + 20000)
        // Local midnight passed but the previous slate still has a live game.
        compare(scores.calls[2].route.date, "20260929")
        scores.reply(2, localServer.fixture("nhl/final"))
        compare(scores.liveGames[0].status, "final")
        compare(scores.games[0].status, "scheduled")
        compare(scores.liveStatusByLeague.nhl.date, "20260929")
        scores.poll(start + 23000)
        compare(scores.calls[3].route.date, "20260930")
        scores.reply(3, '{"games":[]}')
        compare(scores.liveGames.length, 0)
        scores.dateKey = ""
        compare(scores.statusByLeague.nhl.date, "20260930")
        compare(scores.statusByLeague.nhl.state, "fresh")
    }

    function test_midnightAndNavigation() {
        const scores = make()
        scores.reply(0, localServer.fixture("nhl/live"))
        scores.reply(1, localServer.fixture("mlb/mlb-final"))
        scores.poll(start + 10000)
        compare(scores.activeDate, "20260930")
        compare(scores.statusByLeague.nhl.date, "20260929")
        compare(scores.statusByLeague.mlb.date, "20260930")
        compare(scores.games.length, 1)
        compare(scores.calls[2].route.date, "20260930")
        scores.dateKey = "20261001"
        scores.reply(2, localServer.fixture("mlb/mlb-final"))
        compare(scores.games.length, 0)
        scores.poll(start + 12999)
        compare(scores.calls.length, 4)
        scores.poll(start + 13000)
        compare(scores.calls.length, 5)
        scores.leagues = ["nhl"]
        scores.reply(4, localServer.fixture("mlb/mlb-live"))
        scores.leagues = ["nhl", "mlb"]
        compare(scores.games.length, 0)
        scores.dateKey = "20260929"
        compare(scores.games.length, 2)
        compare(Dates.addDays("2028-02-28", 1), "2028-02-29")
    }

    function test_overnightReturnFromExplicitDate_data() {
        return [{tag: "browse before midnight", offset: 5000},
                {tag: "browse after midnight", offset: 11000}]
    }

    function test_overnightReturnFromExplicitDate(data) {
        const scores = make(["nhl"])
        scores.reply(0, localServer.fixture("nhl/live"))
        scores.poll(start + data.offset)
        scores.dateKey = "20261001"
        scores.poll(start + 12000)
        compare(scores.calls[1].route.date, "20261001")
        scores.reply(1, localServer.fixture("nhl/scheduled"))
        compare(scores.games[0].status, "scheduled")
        scores.dateKey = ""
        compare(scores.activeDate, "20260930")
        compare(scores.games[0].status, "live")
        scores.poll(start + 20000)
        compare(scores.calls[2].route.date, "20260929")
    }

    function test_overnightFinish() {
        const scores = make(["nhl"])
        scores.reply(0, localServer.fixture("nhl/live"))
        scores.poll(start + 20000)
        compare(scores.calls[1].route.date, "20260929")
        scores.reply(1, localServer.fixture("nhl/final"))
        scores.poll(start + 23000)
        compare(scores.statusByLeague.nhl.date, "20260930")
        compare(scores.calls[2].route.date, "20260930")
        compare(scores.games.length, 0)
    }

    function test_bothProvidersPaused() {
        const scores = make(["mlb"])
        scores.reply(0, localServer.fixture("mlb/mlb-live"))
        scores.mlbHealth = {espn: {consecutiveFailures: 3, lastFailureAtMs: start},
            "mlb-stats": {consecutiveFailures: 3, lastFailureAtMs: start + 3000}}
        scores.poll(start + 899999, true)
        compare(scores.calls.length, 1)
        compare(scores.statusByLeague.mlb.state, "paused")
        compare(scores.statusByLeague.mlb.retryAt, start + 900000)
        compare(scores.games.length, 1)
        scores.poll(start + 900000)
        compare(scores.calls[1].route.provider, "espn")
    }

    function test_localHTTPOutageAndRecovery() {
        const scores = createTemporaryObject(service, this, {
            transport: localHttp, leagues: ["mlb"], dateKey: "20260816"
        })
        const body = localServer.fixture("mlb/mlb-live")
        localServer.enqueue("ok", body)
        scores.enabled = true
        scores.timer.stop() // Advance the poll clock explicitly, leaving HTTP deadlines real.
        tryVerify(() => scores.games.length === 1)
        const live = scores.statusByLeague.mlb
        compare(live.state, "fresh")
        const game = scores.games[0]

        localServer.enqueue("trickle", "")
        scores.poll(live.retryAt)
        scores.poll(live.retryAt, true)
        verify(scores.statusByLeague.mlb.refreshing)
        tryVerify(() => scores.statusByLeague.mlb.state === "stale")
        const stale = scores.statusByLeague.mlb
        compare(stale.errorCode, "timeout")
        compare(stale.updatedAt, live.updatedAt)
        compare(scores.games[0].homeScore, game.homeScore)
        scores.poll(stale.retryAt - 1)
        compare(scores.sequence, 2)

        localServer.enqueue("503", "180")
        scores.poll(stale.retryAt)
        tryVerify(() => scores.statusByLeague.mlb.state === "paused")
        const paused = scores.statusByLeague.mlb
        compare(paused.errorCode, "server")
        compare(paused.updatedAt, live.updatedAt)
        compare(paused.retryAt, scores.nowMs + 180000)
        compare(scores.games[0].id, game.id)
        scores.poll(paused.retryAt - 1, true)
        compare(scores.sequence, 3)

        const update = JSON.parse(body)
        update.events[0].competitions[0].competitors.find(c => c.homeAway === "home").score = "6"
        localServer.enqueue("ok", JSON.stringify(update))
        scores.poll(paused.retryAt)
        tryVerify(() => scores.statusByLeague.mlb.state === "fresh")
        compare(scores.games[0].id, game.id)
        compare(scores.games[0].homeScore, 6)
        compare(scores.statusByLeague.mlb.failures, 0)
        verify(scores.statusByLeague.mlb.updatedAt >= paused.retryAt)
        compare(localServer.paths.length, 4)
    }

    function test_localHTTP() {
        const scores = createTemporaryObject(service, this, {transport: localHttp, dateKey: "20260929"})
        localServer.enqueueHockey(localServer.fixture("nhl/live"))
        localServer.enqueue("ok", localServer.fixture("mlb/mlb-live"))
        scores.enabled = true
        tryVerify(() => scores.games.length === 2)
        compare(localServer.paths.length, 2)
        verify(localServer.paths.includes("/v1/score/2026-09-29"))
        verify(localServer.paths.includes("/apis/site/v2/sports/baseball/mlb/scoreboard?dates=20260929"))
    }
}

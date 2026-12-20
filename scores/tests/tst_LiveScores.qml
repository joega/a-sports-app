import QtQuick
import QtTest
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

    function test_providerFixtures() {
        const scores = createTemporaryObject(service, this)
        compare(scores.teamCatalog.length, 62)
        compare(new Set(scores.teamCatalog.map(t => t.id)).size, 62)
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
        compare(scores.parse("espn", JSON.stringify(mlb)).games[0].broadcasts, ["NESN"])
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

    function test_correctionAndPartial() {
        const scores = make(["nhl"])
        const raw = JSON.parse(localServer.fixture("nhl/live"))
        scores.reply(0, JSON.stringify(raw))
        compare(scores.games[0].homeScore, 2)
        compare(scores.statusByLeague.nhl.updatedAt, start)
        scores.poll(start + 19999)
        compare(scores.calls.length, 1)
        scores.poll(start + 20000)
        scores.poll(start + 20000)
        compare(scores.calls.length, 2)
        raw.games[0].homeTeam.score = 1
        scores.reply(1, JSON.stringify(raw))
        scores.reply(0, localServer.fixture("nhl/live"))
        compare(scores.games[0].homeScore, 1)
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

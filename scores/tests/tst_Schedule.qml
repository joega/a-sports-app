import QtQuick
import QtTest
import "qrc:/scores" as Scores
import "qrc:/scores/model/DateModel.js" as Dates
import "qrc:/scores/model/ScheduleCache.js" as Cache
import "qrc:/scores/model/TransportOutcome.js" as Outcome
import "qrc:/scores/providers/GlobalCalendarProvider.js" as Global
import "qrc:/scores/providers/NhlProvider.js" as Nhl
import "qrc:/scores/providers/EspnProvider.js" as Espn
import "qrc:/scores/providers/MlbStatsProvider.js" as Mlb

TestCase {
    name: "Schedule"
    readonly property double start: new Date(2027, 2, 15, 12).getTime()
    property string disk
    property bool writable
    function readScheduleCache() { return disk }
    function writeScheduleCache(value) {
        if (writable) disk = value
        return writable
    }
    function init() { failOnWarning(/.*/); disk = ""; writable = true }

    Component {
        id: service
        Scores.LiveScores {
            id: scores
            property var calls: []
            jitter: 0
            transport: ({request(route, done) { scores.calls.push({route, done}) }})
            function reply(body, exitCode = 0) {
                calls[calls.length - 1].done({exitCode, body, completedAt: nowMs})
            }
        }
    }
    function make(leagues, live = true, time = start) {
        const scores = createTemporaryObject(service, this, {leagues, scheduleStorage: this})
        scores.roll(time)
        scores.enabled = live
        return scores
    }

    function test_calendarRoutes() {
        const leagues = ["nhl", "mlb", "nfl", "nba", "college-football", "mens-college-basketball", "eng.1", "usa.1"]
        const evidence = JSON.parse(localServer.fixture("globalcalendar/evidence"))
        evidence.sources.forEach((source, index) => {
            const league = leagues[index]
            const day = league === "mlb" ? "2027-04-01" : index >= 6 ? "2026-11-28" : "2026-11-24"
            const request = Global.buildPlan([league], leagues, day).requests[0]
            compare(request.url, source.url)
            verify(localServer.allowed({league, dateKey: day, url: request.url, host: Outcome.origin(request.url)}))
            const body = localServer.fixture("globalcalendar/" + source.name)
            const parsers = {parseNhl: Nhl.parseScoreResponse, parseMlb: Mlb.parseScoreResponse,
                parseEspn: Espn.parseScoreboardResponse}
            const result = Global.parseResponse(request, body, parsers)
            verify(result.accepted && !result.complete, league + " " + result.reason)
            verify(result.entries.every(entry => entry.dateKey === day))
            verify(!Global.parseResponse(request, "{", parsers).accepted)
        })
    }

    function test_restartAndBadDisk() {
        const scores = make(["mlb"])
        verify(scores.schedule.load("mlb:10"))
        scores.browse.advance()
        verify(localServer.allowed(scores.calls[0].route))
        scores.reply(localServer.fixture("upcoming/mlb-nyy-march-window"))
        const state = scores.schedule.table("mlb:10")
        compare(state.coveredDays, 35)
        verify(state.games.length > 0)
        const saved = disk
        verify(saved.length > 0)
        const restart = make(["mlb"], true, start + 2000)
        const restored = restart.schedule.table("mlb:10")
        compare(restored.games.map(game => game.id), state.games.map(game => game.id))
        compare(restored.lastSuccessAt, state.lastSuccessAt)
        compare(restored.coveredDays, 35)
        verify(!restart.schedule.load("mlb:10"))
        compare(restart.browse.pending.length, 0)
        const tomorrow = make(["mlb"], true, start + 86400000)
        const overlap = tomorrow.schedule.table("mlb:10")
        verify(overlap.stale && overlap.partial && overlap.games.length > 0)
        verify(overlap.games.every(game => game.dateKey >= overlap.startDate && game.dateKey <= overlap.endDate))
        verify(tomorrow.schedule.load("mlb:10"))
        tomorrow.schedule.cancel()
        restart.roll(start + 16 * 60000)
        verify(restart.schedule.table("mlb:10").stale)
        verify(restart.schedule.load("mlb:10"))
        restart.browse.advance()
        restart.reply("invalid")
        compare(restart.schedule.table("mlb:10").lastSuccessAt, state.lastSuccessAt)
        verify(restart.schedule.table("mlb:10").partial)
        const tampered = JSON.parse(saved)
        tampered.rows[0].games[0].dateKey = "2021-01-01"
        for (const value of ["{", JSON.stringify(tampered), '{"version":1,"rows":[null]}']) {
            disk = value
            verify(!make(["mlb"]).schedule.table("mlb:10").hasData)
        }
        compare(Object.keys(Cache.restore(saved, start + Cache.MAX_AGE + 1, scores.teamCatalog, ["mlb"])).length, 0)
    }

    function test_favoritesAndPaging() {
        const scores = make(["nhl"], false)
        const fixture = {id: "nhl:1", league: "nhl", homeTeam: {id: "nhl:6"}, awayTeam: {id: "nhl:54"},
            status: "scheduled", startTime: new Date(start).toISOString()}
        scores.scheduleFixtures = {"nhl:6": [fixture], "nhl:54": [Object.assign({}, fixture, {status: "final"})]}
        const service = scores.schedule
        const ids = ["nhl:6", "nhl:54", "nhl:6", "mlb:10"]
        verify(service.load(ids))
        const result = service.table(ids)
        compare(result.games.length, 1)
        compare(result.games[0].status, "final")
        compare(result.startDate, "2027-03-01")
        compare(result.endDate, "2027-04-04")
        compare(result.coveredDays, 0)
        compare(service.table(ids, -1).endDate, "2027-02-28")
        compare(service.table(ids, 1).startDate, "2027-04-05")
        verify(service.load(ids, false, 1))
        compare(service.table(ids, 1).games.length, 0)
        verify(!service.load(ids, false, 53))
        compare(service.table("mlb:10").games.length, 0)
        compare(scores.calls.length, 0)
        compare(disk, "")
    }

    function test_sharePendingDay() {
        const scores = make(["nfl"])
        scores.dateKey = "20261124"
        scores.poll(start)
        verify(scores.schedule.loadDay("2026-11-24"))
        compare(scores.browse.pending[0].route.url, scores.calls[0].route.url)
        scores.reply(localServer.fixture("globalcalendar/daily-nfl"))
        scores.poll(start + 3000)
        compare(scores.calls.length, 1)
        verify(!scores.schedule.day("2026-11-24").loading)
        verify(scores.schedule.day("2026-11-24").hasData)
    }

    function test_reuseActiveDay() {
        const scores = make(["nhl"])
        const date = scores.today
        scores.publish("nhl", {games: [{id: "nhl:1", league: "nhl", status: "live",
            startTime: new Date(start).toISOString()}], errors: []}, "", "nhl")
        const result = scores.schedule.day(date)
        compare(result.games.length, 1)
        compare(result.games[0].dateKey, date)
        verify(result.partial)
        verify(!scores.schedule.loadDay(date))
        compare(scores.browse.pending.length, 0)
        verify(!scores.games[0].dateKey)
        scores.roll(start + 60000)
        verify(scores.schedule.day(date).canRefresh)
        scores.roll(start + 900000)
        verify(scores.schedule.day(date).stale)
        scores.schedule.masked = true
        compare(scores.schedule.day(date).games.length, 0)
    }

    function test_monthEdges() {
        const plan = {leagueId: "nhl", startDate: "2028-02-27", endDate: "2028-03-03"}
        compare(Cache.covered(plan, ["2028-02"]), ["2028-02-27", "2028-02-28"])
        compare(Cache.covered(plan, ["2028-03"]), ["2028-03-02", "2028-03-03"])
        compare(Cache.covered(plan, ["2028-02", "2028-03"]).length, 6)
    }

    function test_dayAndProtection() {
        const scores = make(["nfl", "nhl"])
        const service = scores.schedule
        const date = "2026-11-24"
        verify(!service.loadDay("2026-02-29"))
        verify(!service.loadDay(date, false, ["nba"]))
        verify(service.loadDay(date, false, ["nfl"]))
        compare(scores.browse.pending.length, 1)
        scores.browse.advance()
        verify(localServer.allowed(scores.calls[0].route))
        writable = false
        scores.reply(localServer.fixture("globalcalendar/daily-nfl"))
        const result = service.day(date, ["nfl"])
        verify(result.hasData && result.partial && service.saveFailed)
        compare(result.coverage[date], "partial")
        compare(service.day("2026-11-25").coverage["2026-11-25"], "unknown")
        verify(service.loadDay(date, false, ["nhl"]))
        service.masked = true
        compare(scores.browse.pending.length, 0)
        verify(!service.loadDay(date, true))
        verify(!service.day(date).hasData)
        service.masked = false
        verify(service.load(["nhl:6", "nhl:54"]))
        compare(scores.browse.pending.length, 1)
        scores.browse.advance()
        service.masked = true
        scores.reply(localServer.fixture("upcoming/nhl-vgk-2026-11"))
        compare(scores.browse.pending.length, 0)
        compare(scores.games.length, 0)
    }

    function test_sharedPause() {
        const scores = make(["nba", "nfl", "nhl"])
        const service = scores.schedule
        verify(service.loadDay("2026-11-24"))
        scores.browse.advance()
        scores.reply(JSON.stringify({sportrayTransport: 1, code: "rate-limited", status: 429, retryAfterMs: 95000}), 4)
        compare(scores.browse.pending.length, 1)
        compare(scores.browse.pending[0].route.league, "nhl")
        verify(!service.load("nba:2", true))
        verify(!service.loadDay("2026-11-25", true, ["nfl"]))
        verify(service.load("nhl:6"))
        scores.leagues = ["nba"]
        compare(scores.browse.pending.length, 0)
        verify(!service.load("nhl:6"))
    }
}

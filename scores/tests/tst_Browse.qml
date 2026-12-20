import QtQuick
import QtTest
import "qrc:/scores" as Scores
import "qrc:/scores/model/DateModel.js" as Dates
import "qrc:/scores/model/TransportOutcome.js" as Outcome
import "qrc:/scores/providers/UpcomingScheduleProvider.js" as Provider
import "qrc:/scores/providers/NhlProvider.js" as Nhl
import "qrc:/scores/providers/EspnProvider.js" as Espn
import "qrc:/scores/providers/MlbStatsProvider.js" as Mlb

TestCase {
    name: "Browse"
    readonly property double start: new Date(2027, 2, 15, 12).getTime()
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

    function init() { failOnWarning(/.*/) }

    function make(leagues, live = true) {
        const scores = createTemporaryObject(service, this, {leagues})
        scores.roll(start)
        if (live) {
            scores.enabled = true
            scores.poll(start)
        }
        return scores
    }

    function test_standingsFixtures() {
        const ids = ["nhl", "nba", "nfl", "mlb", "eng.1", "usa.1"]
        const scores = make(ids.concat(["college-football", "mens-college-basketball"]), false)
        const service = scores.standings
        compare(service.leagues, ids)
        for (const id of ids) {
            const url = service.urlFor(id)
            const route = {league: id, kind: "standings", dateKey: scores.today, host: Outcome.origin(url), url}
            verify(localServer.allowed(route), url)
            verify(!localServer.allowed(Object.assign({}, route, {url: url + "?x=1"})))
            scores.standingsFixtures = {[id]: localServer.fixture("standings/" + id)}
            verify(service.load(id))
            const table = service.table(id)
            verify(table.rows.length > 0, id)
            verify(table.groups[0].rows[0].team.id.startsWith(id + ":"))
            verify(!table.loading && !table.canRefresh)
        }
        verify(!service.load("college-football"))
        service.masked = true
        compare(service.table("nhl").rows.length, 0)
        verify(!service.load("nba"))
        compare(scores.calls.length, 0)
    }

    function test_standingsRefresh() {
        const scores = make(["nba"])
        const service = scores.standings
        verify(service.load("nba"))
        scores.reply(0, localServer.fixture("espn/nba-live"))
        scores.poll(start + 2999)
        compare(scores.calls.length, 1)
        scores.poll(start + 3000)
        compare(scores.calls[1].route.kind, "standings")
        const body = localServer.fixture("standings/nba")
        scores.reply(1, body)
        const first = service.table("nba")
        verify(first.hasData && !first.stale)
        verify(!service.load("nba", true))
        scores.poll(start + 63000)
        verify(service.load("nba", true))
        scores.reply(2, localServer.fixture("espn/nba-live"))
        scores.poll(start + 66000)
        const partial = JSON.parse(body)
        partial.children[0].standings.entries[0] = {}
        scores.reply(3, JSON.stringify(partial))
        const second = service.table("nba")
        verify(second.stale)
        compare(second.errorCode, "partial-data")
        compare(second.lastSuccessAt, first.lastSuccessAt)
        compare(second.rows.length, first.rows.length)
        compare(scores.games.length, 1)
    }

    function test_pauseAndCancel() {
        const scores = make(["nba"])
        scores.reply(0, '{"events":[]}')
        verify(scores.standings.load("nba"))
        scores.poll(start + 3000)
        scores.standings.masked = true
        scores.reply(1, JSON.stringify({sportrayTransport: 1, code: "rate-limited",
            status: 429, retryAfterMs: 95000}), 4)
        scores.standings.masked = false
        verify(!scores.standings.load("nba", true))
        compare(scores.statusByLeague.nba.state, "paused")
        scores.poll(start + 97999, true)
        compare(scores.calls.length, 2)
        scores.poll(start + 98000, true)
        compare(scores.calls.length, 3)
        verify(!scores.standings.table("nba").hasData)
    }

    function test_schedules_data() {
        return [
            ["nhl:54", "nhl-vgk-2026-11", "2026-11-01", "nhl-month"],
            ["mlb:10", "mlb-nyy-march-window", "2027-03-01", "mlb-range"],
            ["nba:2", "nba-bos-2027-regular", "2026-11-01", "espn-season"],
            ["nfl:2", "nfl-buf-2026-regular", "2026-09-01", "espn-season"],
            ["college-football:130", "cfb-mich-2026-regular", "2026-09-01", "espn-season"],
            ["mens-college-basketball:26", "ncaab-ucla-2027-regular", "2026-11-01", "espn-season"],
            ["eng.1:360", "epl-man-2026-fixture", "2026-11-15", "espn-fixture"],
            ["usa.1:9723", "mls-results-2026", "2026-11-01", "espn-results"]
        ].map(([tag, file, date, kind]) => ({tag, file, date, kind}))
    }

    function test_schedules(data) {
        const id = data.tag
        const scores = make([id.split(":")[0]], false)
        const plan = Provider.buildPlan(id, data.date, Dates.addDays(data.date, 34),
            scores.teamCatalog, Mlb.TEAM_IDS_BY_STATS_ID)
        verify(plan.requests.length > 0)
        for (const request of plan.requests) {
            const route = Object.assign({}, request, {host: Outcome.origin(request.url),
                league: plan.leagueId, dateKey: data.date})
            verify(localServer.allowed(route), request.url)
            verify(!localServer.allowed(Object.assign({}, route, {url: route.url + "#x"})))
            verify(!localServer.allowed(Object.assign({}, route, {endDate: Dates.addDays(data.date, 35)})))
        }
        const request = plan.requests.find(req => req.kind === data.kind
            && (!req.monthKey || req.monthKey === "2026-11"))
        const parsers = {parseNhl: Nhl.parseScheduleResponse, parseEspn: Espn.parseScoreboardResponse,
            parseMlb: Mlb.parseScoreResponse}
        const parsed = Provider.parseResponse(request, localServer.fixture("upcoming/" + data.file), parsers)
        verify(parsed.accepted && parsed.entries.length > 0, parsed.reason)
        if (id === "mens-college-basketball:26")
            verify(!Provider.parseResponse(request, localServer.fixture("upcoming/ncaab-mich-2027-regular"), parsers).accepted)
        scores.roll(Dates.parseDateKey(Dates.addDays(data.date, 14)).getTime())
        scores.scheduleFixtures = {[id]: parsed.entries.map(entry =>
            Object.assign({}, entry.game, {dateKey: entry.dateKey, timeKnown: entry.timeKnown}))}
        verify(scores.schedule.load(id))
        compare(scores.schedule.table(id).games.length, parsed.entries.length)
        compare(scores.calls.length, 0)
    }

    function test_liveSchedule() {
        const scores = make(["mlb"])
        const team = scores.teamCatalog.find(t => t.id === "mlb:10")
        verify(scores.schedule.load(team))
        scores.poll(start)
        compare(scores.calls[1].route.kind, "mlb-range")
        scores.reply(1, localServer.fixture("upcoming/mlb-nyy-march-window"))
        const state = scores.schedule.table(team)
        verify(state.hasData && !state.partial && !state.loading, state.message)
        verify(state.games.length > 0)
        verify(state.games.some(game => !game.timeKnown))
        compare(scores.games.length, 0)
        scores.roll(start + 61000)
        verify(scores.schedule.load(team, true))
        scores.poll(start + 61000)
        scores.reply(2, "invalid")
        verify(scores.schedule.table(team).stale)
        compare(scores.schedule.table(team).lastSuccessAt, state.lastSuccessAt)
        scores.schedule.masked = true
        compare(scores.schedule.table(team).games.length, 0)
        verify(!scores.schedule.load(team))
    }
}

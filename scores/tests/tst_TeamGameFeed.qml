import QtQuick
import QtTest
import "qrc:/scores" as Scores
import "../../ui/TeamPlans.js" as Plans

TestCase {
    name: "TeamGameFeed"
    readonly property double start: new Date(2026, 8, 29, 12).getTime()
    Component {
        id: service
        Scores.LiveScores {
            id: scores
            property var calls: []
            jitter: 0
            transport: ({
                request(route, done) { scores.calls.push({route, done}) }
            })
            function reply(index, body, exitCode = 0) {
                calls[index].done({body, exitCode, completedAt: nowMs})
            }
        }
    }

    function make(league = "nhl") {
        failOnWarning(/.*/)
        const s = createTemporaryObject(service, this, {leagues: [league]})
        s.enabled = true
        s.poll(start)
        return s
    }

    function test_demandAndNavigation() {
        const s = make()
        s.reply(0, localServer.fixture("nhl/live"))
        s.recordTeams = ["nhl:9999", "mlb:2"]
        s.poll(start + 3000)
        compare(s.calls.length, 1)
        compare(s.teamFeed.slates, {})
        s.schedule.masked = true
        s.recordTeams = ["nhl:3", "nhl:6", "nhl:3"]
        s.poll(start + 3000)
        compare(s.teamFeed.slates.nhl.map(row => row.day), [
            "20260929", "20260930", "20261001", "20261002", "20261003", "20261004", "20261005"])
        compare(s.teamFeed.slates.nhl[0].games[0].awayScore, 3)
        compare(s.calls[1].route.date, "20260930")
        s.dateKey = "20260927"
        const tomorrow = JSON.parse(localServer.fixture("nhl/scheduled"))
        tomorrow.games[0].gameDate = "2026-09-30"
        s.reply(1, JSON.stringify(tomorrow))
        verify(s.teamFeed.slates.nhl[1].fresh)
        compare(s.games, [])
        compare(s.liveGames[0].status, "live")
        s.poll(start + 5999)
        compare(s.calls.length, 2)
        s.poll(start + 6000)
        compare(s.calls[2].route.date, "20260927")
        s.reply(2, '{"games":[]}')
        s.poll(start + 9000)
        compare(s.calls[3].route.date, "20261001")
        s.recordTeams = []
        s.reply(3, localServer.fixture("nhl/live"))
        compare(s.teamFeed.slates, {})
        verify(!s.cache["nhl:20261001"])
        compare(s.dateKey, "20260927")
    }

    function test_partialAndExpiry() {
        const s = make()
        s.recordTeams = ["nhl:3"]
        const partial = JSON.parse(localServer.fixture("nhl/scheduled"))
        partial.games.push({})
        s.reply(0, JSON.stringify(partial))
        verify(!s.teamFeed.slates.nhl[0].fresh)
        s.poll(start + 3000)
        s.reply(1, '{"games":[]}')
        verify(s.teamFeed.slates.nhl[1].fresh)
        s.poll(start + 6000)
        s.reply(2, '{"currentDate":"2026-09-15","games":[]}')
        verify(!s.teamFeed.slates.nhl[2].fresh)
        for (let i = 3; i < 7; ++i) {
            s.poll(start + i * 3000)
            s.reply(i, '{"games":[]}')
        }
        s.poll(start + 60000)
        s.reply(7, localServer.fixture("nhl/scheduled"))
        verify(s.teamFeed.slates.nhl[0].fresh)
        s.poll(start + 903000)
        verify(!s.teamFeed.slates.nhl[1].fresh)
        compare(s.calls[8].route.date, "20260930")
        s.reply(8, "", 4)
        verify(!s.teamFeed.slates.nhl[1].fresh)
    }

    function test_weekBoundaryAndLivePriority() {
        const s = make()
        s.recordTeams = ["nhl:3", "nhl:6"]
        s.reply(0, localServer.fixture("nhl/live"))
        s.poll(start + 20000)
        compare(s.calls[1].route.date, "20260929")
        s.reply(1, '{"games":[]}')
        for (let offset = 1; offset <= 6; ++offset) {
            const time = start + 20000 + offset * 3000
            s.poll(time - 1)
            compare(s.calls.length, offset + 1)
            s.poll(time)
            compare(s.calls[offset + 1].route.date, s.teamFeed.days.nhl[offset])
            if (offset < 6)
                s.reply(offset + 1, '{"games":[]}')
        }
        const last = JSON.parse(localServer.fixture("nhl/scheduled"))
        const game = last.games[0]
        game.gameDate = "2026-10-05"
        game.startTimeUTC = new Date(2026, 9, 5, 23, 59).toISOString()
        last.games.push(Object.assign({}, game, {id:game.id + 1,
            startTimeUTC:new Date(2026, 9, 6).toISOString()}))
        s.reply(7, JSON.stringify(last))
        const project = () => Plans.project(s.teamFeed.slates, s.recordTeams)
        compare(project().games.map(g => g.start), [Date.parse(game.startTimeUTC)])
        compare(project().demand.length, 1)
        s.poll(start + 41000)
        compare(s.calls.length, 8)
        s.roll(start + 938000)
        compare(project().games, [])
    }

    function test_civilWeek() {
        const s = make()
        s.recordTeams = ["nhl:3"]
        for (const [month, day] of [[2, 6], [9, 30], [11, 29]]) {
            s.roll(new Date(2026, month, day, 23, 45).getTime())
            compare(s.teamFeed.until, new Date(2026, month, day + 7).getTime())
            compare(s.teamFeed.days.nhl, [0,1,2,3,4,5,6].map(i =>
                Qt.formatDate(new Date(2026, month, day + i), "yyyyMMdd")))
        }
    }

    function test_overnight() {
        const s = make()
        s.recordTeams = ["nhl:3"]
        s.reply(0, localServer.fixture("nhl/live"))
        s.roll(new Date(2026, 8, 30, 0, 0, 5).getTime())
        compare(s.teamFeed.slates.nhl.map(row => row.day), [
            "20260930", "20261001", "20261002", "20261003", "20261004", "20261005", "20261006", "20260929"])
        s.leagues = []
        compare(s.teamFeed.slates, {})
    }

    function test_collegeAndTentativeTimes() {
        const s = make("college-football")
        s.recordTeams = ["college-football:0", "college-football:032", "college-football:abc"]
        compare(s.teamFeed.slates, {})
        s.recordTeams = ["college-football:99999"]
        compare(s.teamFeed.slates["college-football"].length, 7)
        const hockey = JSON.parse(localServer.fixture("nhl/scheduled"))
        hockey.games[0].gameScheduleState = "TBD"
        compare(s.parse("nhl", JSON.stringify(hockey)).games[0].timeKnown, false)
        const espn = JSON.parse(localServer.fixture("mlb/mlb-scheduled"))
        espn.events[0].competitions[0].timeValid = false
        compare(s.parse("espn", JSON.stringify(espn)).games[0].timeKnown, false)
        const stats = JSON.parse(localServer.fixture("stats/live"))
        stats.dates[0].games[0].status.startTimeTBD = true
        compare(s.parse("mlb-stats", JSON.stringify(stats)).games[0].timeKnown, false)
    }

    function test_hydration() {
        const s = make("mlb")
        s.recordTeams = ["mlb:2"]
        s.reply(0, '{"events":[]}')
        s.poll(start + 3000)
        compare(s.calls.length, 2)
        s.reply(1, localServer.fixture("mlb/mlb-scheduled"))
        s.poll(start + 4000)
        compare(s.calls[2].route.kind, "mlb-radio")
        compare(s.calls[2].route.dateKey, "2026-09-30")
        compare(s.radioDay, "")
        s.dateKey = "20260930"
        s.requestRadio(s.dateKey)
        compare(s.browse.pending.length, 0)
        const body = JSON.parse(localServer.fixture("stats/live"))
        body.dates[0].date = "2026-09-30"
        const game = body.dates[0].games[0]
        game.teams.home.team.id = 111
        game.teams.away.team.id = 147
        game.gameDate = s.games[0].startTime
        s.reply(2, JSON.stringify(body))
        const row = s.teamFeed.slates.mlb[1].radio[0]
        compare(row.id, "mlb:824233")
        compare(row.a, "mlb:10")
        compare(row.b, "mlb:2")
        compare(row.start, Date.parse(game.gameDate))
        compare(s.mlbRadio, [row])
        s.dateKey = ""
        compare(s.mlbRadio, [])
        compare(s.teamFeed.slates.mlb[1].radio, [row])
        s.leagues = []
        compare(s.teamFeed.slates, {})
        compare(s.radioCache, {})
    }
}

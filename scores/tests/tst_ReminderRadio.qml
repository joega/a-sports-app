import QtQuick
import QtTest
import "qrc:/scores" as Scores
import "../../ui" as UI

TestCase {
    name: "ReminderRadio"

    Component {
        id: harness
        QtObject {
            id: app
            property bool liveMode: true
            property bool visible: false
            property var gameAlerts: QtObject { property var upcomingIds: [] }
            property var radio: UI.GameRadio { owner: app }
            property var catalog: QtObject {
                property string dateKey: "20261212"
                property var liveGames: ({
                    "nhl:1": {id: "nhl:1", league: "NHL", gameDay: "20261213", status: "scheduled",
                              a: "nhl:29", b: "nhl:3", start: Date.UTC(2026, 11, 13, 23)},
                    "mlb:2": {id: "mlb:2", league: "MLB", gameDay: "20261213", status: "scheduled",
                              a: "mlb:10", b: "mlb:2", start: Date.UTC(2026, 11, 13, 23)}
                })
                readonly property var games: dateKey ? {} : liveGames
                property var favoriteTeams: []
                property var stationIds: ["wbz-fm", "weei-fm", "wfan"]
                property var stations: ({})
                property var teams: ({})
                property var source: Scores.LiveScores {
                    id: feed
                    keepLive: true
                    nowMs: new Date(2026, 11, 13, 12).getTime()
                    dateKey: app.catalog?.dateKey ?? ""
                    clubDemand: app.radio?.clubDemand ?? []
                    reminderRadioDay: app.radio?.reminderDay ?? ""
                    property var calls: []
                    transport: ({
                        request(route, done) { feed.calls.push({route, done}) }
                    })
                }
            }
        }
    }

    function make() {
        failOnWarning(/.*/)
        const host = createTemporaryObject(harness, this)
        verify(!!host)
        const feed = host.catalog.source
        feed.enabled = true
        feed.poll(feed.nowMs)
        compare(feed.browse.pending.length, 0)
        compare(feed.browse.active, null)
        return host
    }

    function test_focusedClubDemand() {
        const host = make()
        const feed = host.catalog.source
        host.gameAlerts.upcomingIds = ["nhl:1"]
        compare(Object.keys(feed.clubs.pending).sort(), ["nhl:29", "nhl:3"])
        compare(feed.liveRadioDay, "")
        compare(feed.dateKey, "20261212")
        host.gameAlerts.upcomingIds = []
        compare(feed.browse.pending.length, 0)
        compare(feed.clubs.pending, {})
    }

    function test_liveSlateConflict() {
        const host = make()
        const game = host.catalog.liveGames["mlb:2"]
        compare(host.radio.reminderFeeds(game.id).map(f => f.station), ["weei-fm", "wfan"])
        host.catalog.liveGames = Object.assign({}, host.catalog.liveGames, {
            "nba:3": {id: "nba:3", league: "NBA", a: "nba:17", b: "nba:1", start: game.start}
        })
        compare(host.radio.reminderFeeds(game.id).map(f => f.station), ["weei-fm"])
        host.radio.teamStations = {[game.a]: "wbz-fm"}
        compare(host.radio.reminderFeeds(game.id)[0].station, "wbz-fm")
    }

    function test_withdrawnReminder() {
        const host = make()
        const feed = host.catalog.source
        host.gameAlerts.upcomingIds = ["mlb:2"]
        feed.poll(feed.nowMs)
        const job = feed.calls.find(job => job.route.kind === "mlb-radio")
        verify(!!job)
        host.gameAlerts.upcomingIds = []
        feed.poll(feed.nowMs)
        compare(feed.radioPending, {})
        job.done({exitCode:4, body:"", completedAt:feed.nowMs})
        compare(feed.radioCache, {})
    }

    function test_sharedBaseballListings() {
        const host = make()
        const feed = host.catalog.source
        host.gameAlerts.upcomingIds = ["mlb:2"]
        feed.poll(feed.nowMs)
        compare(feed.radioDay, "")
        compare(feed.clubs.pending, {})
        const jobs = feed.calls.filter(job => job.route.kind === "mlb-radio")
        compare(jobs.length, 1)
        compare(jobs[0].route.dateKey, "2026-12-13")
        const body = JSON.parse(localServer.fixture("stats/live"))
        body.dates[0].date = "2026-12-13"
        const game = body.dates[0].games[0]
        game.gameDate = new Date(host.catalog.liveGames["mlb:2"].start).toISOString()
        game.teams.home.team.id = 111
        game.teams.away.team.id = 147
        game.broadcasts = [{type:"FM", homeAway:"home", callSign:"WBZ-FM"}]
        jobs[0].done({exitCode:0, body:JSON.stringify(body), completedAt:feed.nowMs})
        compare(feed.mlbRadio, [])
        compare(host.radio.reminderFeeds("mlb:2")[0].station, "wbz-fm")
        compare(host.radio.report("mlb:2").feeds, [])
        host.radio.overrides = {"mlb:2": "wfan"}
        const saved = host.radio.reminderFeeds("mlb:2")
        compare(saved.length, 1)
        compare(saved[0].station, "wfan")
        compare(saved[0].reason, "Saved for this game")
        verify(saved[0].note.includes("regional"))
        host.radio.overrides = {}
        host.catalog.dateKey = ""
        compare(host.radio.report("mlb:2").feeds[0].station, "wbz-fm")
        feed.requestRadio("20261213")
        host.gameAlerts.upcomingIds = []
        feed.poll(feed.nowMs)
        compare(feed.browse.pending.length, 0)
        compare(feed.mlbRadio.length, 1)
        compare(feed.calls.filter(job => job.route.kind === "mlb-radio").length, 1)
    }
}

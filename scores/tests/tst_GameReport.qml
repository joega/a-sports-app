import QtQuick
import QtTest
import "qrc:/scores" as Scores
import "qrc:/scores/model/TransportOutcome.js" as Outcome

TestCase {
    name: "GameReport"
    Component {
        id: harness
        Scores.LiveScores {
            id: feed
            property var calls: []
            property var panel: Scores.GameReport {
                scores: feed
                day: "20261222"
                game: null
                section: "overview"
            }
            transport: ({
                request(route, done) {
                    if (route.kind?.startsWith("game-"))
                        feed.calls.push({route, done})
                }
            })
            function reply(index, body, exitCode = 0) {
                calls[index].done({exitCode, body:JSON.stringify(body), completedAt:nowMs})
            }
        }
    }
    function match(league, status = "live", provider = "espn") {
        return {league, id:league + ":101", providerGameId:"101", status, venueProvider:provider,
            awayTeam:{providerTeamId:"2"}, homeTeam:{providerTeamId:"3"}}
    }
    function make() {
        failOnWarning(/.*/)
        const s = createTemporaryObject(harness, this, {leagues:["nhl","nba","mlb"]})
        s.panel.game = match("nhl")
        s.ready = false // The test drives the browse queue without scoreboard traffic.
        s.enabled = true
        s.timer.stop()
        s.pending = {}
        return s
    }
    function test_allowlist() {
        const p = make().panel
        for (const league of ["nfl","college-football","nba","mens-college-basketball","eng.1","usa.1","mlb","nhl","stats"]) {
            const g = league === "stats" ? match("mlb", "final", "mlb-stats") : match(league)
            for (const kind of ["box", "plays"]) {
                const route = p.routeFor(g, kind)
                route.host = Outcome.origin(route.url)
                verify(localServer.allowed(route), route.url)
                for (const change of [{league:"fake"}, {teamId:"nhl:3"}, {host:"example.org"}, {url:route.url+"#other"},
                    {kind:"other"}, {providerGameId:"102"}, {providerGameId:"../"}, {dateKey:"2026-02-30"}])
                    verify(!localServer.allowed(Object.assign({}, route, change)), JSON.stringify(change))
            }
        }
    }
    function test_tabsAndProtection() {
        const s = make(), p = s.panel
        verify(p.eligible)
        compare(s.browse.pending.length, 0)
        p.section = "players"
        tryCompare(p, "loading", true)
        s.browse.advance()
        compare(s.calls.length, 1)
        s.reply(0, {id:101, awayTeam:{id:2,sog:5},homeTeam:{id:3,sog:6}})
        compare(p.data.stats[0].home, "6")
        p.section = "stats"
        p.load(false)
        verify(!p.loading)
        p.section = "plays"
        verify(!p.data)
        tryCompare(p, "loading", true)
        s.browse.advance()
        compare(s.calls.length, 1) // wait for host spacing
        s.nowMs += 4000
        s.browse.advance()
        compare(s.calls.length, 2)
        p.game = null
        verify(!p.eligible && !p.data && !p.loading)
        s.reply(1, {id:101,awayTeam:{id:2},homeTeam:{id:3},plays:[{typeDescKey:"goal",periodDescriptor:{number:1}}]})
        compare(p.cache, {})
        p.game = match("nhl", "scheduled")
        verify(!p.eligible)
        p.game = match("nhl", "final")
        tryCompare(p, "loading", true)
        p.section = "overview"
        compare(s.browse.pending.length, 0)
    }
    function test_refreshAndStale() {
        const s = make(), p = s.panel
        p.section = "stats"
        p.load(false)
        s.browse.advance()
        s.reply(0, {id:101, awayTeam:{id:2,sog:5},homeTeam:{id:3,sog:6}})
        const last = p.entry.updated
        s.nowMs += 59000
        p.load(false)
        verify(!p.loading)
        s.nowMs += 1000
        p.load(false)
        s.browse.advance()
        s.reply(1, {id:999})
        verify(p.failed && !p.canRefresh)
        compare(p.entry.updated, last)
        compare(p.data.stats[0].away, "5")
        s.nowMs += 11000
        p.load(true)
        s.browse.advance()
        s.reply(2, {id:101,awayTeam:{id:2,sog:9},homeTeam:{id:3,sog:10}})
        compare(p.data.stats[0].away, "9")
        verify(!p.failed)
        p.game = match("nhl", "final")
        verify(!p.data)
        tryCompare(p, "loading", true)
        s.nowMs += 4000
        s.browse.advance()
        s.reply(3, {id:101,awayTeam:{id:2,sog:11},homeTeam:{id:3,sog:10}})
        s.nowMs += 100000
        p.load(false)
        verify(!p.loading)
        compare(p.data.stats[0].away, "11")
    }
}

import QtQuick
import QtTest
import "qrc:/scores" as Scores
import "qrc:/scores/model/TransportOutcome.js" as Outcome
import "../../ui/BroadcastStations.js" as Radio
import "fixtures/NhlRadio.js" as Hockey
import "fixtures/GameRadio.js" as Football

TestCase {
    name: "RadioRefresh"
    readonly property var ice: ({id:"nhl:2026020528", league:"NHL", gameDay:"20261213",
        a:"nhl:29", b:"nhl:3", start:Date.UTC(2026,11,13,23)})
    readonly property var nfl: ({id:"nfl:100", league:"NFL", gameDay:"20270103",
        a:"nfl:19", b:"nfl:6", start:Date.UTC(2027,0,4,1,20)})
    readonly property var available: ["espn-new-york", "wbns-fm", "wfan", "krld-fm", "wbz-fm"]

    Component {
        id: service
        Scores.LiveScores {
            id: feed
            property var jobs: []
            transport: ({
                request(route, done) {
                    if (route.kind === "club-radio") feed.jobs.push({route, done})
                }
            })
            function reply(index, body, exitCode = 0) {
                jobs[index].done({body, exitCode, completedAt:nowMs})
            }
        }
    }

    function make(game) {
        failOnWarning(/.*/)
        const s = createTemporaryObject(service, this, {dateKey:game.gameDay, leagues:[game.league.toLowerCase()]})
        s.enabled = true
        compare(s.jobs.length, 0)
        s.clubDemand = [game]
        s.poll(s.nowMs)
        return s
    }

    function test_routes() {
        const s = make(nfl)
        s.leagues = ["nhl", "nfl"]
        const games = [Object.assign({}, ice, {gameDay:nfl.gameDay})]
        for (const id of [3, 5, 6, 16, 17, 19, 20, 21, 23, 25, 26, 27])
            games.push(Object.assign({}, nfl, {a:"nfl:" + id, b:"nfl:1"}))
        const routes = Object.values(s.clubs.sources(games))
        compare(routes.length, 14)
        for (const route of routes) {
            route.host = Outcome.origin(route.url)
            verify(localServer.allowed(route), route.url)
            for (const change of [{league:"mlb"}, {teamId:"nfl:1"}, {host:"example.com"},
                                  {url:route.url + "?other"}, {kind:""}, {dateKey:"2026-02-30"}])
                verify(!localServer.allowed(Object.assign({}, route, change)))
        }
    }

    function test_sharedHostAndExpiry() {
        const s = make(ice)
        const t = s.nowMs
        compare(s.jobs.length, 1)
        compare(s.jobs[0].route.teamId, ice.a)
        s.reply(0, Hockey.cbj)
        s.poll(t + 2999)
        compare(s.jobs.length, 1)
        s.poll(t + 3000)
        s.reply(1, Hockey.nyr)
        const rows = s.clubs.matches([ice])
        compare(rows.length, 2)
        compare(Radio.choices(ice, [ice], rows, available, [], {}, ""), [
            {station:"espn-new-york", side:"home", reason:"Club schedule"},
            {station:"wbns-fm", side:"away", reason:"Club schedule"}])
        s.clubDemand = []
        s.clubDemand = [ice]
        s.poll(t + 899999)
        compare(s.jobs.length, 2)
        s.poll(t + 900000)
        compare(s.jobs.length, 3)
        compare(s.clubs.matches([ice]).length, 1)
        s.reply(2, "<html>unrecognized</html>")
        s.clubDemand = []
        s.poll(t + 903000)
        compare(s.clubs.matches([ice]).length, 0)
        compare(s.jobs.length, 3)
        compare(Radio.choices(ice, [ice], [], available, [], {}, "")[0].reason, "Team listing")
    }

    function test_multiClubAndScheduleChanges() {
        const s = make(nfl)
        s.reply(0, Football.card())
        s.poll(s.nowMs)
        s.reply(1, Football.card("105.3 The Fan").replace("giants.com", "dallascowboys.com"))
        const rows = s.clubs.matches([nfl])
        compare(rows.length, 2)
        compare(Radio.choices(nfl, [nfl], rows, available, [nfl.a], {}, ""), [
            {station:"wfan", side:"away", reason:"Club schedule"},
            {station:"krld-fm", side:"home", reason:"Club schedule"}])
        for (const change of [{a:nfl.b,b:nfl.a}, {start:nfl.start + 60000}])
            compare(s.clubs.matches([Object.assign({}, nfl, change)]), [])
        compare(s.clubs.matches([nfl, Object.assign({}, nfl, {id:"nfl:2"})]), [])
        s.leagues = ["nhl"]
        compare(s.clubs.matches([nfl]), [])
    }

    function test_cancellationAndRetry() {
        const s = make(ice)
        const t = s.nowMs
        s.clubDemand = []
        compare(s.browse.pending.length, 0)
        s.reply(0, Hockey.cbj)
        compare(s.clubs.matches([ice]), [])
        s.clubDemand = [ice]
        s.poll(t + 3000)
        s.reply(1, JSON.stringify({sportrayTransport:1, code:"rate-limited", status:429, retryAfterMs:120000}), 4)
        s.poll(t + 63000)
        compare(s.jobs.length, 2)
        s.poll(t + 123000)
        compare(s.jobs.length, 3)
        s.enabled = false
        s.reply(2, Hockey.cbj)
        compare(s.clubs.matches([ice]), [])
    }

    function test_withdrawnListingAndConflicts() {
        const withdrawn = Radio.resolve(ice, [ice], [], available, [], {}, "", [ice.a])
        compare(withdrawn.feeds, [{station:"espn-new-york", side:"home", reason:"Team listing"},
                                  {station:"wbns-fm", side:"away", reason:"Team radio"}])
        const other = {id:"nba:1", league:"NBA", a:"nba:18", b:"nba:1", start:ice.start,
                       radio:{away:["ESPN 880 AM"]}}
        const slate = [ice, other]
        compare(Radio.resolve(ice, slate, [], available, [], {}, "").shared, ["espn-new-york"])
        compare(Radio.resolve(ice, slate, [], available, [], {}, "espn-new-york").shared, ["espn-new-york"])
        other.finished = true
        compare(Radio.resolve(ice, slate, [], available, [], {}, "").shared, [])
    }

    function test_sharedFlagshipAlternate() {
        const osu = {id:"osu", league:"COLLEGE-FOOTBALL", a:"college-football:194", b:"other", start:ice.start}
        const slate = [osu, ice, nfl]
        compare(Radio.relevantClubs(osu, slate), [ice])
        compare(Radio.relevantClubs(null, slate), [])
        compare(Radio.choices(osu, slate, [], available, [], {}, ""), [])
        const changed = Object.assign({}, ice, {radio:{away:["93.3 The Bus"]}})
        compare(Radio.choices(osu, slate, [changed], available, [], {}, "")[0].station, "wbns-fm")
        const saved = Radio.resolve(ice, slate, [changed], available, [], {[ice.a]:"wbns-fm"}, "")
        compare(saved.conflicts, ["wbns-fm"])
        compare(saved.missing, [{side:"away", label:"93.3 The Bus"}])
    }
}

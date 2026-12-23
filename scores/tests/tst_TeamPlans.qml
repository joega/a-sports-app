import QtQuick
import QtTest
import "../../ui/TeamPlans.js" as Plans

TestCase {
    name: "TeamPlans"
    readonly property double start: Date.UTC(2026, 11, 23, 23, 15)
    readonly property var rule: ({durationMinutes:180, preRollSeconds:300, postRollSeconds:1800, allowUsual:false})

    function raw(league = "nhl", id = "2026020594", away = "8", home = "29") {
        return {id:league + ":" + id, league, providerGameId:id, status:"scheduled",
            awayTeam:{id:league + ":" + away, name:"Away"}, homeTeam:{id:league + ":" + home, name:"Home"},
            startTime:new Date(start).toISOString()}
    }

    function state(game, options = {}) {
        const id = game.homeTeam.id
        const day = Object.assign({day:"20261223", fresh:true, games:[game], radio:[]}, options)
        const data = Plans.project({[game.league]:[day]}, [id])
        return {data, now:start-3600000, rules:{[id]:rule}, names:{}, favorites:[], leagues:[game.league],
            teamStations:{}, overrides:{}, stations:["tsn-690","wbns-fm","wodc-fm","weei-fm","wfan","wbz-fm"],
            schedules:[], skips:{}, unavailable:new Set(), listings:data.radio, currentClubs:[]}
    }

    function booking(s) {
        const result = Plans.reconcile(s)
        compare(result.actions.length, 1)
        compare(result.actions[0].action, "teamSchedule")
        return result.actions[0].fields.schedule
    }

    function test_confirmedOnly() {
        const g = raw()
        const s = state(g)
        compare(Plans.reconcile(s).actions.length, 0)
        s.rules["nhl:29"] = Object.assign({}, rule, {allowUsual:true})
        compare(booking(s).stationId, "wbns-fm")
        s.data.games[0].radio = {home:["unavailable"]}
        compare(Plans.reconcile(s).actions.length, 0)
        s.teamStations["nhl:29"] = "weei-fm"
        compare(booking(s).stationId, "weei-fm")
        s.overrides[g.id] = "wbz-fm"
        compare(booking(s).stationId, "wbz-fm")
    }

    function test_gameFlagsRespectExistingBookings() {
        const game = raw()
        game.radio = {home:["93.3 The Bus"], away:["TSN 690"]}
        const s = state(game)
        const first = booking(s)
        compare(first.stationId, "wodc-fm")
        s.flags = [{station:first.stationId, game:game.id, reason:"region", expires:s.now + 10000}]
        compare(booking(s).stationId, "tsn-690")
        s.schedules = [first]
        const kept = Plans.reconcile(s)
        compare(kept.actions.length, 0)
        verify(kept.plans[0].status.includes("flagged"))
        s.schedules = []
        s.flags[0].game = "nhl:other"
        compare(booking(s).stationId, first.stationId)
        s.flags[0].game = game.id
        s.flags[0].expires = s.now
        compare(booking(s).stationId, first.stationId)
    }

    function test_oneBookingAndNoClockDrift() {
        const g = raw()
        g.radio = {home:["93.3 The Bus"], away:["TSN 690"]}
        const s = state(g)
        s.rules["nhl:8"] = Object.assign({}, rule, {durationMinutes:240, postRollSeconds:3600, autoExtend:true})
        s.favorites = ["nhl:8"]
        const row = booking(s)
        compare(row.id, "team-nhl-2026020594")
        compare(row.stationId, "tsn-690")
        compare(row.teamIds, ["nhl:8","nhl:29"])
        compare(row.endTime, "03:15")
        verify(row.autoExtend)
        compare(Plans.captureTime(row).until, start + 5*3600000)
        s.schedules = [row]
        s.now = start - 301000
        compare(Plans.reconcile(s).actions, [])
        s.now = start - 299000
        s.rules = {}
        compare(Plans.reconcile(s).actions, [])
        s.now = start + 6*3600000
        compare(Plans.reconcile(s).actions[0].action, "teamCancel")
    }

    function test_rescheduleOrCancelOnlyWithEvidence() {
        const g = raw()
        g.radio = {home:["WBNS-FM"]}
        const row = booking(state(g))
        const stale = state(g, {fresh:false})
        stale.schedules = [row]
        compare(Plans.reconcile(stale).actions, [])
        const s = state(g)
        s.schedules = [row]
        const game = s.data.games[0]
        game.start += 3600000
        game.radio = {home:["93.3 The Bus"]}
        compare(booking(s).stationId, "wodc-fm")
        compare(booking(s).startTime, "00:15")
        compare(booking(s).date, "2026-12-24")
        s.skips[g.id] = start + 6000000
        compare(Plans.reconcile(s).actions[0].action, "teamCancel")
        s.skips = {}
        for (const status of ["postponed","canceled"]) {
            game.status = status
            compare(Plans.reconcile(s).actions[0].action, "teamCancel")
        }
        game.status = "scheduled"
        game.start = 0
        compare(Plans.reconcile(s).actions[0].action, "teamCancel")
        s.schedules = []
        compare(Plans.reconcile(s).actions, [])
    }

    function test_inactiveOrPaused() {
        const g = raw()
        g.radio = {home:["WBNS-FM"]}
        const s = state(g)
        const row = booking(s)
        s.schedules = [Object.assign({}, row, {enabled:false})]
        compare(Plans.reconcile(s).actions, [])
        s.schedules = [row]
        s.rules = {}
        compare(Plans.reconcile(s).actions[0].action, "teamCancel")
        const unknown = state(Object.assign({}, g, {timeKnown:false}))
        compare(Plans.reconcile(unknown).actions, [])
    }

    function test_waitForRefreshAndOverlappingGame() {
        const game = raw()
        game.radio = {home:["WBNS-FM"]}
        const s = state(game)
        const row = booking(s)
        s.checking = new Set([game.id])
        compare(Plans.reconcile(s).actions, [])
        s.checking.clear()
        s.schedules = [row]
        s.unavailable.add(game.id)
        s.data.games[0].radio = {home:["93.3 The Bus"]}
        compare(Plans.reconcile(s).actions, [])
        s.unavailable.clear()
        compare(booking(s).stationId, "wodc-fm")
        s.data.games[0].live = true
        compare(Plans.reconcile(s).actions[0].action, "teamCancel")
        const bruins = state(raw("nhl", "2", "10", "6"))
        bruins.rules["nhl:6"] = Object.assign({}, rule, {allowUsual:true})
        compare(booking(bruins).stationId, "wbz-fm")
        bruins.slate = bruins.data.games.concat({id:"nba:3", a:"nba:2", b:"nba:1", start, league:"NBA"})
        compare(Plans.reconcile(bruins).actions, [])
    }

    function test_mlbGamePkAndDoubleheader() {
        const g = raw("mlb", "40123", "10", "2")
        const radio = [{id:"mlb:81234", a:"mlb:10", b:"mlb:2", start, radio:{home:["WEEI"]}}]
        const s = state(g, {radio})
        compare(booking(s).teamGame, "mlb:81234")
        const second = Object.assign({}, g, {id:"mlb:40124", startTime:new Date(start+14400000).toISOString()})
        radio.push({id:"mlb:81235", a:"mlb:10", b:"mlb:2", start:start+14400000, radio:{away:["WFAN"]}})
        const result = Plans.reconcile(state(g, {games:[g,second],radio}))
        compare(result.actions.map(a => a.key), ["mlb:81234","mlb:81235"])
        const ambiguous = state(g, {radio:[radio[0],radio[0]]})
        ambiguous.teamStations["mlb:2"] = "weei-fm"
        compare(Plans.reconcile(ambiguous).actions, [])
    }
}

import QtQuick
import "model/DateModel.js" as Dates
import "model/TransportOutcome.js" as Transport
import "providers/UpcomingScheduleProvider.js" as Provider
import "providers/NhlProvider.js" as Nhl
import "providers/EspnProvider.js" as Espn
import "providers/MlbStatsProvider.js" as Mlb

// A single explicit team selection owns a bounded, sequential batch. Never
// feed these historical results into the scoreboard or its alert baselines.
QtObject {
    id: service
    required property var scores
    property var cache: ({})
    property var run: null
    property bool masked: false
    readonly property bool live: scores.enabled
    readonly property var leagues: scores.selected
    readonly property string today: scores.today
    readonly property string startDate: Dates.addDays(today, -14)
    readonly property string endDate: Dates.addDays(today, 20)
    readonly property int freshMs: 15 * 60000
    readonly property int retryMs: 60000
    property double clock: 0

    onTodayChanged: cancel()
    onMaskedChanged: if (masked) cancel()
    onLeaguesChanged: if (run && !leagues.includes(run.leagueId)) cancel()
    onLiveChanged: {
        cancel()
        cache = {}
    }
    readonly property double nextChange: {
        let next = Infinity
        for (const item of Object.values(cache)) {
            for (const time of [item.updated + freshMs, item.checked + retryMs])
                if (time > clock)
                    next = Math.min(next, time)
        }
        for (const until of Object.values(scores.cooldowns.cooldowns))
            if (until > clock)
                next = Math.min(next, until)
        return next
    }
    property Connections ticks: Connections {
        target: service.scores
        function onNowMsChanged() {
            if (service.scores.nowMs >= service.nextChange)
                service.clock = service.scores.nowMs
        }
    }

    function cancel() {
        const previous = run
        run = null
        if (previous?.key)
            scores.browse.cancel(previous.key)
    }

    function teamId(team) {
        return typeof team === "string" ? team : team?.id ?? ""
    }

    function table(team) {
        const id = teamId(team)
        const available = !masked && leagues.includes(id.split(":")[0])
            && scores.teamCatalog.some(t => t.id === id)
        const item = available ? cache[id] : null
        const hasData = !!item?.games
        const loading = available && run?.teamId === id
        const paused = live && item && Transport.remaining(scores.cooldowns, item.url, clock) > 0
        const stale = live && hasData && (!!item.failed || item.day !== today || clock - item.updated >= freshMs)
        const canRefresh = available && live && !loading && !paused
            && (!item || item.checkedDay !== today || clock - item.checked >= retryMs)
        const message = masked ? qsTr("Schedule hidden in spoiler mode.")
            : !available ? qsTr("Team schedule unavailable.")
            : loading ? qsTr("Loading schedule…")
            : paused ? qsTr("Provider paused. Try again later.")
            : !live ? qsTr("Local fixtures · Only available games are shown.")
            : item?.failed ? (hasData ? qsTr("Update incomplete. Showing available games.") : qsTr("Schedule unavailable."))
            : stale ? qsTr("Showing an earlier schedule. Refresh to update.")
            : item?.partial ? qsTr("Partial schedule · Some games may be missing.") : ""
        return {teamId: id, games: item?.games ?? [], startDate: item?.startDate ?? startDate,
            endDate: item?.endDate ?? endDate, loading, stale, canRefresh, hasData, message,
            partial: !!item?.partial || !!item?.failed, lastSuccessAt: hasData ? new Date(item.updated).toISOString() : ""}
    }

    function load(team, force = false) {
        clock = scores.nowMs
        const id = teamId(team)
        if (run && run.teamId !== id)
            cancel()
        const state = table(id)
        if (masked || state.loading || (live && !state.canRefresh) || (!force && state.hasData && !state.stale))
            return false
        const plan = Provider.buildPlan(id, startDate, endDate, scores.teamCatalog, Mlb.TEAM_IDS_BY_STATS_ID)
        if (plan.kind !== "plan" || !leagues.includes(plan.leagueId))
            return false
        if (!live) {
            const fixtures = scores.scheduleFixtures[id] ?? scores.games
            const games = fixtures.filter(game => game.homeTeam?.id === id || game.awayTeam?.id === id)
                .map(game => Object.assign({dateKey: Dates.dateKeyFromTimestamp(game.startTime),
                    timeKnown: !!game.startTime}, game))
            store(id, {games, updated: clock, partial: true, day: today})
            return true
        }
        run = Object.assign(plan, {index: 0, entries: new Map(), failed: false, partial: false})
        step(run)
        return true
    }

    function store(id, item) {
        const next = Object.assign({}, cache)
        delete next[id]
        next[id] = item
        if (Object.keys(next).length > 16)
            delete next[Object.keys(next)[0]]
        cache = next
    }

    function step(batch) {
        if (run !== batch)
            return
        const request = batch.requests[batch.index++]
        if (!request || Transport.remaining(scores.cooldowns, request.url, scores.nowMs) > 0) {
            batch.failed = batch.failed || !!request
            finish(batch)
            return
        }
        batch.key = "schedule:" + request.url
        const route = Object.assign({}, request, {league: batch.leagueId, dateKey: batch.startDate})
        const done = response => {
            if (run !== batch)
                return
            let parsed = null
            if (response?.exitCode === 0) {
                try {
                    parsed = Provider.parseResponse(request, response.body, {
                        parseNhl: Nhl.parseScheduleResponse, parseMlb: Mlb.parseScoreResponse,
                        parseEspn: Espn.parseScoreboardResponse
                    })
                } catch (error) {
                    parsed = null
                }
            }
            if (parsed?.accepted) {
                batch.partial = batch.partial || !parsed.complete
                for (const entry of parsed.entries)
                    batch.entries.set(entry.game.id, Object.assign({}, entry.game,
                        {dateKey: entry.dateKey, timeKnown: entry.timeKnown}))
            } else {
                batch.failed = true
            }
            step(batch)
        }
        if (!scores.browse.enqueue(batch.key, route, done))
            done(null)
    }

    function finish(batch) {
        clock = scores.nowMs
        const previous = cache[batch.teamId]
        const games = Array.from(batch.entries.values()).sort((a, b) =>
            a.dateKey.localeCompare(b.dateKey) || (a.startTime ?? "").localeCompare(b.startTime ?? ""))
        const keep = (batch.failed && (previous?.games || !games.length))
            || (batch.partial && !games.length && previous?.games?.length)
        const data = keep ? previous : {games, day: today, updated: clock, partial: batch.partial,
            startDate: batch.startDate, endDate: batch.endDate}
        store(batch.teamId, Object.assign({}, data, {url: batch.requests[0].url,
            checked: clock, checkedDay: today, failed: !!keep || batch.failed}))
        run = null
    }
}

import QtQuick
import "model/DateModel.js" as Dates
import "model/TransportOutcome.js" as Transport
import "providers/UpcomingScheduleProvider.js" as Provider
import "providers/NhlProvider.js" as Nhl
import "providers/EspnProvider.js" as Espn
import "providers/MlbStatsProvider.js" as Mlb

import "model/TeamSchedulePolicy.js" as Team
import "model/ScheduleCache.js" as Cache
import "providers/GlobalCalendarProvider.js" as Global

// One foreground visit owns a sequential batch. It shares transport pacing
// with the scoreboard but never publishes games into live alert baselines.
QtObject {
    id: service
    required property var scores
    property var storage: null
    property var cache: ({})
    property var run: null
    property bool masked: false
    readonly property bool live: scores.enabled
    readonly property var leagues: scores.selected
    readonly property string today: scores.today
    readonly property int favoriteLimit: Cache.MAX_FAVORITES
    readonly property int freshMs: 15 * 60000
    readonly property int retryMs: 60000
    property double clock: 0
    property bool ready: false
    property bool saveFailed: false

    Component.onCompleted: { ready = true; restore() }
    onTodayChanged: cancel()
    onMaskedChanged: if (masked) cancel()
    onLeaguesChanged: cancel()
    onLiveChanged: restore()
    onStorageChanged: restore()

    function restore() {
        if (!ready) return
        cancel()
        clock = scores.nowMs
        saveFailed = false
        cache = live && storage ? Cache.restore(storage.readScheduleCache(), clock, scores.teamCatalog, leagues) : {}
    }

    readonly property double nextChange: {
        let next = Infinity
        // Daily views can borrow a slate without creating a schedule entry.
        for (const slate of Object.values(scores.cache)) {
            const updated = Date.parse(slate.lastSuccessAt)
            for (const time of [updated + freshMs, updated + retryMs])
                if (time > clock)
                    next = Math.min(next, time)
        }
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

    function selection(team, page) {
        const values = typeof team === "string" || team?.id ? [team] : team ?? []
        const valid = Number.isInteger(page) && Math.abs(page) <= 52 && values.length <= Cache.MAX_FAVORITES
        const ids = !valid || masked ? [] : Array.from(new Set(Array.from(values, t =>
            typeof t === "string" ? t : t?.id))).filter(id => Team.resolve(id, scores.teamCatalog, leagues))
        const start = Dates.addDays(today, 35 * (valid ? page : 0) - 14)
        return {ids, start, end: Dates.addDays(start, 34), daily: false, page}
    }

    function daily(date, selected) {
        const ids = !masked && Dates.isDateKey(date) ? leagues.filter(id => selected.includes(id)) : []
        return {ids, start: date, end: date, daily: true}
    }

    function teamWindow(id, page = 0) {
        const scope = selection(id, page)
        return scope.ids.length === 1 ? cache[Cache.key(scope.ids[0], scope.start)] ?? null : null
    }

    function table(team, page = 0) { return project(selection(team, page)) }
    function day(date, selected = leagues) { return project(daily(date, selected)) }
    function load(team, force = false, page = 0) { return begin(selection(team, page), force) }
    function loadDay(date, force = false, selected = leagues) { return begin(daily(date, selected), force) }

    function scopeKey(scope) { return scope.start + "/" + scope.ids.join(",") }
    function stale(item) { return live && item?.games && (item.overlap || item.failed || clock - item.updated >= freshMs) }
    function paused(id) {
        const league = id.split(":")[0]
        const host = league === "nhl" ? "api-web.nhle.com" : league === "mlb" ? "statsapi.mlb.com" : "site.api.espn.com"
        return Transport.remaining(scores.cooldowns, "https://" + host + "/", clock) > 0
    }
    function available(id, item) {
        return live && !paused(id) && (!item || clock - item.checked >= retryMs)
    }

    function record(scope, id) {
        const exact = cache[Cache.key(id, scope.start)]
        if (!live) return exact
        if (scope.daily) {
            // Prefer a newer scoreboard snapshot, including the live slate.
            // Never let browsing change the active date or alert baselines.
            const slate = scores.cache[id + ":" + Dates.providerDateKey(scope.start)]
            const updated = Date.parse(slate?.lastSuccessAt ?? "")
            if (!slate?.hasData || !Number.isFinite(updated) || (exact?.updated ?? 0) >= updated)
                return exact
            const games = slate.games.filter(game => game.status !== "canceled"
                && Dates.dateKeyFromTimestamp(game.startTime) === scope.start)
                .map(game => Object.assign({}, game, {dateKey: scope.start, timeKnown: true}))
            return {games, updated, checked: Math.max(exact?.checked ?? 0, updated),
                covered: [], failed: slate.stale || !!exact?.failed && exact.checked > updated}
        }
        if (exact?.games) return exact
        // Local midnight shifts every page by one day. Retain only actual
        // overlap while the replacement is loading or the provider is down.
        const recent = Object.values(cache).filter(item => item.id === id && item.games
            && item.startDate <= scope.end && item.endDate >= scope.start
            && clock - item.updated <= Cache.MAX_AGE).sort((a, b) => b.updated - a.updated)[0]
        if (!recent) return exact
        return {games: recent.games.filter(game => game.dateKey >= scope.start && game.dateKey <= scope.end),
            updated: recent.updated, checked: exact?.checked ?? 0, covered: [], overlap: true, failed: !!exact?.failed}
    }

    function project(scope) {
        const {ids, start, end} = scope
        const records = ids.map(id => record(scope, id))
        const loading = !!run && run.scope === scopeKey(scope)
        const data = records.filter(item => item?.games)
        const hasData = data.length > 0
        const failed = records.some(item => item?.failed)
        const old = records.some(item => stale(item))
        const canRefresh = !loading && ids.some((id, i) => available(id, records[i]))
        const days = Cache.dates(start, end)
        const coverage = {}
        let coveredDays = 0
        for (const date of days) {
            const complete = hasData && records.every(item => !item?.failed && item?.covered?.includes(date))
            coverage[date] = complete ? "complete" : hasData ? "partial" : "unknown"
            if (complete) ++coveredDays
        }
        const partial = coveredDays < days.length
        const message = masked ? qsTr("Schedule hidden in spoiler mode.")
            : !ids.length ? (scope.daily ? qsTr("Choose leagues to follow.") : qsTr("Choose a team to see its schedule."))
            : loading ? qsTr("Loading schedule…")
            : !live ? qsTr("Local fixtures · Only available games are shown.")
            : ids.some(id => paused(id)) ? qsTr("Provider paused. Try again later.")
            : failed ? (hasData ? qsTr("Update incomplete. Showing available games.") : qsTr("Schedule unavailable."))
            : old ? qsTr("Showing an earlier schedule. Refresh to update.")
            : partial && hasData ? qsTr("Partial schedule · Some games may be missing.") : ""
        return {teamId: ids.length === 1 && !scope.daily ? ids[0] : "", games: Cache.merge(data),
            startDate: start, endDate: end, loading, stale: old, canRefresh, hasData, partial,
            coverage, coveredDays, totalDays: days.length,
            message: !masked && saveFailed ? message + " " + qsTr("Could not save schedule.") : message,
            lastSuccessAt: hasData ? new Date(Math.min(...data.map(item => item.updated))).toISOString() : ""}
    }

    function begin(scope, force) {
        clock = scores.nowMs
        const key = scopeKey(scope)
        if (run?.scope === key) return false
        cancel()
        const plans = []
        for (const id of scope.ids) {
            const item = record(scope, id)
            if (live && (!available(id, item) || (!force && item?.games && !stale(item)))) continue
            if (!live) {
                const fixtures = scope.daily ? scores.scheduleFixtures[scope.start] ?? scores.games
                    : scores.scheduleFixtures[id] ?? scores.games
                const rows = fixtures.filter(game => scope.daily ? game.league === id
                    : game.homeTeam?.id === id || game.awayTeam?.id === id)
                    .map(game => Object.assign({dateKey: Dates.dateKeyFromTimestamp(game.startTime),
                        timeKnown: !!game.startTime}, game))
                const games = rows.filter(game => game.dateKey >= scope.start && game.dateKey <= scope.end)
                cache = Cache.put(cache, {id, games, updated: clock, partial: true, covered: [],
                    startDate: scope.start, endDate: scope.end})
                continue
            }
            const plan = scope.daily ? Global.buildPlan([id], leagues, scope.start)
                : Provider.buildPlan(id, scope.start, scope.end, scores.teamCatalog, Mlb.TEAM_IDS_BY_STATS_ID)
            if (plan.kind === "plan")
                plans.push(Object.assign(plan, {id, entries: new Map(), complete: [], forms: [], accepted: false, failed: false}))
        }
        if (!plans.length) return !live && scope.ids.length > 0
        run = {scope: key, plans}
        step(run)
        return true
    }

    function step(batch) {
        if (batch !== run) return
        const plan = batch.plans[0]
        if (!plan) {
            run = null
            return
        }
        const request = plan.requests.shift()
        if (!request || Transport.remaining(scores.cooldowns, request.url, scores.nowMs) > 0) {
            if (request) plan.failed = true
            finish(plan)
            batch.plans.shift()
            step(batch)
            return
        }
        batch.key = "schedule:" + request.url
        const daily = request.kind === "global-day"
        const route = daily ? {league: request.leagueId, dateKey: request.dateKey, url: request.url}
            : Object.assign({}, request, {league: request.leagueId, dateKey: plan.startDate})
        const done = response => {
            if (run !== batch) return
            let parsed = null
            if (response?.exitCode === 0) {
                try {
                    const parsers = {parseNhl: daily ? Nhl.parseScoreResponse : Nhl.parseScheduleResponse,
                        parseMlb: Mlb.parseScoreResponse, parseEspn: Espn.parseScoreboardResponse}
                    parsed = daily ? Global.parseResponse(request, response.body, parsers)
                        : Provider.parseResponse(request, response.body, parsers)
                } catch (error) {
                    parsed = null
                }
            }
            if (parsed?.accepted) {
                plan.accepted = true
                if (parsed.complete) plan.complete.push(request.monthKey ?? request.kind)
                if (parsed.regularSeasonForm) plan.forms.push(parsed.regularSeasonForm)
                for (const entry of parsed.entries)
                    plan.entries.set(entry.game.id, Object.assign({}, entry.game,
                        {dateKey: entry.dateKey, timeKnown: entry.timeKnown}))
            } else {
                plan.failed = true
            }
            step(batch)
        }
        if (!scores.browse.enqueue(batch.key, route, done))
            done(null)
    }

    function finish(plan) {
        clock = scores.nowMs
        const {id, startDate, endDate} = plan
        const previous = cache[Cache.key(id, startDate)]
        const games = Array.from(plan.entries.values())
        const covered = Cache.covered(plan, plan.complete)
        const partial = covered.length !== (startDate === endDate ? 1 : 35)
        const keep = !plan.accepted || (plan.failed && previous?.games)
            || (partial && previous?.games?.length && (!games.length || !previous.partial))
        const data = keep ? previous : {games, updated: clock, partial, covered, regularSeasonForm: plan.forms}
        cache = Cache.put(cache, Object.assign({}, data, {id, startDate, endDate,
            checked: clock, failed: !!keep || plan.failed}))
        if (storage && (plan.accepted || previous?.games))
            saveFailed = !storage.writeScheduleCache(Cache.encode(cache, clock))
    }
}

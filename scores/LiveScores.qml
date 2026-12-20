import QtQuick
import Sports.Scores 1.0
import "model/DateModel.js" as Dates
import "model/FreshnessPolicy.js" as Freshness
import "model/PollPolicy.js" as Poll
import "model/ProviderFallbackPolicy.js" as Fallback
import "model/ResponsePolicy.js" as Response
import "model/TransportOutcome.js" as Outcome
import "providers/LeagueCatalog.js" as Catalog
import "providers/NhlTeamCatalog.js" as Hockey
import "providers/EspnTeamCatalog.js" as Teams
import "providers/NhlProvider.js" as Nhl
import "providers/EspnProvider.js" as Espn
import "providers/MlbStatsProvider.js" as Stats

// One instance belongs to the session. Views only consume the published slate.
QtObject {
    id: root
    property bool enabled: false
    property string dateKey: "" // Local YYYYMMDD. An empty key follows midnight.
    property var leagues: ["nhl", "mlb"]
    property var transport: ScoreTransport
    property var standingsFixtures: ({})
    property var scheduleFixtures: ({})
    readonly property BrowseQueue browse: BrowseQueue { scores: root }
    readonly property StandingsService standings: StandingsService { scores: root }
    readonly property ScheduleService schedule: ScheduleService { scores: root }
    readonly property var teamCatalog: Hockey.listTeams().concat(Teams.listTeamsForLeagues(
        Catalog.listLeagues().filter(item => item.provider === "espn").map(item => item.id)))
    readonly property string activeDate: dateKey || Dates.providerDateKey(today)
    readonly property var selected: Array.from(new Set(Array.from(leagues)))
        .filter(id => typeof id === "string" && Catalog.getLeague(id)?.id === id)
    readonly property var games: selected.reduce((rows, id) =>
        rows.concat(cache[key(id)]?.games ?? []), [])
    // Compare a small value snapshot before notifying views. A clock tick alone
    // must not rebuild rows or disturb keyboard selection in a list.
    readonly property string statusSnapshot: JSON.stringify(statuses())
    readonly property var statusByLeague: JSON.parse(statusSnapshot)

    property double nowMs: Date.now()
    property string today: Dates.localDateKey(nowMs)
    property var overnight: ({})
    property var cache: ({})
    property var pending: ({})
    property var manualKeys: []
    property var hostReady: ({})
    property var cooldowns: Outcome.createState()
    property var mlbHealth: ({})
    property int sequence: 0
    property real jitter: Math.random()
    property bool ready: false
    readonly property Timer timer: Timer {
        running: root.enabled
        repeat: true
        interval: 1000
        onTriggered: root.poll(Date.now())
    }
    Component.onCompleted: {
        ready = true
        if (enabled)
            poll(Date.now())
    }
    onEnabledChanged: reconcile()
    onSelectedChanged: reconcile()
    onDateKeyChanged: reconcile()

    function day(id) {
        return dateKey || overnight[id] || activeDate
    }

    function key(id) {
        return id + ":" + day(id)
    }

    function iso(date) {
        return date.replace(/^(\d{4})(\d{2})(\d{2})$/, "$1-$2-$3")
    }

    function reconcile() {
        if (!ready)
            return
        manualKeys = []
        for (const request of Object.values(pending)) {
            if (enabled && selected.includes(request.league) && request.date === day(request.league))
                continue
            // A transfer already on the wire must still establish its host's gap.
            request.discard = true
            if (transport.cancelPending?.(request.id))
                clearPending(request.league)
        }
        if (enabled)
            Qt.callLater(root.tick)
    }

    function tick() {
        poll(Date.now())
    }

    function roll(time) {
        const next = Dates.localDateKey(time)
        // Keep tracking yesterday even while an explicit date overrides day().
        if (today !== next || Object.keys(overnight).length) {
            const holds = {}
            const yesterday = Dates.addDays(next, -1)
            const previous = Dates.providerDateKey(yesterday)
            for (const id of selected) {
                if (Poll.hasOvernightLiveGame(cache[id + ":" + previous]?.games, yesterday, next))
                    holds[id] = previous
            }
            if (JSON.stringify(holds) !== JSON.stringify(overnight))
                overnight = holds
        }
        today = next
        nowMs = time
    }

    function routeFor(id) {
        if (!id || Catalog.getLeague(id)?.id !== id)
            return null
        const date = day(id)
        const dateKey = iso(date)
        if (!/^\d{8}$/.test(date) || !Dates.isDateKey(dateKey))
            return null
        const provider = id !== "mlb" ? Catalog.getLeague(id)?.provider : Fallback.evaluate({
            leagueId: id, candidates: Catalog.providerChain(id), health: mlbHealth, nowMs
        }).providerId
        if (!provider)
            return null
        const url = provider === "nhl" ? Nhl.buildScoreUrl(dateKey)
            : provider === "mlb-stats" ? Stats.buildScoreUrl(dateKey) : Espn.buildScoreUrl(id, date)
        return {league: id, date, dateKey, url, provider, host: Outcome.origin(url)}
    }

    function statuses() {
        const rows = {}
        for (const id of selected) {
            const current = cache[key(id)] ?? {}
            const route = routeFor(id)
            const pause = route ? Outcome.remaining(cooldowns, route.url, nowMs) : 0
            const resume = route ? (pause ? nowMs + pause : 0)
                : id === "mlb" && mlbHealth.espn && mlbHealth["mlb-stats"]
                ? Math.min(...Object.values(mlbHealth).map(h => h.lastFailureAtMs + Fallback.COOLDOWN_MS)) : 0
            // A successful idle slate can legitimately go hours between polls.
            const stale = current.stale || (current.hasData
                && nowMs > current.dueAt + Freshness.MIN_STALE_THRESHOLD_MS)
            const state = resume > nowMs ? "paused" : stale ? "stale" : current.hasData ? "fresh"
                : current.errorCode || !route ? "error" : "loading"
            rows[id] = {state, date: day(id), updatedAt: Date.parse(current.lastSuccessAt) || 0,
                refreshing: !!pending[id] && !pending[id].discard && pending[id].date === day(id),
                retryAt: Math.max(current.dueAt ?? 0, resume, hostReady[route?.host] ?? 0),
                provider: current.provider ?? route?.provider ?? "", errorCode: current.errorCode ?? ""}
        }
        return rows
    }

    function refresh() {
        poll(Date.now(), true)
    }

    function poll(time, manual = false) {
        if (!enabled || !Number.isFinite(time))
            return
        roll(time)
        // A refresh covers every league on this date, including those that
        // must wait behind another league on the same host.
        if (manual)
            manualKeys = selected.filter(id => !pending[id]).map(id => key(id))
        browse.advance(true)
        // Oldest deadlines first so a busy host cannot starve the last league.
        const order = selected.slice().sort((a, b) =>
            (cache[key(a)]?.dueAt ?? 0) - (cache[key(b)]?.dueAt ?? 0) || selected.indexOf(a) - selected.indexOf(b))
        for (const id of order) {
            const route = routeFor(id)
            if (!route || pending[id] || hostBusy(route.host)
                || Outcome.remaining(cooldowns, route.url, nowMs) > 0
                || (!manualKeys.includes(key(id)) && nowMs < (cache[key(id)]?.dueAt ?? 0)))
                continue
            if (manualKeys.includes(key(id)))
                manualKeys = manualKeys.filter(slot => slot !== key(id))
            const request = Object.assign(route, {id: ++sequence, startedAt: nowMs})
            pending = Object.assign({}, pending, {[id]: request})
            transport.request(request, response => finish(request, response))
        }
        browse.advance()
    }

    function hostBusy(host) {
        return nowMs < (hostReady[host] ?? 0) || browse.active?.route.host === host
            || Object.values(pending).some(request => request.host === host)
    }

    function clearPending(id) {
        const next = Object.assign({}, pending)
        delete next[id]
        pending = next
    }

    function finish(request, response) {
        const id = request.league
        if (pending[id]?.id !== request.id)
            return
        clearPending(id)
        const outcome = releaseHost(request, response)
        const time = nowMs
        if (request.discard || !enabled || !selected.includes(id) || request.date !== day(id))
            return
        const parsed = outcome.code ? null : parse(request.provider, response.body, id)
        if (id === "mlb")
            mlbHealth = !parsed || parsed.errors.length
                ? Fallback.recordFailure(mlbHealth, request.provider, time)
                : Fallback.recordSuccess(mlbHealth, request.provider)
        publish(id, parsed, outcome.code, request.provider)
    }

    function releaseHost(request, response) {
        const outcome = Outcome.decode(response?.exitCode, response?.body)
        const time = Number.isFinite(response?.completedAt) ? Math.max(nowMs, response.completedAt) : nowMs
        hostReady = Object.assign({}, hostReady, {[request.host]: time + 3000})
        cooldowns = Outcome.record({cooldowns: cooldowns.cooldowns}, request.url, outcome, time)
        nowMs = time
        return outcome
    }

    function parse(provider, body, league = "mlb") {
        if (!Response.bodyWithinLimit(body))
            return null
        try {
            const payload = JSON.parse(body)
            if (provider === "mlb-stats")
                return Stats.parseScoreResponse(payload)
            return provider === "nhl" ? Nhl.parseScoreResponse(payload)
                                      : Espn.parseScoreboardResponse(payload, league)
        } catch (error) {
            return null
        }
    }

    function applyFixture(id, rows, time, errorCode = "") {
        if (enabled || !selected.includes(id))
            return
        roll(time)
        publish(id, errorCode ? null : {games: rows, errors: []}, errorCode, "fixture")
    }

    // ESPN event IDs and MLB gamePk values identify the same games differently.
    // Keep the published ID across a provider switch, and on subsequent updates
    // from that provider. Never guess between games in a doubleheader.
    function preserveGameIds(old, rows, provider) {
        if (!old?.games?.length)
            return
        for (const game of rows) {
            const sameMatch = candidate => candidate.startTime === game.startTime
                && candidate.homeTeam.id === game.homeTeam.id && candidate.awayTeam.id === game.awayTeam.id
            if (old.provider === provider) {
                const previous = old.games.find(item => item.providerGameId === game.providerGameId)
                if (previous)
                    game.id = previous.id
            } else if (game.startTime && rows.filter(sameMatch).length === 1) {
                const matches = old.games.filter(sameMatch)
                if (matches.length === 1)
                    game.id = matches[0].id
            }
        }
    }

    function publish(id, parsed, errorCode, provider) {
        const slot = key(id)
        const old = cache[slot]
        let next
        if (!parsed || parsed.errors.length) {
            next = parsed?.games.length ? Freshness.applyPartial(old, parsed.games, parsed.errors.length)
                : Freshness.applyFailure(old, errorCode || "invalid-data")
            next.failures = (old?.failures ?? 0) + 1
            next.provider = old?.provider
            next.intervalMs = Poll.retryDelayMs(next.failures)
        } else {
            if (id === "mlb" && provider !== "fixture")
                preserveGameIds(old, parsed.games, provider)
            next = Freshness.applySuccess(old, parsed.games, nowMs)
            next.provider = provider
            next.intervalMs = Poll.selectCadence(parsed.games, [], true, nowMs,
                Poll.seedForGames(parsed.games), iso(day(id)), today).intervalMs
        }
        next.dueAt = nowMs + Poll.spreadIntervalMs(next.intervalMs, jitter)
        // Keep recent slates for quick return navigation without unbounded growth.
        const recent = Object.assign({}, cache)
        delete recent[slot]
        recent[slot] = next
        if (Object.keys(recent).length > 16)
            delete recent[Object.keys(recent).find(k => !selected.some(league => key(league) === k))]
        cache = recent
    }
}

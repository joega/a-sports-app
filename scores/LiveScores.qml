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
    // Date-only consumers can still request a single specific slate. The main
    // session always reserves the live slate alongside the one being browsed.
    property bool keepLive: false
    property var leagues: ["nhl", "mlb"]
    // Detached windows share this scheduler and its per-host limits. Only
    // distinct explicit dates need extra work. An empty date uses liveGames.
    property var windowViews: []
    // The shell has a single shared browser, separate from the three
    // detachable windows and the main app's current date.
    property var panelView: null
    readonly property var windowRequests: {
        const requests = {}
        for (const view of windowViews.slice(0, 3).concat(panelView ? [panelView] : [])) {
            const date = view.date
            if (typeof date !== "string" || !/^\d{8}$/.test(date) || !Dates.isDateKey(iso(date)))
                continue
            const leagues = selected.includes(view.league) ? [view.league] : selected
            requests[date] = Array.from(new Set((requests[date] ?? []).concat(leagues)))
        }
        return requests
    }
    readonly property var extraDates: Object.keys(windowRequests)
    property var transport: ScoreTransport
    property var standingsFixtures: ({})
    property var scheduleStorage: null
    property var scheduleFixtures: ({})
    readonly property BrowseQueue browse: BrowseQueue { scores: root }
    property var recordTeams: []
    readonly property TeamGameFeed teamFeed: TeamGameFeed { scores: root }
    onRecordTeamsChanged: reconcile(false)
    property var clubDemand: []
    readonly property RadioListings clubs: RadioListings { scores: root }
    onClubDemandChanged: if (ready) clubs.sync()
    readonly property StandingsService standings: StandingsService { scores: root }
    readonly property ScheduleService schedule: ScheduleService { scores: root; storage: root.scheduleStorage }
    readonly property var teamCatalog: Hockey.listTeams().concat(Teams.listTeamsForLeagues(
        Catalog.listLeagues().filter(item => item.provider === "espn").map(item => item.id)))
    readonly property string activeDate: dateKey || Dates.providerDateKey(today)
    readonly property var selected: Array.from(new Set(Array.from(leagues)))
        .filter(id => typeof id === "string" && Catalog.getLeague(id)?.id === id)
    // Separate the immutable game arrays from poll metadata. A successful
    // refresh can update deadlines and freshness without changing any game.
    property var slates: ({})
    readonly property var games: selected.reduce((rows, id) =>
        rows.concat(slates[key(id)] ?? []), [])
    readonly property var liveGames: !dateKey ? games : selected.reduce((rows, id) =>
        rows.concat(slates[id + ":" + liveDay(id)] ?? []), [])
    readonly property string liveSnapshot: dateKey ? JSON.stringify(statuses(true)) : statusSnapshot
    readonly property var liveStatusByLeague: dateKey ? JSON.parse(liveSnapshot) : statusByLeague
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
    onWindowRequestsChanged: if (ready) reconcile()

    function liveDay(id) {
        return overnight[id] || Dates.providerDateKey(today)
    }

    function wanted(id, date) {
        return selected.includes(id) && (date === day(id) || (keepLive && date === liveDay(id))
            || !!windowRequests[date]?.includes(id) || !!teamFeed.days[id]?.includes(date))
    }

    function day(id) {
        return dateKey || liveDay(id)
    }

    function key(id) {
        return id + ":" + day(id)
    }

    function iso(date) {
        return date.replace(/^(\d{4})(\d{2})(\d{2})$/, "$1-$2-$3")
    }

    function reconcile(clearManual = true) {
        if (!ready)
            return
        invalidateRadio()
        if (clearManual) manualKeys = []
        for (const request of Object.values(pending)) {
            if (enabled && wanted(request.league, request.date))
                continue
            // A transfer already on the wire must still establish its host's gap.
            // Date navigation can return before this transfer completes.
            // finish() checks current demand again. Explicitly disabling the
            // feed or league still invalidates the old transfer permanently.
            if (!enabled || !selected.includes(request.league))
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
        invalidateRadio()
    }

    function routeFor(id, date = day(id)) {
        if (!id || Catalog.getLeague(id)?.id !== id)
            return null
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

    function statuses(live = false, explicitDate = "") {
        const rows = {}
        for (const id of selected) {
            const date = explicitDate || (live ? liveDay(id) : day(id))
            const current = cache[id + ":" + date] ?? {}
            const route = routeFor(id, date)
            const pause = route ? Outcome.remaining(cooldowns, route.url, nowMs) : 0
            const resume = route ? (pause ? nowMs + pause : 0)
                : id === "mlb" && mlbHealth.espn && mlbHealth["mlb-stats"]
                ? Math.min(...Object.values(mlbHealth).map(h => h.lastFailureAtMs + Fallback.COOLDOWN_MS)) : 0
            // A successful idle slate can legitimately go hours between polls.
            const stale = current.stale || (current.hasData
                && nowMs > current.dueAt + Freshness.MIN_STALE_THRESHOLD_MS)
            const state = resume > nowMs ? "paused" : stale ? "stale" : current.hasData ? "fresh"
                : current.errorCode || !route ? "error" : "loading"
            rows[id] = {state, date, updatedAt: Date.parse(current.lastSuccessAt) || 0,
                refreshing: !!pending[id] && !pending[id].discard && pending[id].date === date,
                retryAt: Math.max(current.dueAt ?? 0, resume, hostReady[route?.host] ?? 0),
                failures: current.failures ?? 0, sharedPause: pause > 0, nextProvider: route?.provider ?? "",
                lastProvider: current.provider ?? "",
                provider: current.provider ?? route?.provider ?? "", errorCode: current.errorCode ?? ""}
        }
        return rows
    }

    function refreshPanel(date, league) {
        if (!enabled)
            return
        const slots = []
        for (const id of selected) {
            if (league && league !== id)
                continue
            const target = date || liveDay(id)
            if (wanted(id, target) && pending[id]?.date !== target)
                slots.push(id + ":" + target)
        }
        manualKeys = Array.from(new Set(manualKeys.concat(slots)))
        poll(Date.now())
    }

    function refresh() {
        poll(Date.now(), true)
    }

    function poll(time, manual = false) {
        if (!enabled || !Number.isFinite(time))
            return
        roll(time)
        if (radioDemand && nowMs >= nextRadioCheck)
            requestRadio(radioDemand)
        if (liveRadioDay)
            hydrateRadio(liveRadioDay)
        for (const date of teamFeed.radioDates)
            hydrateRadio(date)
        // A refresh covers every league on this date, including those that
        // must wait behind another league on the same host.
        if (manual)
            manualKeys = selected.filter(id => pending[id]?.date !== day(id) || pending[id].discard)
                .map(id => key(id))
        browse.advance(true)
        // Due live and visible slates stay ahead of background discovery.
        // All dates share pending slots, host pacing and cooldowns.
        const order = []
        function add(id, date, background = false) {
            const slot = id + ":" + date
            const due = teamFeed.deadline(id, date, cache[slot])
            if (manualKeys.includes(slot) || nowMs >= due)
                order.push({id, date, slot, due, background})
        }
        if (keepLive)
            selected.forEach(id => add(id, liveDay(id)))
        for (const id of selected)
            if (!keepLive || day(id) !== liveDay(id))
                add(id, day(id))
        for (const date of extraDates)
            for (const id of windowRequests[date])
                if (date !== day(id) && (!keepLive || date !== liveDay(id)))
                    add(id, date)
        for (const [id, dates] of Object.entries(teamFeed.days))
            for (const date of dates)
                if (date !== day(id) && (!keepLive || date !== liveDay(id)) && !windowRequests[date]?.includes(id))
                    add(id, date, true)
        order.sort((a, b) => a.background - b.background || a.due - b.due
            || (a.background ? Number(a.date) - Number(b.date) : 0))
        for (const {id, date, slot} of order) {
            const route = routeFor(id, date)
            if (!route || pending[id] || hostBusy(route.host)
                || Outcome.remaining(cooldowns, route.url, nowMs) > 0)
                continue
            if (manualKeys.includes(slot))
                manualKeys = manualKeys.filter(key => key !== slot)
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
        if (!request.discard && enabled && selected.includes(id))
            browse.completeMatchingDay(request, response)
        if (request.discard || !enabled || !wanted(id, request.date))
            return
        const parsed = outcome.code ? null : parse(request.provider, response.body, id, request.dateKey)
        if (id === "mlb")
            mlbHealth = !parsed || parsed.errors.length
                ? Fallback.recordFailure(mlbHealth, request.provider, time)
                : Fallback.recordSuccess(mlbHealth, request.provider)
        publish(id, parsed, outcome.code, request.provider, request.date)
    }

    function releaseHost(request, response) {
        const outcome = Outcome.decode(response?.exitCode, response?.body)
        const time = Number.isFinite(response?.completedAt) ? Math.max(nowMs, response.completedAt) : nowMs
        hostReady = Object.assign({}, hostReady, {[request.host]: time + 3000})
        cooldowns = Outcome.record({cooldowns: cooldowns.cooldowns}, request.url, outcome, time)
        nowMs = time
        return outcome
    }

    function parse(provider, body, league = "mlb", expectedDay = "") {
        if (!Response.bodyWithinLimit(body))
            return null
        try {
            const payload = JSON.parse(body)
            const parsed = provider === "mlb-stats" ? Stats.parseScoreResponse(payload)
                : provider === "nhl" ? Nhl.parseScoreResponse(payload)
                                     : Espn.parseScoreboardResponse(payload, league)
            if (expectedDay && !parsed.errors.length)
                parsed.incomplete = !teamFeed.complete(provider, payload, expectedDay, parsed.games)
            return parsed
        } catch (error) {
            return null
        }
    }

    // ESPN is normally the MLB scoreboard. Fetch the league's radio listings
    // for visible game controls through the same paced queue as calendar reads.
    // A stable slate can outlive the listings, so poll() also checks the deadline.
    property string radioDemand: ""
    onRadioDemandChanged: if (radioDemand) requestRadio(radioDemand)
    // Reminders can reserve only the current MLB slate, independently of
    // whichever day the picker is showing.
    property string reminderRadioDay: ""
    readonly property string liveRadioDay: enabled && keepLive && selected.includes("mlb")
        && reminderRadioDay === liveDay("mlb") ? reminderRadioDay : ""
    property string radioDay: ""
    property var radioCache: ({})
    property var radioPending: ({})
    readonly property double nextRadioCheck: radioCache[radioDay]?.expires ?? 0
    readonly property var mlbRadio: radioCache[radioDay]?.rows ?? []
    function wantsRadio(date) {
        return enabled && selected.includes("mlb")
            && (date === radioDay || date === liveRadioDay || teamFeed.radioDates.includes(date))
    }
    function invalidateRadio() {
        clubs.sync()
        if (!enabled || !selected.includes("mlb") || radioDay !== day("mlb"))
            radioDay = ""
        for (const date of Object.keys(radioPending)) {
            if (!wantsRadio(date)) {
                browse.cancel("radio:" + date)
                delete radioPending[date]
            }
        }
        for (const [date, item] of Object.entries(radioCache)) {
            if (!wantsRadio(date) || nowMs >= item.expires || nowMs < item.fetched) {
                const next = Object.assign({}, radioCache)
                delete next[date]
                radioCache = next
            }
        }
    }

    function requestRadio(date) {
        if (!enabled || !selected.includes("mlb") || date !== day("mlb")
                || !/^\d{8}$/.test(date) || !Dates.isDateKey(iso(date)))
            return
        invalidateRadio()
        radioDay = date
        hydrateRadio(date)
    }

    // The picker, reminders and recording rules share a single paced lookup per date.
    function hydrateRadio(date) {
        if (radioPending[date] || radioCache[date]) return
        const dateKey = iso(date)
        const route = {league: "mlb", dateKey, kind: "mlb-radio",
                       url: Stats.buildScoreUrl(dateKey) + ",broadcasts"}
        if (browse.enqueue("radio:" + date, route, response => {
            delete radioPending[date]
            if (!wantsRadio(date)) return
            const result = response.exitCode === 0 ? parse("mlb-stats", response.body, "mlb", dateKey) : null
            const ok = result && !result.errors.length && !result.incomplete && result.games.length > 0
            const rows = !ok ? [] : result.games.map(g => ({id: g.id, a: g.awayTeam.id, b: g.homeTeam.id,
                start: Date.parse(g.startTime), timeKnown: g.timeKnown !== false, radio: g.radio}))
            radioCache = Object.assign({}, radioCache, {[date]: {
                rows, fetched: nowMs, expires: nowMs + (ok ? teamFeed.freshMs : 60000)}})
        }))
            radioPending[date] = true
    }

    function applyFixture(id, rows, time, errorCode = "", live = false) {
        if (enabled || !selected.includes(id))
            return
        roll(time)
        publish(id, errorCode ? null : {games: rows, errors: []}, errorCode, "fixture", live ? liveDay(id) : day(id))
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

    function publish(id, parsed, errorCode, provider, date = day(id)) {
        const slot = id + ":" + date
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
            next.incomplete = !!parsed.incomplete
            next.intervalMs = Poll.selectCadence(parsed.games, [], true, nowMs,
                Poll.seedForGames(parsed.games), iso(date), today).intervalMs
        }
        next.dueAt = nowMs + Poll.spreadIntervalMs(next.intervalMs, jitter)
        // Keep recent slates for quick return navigation without unbounded growth.
        const recent = Object.assign({}, cache)
        delete recent[slot]
        recent[slot] = next
        const limit = 16 + extraDates.length * selected.length
        for (const k of Object.keys(recent)) {
            if (Object.keys(recent).length <= limit)
                break
            const [league, date] = k.split(":")
            if (!wanted(league, date))
                delete recent[k]
        }
        // Providers return plain data. Compare the complete normalized
        // games so changes to coverage, clocks and venue details count too.
        // Fixtures can mutate previously published objects in place.
        const changed = !old || old.provider === "fixture" || provider === "fixture"
            || old.games.length !== next.games.length
            || JSON.stringify(old.games) !== JSON.stringify(next.games)
        if (!changed) {
            next.games = old.games
            if (!next.stale)
                next.lastKnownGames = old.games
        }
        if (changed || Object.keys(slates).length !== Object.keys(recent).length) {
            const rows = {}
            for (const key of Object.keys(recent))
                rows[key] = recent[key].games
            slates = rows
        }
        cache = recent
    }
}

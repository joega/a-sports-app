import QtQuick
import "model/DateModel.js" as Dates
import "model/ResponsePolicy.js" as Response
import "providers/LeagueCatalog.js" as Catalog
import "model/TransportOutcome.js" as Transport
import "providers/NhlProvider.js" as Nhl
import "providers/EspnProvider.js" as Espn

// One session snapshot per supported league. Reading a table, including
// from pregame Details, never starts work or changes scoreboard baselines.
QtObject {
    id: service
    required property var scores
    readonly property var leagues: scores.selected.filter(id =>
        Catalog.getLeague(id).standingsSupported)
    property bool masked: false
    readonly property string today: scores.today
    readonly property int freshMs: 15 * 60000
    readonly property int retryMs: 60000
    property var cache: ({})
    property var visitors: []
    property double clock: 0

    // Avoid disturbing list selection on every scoreboard tick.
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

    function urlFor(id) {
        return id === "nhl" ? Nhl.buildStandingsUrl(today) : Espn.buildStandingsUrl(id)
    }

    function store(id, data) {
        cache = Object.assign({}, cache, {[id]: data})
    }

    function cancel(id) {
        const item = cache[id]
        if (item?.token) {
            store(id, Object.assign({}, item, {token: null}))
            scores.browse.cancel(item.key)
        }
    }

    function release(owner = service) {
        const old = visitors.find(item => item.owner === owner)
        if (!old)
            return
        visitors = visitors.filter(item => item.owner !== owner)
        if (!visitors.some(item => item.id === old.id))
            cancel(old.id)
    }

    function checkVisitors() {
        for (const item of visitors)
            if (masked || !leagues.includes(item.id))
                release(item.owner)
    }
    onMaskedChanged: checkVisitors()
    readonly property bool live: scores.enabled
    onLiveChanged: {
        for (const item of visitors)
            release(item.owner)
        cache = {}
    }
    onLeaguesChanged: checkVisitors()
    onTodayChanged: {
        // Only the NHL URL changes at local midnight. A stale response
        // cannot replace the new day's table, even if already on the wire.
        const viewer = visitors.find(item => item.id === "nhl")
        if (viewer) {
            cancel("nhl")
            load("nhl", false, viewer.owner)
        }
    }

    function table(id) {
        const available = !masked && leagues.includes(id)
        const item = available ? cache[id] : null
        const paused = available && scores.enabled
            && Transport.remaining(scores.cooldowns, urlFor(id), clock) > 0
        const loading = !!item?.token
        const hasData = !!item?.rows
        const expired = hasData && scores.enabled
            && (item.url !== urlFor(id) || clock - item.updated >= freshMs)
        const error = item?.error ?? ""
        const stale = hasData && (expired || !!error)
        const canRefresh = available && scores.enabled && !loading && !paused
            && (item?.checkedUrl !== urlFor(id) || clock - item.checked >= retryMs)
        const message = masked ? qsTr("Standings hidden in spoiler mode.")
            : !available ? qsTr("Enable a league with standings.")
            : loading ? (hasData ? qsTr("Refreshing standings…") : qsTr("Loading standings…"))
            : paused ? qsTr("Provider paused. Try again later.")
            : !scores.enabled && error === "partial-data" ? qsTr("Local fixture replay · Partial standings")
            : error === "partial-data" ? qsTr("Standings update incomplete.")
            : error ? (hasData ? qsTr("Update failed. Showing previous standings.") : qsTr("Standings unavailable."))
            : expired ? qsTr("Showing previous standings. Refresh to update.")
            : !scores.enabled ? qsTr("Local fixture replay") : ""
        return {leagueId: id, rows: item?.rows ?? [], groups: item?.groups ?? [], season: item?.season ?? null,
            hasData, stale, loading, canRefresh, message, errorCode: error, errorSummary: error ? message : "",
            lastSuccessAt: hasData ? new Date(item.updated).toISOString() : ""}
    }

    // Returning from a team schedule resumes ownership for the next local
    // midnight without treating Back as a refresh, even for stale tables.
    function observe(id, owner) {
        const old = visitors.find(item => item.owner === owner)
        if (old && old.id !== id)
            release(owner)
        if (masked || !leagues.includes(id) || !Dates.isDateKey(today))
            return false
        if (!old || old.id !== id)
            visitors = visitors.concat({owner, id})
        clock = scores.nowMs
        return true
    }

    function load(id, force = false, owner = service) {
        if (!observe(id, owner))
            return false
        const state = table(id)
        if (state.loading || (scores.enabled && !state.canRefresh)
                || (state.hasData && !state.stale && !force))
            return false
        const url = urlFor(id)
        const key = "standings:" + url
        const token = {}
        store(id, Object.assign({}, cache[id], {key, token}))
        const done = response => complete(id, url, token, response)
        if (!scores.enabled) {
            done({exitCode: 0, body: scores.standingsFixtures[id]})
            return true
        }
        // BrowseQueue checks the host again at dispatch, after due scores.
        if (scores.browse.enqueue(key, {kind: "standings", league: id, dateKey: today, url}, done))
            return true
        done(null)
        return false
    }

    function parse(id, body) {
        if (!Response.bodyWithinLimit(body))
            return null
        try {
            const payload = JSON.parse(body)
            const parsed = id === "nhl" ? Nhl.parseStandingsResponse(payload)
                : Espn.parseStandingsResponse(payload, id)
            return parsed.rows.length ? parsed : null
        } catch (error) {
            return null
        }
    }

    function complete(id, url, token, response) {
        const prior = cache[id]
        if (prior?.token !== token)
            return
        clock = scores.nowMs
        const result = response?.exitCode === 0 ? parse(id, response.body) : null
        const error = !result ? (response?.exitCode === 0 ? "invalid-data" : "unavailable")
            : result.errors.length ? "partial-data" : ""
        // Keep the last complete table on a failed or partial refresh. A
        // partial first load may be displayed, but cannot supply NBA records.
        const data = result && (!error || !prior.rows)
            ? {url, updated: clock, rows: result.rows, groups: result.groups, season: result.season}
            : prior
        store(id, Object.assign({}, data, {token: null, error, checked: clock, checkedUrl: url}))
    }
}

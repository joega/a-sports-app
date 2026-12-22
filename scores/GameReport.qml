import QtQuick
import "providers/EspnGameReport.js" as Espn
import "providers/LeagueGameReport.js" as League
import "model/TransportOutcome.js" as Outcome
import "model/ResponsePolicy.js" as Response

// Owned by one Details dialog. Never add a report to the score or alert cache.
// The NHL has two endpoints. The other providers share one response across tabs.
QtObject {
    id: report
    required property var scores
    required property var game
    required property string day
    required property string section
    readonly property bool eligible: !!game && ["live", "intermission", "final"].includes(game.status)
        && scores.selected.includes(game.league) && !!urlFor(game, "box")
    readonly property string identity: eligible ? JSON.stringify([game.league, game.providerGameId,
        game.venueProvider, game.awayTeam?.providerTeamId, game.homeTeam?.providerTeamId, day, game.status === "final"]) : ""
    readonly property string kind: ["scoring", "plays"].includes(section) ? "plays" : "box"
    readonly property string url: identity && section !== "overview" ? urlFor(game, kind) : ""
    readonly property string key: url ? identity + url : ""
    property var cache: ({})
    property string pending: ""
    readonly property var entry: key ? cache[key] : null
    readonly property var data: entry?.data ?? null
    readonly property bool loading: !!key && pending === key
    readonly property bool failed: !!entry?.failed
    readonly property bool canRefresh: !!key && !loading && scores.enabled
        && (!entry || scores.nowMs - entry.attempt >= 10000)
        && !Outcome.remaining(scores.cooldowns, url, scores.nowMs)
    readonly property Timer tick: Timer {
        interval: 5000
        repeat: true
        running: !!report.key && report.game?.status !== "final" && report.scores.enabled
        onTriggered: report.load(false)
    }

    function urlFor(row, type) {
        return League.url(row, type) || Espn.url(row)
    }
    function routeFor(row, type) {
        return {kind: "game-" + type, league: row.league, dateKey: scores.iso(day),
                providerGameId: row.providerGameId, url: urlFor(row, type)}
    }
    function cancel() {
        if (pending)
            scores.browse.cancel(pending)
        pending = ""
    }
    onIdentityChanged: cache = ({})
    onKeyChanged: {
        cancel()
        if (key)
            Qt.callLater(load, false)
    }
    Component.onDestruction: if (scores) cancel()

    function load(force) {
        if (!key || pending || (force && !canRefresh))
            return
        if (!force && entry && (game.status === "final" || scores.nowMs - entry.attempt < 60000))
            return
        const request = key
        const row = game
        const type = kind
        pending = request
        if (!scores.browse.enqueue(request, routeFor(row, type), reply => complete(request, row, type, reply)))
            complete(request, row, type, null)
    }
    function complete(request, row, type, reply) {
        if (!request || pending !== request || request !== key)
            return
        pending = ""
        let result = null
        // HttpTransport enforces the byte limit. Large summaries can exceed
        // the more conservative scoreboard character budget.
        if (reply?.exitCode === 0 && typeof reply.body === "string" && reply.body.length <= Response.MAX_RESPONSE_BYTES) {
            try {
                const payload = JSON.parse(reply.body)
                result = League.url(row, type) ? League.parse(row, payload, type) : Espn.parse(row, payload)
            } catch (error) {
                result = null
            }
        }
        const stamp = scores.nowMs
        cache = Object.assign({}, cache, {[request]: {
            data: result || entry?.data, failed: !result, attempt: stamp,
            updated: result ? stamp : entry?.updated
        }})
    }
}

import QtQuick
import "model/TransportOutcome.js" as Transport

// Due scores have priority until a browse job has waited 20 seconds. Browsing
// shares its reservations, cooldowns and request IDs, never its baselines.
QtObject {
    required property var scores
    property var pending: []
    property var active: null

    function enqueue(key, route, callback) {
        const host = Transport.origin(route.url)
        if (!scores.enabled || !host
                || !scores.selected.includes(route.league) || pending.length >= 32
                || pending.some(job => job.key === key))
            return false
        // A user can leave and return while the original read is already
        // on the wire. Reattach to it instead of sending another request.
        if (active?.key === key) {
            if (active.callback || active.route.url !== route.url)
                return false
            active.callback = callback
            return true
        }
        pending = pending.concat({key, queued: scores.nowMs, route: Object.assign({}, route, {host}), callback})
        return true
    }

    function cancel(key) {
        pending = pending.filter(job => job.key !== key)
        if (active?.key !== key)
            return
        active.callback = null
        if (typeof scores.transport.cancelPending === "function" && scores.transport.cancelPending(active.id)) {
            active = null
        }
    }

    function advance(overdueOnly = false) {
        if (active || !pending.length)
            return
        for (const job of pending) {
            const route = job.route
            if (!scores.enabled || !scores.selected.includes(route.league)
                    || Transport.remaining(scores.cooldowns, route.url, scores.nowMs) > 0) {
                cancel(job.key)
                job.callback({exitCode: 4, body: "", completedAt: scores.nowMs})
                continue
            }
            if ((overdueOnly && scores.nowMs - job.queued < 20000) || scores.hostBusy(route.host))
                continue
            cancel(job.key)
            const id = ++scores.sequence
            active = Object.assign({}, job, {id})
            scores.transport.request(Object.assign({}, route, {id, startedAt: scores.nowMs}),
                response => finish(id, response))
            return
        }
    }

    // A calendar day queued behind a scoreboard read can validate the
    // same response itself. Share failures too, so retries stay paced.
    function completeMatchingDay(request, response) {
        const job = pending.find(item => item.route.url === request.url
            && item.route.league === request.league && item.route.dateKey === request.dateKey)
        if (job) {
            cancel(job.key)
            job.callback(response)
        }
    }

    function finish(id, response) {
        if (active?.id !== id)
            return
        const job = active
        active = null
        scores.releaseHost(job.route, response)
        if (!job.callback)
            return
        job.callback(scores.enabled && scores.selected.includes(job.route.league) ? response
            : {exitCode: 4, body: "", completedAt: scores.nowMs})
    }
}

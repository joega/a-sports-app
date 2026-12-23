.pragma library
.import "ListeningProgress.js" as Progress

// A retry belongs to the same show. Count its window once, but include
// the audio from each part and keep a link to the affected file.
function history(recordings) {
    const counts = {complete: 0, partial: 0, missed: 0, error: 0, recording: 0, missing: 0}
    const rows = []
    for (const parts of Progress.index(recordings).groups.values()) {
        const active = parts.find(r => r.status === "recording")
        const problem = parts.find(r => r.status !== "complete")
        const row = active || problem || parts[0]
        const status = active ? "recording" : parts.length > 1 && parts.some(r => r.playable)
            ? "partial" : row.status
        counts[status]++
        const start = Date.parse(row.captureStart || row.plannedStart)
        const end = Date.parse(row.captureEnd || row.plannedEnd)
        let seconds = 0, gap = 0
        for (let i = 0; i < parts.length; ++i) {
            seconds += parts[i].durationSeconds || 0
            if (i) {
                // Wall-clock timestamps cannot establish exact audio boundaries.
                const elapsed = Date.parse(parts[i].startedAt) - Date.parse(parts[i - 1].endedAt)
                gap += elapsed > 0 ? elapsed / 1000 : NaN
            }
        }
        const reason = parts.find(r => r.reason)?.reason || ""
        rows.push({row, status, reason, start, planned: (end - start) / 1000,
            seconds, gap, parts: parts.length})
    }
    return {counts, rows}
}

// Snapshot order reflects when a recording was added. Overlapping shows
// can finish in another order. A recovered show is still one partial capture.
function recent(recordings) {
    const result = {success: null, issue: null}
    for (const entry of history(recordings).rows) {
        if (entry.status === "recording")
            continue
        const key = entry.status === "complete" ? "success" : "issue"
        const end = Date.parse(entry.row.endedAt)
        const time = entry.status !== "missed" && isFinite(end) ? end : entry.start
        if (!result[key] || !isFinite(result[key].time) || time > result[key].time)
            result[key] = {row: entry.row, status: entry.status, reason: entry.reason, time}
    }
    return result
}

// Only the next occurrence of each rule is in the snapshot. Check those
// padded windows against running captures. Touching endpoints share a slot.
function bookings(schedules, recordings, limit, now = Date.now()) {
    const plan = Progress.schedules(schedules, now)
    let ends = recordings.filter(r => r.status === "recording")
        .map(r => Date.parse(r.captureEnd || r.plannedEnd))
    const conflicts = []
    for (const rule of plan.upcoming) {
        const start = Date.parse(rule.nextCaptureStart || rule.nextStart)
        const end = Date.parse(rule.nextCaptureEnd || rule.nextEnd)
        ends = ends.filter(t => t > start)
        if (limit > 0 && ends.length >= limit)
            conflicts.push(rule)
        if (end > start)
            ends.push(end)
    }
    return {next: plan.next, conflicts}
}

function duration(seconds) {
    if (!(seconds >= 0))
        return "—"
    const n = Math.round(seconds)
    return Math.floor(n / 60) + ":" + String(n % 60).padStart(2, "0")
}

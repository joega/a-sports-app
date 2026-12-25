.pragma library
.import "ListeningProgress.js" as Progress

// Only report the control the recorder observed, never who used it.
function stopLabel(reason) {
    switch (reason) {
    case "stopped by user via Library": return qsTr("Stop requested from Library")
    case "stopped by user via compact player": return qsTr("Stop requested from compact player")
    case "stopped by user": return qsTr("Stop requested · Control unknown")
    default: return ""
    }
}

function outcome(row) {
    const reason = row.reason || ""
    const first = reason.split("; ")[0]
    const label = stopLabel(first)
    if (!label)
        return reason
    return label + (stopped(row) ? qsTr(" · Partial audio saved") : reason.slice(first.length))
}

// Keep the durable partial status. As in Yakker's RecordingNotices,
// only an unqualified stop is distinct from a capture problem.
function stopped(row) {
    return row.status === "partial" && row.playable && !!stopLabel(row.reason)
}

function recurring(row, schedules) {
    if (!row.scheduleId)
        return ""
    const rule = schedules.find(s => s.id === row.scheduleId)
    if (!rule || rule.kind === "once")
        return ""
    if (!rule.enabled)
        return qsTr("Weekly schedule paused")
    const start = Date.parse(rule.nextCaptureStart || rule.nextStart)
    return start > Date.now()
        ? qsTr("Weekly schedule on · Next capture %1").arg(Qt.formatDateTime(new Date(start), "ddd MMM d HH:mm t"))
        : qsTr("Weekly schedule on · Check Schedules for the next capture")
}

function guidance(row) {
    const reason = row.reason || ""
    if (row.status === "missing")
        return qsTr("Reconnect the drive or use Locate file to find the original audio.")
    if (row.status === "error" && stopLabel(reason))
        return qsTr("Stop was requested before any playable audio was saved.")
    if (reason.includes("storage cap") || reason.includes("free-space reserve"))
        return qsTr("Free disk space or review recording limits in Storage.")
    if (reason.includes("recording folder") || reason.includes("free space") || reason.includes("recording file"))
        return qsTr("Check the drive and folder permissions in Storage.")
    if (reason.includes("simultaneous recording"))
        return qsTr("Check overlapping schedules, padding and recording slots.")
    if (reason.includes("stream") || reason.includes("encoder") || reason.includes("no recoverable audio"))
        return qsTr("Test this station in Radio before the next recording.")
    if (reason.includes("app ") || reason.includes("suspend"))
        return qsTr("Keep the recorder running and the computer awake through the show.")
    return ""
}

// A retry belongs to the same show. Count its window once, but include
// the audio from each part and keep a link to the affected file.
function history(recordings) {
    const counts = {complete: 0, stopped: 0, partial: 0, missed: 0, error: 0, recording: 0, missing: 0}
    const rows = []
    for (const parts of Progress.index(recordings).groups.values()) {
        const active = parts.find(r => r.status === "recording")
        const problem = parts.find(r => r.status !== "complete")
        const row = active || problem || parts[0]
        let status = row.status
        if (!active && parts.length > 1 && parts.some(r => r.playable))
            status = "partial"
        else if (parts.length === 1 && !row.parentId && stopped(row))
            status = "stopped"
        counts[status]++
        const start = Date.parse(row.captureStart || row.plannedStart)
        const last = parts[parts.length - 1]
        const end = Date.parse(last.captureEnd || last.plannedEnd)
        // Use the last capture's observed end, not audio length. Late starts
        // and retry gaps consume time too. Match the recorder's 2s tolerance.
        const ended = Date.parse(last.endedAt)
        const early = !active && last.status === "partial" && last.playable
            && ended >= Date.parse(last.startedAt) && end - ended > 2000
            ? (end - ended) / 1000 : 0
        let seconds = 0, gap = 0
        for (let i = 0; i < parts.length; ++i) {
            seconds += parts[i].durationSeconds || 0
            if (i) {
                // Wall-clock timestamps cannot establish exact audio boundaries.
                const elapsed = Date.parse(parts[i].startedAt) - Date.parse(parts[i - 1].endedAt)
                gap += elapsed > 0 ? elapsed / 1000 : NaN
            }
        }
        const reason = Array.from(new Set(parts.map(outcome).filter(Boolean))).join(" · ")
        rows.push({row, status, reason, start, endedAt: last.endedAt, planned: (end - start) / 1000,
            seconds, gap, early, parts: parts.length})
    }
    return {counts, rows}
}

// Snapshot order reflects when a recording was added. Overlapping shows
// can finish in another order. A recovered show is still one partial capture.
function recent(recordings) {
    const result = {success: null, issue: null}
    for (const entry of history(recordings).rows) {
        if (entry.status === "recording" || entry.status === "stopped")
            continue
        const key = entry.status === "complete" ? "success" : "issue"
        const end = Date.parse(entry.endedAt)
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

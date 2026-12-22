.pragma library

function groupKey(row) {
    return row?.showId || row?.id || ""
}

// Keep exact file IDs for bookmarks, edits and links into a recovered show.
function index(rows) {
    const byId = new Map(), groups = new Map()
    for (const row of rows) {
        byId.set(row.id, row)
        const key = groupKey(row)
        if (!groups.has(key))
            groups.set(key, [])
        groups.get(key).push(row)
    }
    for (const parts of groups.values()) {
        if (parts.length > 1) {
            // Older snapshots list files newest first and omit part numbers.
            parts.reverse()
            if (parts.every(r => r.showPart))
                parts.sort((a, b) => a.showPart - b.showPart)
        }
    }
    return {byId, groups}
}

function partState(row) {
    if (row.status === "recording")
        return "active"
    if (!row.playable)
        return "unavailable"
    if (row.playbackCompleted)
        return "played"
    // An explicit rewind to zero still records a listening timestamp.
    return row.lastPlayedAt || row.resumePosition > 0 ? "resume" : "unplayed"
}

function describe(key, parts, savedId, atEnd) {
    const active = parts.find(r => r.status === "recording")
    const first = parts.find(r => r.playable)
    const current = savedId && parts.find(r => r.id === savedId && r.playable)
    const entry = {key, parts, row: active || first || parts[0], position: 0,
        state: active ? "active" : "unavailable", lastPlayed: 0}
    if (active || !first)
        return entry

    let latest
    for (const part of parts) {
        const time = part.lastPlayedAt ? Date.parse(part.lastPlayedAt) : 0
        if (time > entry.lastPlayed) {
            entry.lastPlayed = time
            latest = part
        } else if (!entry.lastPlayed && part.playable && (part.resumePosition > 0 || part.playbackCompleted)) {
            latest = part
        }
    }
    // The live player can be ahead of the most recent recorder checkpoint.
    // The caller reads its live position separately to avoid regrouping on ticks.
    if (current && !atEnd) {
        entry.row = current
        entry.state = "resume"
        entry.position = current.resumePosition || 0
        entry.lastPlayed = Infinity
        return entry
    }

    const meta = parts[0]
    const target = meta.showResumeId && parts.find(r => r.id === meta.showResumeId && r.playable)
    if (target) {
        entry.row = target
        entry.state = meta.showResumeState === "replay" ? "played"
            : meta.showResumeState === "resume" ? "resume" : "unplayed"
        // A zero position (omitted in JSON) overrides stale per-file progress.
        entry.position = meta.showResumePosition || 0
    } else if (current && atEnd) {
        entry.state = "played"
    } else if (!latest) {
        entry.state = "unplayed"
    } else if (latest.playable && !latest.playbackCompleted) {
        entry.row = latest
        entry.state = "resume"
        entry.position = latest.resumePosition >= latest.durationSeconds ? 0 : latest.resumePosition || 0
    } else {
        // Older helpers may omit show metadata. Follow the next playable part.
        const next = parts.slice(parts.indexOf(latest) + 1).find(r => r.playable && !r.playbackCompleted)
        entry.row = next || first
        entry.state = next ? "resume" : "played"
    }
    return entry
}

function recordings(rows, savedId = "", atEnd = false) {
    const result = index(rows)
    result.byKey = new Map()
    result.all = []
    result.active = []
    result.unplayed = []
    result.resume = []
    result.played = []
    result.unavailable = []
    for (const [key, parts] of result.groups) {
        const entry = describe(key, parts, savedId, atEnd)
        entry.order = result.all.length
        result.byKey.set(key, entry)
        result.all.push(entry)
        result[entry.state].push(entry)
    }
    result.resume.sort((a, b) => b.lastPlayed - a.lastPlayed || a.order - b.order)
    return result
}

function schedules(rows, nowMs = Date.now()) {
    // Preview includes a running occurrence until its post-roll ends. Only
    // future capture starts belong in Upcoming, including pre-roll.
    const ranked = rows.map((row, order) => {
        const start = Date.parse(row.nextCaptureStart || row.nextStart || "")
        const rank = !row.enabled ? 2 : start > nowMs ? 0 : 1
        return {row, rank, start, order}
    })
    // Preserve snapshot order on ties without sorting by spoiler-sensitive titles.
    ranked.sort((a, b) => a.rank - b.rank || (a.rank === 0 ? a.start - b.start : 0) || a.order - b.order)
    const all = ranked.map(r => r.row)
    const upcoming = ranked.filter(r => r.rank === 0).map(r => r.row)
    return {all, upcoming, next: upcoming[0] || null}
}

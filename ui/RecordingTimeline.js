.pragma library

// The recorder writes UTC RFC3339Nano. Normalize to the millisecond precision
// of event timestamps before parsing, and reject impossible calendar dates.
function recorderMs(value) {
    if (typeof value !== "string")
        return NaN
    const match = /^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(?:\.(\d{1,9}))?Z$/.exec(value)
    if (!match)
        return NaN
    const iso = match[1] + "." + ((match[2] || "") + "000").slice(0, 3) + "Z"
    const ms = Date.parse(iso)
    return ms > 0 && new Date(ms).toISOString() === iso ? ms : NaN
}

// The caller supplies the parts for one game. A positive broadcast delay
// puts the call later in the audio. Each retry has its own media clock.
function target(parts, atMs, leadMs = 12000, delayMs = 0) {
    if (!Array.isArray(parts) || !Number.isSafeInteger(atMs) || atMs <= 0
            || !Number.isSafeInteger(leadMs) || leadMs < 0 || !Number.isSafeInteger(delayMs))
        return null
    const time = atMs + delayMs
    if (!Number.isSafeInteger(time))
        return null

    let result = null
    for (const part of parts) {
        if (!part || part.playable !== true || (part.status !== "complete" && part.status !== "partial"))
            continue
        const start = recorderMs(part.startedAt)
        const end = recorderMs(part.endedAt)
        if (!(start <= time && time < end))
            continue

        // Sample count can differ slightly from reader time due to buffering.
        // Use the recorder's two-second timing tolerance, never stretch the
        // audio to cover a stall or infer an offset from scheduled padding.
        const eventMs = time - start
        if (result || typeof part.id !== "string" || !part.id.trim()
                || !Number.isFinite(part.durationSeconds))
            return null
        const duration = part.durationSeconds * 1000
        if (eventMs >= duration
                || Math.abs(end - start - duration) > 2000)
            return null
        result = {id: part.id, positionMs: Math.max(0, eventMs - leadMs), eventMs}
    }
    return result
}

.pragma library

// The recorder owns civil-time recurrence. Project its UTC intervals back
// onto the rule metadata without mutating the row used by the editor.
function project(schedules, forecast) {
    const rules = new Map(schedules.map(rule => [rule.id, rule]))
    const rows = []
    for (const item of forecast.occurrences) {
        const rule = rules.get(item.scheduleId)
        if (!rule?.enabled)
            continue
        rows.push(Object.assign({}, rule, {
            occurrenceKey: item.key, nextStart: item.start, nextEnd: item.end,
            nextCaptureStart: item.captureStart, nextCaptureEnd: item.captureEnd,
            estimatedBytes: item.estimatedBytes, skipped: !!item.skipped,
            conflict: false, overlap: []
        }))
    }
    return rows
}

// A clash involves everyone holding a slot at that instant. Do not predict
// which capture will win. Endpoints that touch share the same slot.
function plan(schedules, recordings, forecast, limit) {
    if (!forecast?.occurrences)
        return {rows: [], scheduled: schedules, conflicts: [], complete: false}
    const rows = project(schedules, forecast)
    const scheduled = rows.filter(r => !r.skipped)
    let active = recordings.filter(r => r.status === "recording").map(r => ({
        rule: r, end: Date.parse(r.captureEnd || r.plannedEnd)
    }))
    const conflicts = []
    for (const row of scheduled) {
        const start = Date.parse(row.nextCaptureStart)
        active = active.filter(other => other.end > start)
        if (limit > 0 && active.length >= limit) {
            const group = active.map(other => other.rule).concat(row)
            conflicts.push({start, group})
            for (const member of group) {
                if (!member.occurrenceKey || member.conflict)
                    continue
                member.conflict = true
                member.overlap = group.filter(r => r !== member).map(r => r.stationName)
                member.conflictAt = start
            }
        }
        active.push({rule: row, end: Date.parse(row.nextCaptureEnd)})
    }
    return {rows, scheduled, conflicts, complete: true}
}

// Estimate every requested window, even when slots clash. Resolving the
// conflict may let the recorder finish both shows. Never count a skip.
function capacity(week, state) {
    const forecast = state.forecast
    if (!week.complete || !forecast)
        return {available: false, shortfall: 0}
    const projected = week.scheduled.reduce((bytes, row) => bytes + row.estimatedBytes, forecast.activeBytes)
    const library = Math.max(0, state.settings.storageCapBytes - state.usedBytes)
    const disk = forecast.diskChecked ? forecast.diskBytes : null
    const available = disk === null ? library : Math.min(library, disk)
    return {available: true, projected, library, disk, shortfall: Math.max(0, projected - available),
        overLibrary: projected > library, overDisk: disk !== null && projected > disk}
}

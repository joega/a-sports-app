.pragma library

// The saved start is the listener's choice, not necessarily the game's old
// kickoff. Compare nominal times, excluding pre-roll and sub-minute precision.
function bookedStart(row) {
    return Date.parse(row.nextStart) || Date.parse(row.nextCaptureStart) + (row.preRollSeconds || 0) * 1000
}

function inspect(app, row) {
    if (!row?.gameId || row.teamGame || row.kind !== "once" || !row.enabled || !row.nextCaptureStart)
        return null
    const catalog = app.session.catalog, source = catalog.source
    if (!source)
        return null
    const now = source.nowMs, booked = bookedStart(row)
    if (!(Date.parse(row.nextCaptureStart) > now && booked >= Date.parse(row.nextCaptureStart)))
        return null
    const league = row.gameId.split(":")[0]
    // Keep today's game visible while the user is browsing another day.
    // A partial response or a missing game never implies a cancellation.
    const days = [source.liveStatusByLeague?.[league], source.statusByLeague?.[league]]
    let match = null
    for (const health of days) {
        if (!health || health.state !== "fresh" || health.errorCode || !(health.updatedAt > 0 && health.updatedAt <= now))
            continue
        const slate = source.cache[league + ":" + health.date]
        if (!slate?.hasData || slate.stale || slate.incomplete || slate.errorCode)
            continue
        const games = slate.games.filter(g => g.id === row.gameId || league + ":" + g.providerGameId === row.gameId)
        if (games.length > 1)
            return null
        if (!games.length)
            continue
        if (match && match.day !== health.date)
            return null
        match = {game: games[0], day: health.date, today: health === days[0]}
        if (days[0]?.date === days[1]?.date)
            break
    }
    if (!match || match.game.isValid === false)
        return null
    const game = match.game, radio = app.session.radio
    const projected = match.today ? radio?.liveRows : radio?.rows
    if (radio?.spoilerMode || projected?.[game.id]?.masked || (!projected && app.dvr.masked))
        return null
    const status = game.status
    // MLB groups delays and suspensions under the postponed status.
    if (status === "postponed" && /delay|suspend/i.test(game.statusDetail || "") && !/postpon/i.test(game.statusDetail))
        return null
    if (status === "postponed" || status === "canceled")
        return {row, status, booked, start: 0, listings: [], stationId: ""}
    const start = Math.floor(Date.parse(game.startTime) / 60000) * 60000
    if (status !== "scheduled" || game.timeKnown === false || !(start > now))
        return null
    const listings = app.dvr.listedStations(game.id, match.today)
    const stationId = listings.includes(row.stationId) ? "" : listings[0] || ""
    return {row, status, booked, start, listings, stationId}
}

function needsReview(info) {
    return !!info && (info.status !== "scheduled" || info.start !== info.booked || !!info.stationId)
}

function reviews(app) {
    return (app.dvr?.schedules ?? []).map(row => inspect(app, row)).filter(needsReview)
}

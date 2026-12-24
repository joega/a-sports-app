.pragma library
.import "../scores/model/DateModel.js" as Dates
.import "ListeningProgress.js" as Progress
.import "../scores/model/NotificationModel.js" as Notifications

// Both views read the cache. Only the foreground weekly agenda loads it.
function teamScope(catalog, radio) {
    const service = catalog.source.schedule
    const favorites = catalog.favoriteTeams.filter(id => catalog.enabledLeagues.includes(id.split(":")[0])
        && catalog.source.teamCatalog.some(t => t.id === id))
    const allowed = favorites.filter(id => !radio.standingsHidden(id.split(":")[0]))
    return {favorites, allowed, teams: allowed.slice(0, service?.favoriteLimit ?? 0)}
}

function scheduleRows(catalog, table, today) {
    const end = Dates.addDays(today, 7)
    return (table?.games ?? []).filter(g => g.dateKey >= today && g.dateKey < end).map(g => {
        const date = Dates.providerDateKey(g.dateKey)
        const row = catalog.row(g, false, {date, state: table.stale ? "stale" : "fresh"})
        return Object.assign(row, {sourceGame: g, day: g.dateKey, start: g.timeKnown ? row.start : 0})
    })
}

function openGame(app, game, table) {
    if (game.sourceGame) {
        app.showAgendaDetails(game.sourceGame, {overlay: "", date: game.gameDay},
            {stale: table.stale, partial: table.partial, updated: table.lastSuccessAt})
        return
    }
    if (app.session.catalog.dateKey)
        app.openLiveGame(game.id, "", true)
    else
        app.openGameDay(game.id)
}

// Use the spoiler-safe live projection, independently of the date or league
// currently selected in Following. A favorite on both sides is still one game.
// The schedule may use a different MLB ID from the scoreboard. Prefer a
// known ID, then a unique matchup at the exact same start time. Keep the
// schedule ID as an alias for team bookings even when the live row wins.
function weekGames(live, scheduled, today) {
    const result = Object.assign({}, live)
    const end = Dates.addDays(today, 7)
    const slate = Object.values(live)
    for (const game of scheduled) {
        if (game.day < today || game.day >= end)
            continue
        let match = live[game.id] || slate.find(row => row.providerId === game.id)
        if (!match && game.league === "MLB" && game.start) {
            const same = row => row.a === game.a && row.b === game.b && row.start === game.start
            const candidates = slate.filter(same)
            if (candidates.length === 1 && scheduled.filter(same).length === 1)
                match = candidates[0]
        }
        if (match)
            result[match.id] = Object.assign({}, match, {scheduleId: game.id})
        else if (["scheduled", "postponed", "live", "intermission"].includes(game.status))
            result[game.id] = game
    }
    return result
}

function timeline(games, favorites, watches, schedules, recordings, now, weekly = false) {
    const rows = [], byGame = new Map()
    for (const game of Object.values(games)) {
        if (!favorites.includes(game.a) && !favorites.includes(game.b) && !(watches[game.id] > now))
            continue
        const rank = game.masked ? 2 : game.live && !game.stale ? 0 : game.status === "scheduled" ? 1 : 3
        const entry = {game, rank, time: game.start || 0, id: "game-" + game.id}
        rows.push(entry)
        byGame.set(game.id, entry)
        if (game.scheduleId)
            byGame.set(game.scheduleId, entry)
        if (game.providerId)
            byGame.set(game.providerId, entry)
    }
    const today = Dates.localDateKey(now)
    const end = Dates.parseDateKey(Dates.addDays(today, weekly ? 7 : 1)).getTime()
    for (const rule of Progress.schedules(schedules, now).upcoming) {
        const time = Date.parse(rule.nextCaptureStart || rule.nextStart)
        if (time >= end)
            break
        const game = byGame.get(rule.gameId || rule.teamGame)
        if (game && !game.schedule) {
            game.schedule = rule
        } else {
            rows.push({schedule: rule, time, rank: 1, id: "schedule-" + (rule.occurrenceKey || rule.id)})
        }
    }
    for (const parts of Progress.index(recordings).groups.values()) {
        const active = parts.find(r => r.status === "recording")
        const last = parts[parts.length - 1]
        const time = Date.parse(last.endedAt || last.startedAt || last.plannedStart)
        if (!active && !(time >= now - 86400000 && time <= now))
            continue
        const recording = active || last
        const game = byGame.get(recording.gameId || recording.teamGame)
        if (game && !game.recording) {
            game.recording = recording
            if (active)
                game.rank = 0
        } else {
            rows.push({recording, time: time || 0, rank: active ? 0 : 3, id: "recording-" + recording.id})
        }
    }
    // Keep today's live-first order and recent recordings together. Later
    // days are chronological, with unknown start times last on each day.
    if (weekly) {
        for (const row of rows)
            row.day = row.game?.day || (row.schedule && !row.game ? Dates.localDateKey(row.time) : today)
    }
    return rows.sort((a, b) => weekly && a.day !== b.day ? a.day.localeCompare(b.day)
        : weekly && a.day > today ? (a.time || Infinity) - (b.time || Infinity)
        : a.rank - b.rank || (a.rank === 3 ? b.time - a.time : a.time - b.time))
}

// Evaluate quiet hours and team overrides at the reminder time, not now.
function reminder(game, catalog, daily, now) {
    if (!game || game.masked || game.stale || game.status !== "scheduled" || !game.start)
        return 0
    const raw = catalog.source.liveGames.find(row => row.id === game.id)
    if (!raw || raw.timeKnown === false)
        return 0
    const at = game.start - Notifications.reminderLead(raw, catalog.favoriteTeams, catalog.watches, daily, now) * 60000
    if (at <= now)
        return 0
    const status = catalog.source.liveStatusByLeague[raw.league]
    return status?.state === "fresh" && !status.errorCode
        && Notifications.gameEventEnabled("pregame-reminder", raw, catalog.favoriteTeams,
            catalog.watches, daily, at) ? at : 0
}

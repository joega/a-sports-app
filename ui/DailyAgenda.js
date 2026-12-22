.pragma library
.import "ListeningProgress.js" as Progress
.import "../scores/model/NotificationModel.js" as Notifications

// Use the spoiler-safe live projection, independently of the date or league
// currently selected in Following. A favorite on both sides is still one game.
function timeline(games, favorites, watches, schedules, recordings, now) {
    const rows = [], byGame = new Map()
    for (const game of Object.values(games)) {
        if (!favorites.includes(game.a) && !favorites.includes(game.b) && !(watches[game.id] > now))
            continue
        const rank = game.masked ? 2 : game.live && !game.stale ? 0 : game.status === "scheduled" ? 1 : 3
        const entry = {game, rank, time: game.start || 0, id: "game-" + game.id}
        rows.push(entry)
        byGame.set(game.id, entry)
        if (game.providerId)
            byGame.set(game.providerId, entry)
    }
    const tomorrow = new Date(now)
    tomorrow.setHours(24, 0, 0, 0)
    for (const rule of Progress.schedules(schedules, now).upcoming) {
        const time = Date.parse(rule.nextCaptureStart || rule.nextStart)
        if (time >= tomorrow.getTime())
            break
        const game = byGame.get(rule.gameId || rule.teamGame)
        if (game && !game.schedule) {
            game.schedule = rule
        } else {
            rows.push({schedule: rule, time, rank: 1, id: "schedule-" + rule.id})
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
    return rows.sort((a, b) => a.rank - b.rank || (a.rank === 3 ? b.time - a.time : a.time - b.time))
}

// Evaluate quiet hours and team overrides at the reminder time, not now.
function reminder(game, catalog, daily, now) {
    if (!game || game.masked || game.stale || game.status !== "scheduled" || !game.start)
        return 0
    const at = game.start - daily.reminderMinutes * 60000
    if (at <= now)
        return 0
    const raw = catalog.source.liveGames.find(row => row.id === game.id)
    const status = raw && catalog.source.liveStatusByLeague[raw.league]
    return raw && raw.timeKnown !== false && status?.state === "fresh" && !status.errorCode
        && Notifications.gameEventEnabled("pregame-reminder", raw, catalog.favoriteTeams,
            catalog.watches, daily, at) ? at : 0
}

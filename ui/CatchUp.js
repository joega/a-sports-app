.pragma library
.import "ListeningProgress.js" as Progress

// Never infer a game from a station, label, teams or approximate start.
// A provider alias is safe only when the slate maps it to one game.
function aliases(id, games) {
    const game = games[id]
    const provider = game?.providerId
    return provider && provider !== id && !Object.values(games).some(other =>
        other.id !== id && (other.id === provider || other.providerId === provider))
        ? [id, provider] : [id]
}

function options(ids, recordings, savedId, atEnd) {
    if (!ids[0])
        return []
    const rows = recordings.filter(r => ids.includes(r.gameId))
    const progress = Progress.recordings(rows, savedId, atEnd)
    return progress.active.concat(progress.resume, progress.unplayed, progress.played)
}

function target(entry, restart) {
    if (!entry)
        return null
    const row = restart ? entry.parts.find(r => r.playable || (r.status === "recording" && r.growingFrames)) : entry.row
    if (!row)
        return null
    const args = {kind:"recording", id:row.id}
    if (row.status === "recording") {
        if (!row.growingFrames)
            return null
        if (restart)
            args.positionMs = 0
        return {action:"playGrowing", args}
    }
    if (!row.playable)
        return null
    args.positionMs = restart || entry.state === "played" ? 0 : Math.round(entry.position * 1000)
    return {action:"playSaved", args}
}

function teams(game, id) {
    const league = id.split(":")[0]
    if (!game?.a || !game.b || game.a === game.b || !game.a.startsWith(league + ":") || !game.b.startsWith(league + ":"))
        return null
    return {a:game.a, b:game.b, league}
}

// Retain only exact identifiers. Prefer current captures and schedules when
// the optional team-mark cache fills up.
function remember(previous, games, ids) {
    const result = {}
    let count = 0
    for (const id of ids) {
        if (!id || result[id])
            continue
        const pair = previous[id] || teams(games.get(id), id)
        if (pair) {
            result[id] = pair
            if (++count === 1024)
                break
        }
    }
    return result
}

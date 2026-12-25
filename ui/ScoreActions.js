.pragma library
.import "CatchUp.js" as CatchUp
.import "BroadcastDiscovery.js" as Discovery

// Detached dates have their own slates. Only the main calendar can resolve
// broadcasts and recording drafts. Other dates open through Game day first.
function options(app, id, dateKey, listOnly = false) {
    const session = app.session
    const catalog = session.catalog
    if (!app.liveMode || dateKey !== catalog.dateKey)
        return {}
    const game = session.radio.rows[id]
    if (!game)
        return {}
    const dvr = app.dvr
    const player = session.player
    const broadcast = game.masked || game.live || game.status === "scheduled"
    // A paused game still owns its stream and rewind history. Returning to it
    // should never tune again, even if the listing disappeared meanwhile.
    const linked = session.radio.linkedId === id
    const eligible = broadcast && (game.masked || (!game.stale && game.state !== "Partial"))
    const report = !linked && (listOnly ? eligible : broadcast) ? session.radio.report(id) : null
    const listen = linked || !!(listOnly ? report?.feeds.some(Discovery.usable) : report?.feeds.length)
    const listenHint = linked ? qsTr("Open the current game in Radio") : report?.summary || ""
    // Ordinary rows stay independent of the recording library and playhead.
    if (listOnly || !dvr.available)
        return {listen, listenHint, linked}
    if (!dvr.recordings.length && !dvr.schedules.length)
        return {listen, listenHint, linked, record: broadcast}
    const ids = CatchUp.aliases(id, catalog.games)
    const atEnd = app.scorePlaybackEnded
    const choices = CatchUp.options(ids, dvr.recordings, dvr.savedId, atEnd)
    const entry = choices.find(option => CatchUp.target(option, false))
    const current = !!entry && entry.row.id === dvr.savedId && !atEnd
    const booked = dvr.schedules.some(row => row.enabled && ids.includes(row.teamGame || row.gameId))
    return {
        listen, listenHint, linked,
        record: broadcast && !booked && !choices.some(option => option.state === "active"),
        replay: !!entry,
        replayLabel: current && player.playing ? qsTr("Pause")
            : current || entry?.state === "resume" || (entry?.state === "active" && entry.row.resumePosition)
                ? qsTr("Resume") : entry?.state === "played" ? qsTr("Replay") : qsTr("Play"),
        current,
        request: CatchUp.target(entry, false)
    }
}

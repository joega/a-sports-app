.pragma library
.import "CatchUp.js" as CatchUp

// Detached dates have their own slates. Only the main calendar can resolve
// broadcasts and recording drafts. Other dates open through Game day first.
function options(app, id, dateKey) {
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
    const listen = broadcast && session.radio.report(id).feeds.length > 0
    if (!dvr.available)
        return {listen}
    if (!dvr.recordings.length && !dvr.schedules.length)
        return {listen, record: broadcast}
    const ids = CatchUp.aliases(id, catalog.games)
    const atEnd = app.scorePlaybackEnded
    const choices = CatchUp.options(ids, dvr.recordings, dvr.savedId, atEnd)
    const entry = choices.find(option => CatchUp.target(option, false))
    const current = !!entry && entry.row.id === dvr.savedId && !atEnd
    const booked = dvr.schedules.some(row => row.enabled && ids.includes(row.teamGame || row.gameId))
    return {
        listen,
        record: broadcast && !booked && !choices.some(option => option.state === "active"),
        replay: !!entry,
        replayLabel: current && player.playing ? qsTr("Pause")
            : current || entry?.state === "resume" || (entry?.state === "active" && entry.row.resumePosition)
                ? qsTr("Resume") : entry?.state === "played" ? qsTr("Replay") : qsTr("Play"),
        current,
        request: CatchUp.target(entry, false)
    }
}

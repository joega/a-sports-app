.pragma library

// The scheduler includes pre-roll and keeps an occurrence through post-roll.
// An expired one-off remains enabled in the library with an empty preview.
function scheduleBlockReason(schedules, now) {
    for (const rule of schedules) {
        if (rule.enabled === false)
            continue
        if (rule.enabled && rule.kind === "once" && rule.nextStart === "" && !rule.nextCaptureStart)
            continue
        const start = rule.nextCaptureStart ? Date.parse(rule.nextCaptureStart)
            : Date.parse(rule.nextStart) - (rule.preRollSeconds ?? 0) * 1000
        if (rule.enabled !== true || !Number.isFinite(start))
            return qsTr("Refresh the library to confirm the next recording time.")
        if (start <= now + 10 * 60000)
            return qsTr("A recording is due or starts within 10 minutes. Wait for it to finish.")
    }
    return ""
}

function blockReason(app, now) {
    const session = app.session, player = session.player, dvr = app.dvr
    if (app.quitting || app.migration?.busy)
        return qsTr("Wait for the import or profile change to finish.")
    if (!app.liveMode || !app.profile || !session.loaded || app.profile.error || session.radio.protectionUnsaved)
        return qsTr("Make sure your profile is open and your settings are saved.")
    if (dvr.busy || dvr.teams.busy || app.clipOpen)
        return qsTr("Finish the recorder operation or clip edit before restarting.")
    if (!player.ready || !dvr.available || !dvr.reachable || dvr.state.activeCount === undefined
            || !dvr.state.schedules || !dvr.state.recordings
            || (dvr.managed && (dvr.state.error || !dvr.snapshotTime
                || now < dvr.snapshotTime || now - dvr.snapshotTime > 10000)))
        return qsTr("Reconnect the recorder and refresh the library before restarting.")
    if (dvr.state.activeCount !== 0 || dvr.recordings.some(row => row.status === "recording"))
        return qsTr("Wait for recording to finish before restarting.")
    if (player.hasSession || player.playing || player.state !== "idle" || player.delay > 0
            || dvr.saved || dvr.previewing || app.audioService.syncing)
        return qsTr("Stop playback before restarting. Paused and delayed audio will be lost.")
    if (app.pairingId || app.audioService.outputBusy)
        return qsTr("Finish connecting your audio output before restarting.")
    return scheduleBlockReason(dvr.schedules, now)
}

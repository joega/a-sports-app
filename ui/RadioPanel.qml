import QtQuick

// One projection of the live app for the optional shell panel. Avoid binding
// the timeline, directory or library while there is only a bar icon.
QtObject {
    id: panel
    required property var owner
    readonly property var bridge: owner.liveMode ? owner.desktopService?.radioPanel ?? null : null
    readonly property bool watching: !!bridge?.connected
    readonly property bool expanded: !!bridge?.expanded
    readonly property var session: owner.session
    readonly property var player: session.player
    readonly property var dvr: owner.dvr
    readonly property bool blocked: owner.clipOpen || dvr.pending === "freeze" || dvr.previewing
    readonly property var station: watching ? session.station : null
    readonly property string logo: station?.art ? bridge.logo(station.art) : ""
    readonly property var barData: !watching ? null : ({
        id: session.stationId, name: station.name, subtitle: [station.call, station.city].filter(Boolean).join(" · "),
        logo, state: player.state, saved: dvr.saved, active: dvr.activeCount, blocked
    })
    readonly property var jobs: expanded ? dvr.recordings.filter(r => r.status === "recording" && r.stationId === session.stationId) : []
    readonly property var details: !expanded ? null : ({
        sleep: session.sleepUntil, ready: player.ready, toggle: player.canToggle, stop: player.canStop,
        retry: player.canRetryStream || !!player.error, liveOnly: player.liveOnly, muted: !session.preferredVolume,
        favorite: session.favorites.includes(session.stationId), available: dvr.available, busy: dvr.busy,
        recording: jobs.length === 1 ? jobs[0].id : "", multiple: jobs.length > 1,
        problem: !!dvr.error, savedTitle: dvr.saved ? dvr.title(dvr.playingRow) : "",
        savedId: dvr.savedId, speed: dvr.speed, bookmark: dvr.canBookmark, marked: dvr.bookmarkSaved
    })
    readonly property int positionSeconds: expanded ? Math.floor(player.positionMs / 1000) : 0
    readonly property var timeline: !expanded ? null : ({
        cursor: positionSeconds, end: player.buffered, delay: player.delay, seek: player.canSeek
    })
    readonly property var directory: !expanded ? null : ({
        rows: session.catalog.stationIds.slice(0, 512).map(id => {
            const s = session.catalog.stations[id];
            return {id, name: s.name.slice(0, 100), city: s.city.slice(0, 70), call: s.call.slice(0, 40),
                    preset: session.favorites.indexOf(id)};
        })
    })
    readonly property var library: !expanded ? null : ({
        recordings: dvr.recordings.slice(0, 50).map(row => ({
            id: row.id, title: dvr.title(row).slice(0, 100), date: row.startedAt || "", active: row.status === "recording",
            playable: row.status === "recording" ? !!row.growingFrames : !!row.playable, seconds: row.durationSeconds || 0
        })),
        clips: dvr.clips.slice(0, 50).map(row => ({
            id: row.id, title: dvr.title(row).slice(0, 100), date: row.createdAt || "", playable: !!row.playable,
            seconds: row.durationSeconds || 0
        })),
        schedules: dvr.schedules.slice(0, 50).map(row => ({
            id: row.id, title: dvr.title(row).slice(0, 100), date: row.nextCaptureStart || row.nextStart || "",
            enabled: !!row.enabled, minutes: row.durationMinutes || 0
        }))
    })

    // Collapse the intermediate bindings of a station or library change.
    function syncBar() { if (watching) bridge.publish("bar", barData); }
    function syncDetails() { if (expanded) bridge.publish("detail", details); }
    function syncDirectory() { if (expanded) bridge.publish("directory", directory); }
    function syncLibrary() { if (expanded) bridge.publish("library", library); }
    function syncTimeline() { if (expanded) bridge.publish("time", timeline); }
    onBarDataChanged: Qt.callLater(syncBar)
    onDetailsChanged: Qt.callLater(syncDetails)
    onDirectoryChanged: Qt.callLater(syncDirectory)
    onLibraryChanged: Qt.callLater(syncLibrary)
    onTimelineChanged: Qt.callLater(syncTimeline)

    readonly property Connections requests: Connections {
        target: panel.bridge
        function onAction(name, args) { panel.dispatch(name, args); }
    }
    function dispatch(name, args) {
        if (!expanded || blocked || owner.quitting)
            return;
        if (["compact", "settings", "manage", "schedule", "newSchedule"].includes(name)) {
            owner.restoreMain();
            if (owner.overlay)
                return;
            if (name === "compact") {
                if (!owner.compact)
                    owner.switchSize();
            } else if (name === "manage" && ["Recordings", "Clips", "Schedules"].includes(args.tab)) {
                dvr.showLibrary(args.tab);
            } else if (name === "settings") {
                if (owner.compact)
                    owner.switchSize();
                owner.overlay = "Settings";
            } else if (name === "newSchedule" && !dvr.busy && dvr.available && args.id === session.stationId) {
                dvr.showLibrary("Schedules");
                dvr.openRecord("once", session.stationId, "");
            } else if (name === "schedule" && !dvr.busy && dvr.available) {
                const row = dvr.schedules.find(r => r.id === args.id);
                if (row) {
                    dvr.showLibrary("Schedules", row.id);
                    dvr.editSchedule(row);
                }
            }
            return;
        }
        if (name === "station" && session.catalog.stationIds.includes(args.id))
            session.tune(args.id);
        else if (name === "favorite" && args.id === session.stationId && !dvr.saved)
            session.toggleFavorite(args.id);
        else if (name === "mute")
            session.toggleMute();
        else if (name === "sleep" && [0, 15, 30, 45, 60].includes(args.minutes))
            session.setSleep(args.minutes);
        else if (name === "retry" && !dvr.saved && (player.canRetryStream || player.error))
            player.retry();
        else if (name === "live" && (player.canSeek || dvr.saved))
            player.goLive();
        else if (name === "scrub" && player.canSeek && Number.isFinite(args.fraction)
                 && args.fraction >= 0 && args.fraction <= 1 && args.id === (dvr.savedId || session.stationId))
            player.scrub(args.fraction);
        else if (dvr.available && !dvr.busy) {
            if (name === "record" && !dvr.saved && args.id === session.stationId && !jobs.length
                    && [15, 30, 60, 180].includes(args.minutes))
                dvr.send("record", {schedule: {stationId: args.id, label: ""}, durationMinutes: args.minutes});
            else if (name === "stopRecord" && !dvr.saved && jobs.length === 1 && args.id === jobs[0].id)
                dvr.send("stopRecord", {id: args.id, kind: "recording", stopSource: "compact"});
            else if (name === "saved" && ["recording", "clip"].includes(args.kind)) {
                const row = (args.kind === "clip" ? dvr.clips : dvr.recordings).find(r => r.id === args.id);
                if (row?.status === "recording")
                    dvr.listenGrowing(row);
                else if (row?.playable)
                    dvr.send("playSaved", {id: row.id, kind: args.kind});
            } else if (name === "bookmark" && dvr.canBookmark && args.id === dvr.savedId)
                dvr.bookmarkNow();
            else if (name === "speed" && dvr.saved && args.id === dvr.savedId
                     && [0.75, 1, 1.25, 1.5, 1.75, 2].includes(args.speed))
                dvr.send("speed", {speed: args.speed});
        }
    }
}

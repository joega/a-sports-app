import QtQuick

// All desktop surfaces use the existing profile, player and projected scores.
QtObject {
    id: daily
    readonly property RadioPanel radioPanel: RadioPanel { owner: daily.owner }
    required property var owner
    readonly property var desktop: owner.desktopService
    readonly property var prefs: owner.liveMode ? owner.profile?.settings ?? ({}) : ({})
    readonly property bool available: desktop?.available ?? false
    readonly property bool background: prefs.background === true || (prefs.background === undefined
        && (owner.startInTray || owner.profile?.launchMode === "tray"))
    readonly property bool keepIfBusy: prefs.background === "busy"
    // Like Yakker, decide at close time. Finishing later never kills a hidden session.
    readonly property bool keepOnClose: available && (background || (keepIfBusy && owner.liveMode
        && (owner.dvr.needsWindow || owner.dvr.saved || owner.dvr.previewing
            || !["idle", "error"].includes(owner.session.player.state))))
    function cycleCloseMode() {
        setOption("background", background ? "busy" : !keepIfBusy);
    }
    readonly property bool ticker: prefs.ticker ?? false
    readonly property bool tickerPaused: prefs.tickerPaused ?? false
    readonly property bool alerts: prefs.alerts ?? false
    readonly property bool scoreAlerts: prefs.scoreAlerts ?? true
    readonly property bool finalAlerts: prefs.finalAlerts ?? true
    readonly property bool reminders: prefs.reminders ?? (prefs.reminderMinutes !== 0)
    readonly property int reminderMinutes: prefs.reminderMinutes || 15
    readonly property bool startAlerts: prefs.startAlerts ?? false
    readonly property bool closeAlerts: prefs.closeAlerts ?? false
    readonly property bool desktopAlerts: prefs.desktopAlerts ?? true
    readonly property bool snoozed: (prefs.snoozedUntilMs ?? 0) > clock
    property double clock: Date.now()
    readonly property Timer clockTimer: Timer {
        running: daily.alerts || daily.snoozed || daily.owner.overlay === "Daily"
        interval: 1000
        repeat: true
        onTriggered: daily.clock = Date.now()
    }
    readonly property bool quietNow: quietAt(clock)
    readonly property bool quietHours: prefs.quietHours ?? false
    readonly property int quietStart: prefs.quietStart ?? 1320
    readonly property int quietEnd: prefs.quietEnd ?? 420
    // A final shortens a watch's expiry. That is still the same watch and
    // must not retire the very notification that announced the result.
    readonly property string policy: [alerts, scoreAlerts, finalAlerts, reminders, reminderMinutes,
        quietHours, quietStart, quietEnd, quietNow, startAlerts, closeAlerts, desktopAlerts,
        prefs.snoozedUntilMs, JSON.stringify(prefs.teamAlerts), JSON.stringify(prefs.favoriteTeams),
        JSON.stringify(Object.keys(prefs.watchedGames ?? {}).sort()), JSON.stringify(prefs.enabledLeagues)].join("/")
    property int generation: 0
    onPolicyChanged: {
        ++generation;
        owner.clearGameAlerts();
    }

    function setOption(key, value) {
        return owner.session.save({[key]: value});
    }

    // Local wall time, including intervals crossing midnight, as in Sportray.
    function quietAt(nowMs) {
        if (!quietHours)
            return false;
        const now = new Date(nowMs);
        const minute = now.getHours() * 60 + now.getMinutes();
        return quietStart < quietEnd ? minute >= quietStart && minute < quietEnd
                                     : minute >= quietStart || minute < quietEnd;
    }
    function testDelivery() {
        const text = "Test notification · A Sports App is ready.";
        if (desktopAlerts && desktop)
            desktop.sendAlert("A Sports App", text, "", "", "preview");
        else
            owner.notify(text);
    }

    readonly property bool allowRemote: !owner.clipOpen && owner.dvr?.pending !== "freeze"
    readonly property var trayStations: {
        if (!available || !owner.liveMode || !owner.session?.loaded)
            return [];
        const session = owner.session;
        const presets = session.presets;
        return session.catalog.stationIds.slice(0, 512).map(id => ({
            id, name: session.catalog.stations[id].name, favorite: presets.includes(id)
        })).sort((a, b) => a.name.localeCompare(b.name));
    }
    function syncStations() {
        if (available && owner.liveMode)
            desktop.setStations(trayStations);
    }
    onTrayStationsChanged: Qt.callLater(syncStations)
    onAllowRemoteChanged: if (owner.session?.player) publish()
    function publish() {
        if (!desktop || !owner.liveMode)
            return;
        const session = owner.session;
        const player = session.player;
        // A metadata title can contain a result. Export only the station.
        const station = player.state === "idle" ? session.station : session.catalog.stations[player.stationId] ?? session.station;
        const audio = owner.audioService;
        const key = audio.savedId ? audio.savedType + "/" + audio.savedId
            : player.state === "idle" ? session.stationId : audio.stationId || session.stationId;
        desktop.setPlayback(audio.savedId ? "Saved audio" : station?.name ?? "", player.state, player.volume,
                            key, audio.savedId ? audio.speed : 1, allowRemote && !audio.previewing);
        publishTimeline();
    }
    function publishTimeline() {
        if (desktop && owner.liveMode)
            desktop.setTimeline(owner.audioService.positionMs, owner.audioService.durationMs);
    }
    Component.onCompleted: publish()
    readonly property Connections selection: Connections {
        target: daily.desktop && daily.owner.liveMode ? daily.owner.session : null
        function onStationChanged() {
            if (daily.owner.session.player.state === "idle")
                daily.publish();
        }
    }
    readonly property Connections transport: Connections {
        target: daily.desktop ? daily.owner.audioService : null
        function onStateChanged() { daily.publish(); }
        function onTimelineChanged() { daily.publishTimeline(); }
        function onVolumeChanged() { daily.publish(); }
    }
    readonly property Connections controls: Connections {
        target: daily.desktop
        function onOpenGame(id, day) { daily.owner.openLiveGame(id, day); }
        function onReminderAction(id, day, action) { daily.owner.gameAlerts.activate(id, day, action); }
        function onFallback(id, day, message, type) {
            if (!id) {
                daily.owner.notify(message);
                return;
            }
            if (type === "pregame-reminder") {
                if (daily.owner.gameAlerts.canDeliver(id, type, day))
                    daily.owner.notify(message, id, day, type);
                return;
            }
            const source = daily.owner.session.catalog.source;
            const status = source.liveStatusByLeague[id.split(":")[0]];
            if (daily.alerts && !daily.quietNow && !daily.snoozed
                    && daily.owner.session.radio.canAnnounce(id) && status?.date === day
                    && status.state === "fresh" && !status.errorCode)
                daily.owner.notify(message, id, day);
        }
        function onVolumeRequested(volume) { daily.owner.session.setVolume(volume); }
        function onStationRequested(id) {
            if (daily.allowRemote && !daily.owner.audioService.previewing)
                daily.owner.session.tune(id);
        }
        function onSeekRequested(seconds) { daily.owner.session.player.skip(seconds); }
        function onCommand(action) {
            const window = daily.owner;
            const session = window.session;
            const player = session.player;
            // The tray, media keys and MPRIS can still arrive over a modal editor.
            if ((action === "next" || action === "previous") && (window.clipOpen || window.dvr.pending === "freeze")) {
                window.notify("Close the clip editor before switching stations.");
                return;
            }
            switch (action) {
            case "show": window.restoreMain(); break;
            case "hide": if (daily.available) window.hide(); break;
            case "quit": window.quitApp(); break;
            case "ticker": daily.setOption("ticker", !daily.ticker); break;
            case "pauseTicker": daily.setOption("tickerPaused", !daily.tickerPaused); break;
            case "mute": session.toggleMute(); break;
            case "louder": session.stepVolume(5); break;
            case "quieter": session.stepVolume(-5); break;
            case "toggle": player.togglePlayback(); break;
            case "play": if (!player.playing) player.togglePlayback(); break;
            case "pause": if (player.playing) player.togglePlayback(); break;
            case "stop": player.stop(); break;
            case "next": session.stepStation(1); break;
            case "previous": session.stepStation(-1); break;
            }
        }
    }
}

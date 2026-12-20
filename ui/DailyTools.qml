import QtQuick

// All desktop surfaces use the existing profile, player and projected scores.
QtObject {
    id: daily
    required property var owner
    readonly property var desktop: owner.desktopService
    readonly property var prefs: owner.liveMode ? owner.profile?.settings ?? ({}) : ({})
    readonly property bool available: desktop?.available ?? false
    readonly property bool background: prefs.background ?? false
    readonly property bool ticker: prefs.ticker ?? false
    readonly property bool tickerPaused: prefs.tickerPaused ?? false
    readonly property bool alerts: prefs.alerts ?? false
    readonly property bool scoreAlerts: prefs.scoreAlerts ?? true
    readonly property bool finalAlerts: prefs.finalAlerts ?? true
    readonly property int reminderMinutes: prefs.reminderMinutes ?? 15
    readonly property bool quietHours: prefs.quietHours ?? false
    readonly property int quietStart: prefs.quietStart ?? 1320
    readonly property int quietEnd: prefs.quietEnd ?? 420
    readonly property string policy: [alerts, scoreAlerts, finalAlerts, reminderMinutes,
        quietHours, quietStart, quietEnd].join("/")
    property int generation: 0
    onPolicyChanged: ++generation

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
    function canDeliver(id) {
        const catalog = owner.session.catalog;
        const state = catalog.source.statusByLeague[id.split(":")[0]];
        return alerts && !quietAt(Date.now()) && !catalog.dateKey && catalog.following.includes(id)
            && state?.state === "fresh" && !state.errorCode;
    }

    function publish() {
        if (!desktop || !owner.liveMode)
            return;
        const session = owner.session;
        const player = session.player;
        // A metadata title can contain a result. Export only the station.
        desktop.setPlayback(owner.dvr.saved ? "Saved audio" : session.catalog.stations[player.stationId]?.name ?? session.station?.name ?? "",
                            player.state, player.volume);
        desktop.setTimeline(player.positionMs, player.durationMs);
    }
    Component.onCompleted: publish()
    readonly property Connections transport: Connections {
        target: daily.desktop ? daily.owner.audioService : null
        function onStateChanged() { daily.publish(); }
        function onVolumeChanged() { daily.publish(); }
    }
    readonly property Connections controls: Connections {
        target: daily.desktop
        function onAvailableChanged() {
            if (!daily.desktop.available && !daily.owner.visible)
                daily.owner.restoreMain();
        }
        function onVolumeRequested(volume) { daily.owner.session.setVolume(volume); }
        function onSeekRequested(seconds) { daily.owner.session.player.skip(seconds); }
        function onCommand(action) {
            const window = daily.owner;
            const session = window.session;
            const player = session.player;
            switch (action) {
            case "show": window.restoreMain(); break;
            case "hide": if (daily.available) window.hide(); break;
            case "quit": window.quitApp(); break;
            case "ticker": daily.setOption("ticker", !daily.ticker); break;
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

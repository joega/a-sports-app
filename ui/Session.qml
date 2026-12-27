import QtQuick

// One selection and one transport for all windows and pages. Navigation is
// independent of tuning, so a new matchup never interrupts the current audio.
QtObject {
    id: session
    objectName: "session"
    required property string initialView
    required property QtObject catalog
    required property QtObject player
    required property bool liveMode
    required property bool sampleMode
    required property var profile
    signal message(string text)
    property bool highContrast: false
    property bool motion: true
    readonly property var treatments: scenePhotos.treatments
    property string sceneTreatment: treatments[0].id
    readonly property string treatmentLabel: treatments.find(look => look.id === sceneTreatment).label

    readonly property GameRadio radio: GameRadio { owner: session }
    property string gameId: liveMode ? catalog.selectGame(radio.rows, following) : initialView === "hockey" ? catalog.hockey : catalog.baseball
    property string stationId: catalog.startingStation(initialView)
    readonly property var game: (liveMode ? radio.rows : catalog.games)[gameId] || catalog.empty
    readonly property var station: catalog.stations[stationId] ?? catalog.stations["weei-fm"]
    readonly property bool hockey: game.league === "NHL"
    readonly property string alternateGameId: liveMode ? "" : hockey ? catalog.baseball : catalog.hockey
    // Check the entire scope before filtering, including hidden non-live games.
    readonly property bool followingProtected: liveMode && (radio.spoilerMode
        || catalog.following.some(id => radio.rows[id]?.masked) || !!radio.rows[catalog.pinned]?.masked)
    onFollowingProtectedChanged: if (followingProtected) catalog.followingLiveOnly = false
    readonly property var followingLive: !liveMode || followingProtected ? [] : catalog.following.filter(id =>
        radio.rows[id]?.live && !radio.rows[id].stale)
    readonly property var following: !liveMode ? (hockey ? catalog.winter : catalog.summer)
        : catalog.followingLiveOnly && !followingProtected ? followingLive : catalog.following
    property var hiddenGames: []
    readonly property bool hiddenScore: liveMode ? !!game.masked : hiddenGames.includes(gameId)
    property var favorites: liveMode ? catalog.featuredStations.slice() : catalog.stationIds.slice()
    readonly property var presets: favorites.filter(id => catalog.stationIds.includes(id))
    property bool presetsExpanded: false
    property var recentStations: []
    readonly property string lastStation: recentStations.find(id => id !== stationId && catalog.stationIds.includes(id)) || ""
    property string heardStation: ""
    // Only the helper knows when a tune actually succeeded. A silent picker
    // selection, failed request or saved recording is not a listening event.
    readonly property Connections playbackHistory: Connections {
        target: session.liveMode ? session.player.service : null
        function onStateChanged() {
            const audio = session.player.service;
            if (audio.state === "idle" || audio.savedId)
                session.heardStation = "";
            const id = audio.stationId;
            if (!session.loaded || !audio.playing || audio.savedId || audio.previewing || !id
                || id === session.heardStation || !session.catalog.stationIds.includes(id))
                return;
            session.heardStation = id;
            if (session.recentStations[0] !== id)
                session.setRecentStations([id, ...session.recentStations.filter(old => old !== id)].slice(0, 10));
        }
    }
    function setRecentStations(ids) {
        if (profile && !profile.saveRecentStations(ids)) {
            message(qsTr("Could not save recent stations."));
            return;
        }
        recentStations = ids;
    }
    function returnToStation() {
        if (liveMode && lastStation && !player.service.savedId && !player.service.previewing)
            tune(lastStation);
    }
    property int rewindMinutes: 30
    property double sleepUntil: 0
    property int sleepDuration: 0
    function setSleep(minutes) {
        if (!Number.isInteger(minutes) || minutes < 0 || minutes > 240)
            return;
        sleepDuration = minutes;
        sleepUntil = minutes ? Date.now() + minutes * 60000 : 0;
    }
    function checkSleep(now) {
        if (!sleepUntil || now < sleepUntil)
            return;
        setSleep(0);
        player.stop();
        message("Sleep timer finished.");
    }
    readonly property Timer sleepCheck: Timer {
        running: session.sleepUntil > 0
        interval: 1000
        repeat: true
        onTriggered: session.checkSleep(Date.now())
    }
    function setRewind(minutes) {
        if (!save({rewindMinutes: minutes}))
            return;
        rewindMinutes = minutes;
        if (ready)
            player.service.setRewindMinutes(minutes);
    }
    function restoreAudio() {
        player.setVolume(preferredVolume);
        if (liveMode && rewindMinutes !== player.service.rewindMinutes)
            player.service.setRewindMinutes(rewindMinutes);
    }
    function removeStation(id) {
        if (!catalog.stations[id]?.custom)
            return false;
        if (!app.stationStore.remove(id)) {
            message(app.stationStore.error);
            return false;
        }
        if (id === stationId) {
            if (player.stationId === id || player.pendingStation === id)
                player.stop();
            stationId = "weei-fm";
        }
        favorites = favorites.filter(key => key !== id);
        if (recentStations.includes(id))
            setRecentStations(recentStations.filter(key => key !== id));
        const kept = map => {
            const next = Object.assign({}, map);
            for (const key of Object.keys(next))
                if (next[key] === id)
                    delete next[key];
            return next;
        };
        radio.teamStations = kept(radio.teamStations);
        radio.overrides = kept(radio.overrides);
        save({favoriteStations: favorites, stationId, teamStations: radio.teamStations, gameStations: radio.overrides});
        return true;
    }

    readonly property bool playing: player.playing
    readonly property real volume: player.volume
    property real lastVolume: 0.68
    readonly property int delay: sampleMode ? 0 : player.delay
    readonly property bool ready: player.ready
    property real preferredVolume: 0.68
    property bool loaded: false

    Component.onCompleted: {
        if (profile) {
            const prefs = profile.settings;
            if (liveMode) {
                radio.restore(prefs);
                recentStations = Array.from(profile.recentStations()).filter(id => catalog.stationIds.includes(id));
            }
            if (!liveMode && initialView !== "hockey" && [catalog.baseball, catalog.hockey].includes(prefs.gameId))
                gameId = prefs.gameId;
            if (catalog.stationIds.includes(prefs.stationId))
                stationId = prefs.stationId;
            if (prefs.favoriteStations !== undefined)
                favorites = Array.from(prefs.favoriteStations);
            highContrast = prefs.highContrast ?? false;
            motion = prefs.motion ?? true;
            sceneTreatment = prefs.sceneTreatment ?? treatments[0].id;
            preferredVolume = prefs.volume ?? 0.68;
            lastVolume = preferredVolume || prefs.unmuteVolume || 0.68;
            rewindMinutes = prefs.rewindMinutes ?? 30;
        }
        loaded = true;
        if ((liveMode || sampleMode) && ready)
            restoreAudio();
    }
    onReadyChanged: {
        if (loaded && (liveMode || sampleMode) && ready)
            restoreAudio();
    }

    // Save only the changed field so IDs absent from this small catalog
    // survive a round trip. Volume drags commit once after input settles.
    function save(changes) {
        if (radio.protectionUnsaved)
            changes = Object.assign({protectedGames: radio.protectedGames, spoilerMode: radio.spoilerMode}, changes);
        if (profile && !profile.save(changes)) {
            message(profile.error);
            return false;
        }
        radio.protectionUnsaved = false;
        return true;
    }
    readonly property Timer volumeSave: Timer {
        interval: 300
        onTriggered: session.saveVolume()
    }
    function saveVolume() {
        save({volume: preferredVolume, unmuteVolume: lastVolume});
    }
    function flushVolume() {
        if (volumeSave.running) {
            volumeSave.stop();
            saveVolume();
        } else if (radio.protectionUnsaved)
            save({});
    }
    function setVolume(value) {
        if (!ready || value === preferredVolume)
            return;
        preferredVolume = value;
        if (value > 0)
            lastVolume = value;
        player.setVolume(value);
        if (profile)
            volumeSave.restart();
    }
    function toggleContrast() {
        highContrast = !highContrast;
        save({
            highContrast: highContrast
        });
    }
    function chooseTreatment(id) {
        if (id !== sceneTreatment && save({sceneTreatment: id}))
            sceneTreatment = id;
    }
    function toggleMotion() {
        motion = !motion;
        save({
            motion: motion
        });
    }
    function feature(id) {
        if (liveMode) {
            catalog.feature(id);
            return;
        }
        if (id !== gameId) {
            gameId = id;
            save({
                gameId: id
            });
        }
    }

    function toggleScore() {
        if (liveMode) {
            radio.toggleScore(gameId);
            return;
        }
        hiddenGames = hiddenScore ? hiddenGames.filter(id => id !== gameId) : hiddenGames.concat([gameId]);
    }
    function toggleFavorite(id) {
        const next = favorites.includes(id) ? favorites.filter(v => v !== id) : favorites.concat([id]);
        return saveFavorites(next);
    }
    function movePreset(id, step) {
        const index = presets.indexOf(id);
        const neighbor = presets[index + step];
        if (index < 0 || !neighbor || Math.abs(step) !== 1)
            return false;
        // Leave favorites absent from this catalog in their original slots.
        return saveFavorites(favorites.map(key => key === id ? neighbor : key === neighbor ? id : key));
    }
    function saveFavorites(next) {
        if (!save({favoriteStations: next}))
            return false;
        favorites = next;
        return true;
    }
    function choosePreset(index) {
        const id = presets[index];
        if (liveMode && id && id !== stationId && !player.service.savedId && !player.service.previewing)
            tune(id);
    }
    // Consecutive key presses can arrive before the helper confirms the
    // first adjustment. Step from the requested value, just as mute does.
    function stepVolume(points) {
        setVolume(Math.max(0, Math.min(100, Math.round(preferredVolume * 100) + points)) / 100);
    }
    function toggleMute() {
        setVolume(preferredVolume > 0 ? 0 : lastVolume);
    }
    function tune(id) {
        if (!catalog.stationIds.includes(id))
            return;
        radio.linkedKey = "";
        if (stationId !== id) {
            stationId = id;
            save({
                stationId: id
            });
        }
        if (liveMode) {
            // An idle selection queues the next Play. Keep a requested tune
            // current if the helper is still starting or reconnecting.
            if (player.state !== "idle" || player.pendingStation)
                player.tune(id);
        } else if (sampleMode)
            message(station.name + " selected for preview. Audio stays on the local sample.");
        else
            player.goLive();
    }
    function stepStation(step) {
        const choices = catalog.stationIds;
        tune(choices[(choices.indexOf(stationId) + step + choices.length) % choices.length]);
    }
}

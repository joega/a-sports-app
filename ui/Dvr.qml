import QtQuick
import "CatchUp.js" as CatchUp
import "ScheduleChanges.js" as Changes
import "RecordingWeek.js" as Week
import "Overtime.js" as Overtime
import "ListeningProgress.js" as Progress
import "GameIdentity.js" as Identity
import "BroadcastStations.js" as Broadcasts

// One recorder per session, independent of the currently loaded page and player.
QtObject {
    id: dvr
    required property var owner
    readonly property TeamRecorder teams: TeamRecorder { controller: dvr }
    property string weekSelection: ""
    property string retentionId: ""
    signal reliabilityOpened()
    function showReliability() {
        showLibrary("Recordings");
        reliabilityOpened();
    }

    property var catchUp: owner.liveMode && owner.profile?.catchUpSettings ? owner.profile.catchUpSettings() : ({})
    readonly property bool recordingNotifications: !!catchUp.recordingNotifications
    readonly property bool protectTeamGames: !!catchUp.protectTeamGames
    readonly property var matchups: catchUp.matchups ?? ({})
    function saveCatchUp(patch) {
        const next = Object.assign({matchups, recordingNotifications, protectTeamGames}, patch);
        if (!owner.profile?.saveCatchUpSettings(next)) {
            problem = qsTr("Could not save recording preferences. Check the profile folder.");
            return false;
        }
        catchUp = next;
        return true;
    }
    function setRecordingNotifications(value) {
        return saveCatchUp({recordingNotifications: value});
    }
    function indexMatchups() {
        if (!owner.liveMode || !owner.profile?.saveCatchUpSettings || !available)
            return;
        const ids = [...new Set(schedules.map(r => r.gameId || r.teamGame).concat(recordings.map(r => r.gameId)).filter(Boolean))];
        if (!ids.some(id => !matchups[id]))
            return;
        const catalog = owner.session.catalog;
        const games = new Map();
        for (const game of Object.values(owner.session.radio.pairedGames))
            games.set(game.id, game);
        if (teams.enabled)
            for (const game of catalog.recordingData.games)
                if (game.key) games.set(game.key, game);
        const next = CatchUp.remember(matchups, games, ids);
        if (Object.keys(next).some(key => !matchups[key]))
            saveCatchUp({matchups: next});
    }
    onSchedulesChanged: Qt.callLater(indexMatchups)
    onRecordingsChanged: Qt.callLater(indexMatchups)
    readonly property Connections gameChanges: Connections {
        target: dvr.owner.liveMode ? dvr.owner.session.radio : null
        function onPairedGamesChanged() { Qt.callLater(dvr.indexMatchups); }
    }
    readonly property Connections teamChanges: Connections {
        target: dvr.teams
        function onDataChanged() { Qt.callLater(dvr.indexMatchups); }
    }
    property string teamGameId: ""
    property string recordingTeam: ""
    function openTeams(gameId = "", team = "") {
        recordingTeam = team;
        teamGameId = gameId;
        teams.refresh();
        owner.overlay = "TeamRecord";
    }
    readonly property var service: owner.liveMode ? owner.audioService : null
    readonly property var state: service?.library ?? ({})
    // The login recorder sends a snapshot every three seconds, even when
    // its library revision is unchanged. Local snapshots are event-driven.
    property double snapshotTime: 0
    readonly property var settings: state.settings ?? ({})
    readonly property var recordings: Array.from(state.recordings ?? [])
    readonly property var schedulePlan: Progress.schedules(Array.from(state.schedules ?? []))
    readonly property var schedules: schedulePlan.all
    readonly property var nextSchedule: schedulePlan.next
    readonly property var reviews: owner.liveMode && owner.page === 0 && !masked ? Changes.reviews(owner) : []
    readonly property var week: Week.plan(schedules, recordings, state.forecast, settings.concurrency)
    readonly property var capacity: Week.capacity(week, state)
    readonly property var weekSchedules: week.scheduled
    readonly property bool weekComplete: week.complete
    // Local snapshots are event-driven. Advance the horizon if the app
    // stays open overnight without a booking or another library change.
    readonly property Timer weekClock: Timer {
        interval: 60000
        repeat: true
        running: dvr.available && dvr.weekComplete && !dvr.managed && dvr.schedules.length > 0
        onTriggered: {
            const from = new Date(dvr.state.forecast.from);
            if (!dvr.busy && from.toDateString() !== new Date().toDateString())
                dvr.refreshLibrary();
        }
    }
    // An unchanged provider snapshot needs only one command. Keep polling
    // independent of which screen is loaded and serialize with user commands.
    property var observations: ({})
    property string overtimeError: ""
    readonly property Timer overtimeCheck: Timer {
        interval: 5000
        repeat: true
        running: dvr.available && dvr.recordings.some(r => r.autoExtend && !r.gameFinal && r.status === "recording")
        onRunningChanged: if (!running) dvr.observations = ({})
        onTriggered: dvr.checkOvertime()
    }
    function checkOvertime() {
        if (busy || !available)
            return;
        const now = Date.now();
        for (const row of recordings) {
            const update = Overtime.observation(row, owner.session.catalog.source, now);
            if (!update || observations[row.id] === update.observedAt)
                continue;
            if (send("gameStatus", update))
                observations[row.id] = update.observedAt;
            return;
        }
    }
    readonly property var clips: Array.from(state.clips ?? [])
    readonly property int activeCount: state.activeCount ?? 0
    readonly property bool available: !!service?.ready && !!state.available
    readonly property bool loading: !!service && !service.ready && !service.error
    readonly property bool reachable: !!service?.ready && !!state.revision
    readonly property bool hasRecorder: !!service && (!service.ready || state.available !== undefined)
    readonly property bool canRefresh: hasRecorder && !loading && !busy
    readonly property string availabilityText: loading ? qsTr("Loading library…") : qsTr("Recorder unavailable")
    readonly property string unavailableReason: loading ? qsTr("Connecting to the recorder…")
        : !hasRecorder ? qsTr("Open the app with a recording profile to use the library.")
        : !service.ready ? service.error : state.error || problem || (managed && !reachable
            ? qsTr("The login recorder disconnected.") : reachable
            ? qsTr("Cannot update the recording index. Review a metadata backup in recording settings.")
            : qsTr("Cannot open the library. Check folder permissions and retry."))
    function refreshLibrary() {
        if (!canRefresh)
            return;
        problem = "";
        if (!service.ready)
            service.retry();
        else
            send(managed && !reachable ? "retryLogin" : "refresh");
    }
    readonly property string savedId: service?.savedId ?? ""
    readonly property bool saved: !!savedId
    readonly property var playingRow: saved ? (service.savedType === "clip" ? clips : recordings).find(r => r.id === savedId) : null
    readonly property bool chasing: saved && playingRow?.status === "recording"
    readonly property bool bookmarkable: saved && service.savedType === "recording"
        && (chasing ? playingRow.growingFrames > 0 : !!playingRow?.playable)
    readonly property bool canBookmark: bookmarkable && available && !busy && !previewing
    readonly property bool bookmarkSaved: bookmarkFeedback.running
    readonly property Timer bookmarkFeedback: Timer { interval: 1600 }
    property string markingId: ""
    onSavedIdChanged: bookmarkFeedback.stop()
    function bookmarkNow() {
        if (!canBookmark)
            return;
        // The helper samples the audio head, including any sub-second offset.
        if (send("bookmark", {kind: "recording", id: savedId}))
            markingId = savedId;
        else
            owner.notify(error);
    }
    onCompleted: (action, success) => {
        if (action === "bookmark" && markingId) {
            if (success && savedId === markingId)
                bookmarkFeedback.restart();
            markingId = "";
        }
    }
    readonly property var returnStation: chasing ? owner.session.catalog.stations[playingRow.stationId] : null
    function listenGrowing(row, restart = false) {
        if (!row || row.status !== "recording" || !row.growingFrames)
            return false;
        const args = {id: row.id, kind: "recording"};
        if (restart)
            args.positionMs = 0;
        return send("playGrowing", args);
    }
    readonly property real speed: service?.speed ?? 1
    readonly property bool previewing: !!service?.previewing
    readonly property bool busy: !!pending
    readonly property bool managed: state.loginEnabled ?? false
    readonly property bool committing: ["enableLogin", "disableLogin", "updateLogin", "retryLogin", "metadataBackup",
        "metadataRestore", "metadataExport", "teamSchedule", "teamCancel"].includes(pending)
    readonly property bool working: committing || (!managed && activeCount > 0) || ["record", "export"].includes(pending)
    readonly property bool needsWindow: working || (!managed && (pending === "schedule"
        || schedules.some(s => s.enabled))) || teams.enabled
    readonly property bool masked: owner.liveMode && (owner.session.radio.spoilerMode || owner.session.radio.protectedGames.length > 0)
    property string pending: ""
    property string protection: ""
    property string problem: ""
    readonly property string error: problem || state.error || (activeCount ? overtimeError : "")
    property string tab: "Recordings"
    property var draft: ({})
    property var preview: ({})
    property int frozenPlayheadMs: 0
    property bool momentClip: false
    property string originalId: ""
    signal originalOpened(string id)
    property var cut: ({})
    property var editState: ({})
    signal libraryOpened(string id)
    signal completed(string action, bool success)
    signal pathChosen(string purpose, string path)

    function title(row) {
        if (!row)
            return "Saved audio";
        if (masked)
            return row.stationName || "Saved audio";
        return row.label || row.title || row.sourceTitle || row.stationName || "Saved audio";
    }
    function showLibrary(section, id = "") {
        if (owner.compact)
            owner.switchSize();
        tab = section;
        owner.navigate(4);
        libraryOpened(id);
    }
    readonly property int recordMinutes: owner.profile?.settings.recordMinutes ?? 60
    function openRecord(mode, stationId, gameId) {
        const catalog = owner.session.catalog;
        const game = catalog.games[gameId];
        const start = new Date(game?.start > Date.now() ? game.start : Date.now() + (game ? 60000 : 300000));
        const duration = game ? 180 : recordMinutes;
        const end = new Date(start.getTime() + duration * 60000);
        const zone = state.localTimezone || "UTC";
        const stamp = date => zone === "UTC" ? date.toISOString().slice(11, 16) : Qt.formatTime(date, "HH:mm");
        const radio = owner.session.radio;
        const proposed = stationId || radio.recommendedStation(gameId) || owner.session.stationId;
        const station = game && radio.resolve(gameId).feeds.some(f => f.station === proposed && f.issue)
            ? radio.recommendedStation(gameId) : proposed;
        if (owner.overlay === "Record")
            owner.overlay = "";
        problem = "";
        draft = {mode, stationId: station, gameId, originalStartMs: game?.start || 0,
            label: game ? [game.a, game.b].map(id => catalog.teams[id]?.name || id).join(" at ") : "",
            durationMinutes: duration, timezone: zone,
            date: zone === "UTC" ? start.toISOString().slice(0, 10) : Qt.formatDate(start, "yyyy-MM-dd"),
            startTime: stamp(start), endTime: stamp(end),
            weekdays: [zone === "UTC" ? start.getUTCDay() : start.getDay()],
            preRollSeconds: 0, postRollSeconds: game ? 1800 : 0};
        owner.overlay = "Record";
    }
    function changedStart(original) {
        const start = owner.session.catalog.games[original.gameId]?.start;
        return start && start !== original.originalStartMs ? start : 0;
    }
    // Only suggest stations from explicit listings already available for this
    // matchup. A saved pairing or the usual flagship is not a new listing.
    function listedStations(id, today = false) {
        const radio = owner.session.radio;
        const game = today ? radio.liveGames[id] : radio.games[id];
        if (!game)
            return [];
        const source = owner.session.catalog.source;
        const slate = today ? Object.values(radio.liveGames) : radio.slate;
        const clubs = today ? source.clubs.matches(slate) : radio.clubListings;
        const report = Broadcasts.resolve(game, slate,
            clubs.concat(source.radioCache[game.gameDay]?.rows ?? []),
            owner.session.catalog.stationIds, owner.session.catalog.favoriteTeams,
            {}, "", Object.keys(source.clubs.pages));
        const flagged = (today ? radio.resolveToday(id) : radio.resolve(id)).feeds.filter(row => row.issue).map(row => row.station);
        return report.feeds.filter(feed => !flagged.includes(feed.station) && !["Team radio", "UK radio slot"].includes(feed.reason)
            && !report.shared.includes(feed.station) && !radio.failed(feed.station)).map(feed => feed.station);
    }
    function editSchedule(row) {
        if (row.teamGame) {
            openTeams(row.teamGame);
            return;
        }
        problem = "";
        draft = Object.assign({}, row, {mode: row.kind});
        owner.overlay = "Record";
    }
    function edit(action, kind, row) {
        problem = "";
        editState = {action, kind, row};
        owner.overlay = "LibraryEdit";
    }
    function canPlayOriginal(row) {
        const source = recordings.find(r => r.id === row.sourceRecordingId);
        return !!source?.playable && source.status !== "recording" && row.sourceStart >= 0
            && row.sourceStart < source.durationSeconds;
    }
    function playOriginal(row) {
        if (canPlayOriginal(row) && send("playSaved", {id: row.sourceRecordingId, kind: "recording",
                positionMs: Math.round(row.sourceStart * 1000)}))
            originalId = row.sourceRecordingId;
    }
    function openClip(kind, id, eventMs = -1) {
        if (busy)
            return;
        const row = (kind === "clip" ? clips : recordings).find(r => r.id === id);
        momentClip = kind === "recording" && eventMs >= 0;
        if (momentClip && (!row?.playable || eventMs >= row.durationSeconds * 1000))
            return;
        const playhead = momentClip ? eventMs : savedId === id && saved ? owner.session.player.positionMs : (row?.resumePosition || 0) * 1000;
        frozenPlayheadMs = Math.round(playhead);
        // Yakker leaves room after a saved playhead and moves the two-minute
        // window earlier near the end of a recording.
        const lastWindow = Math.round((row?.durationSeconds ?? 0) * 1000) - 120000;
        const positionMs = Math.max(0, Math.min(frozenPlayheadMs - (momentClip ? 60000 : 90000), lastWindow));
        send("freeze", {kind, id, stationName: owner.session.station.name, positionMs});
    }
    function choosePath(purpose, initialPath) {
        problem = "";
        if (owner.desktopService?.choosePath)
            owner.desktopService.choosePath(purpose, initialPath);
        else
            problem = "File picker unavailable. Enter the full path.";
    }
    function send(action, fields = {}) {
        if (busy)
            return false;
        const request = Object.assign({revision: state.revision ?? 0}, fields);
        if (fields.schedule) {
            const id = fields.schedule.stationId;
            const station = owner.session.catalog.stations[id];
            if (!station) {
                problem = "Choose an available station.";
                return false;
            }
            request.schedule = Object.assign({}, fields.schedule, {stationName: station.name,
                streamUrl: station.custom ? owner.stationStore.url(id) : ""});
        }
        delete request.protectGame;
        if (action !== "gameStatus") problem = "";
        if (!service?.libraryCommand(action, request)) {
            problem = "Could not reach the recorder. Try again.";
            return false;
        }
        // Only a new booking can arm protection. A schedule refresh must
        // respect a listener who already revealed that game's score.
        const teamId = action === "teamSchedule" && protectTeamGames ? fields.schedule?.teamGame : "";
        protection = fields.protectGame ? Identity.key(draft.gameId, owner.session.catalog.games)
            : teamId && !schedules.some(r => r.teamGame === teamId) ? teamId : "";
        pending = action;
        return true;
    }
    function finish(result) {
        const action = result.action;
        if (action === pending) {
            pending = "";
            if (!result.error && protection)
                owner.session.radio.protect(protection);
            protection = "";
        }
        if (action === "gameStatus") {
            overtimeError = result.error ? qsTr("Could not update the recording deadline. Check the end time in Library.") : "";
            return;
        }
        if (action === "teamSchedule" || action === "teamCancel") {
            teams.finish(result.error || "");
            return;
        }
        if (result.error) {
            problem = result.error;
            if (owner.page !== 4 && !owner.overlay)
                owner.notify(problem);
        } else if (action === "updateLogin") {
            owner.notify("Login recorder updated.");
        } else if (result.preview) {
            preview = result.preview;
        } else if (result.cut) {
            // A re-trim uses the clip playhead, independent of the original recording offset.
            const offset = frozenPlayheadMs - (result.cut.windowStartMs ?? Math.round(result.cut.sourceStart * 1000));
            cut = Object.assign({}, result.cut, {moment: momentClip && result.cut.kind === "recording", playheadMs: result.cut.kind === "live"
                ? result.cut.durationMs : Math.max(0, Math.min(result.cut.durationMs, offset))});
            if (owner.compact)
                owner.switchSize();
            owner.overlay = "Clip";
        } else if (action === "playSaved" || action === "playGrowing") {
            owner.session.radio.linkedKey = "";
        } else if (action === "reveal" && !owner.desktopService?.reveal(result.path)) {
            problem = "Could not open the containing folder.";
        }
        if (action === "playSaved" && originalId) {
            if (!result.error)
                originalOpened(originalId);
            originalId = "";
        }
        completed(action, !result.error);
    }
    readonly property Connections audioEvents: Connections {
        target: dvr.service
        function onLibraryChanged() { dvr.snapshotTime = Date.now(); }
        function onLibraryResult(result) { dvr.finish(result); }
        function onReadyChanged() {
            if (!dvr.service?.ready && dvr.pending)
                dvr.finish({action: dvr.pending, error: "Recorder disconnected. Check the Library before retrying."});
        }
    }
    readonly property Connections desktopEvents: Connections {
        target: owner.desktopService
        ignoreUnknownSignals: true
        function onPathChosen(purpose, path) { dvr.pathChosen(purpose, path); }
        function onPathError(reason) { dvr.problem = reason; }
    }
}

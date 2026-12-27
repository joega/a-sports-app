import QtQuick
import QtQuick.Controls.Basic
import "Scenes.js" as Scenes
import "ScoreActions.js" as ScoreActions
import "UpdateSafety.js" as UpdateSafety

ApplicationWindow {
    id: app
    // The design grid is 1400 x 1120 for full view and 480 x 480 or 480 x 320 for radio.
    required property string initialView
    property var audioService: null
    readonly property string outputError: audioService?.outputError ?? ""
    readonly property string pairingId: audioService?.pairingId ?? ""
    onPairingIdChanged: {
        if (pairingId && overlay !== "Outputs")
            notify("Open Audio output to enter the AirPlay code.");
    }
    onOutputErrorChanged: {
        if (outputError && overlay !== "Outputs")
            notify(outputError);
    }
    property var desktopService: null
    property bool startInTray: false
    // The session, alerts and widget bridges live outside the page loaders.
    // Only defer the first construction, so hiding an editor preserves it.
    property bool awaitingFirstShow: startInTray
    property var appUpdater: null
    readonly property bool updateNotice: liveMode && !!appUpdater?.configured
        && ["available", "staged"].includes(appUpdater.state) && !!appUpdater.availableVersion
    function updateBlockReason() {
        return UpdateSafety.blockReason(app, Date.now());
    }
    property var compactPlacement: null
    property var profile: null
    property var migration: null
    property var stationStore: null
    property string editingStation: ""
    property string stationInfoId: ""
    function openStationInfo(id) {
        if (liveMode && session.catalog.stations[id]) {
            stationInfoId = id;
            overlay = "StationInfo";
        }
    }
    property bool liveMode: false
    property bool welcome: false
    function finishWelcome() {
        if (!welcome)
            return;
        welcome = false;
        if (profile && !profile.finishWelcome())
            notify(profile.error);
    }
    property bool demoCapture: false
    property bool scorePolling: true
    readonly property bool sampleMode: !liveMode && audioService !== null
    // Construct exactly one player before loading any of the screens.
    Component {
        id: demoFactory
        DemoPlayer {
            onMessage: text => app.notify(text)
        }
    }
    Component {
        id: sampleFactory
        SamplePlayer {
            service: app.audioService
        }
    }
    Component {
        id: liveFactory
        LivePlayer {
            service: app.audioService
            selectedId: app.session.stationId
            onDelaying: if (!app.dvr.saved) app.session.radio.protect(app.session.radio.linkedKey)
            onStopped: {
                app.session.radio.linkedKey = "";
                app.session.setSleep(0);
            }
        }
    }
    Component {
        id: demoData
        DemoCatalog {}
    }
    Component {
        id: liveData
        LiveCatalog {
            profile: app.profile
            polling: app.scorePolling
            onMessage: text => app.notify(text)
        }
    }
    property bool initialCompact: initialView === "compact"
    property bool compact: initialCompact
    property int page: Math.max(0, ["following", "scores", "standings", "radio", "library"].indexOf(initialView))
    readonly property Session session: Session {
        initialView: app.initialView
        catalog: (app.liveMode ? liveData : demoData).createObject(this)
        liveMode: app.liveMode
        profile: app.profile
        sampleMode: app.sampleMode
        player: (app.liveMode ? liveFactory : app.sampleMode ? sampleFactory : demoFactory).createObject(this)
        onMessage: text => app.notify(text)
    }
    readonly property OutputPreferences outputs: OutputPreferences { owner: app }
    readonly property Dvr dvr: Dvr { owner: app }
    readonly property bool playbackIdle: liveMode && !session.player.hasSession
        && !dvr.activeCount && !dvr.working
    readonly property StationHealth stationHealth: StationHealth { owner: app }
    readonly property DailyTools daily: DailyTools { owner: app }
    readonly property GameAlerts gameAlerts: GameAlerts { owner: app }
    readonly property bool tickerAnchored: tickerLoader.item?.edgeAnchored ?? false
    Loader {
        id: tickerLoader
        active: app.liveMode && app.daily.ticker
        source: "SportsTicker.qml"
    }
    property string previewId: liveMode ? "" : session.catalog.upcoming
    property bool scoreGridMode: liveMode && !!session.catalog.scoreboard.grid
    onScoreGridModeChanged: {
        if (liveMode && scoreGridMode !== !!session.catalog.scoreboard.grid)
            session.catalog.saveBoard(scoreGridMode, session.catalog.scorePins);
    }
    // Only the transition to the end of a recording affects the board.
    // Avoid resolving every card's broadcast on every playback position tick.
    readonly property bool scorePlaybackEnded: session.player.durationMs > 0
        && session.player.positionMs >= session.player.durationMs
    function scoreActions(id, dateKey, listOnly = false) {
        return ScoreActions.options(app, id, dateKey, listOnly);
    }
    function scoreAction(action, id, dateKey, listOnly = false) {
        if (overlay) {
            restoreMain();
            notify(qsTr("Close the current dialog to open another game."));
            return;
        }
        // Recheck the exact game at activation. A provider refresh or recorder
        // update may have invalidated the button since it was drawn.
        const options = scoreActions(id, dateKey, listOnly);
        if (!options[action])
            return;
        if (action === "replay") {
            if (options.current)
                session.player.togglePlayback();
            else if (!dvr.busy && options.request)
                dvr.send(options.request.action, options.request.args);
        } else if (action === "record") {
            restoreMain();
            if (compact)
                switchSize();
            dvr.openRecord("once", "", id);
        } else if (action === "listen" && options.linked) {
            if (compact)
                switchSize();
            navigate(3);
            restoreMain();
        } else if (action === "listen") {
            session.radio.openBroadcasts(id);
            if (overlay)
                restoreMain();
        }
    }
    property var scoreWindows: []
    Component { id: scoreWindow; ScoreWindow {} }
    readonly property var followingWindow: scoreWindows.find(view => view.following) ?? null
    function showFollowingWindow() {
        // Reuse a board without resetting its day, search or selected team.
        const view = followingWindow;
        if (!view) {
            newScoreWindow("", true);
            return;
        }
        if (view.visibility === Window.Minimized)
            view.showNormal();
        else if (!view.visible)
            view.show();
        view.raise();
        view.requestActivate();
    }
    function newScoreWindow(league = "", following = false) {
        if (!liveMode || scoreWindows.length >= 3)
            return;
        const view = scoreWindow.createObject(app, {dateKey: following ? "" : session.catalog.dateKey,
            leagueFilter: league, following, gridMode: !following && scoreGridMode});
        if (view) {
            scoreWindows = scoreWindows.concat([view]);
            view.show();
        }
    }
    property var agendaOrigin: null
    property var agendaReturn: null
    property var agendaDetail: null
    property bool orderFavoritesOnOpen: false
    function openFavoriteOrder() {
        orderFavoritesOnOpen = true;
        overlay = "Following";
    }
    function openPinnedRadio() {
        if (liveMode && !overlay)
            overlay = "PinnedRadio";
    }
    Shortcut {
        sequence: "Ctrl+Shift+P"
        enabled: app.liveMode && !app.overlay
        onActivated: app.openPinnedRadio()
    }
    function listenOnAir(id) {
        if (!overlay && session.radio.onAir.some(entry => entry.id === id))
            session.radio.listenOnAir(id);
    }
    function openOnAirGame(id) {
        const entry = session.radio.onAir.find(row => row.id === id);
        if (entry && !overlay)
            openLiveGame(id, entry.game.gameDay, "gameDay");
    }
    function openRecordingMoments(recordingId) {
        const row = dvr.recordings.find(r => r.id === recordingId);
        if (!row?.gameId || !row.playable || dvr.masked)
            return;
        const catalog = session.catalog;
        const league = row.gameId.split(":")[0];
        if (!catalog.enabledLeagues.includes(league)) {
            notify(qsTr("Enable this league in Teams to load the game report."));
            return;
        }
        const game = catalog.games[row.gameId];
        if (game) {
            showGameMoments(row.gameId, recordingId);
            return;
        }
        // Use the planned date only to find a slate. Playback still requires
        // an exact ID match, including the selected file in a recovered show.
        const time = new Date(row.plannedStart || row.startedAt);
        if (!Number.isFinite(time.getTime())) {
            notify(qsTr("Open this game from Scores to find its recording."));
            return;
        }
        openLiveGame(row.gameId, Qt.formatDate(time, "yyyyMMdd"), "moments", null, recordingId);
    }
    function showGameMoments(id, recordingId) {
        if (dvr.masked || !session.radio.rows[id] || session.radio.rows[id].masked)
            return;
        openGameDay(id);
        if (overlay === "GameDay" && !panelLoader.item?.showRecording(recordingId)) {
            overlay = "";
            notify(qsTr("This game report is unavailable. Open Bookmarks in Library to play saved marks."));
        }
    }
    function openGameDay(id) {
        if (liveMode && session.radio.rows[id]) {
            openRelatedPanel("GameDay", id);
        }
    }
    function openTeam(team) {
        if (!liveMode || !team || !session.catalog.enabledLeagues.includes(team.split(":")[0]))
            return;
        agendaReturn = null;
        openRelatedPanel("Schedule", team);
    }
    function showAgendaDetails(game, context, freshness) {
        agendaDetail = {game, context, freshness};
        overlay = "AgendaDetails";
    }
    function openAgendaDate(day, context) {
        navigate(1);
        session.catalog.selectDate(day);
        agendaOrigin = context;
    }
    function openAgendaGame(game, context) {
        // MLB schedules use StatsAPI gamePk, while the main slate often
        // uses ESPN event IDs. Carry the reviewed matchup across a fetch.
        const origin = Object.assign({}, context, {
            away: game.awayTeam.id, home: game.homeTeam.id,
            start: game.timeKnown ? Date.parse(game.startTime) : 0
        });
        openLiveGame(game.id, context.date, false, origin);
        agendaOrigin = origin;
    }
    function backToAgenda() {
        if (!agendaOrigin)
            return;
        if (!noticeGame)
            notice = "";
        agendaReturn = agendaOrigin;
        agendaOrigin = null;
        previewId = agendaReturn.team || "";
        overlay = agendaReturn.overlay;
    }
    property string browseLeague: ""
    readonly property var radioStation: dvr.saved ? session.catalog.stations[dvr.playingRow?.stationId] : session.station
    readonly property string scene: liveMode
        ? Scenes.resolve(session.game, compact ? radioStation : session.station, page, compact, browseLeague)
        : Scenes.resolveDemo(session.game, session.station, page, compact, browseLeague)
    readonly property string typeface: Qt.platform.os === "windows" ? "Segoe UI" : Qt.platform.os === "osx" ? Qt.application.font.family : "Adwaita Sans"
    property var desktopAccent: null
    readonly property color mint: desktopAccent?.color ?? "#7df4d2"
    readonly property Design design: Design {}
    // Keep the original glass tints unless the user follows a desktop theme.
    function accentFill(alpha, original = "") {
        if (original && !desktopAccent?.available)
            return original;
        return Qt.rgba(mint.r, mint.g, mint.b, alpha / 255);
    }
    readonly property color dialogShade: design.shade
    readonly property color dialogSurface: design.dialog
    readonly property color divider: design.divider
    readonly property bool highContrast: session.highContrast
    readonly property bool motion: session.motion
    property string notice: ""
    property string noticeGame: ""
    readonly property int alertGeneration: session.radio.alertGeneration
    property string noticeDay: ""
    property string noticeType: ""
    readonly property bool compactReminder: compact && reminder.visible
    function dismissNotice() {
        dismiss.stop();
        noticeGame = "";
        noticeDay = "";
        noticeType = "";
        notice = "";
    }
    function clearGameAlerts() {
        desktopService?.clearAlerts();
        if (noticeGame)
            dismissNotice();
    }
    onAlertGenerationChanged: {
        // Retire the old banner immediately, before row bindings reevaluate.
        clearGameAlerts();
    }
    property string overlay: ""
    // The same panels are also opened from the player and Library.
    property bool fromSettings: false
    // Preserve the search and selection across panel loaders until dismissal.
    property string settingsQuery: ""
    property string settingsOrigin: ""
    property int dailyStartPage: 0
    function openSetting(panel, origin, page) {
        settingsOrigin = origin;
        dailyStartPage = page;
        fromSettings = true;
        overlay = panel;
    }
    // Dialog loaders are destroyed between views. Retain only navigation
    // choices. Scores, rights and feeds must be projected again on return.
    property var gameTrail: []
    readonly property var gameBack: gameTrail[gameTrail.length - 1] ?? null
    function openRelatedPanel(to, id) {
        const current = panelLoader.item;
        if (gameBack?.panel === to && gameBack.id === id) {
            backFromPanel();
            return;
        }
        if (["Details", "GameDay", "Broadcasts"].includes(overlay) && current?.gameId) {
            gameTrail = gameTrail.concat([{panel: overlay, destination: to, id: current.gameId,
                section: current.section ?? "", choice: current.choice ?? "",
                recordingId: current.playback?.row?.id ?? "", delay: current.playback?.delaySeconds ?? 0}]);
        }
        if (to === "Broadcasts" || to === "Pairing")
            session.radio.pairingId = id;
        else
            previewId = id;
        overlay = to;
    }
    function backFromPanel() {
        if (gameBack) {
            const back = gameBack;
            gameTrail = gameTrail.slice(0, -1);
            if (back.panel === "Broadcasts")
                session.radio.pairingId = back.id;
            else
                previewId = back.id;
            overlay = back.panel;
            const restored = panelLoader.item;
            const sameRecording = !!back.recordingId && restored?.playback?.selectPart(back.recordingId);
            if (sameRecording)
                restored.playback.delaySeconds = back.delay;
            if (restored && back.panel === "GameDay") {
                restored.choice = back.choice;
                restored.section = back.section === "moments" && !(sameRecording && restored.playback.hasAudio)
                    ? "plays" : back.section;
            } else if (restored && back.panel === "Details" && restored.reports.eligible) {
                restored.section = back.section;
            }
            return;
        }
        if (overlay === "AgendaDetails" && agendaDetail) {
            agendaReturn = agendaDetail.context;
            previewId = agendaReturn.team || "";
            overlay = agendaReturn.overlay;
            return;
        }
        overlay = fromSettings ? "Settings" : "";
    }
    property bool clipOpen: false
    property Item outputOrigin: null
    property Item pageFocus: null
    onActiveFocusItemChanged: {
        if (!overlay && (pageLoader?.activeFocus || desktopHeader?.activeFocus) && activeFocusItem)
            pageFocus = activeFocusItem;
    }
    function returnFocus() {
        if (!overlay && !pageLoader.activeFocus && !desktopHeader.activeFocus && pageFocus?.visible && pageFocus.enabled)
            pageFocus.forceActiveFocus(Qt.TabFocusReason);
    }
    onOverlayChanged: {
        if (compact && overlay === "Stations")
            radioStations.release();
        if (gameBack && gameBack.destination !== overlay)
            gameTrail = [];
        if (overlay === "Following" || overlay === "Import")
            finishWelcome();
        if (overlay !== "Health" && stationHealth?.scanning)
            stationHealth.stop();
        if (overlay !== "AgendaDetails")
            agendaDetail = null;
        if (!overlay || overlay === "Quit") {
            settingsQuery = "";
            settingsOrigin = "";
            dailyStartPage = 0;
        }
        if (!overlay || overlay === "Settings" || overlay === "Quit")
            fromSettings = false;
        if (!overlay && !outputOrigin)
            Qt.callLater(returnFocus);
        if (outputOrigin && overlay !== "Outputs") {
            if (pairingId)
                audioService.pairAirplay(pairingId, "");
            const button = outputOrigin;
            outputOrigin = null;
            // Wait for the player loader to be enabled again.
            Qt.callLater(function () {
                if (!app.overlay && button?.visible)
                    button.forceActiveFocus(Qt.TabFocusReason);
            });
        }
        if (overlay)
            pendingMatch = null;
        if (overlay === "Clip")
            clipOpen = true;
        else if (clipOpen) {
            // Release is independent of export, which holds its own frozen copy.
            audioService.libraryCommand("release", {});
            clipOpen = false;
        }
    }
    readonly property alias backdrop: backgroundPhotos
    readonly property string displayedScene: backdrop.displayed
    readonly property rect photo: backdrop.frame
    property size fullSize: Qt.size(Math.min(1120, Screen.width * 0.92, Screen.height * 1.125), Math.min(896, Screen.height * 0.90, Screen.width * 0.736))
    readonly property bool tallRadio: compact && height >= 414
    property size smallSize: liveMode && profile ? profile.compactSize() : Qt.size(480, 480)
    function fitCompact(size) {
        return Qt.size(Math.max(360, Math.min(size.width, Screen.desktopAvailableWidth || Screen.width)),
                       Math.max(240, Math.min(size.height, Screen.desktopAvailableHeight || Screen.height)));
    }
    width: compact ? fitCompact(smallSize).width : fullSize.width
    height: compact ? fitCompact(smallSize).height : fullSize.height
    function rememberSize() {
        sizeSave.stop();
        // Qt can keep reporting Maximized after Hyprland floats a tile.
        const resizable = compactPlacement ? compactPlacement.canRemember()
            && (visibility === Window.Windowed || visibility === Window.Maximized)
            : visibility === Window.Windowed;
        if (!compact || !resizable || width < 360 || height < 240)
            return;
        const next = Qt.size(width, height);
        if (next === smallSize)
            return;
        smallSize = next;
        if (liveMode && profile && !profile.saveCompactSize(next))
            notify(qsTr("Could not save the compact window size."));
    }
    Timer { id: sizeSave; interval: 450; onTriggered: app.rememberSize() }
    function compactResized() {
        if (compact && visible) {
            compactPlacement?.resized();
            sizeSave.restart();
        }
    }
    onWidthChanged: compactResized()
    onHeightChanged: compactResized()
    onVisibleChanged: {
        if (!visible)
            return;
        awaitingFirstShow = false;
        if (compact)
            compactPlacement?.place(true, fitCompact(smallSize));
    }
    minimumWidth: compact ? 360 : 760
    minimumHeight: compact ? 240 : 560
    color: "#132639"
    title: liveMode ? "A Sports App" : sampleMode ? "A Sports App  ·  Local audio and demo scores" : "A Sports App  ·  Visual preview"
    property bool quitting: false
    onClosing: event => {
        rememberSize();
        session.flushVolume();
        if (!quitting && daily.keepOnClose) {
            event.accepted = false;
            hide();
        } else if (liveMode && !quitting && (dvr.working || migration?.busy)) {
            event.accepted = false;
            quitApp();
        } else if (liveMode && desktopService && !quitting) {
            // Auxiliary windows must never keep a closed session alive.
            quitApp();
        }
    }
    function restoreMain() {
        if (visibility === Window.Minimized)
            showNormal();
        else if (!visible)
            show();
        raise();
        requestActivate();
    }
    function switchImport(action, token) {
        if (dvr.working || dvr.managed || session.player.canStop || !migration?.requestSwitch(action, token))
            return;
        quitApp(true);
    }
    function quitApp(force = false) {
        if (migration?.busy || dvr.committing) {
            restoreMain();
            notify(dvr.committing ? "Wait for the recorder change to finish before quitting."
                                  : "Wait for the import to finish before quitting.");
            return;
        }
        if (!force && dvr.working) {
            if (!visible || visibility === Window.Minimized)
                restoreMain();
            if (compact)
                switchSize(false);
            overlay = "Quit";
            return;
        }
        rememberSize();
        quitting = true;
        session.flushVolume();
        Qt.quit();
    }
    visible: !startInTray
    // The notification host can register after the login entry. Give it a
    // bounded grace period without ever mapping a temporary desktop tile.
    Timer {
        running: app.liveMode && !!app.desktopService && !app.visible && !app.daily.available && !app.quitting
        interval: app.awaitingFirstShow ? 4000 : 1500
        onTriggered: if (!app.quitting && !app.daily.available)
            app.restoreMain()
    }
    // Changing the decoration mode on Wayland makes Qt renegotiate the
    // frame with the compositor, adding its margins on every restore.
    readonly property bool canStayOnTop: !Qt.platform.pluginName.startsWith("wayland")
    flags: compact && canStayOnTop
        ? Qt.Window | Qt.FramelessWindowHint | (liveMode && profile?.compactOnTop ? Qt.WindowStaysOnTopHint : 0)
        : Qt.Window
    function notify(message, gameId = "", day = "", type = "") {
        noticeType = type;
        noticeGame = gameId;
        noticeDay = day;
        notice = message;
        dismiss.restart();
    }
    // An older notification may point to a slate evicted since delivery.
    // Wait for the normal calendar request, unless the user navigates away.
    property var pendingMatch: null
    Timer {
        id: matchTimeout
        interval: 45000
        onTriggered: app.resolveMatch(true)
    }
    Connections {
        target: app.pendingMatch ? app.session.catalog.source : null
        function onStatusByLeagueChanged() { Qt.callLater(app.resolveMatch); }
        function onGamesChanged() { Qt.callLater(app.resolveMatch); }
        function onDateKeyChanged() { app.pendingMatch = null; }
    }
    onPendingMatchChanged: if (!pendingMatch) matchTimeout.stop()
    function resolveMatch(expired = false) {
        const target = pendingMatch;
        if (!target)
            return;
        const catalog = session.catalog;
        const status = catalog.source.statusByLeague[target.league];
        const id = catalog.matchupId(target);
        if (id) {
            if (target.details === "moments") {
                pendingMatch = null;
                if (dvr.recordings.some(r => r.id === target.recordingId && r.gameId === target.id && r.playable))
                    showGameMoments(id, target.recordingId);
            } else if (target.details === "gameDay") {
                chooseGame(id);
                openGameDay(id);
            } else if (target.details) {
                previewId = id;
                overlay = "Details";
            } else {
                chooseGame(id);
            }
            agendaOrigin = target.origin ?? null;
        } else if (!expired && status?.date === target.day && status.state === "loading") {
            if (!matchTimeout.running)
                matchTimeout.start();
        } else {
            pendingMatch = null;
            notify("That matchup is unavailable. Showing scores for the day.");
        }
    }
    function openLiveGame(id, day = "", details = false, origin = null, recordingId = "") {
        if (!active || !visible || visibility === Window.Minimized)
            restoreMain();
        if (!liveMode || !id)
            return;
        const catalog = session.catalog;
        const league = id.split(":")[0];
        const live = catalog.source.liveDay(league);
        navigate(1);
        catalog.dateKey = day && day !== live ? day : "";
        if (compact)
            switchSize();
        pendingMatch = {id, league, details, origin, recordingId, day: day || live};
        resolveMatch();
    }
    function queueGameNotice(id, text, deliver = false, type = "score-change", day = "") {
        if (!session.radio.canAnnounce(id))
            return;
        const generation = alertGeneration;
        const policy = daily.generation;
        Qt.callLater(function() {
            if (generation !== app.alertGeneration || !app.session.radio.canAnnounce(id))
                return;
            if (deliver) {
                if (policy !== app.daily.generation || !app.gameAlerts.canDeliver(id, type, day))
                    return;
                app.gameAlerts.notices.addGame(id, type, day);
                if (app.desktopService) {
                    const options = type === "pregame-reminder" ? app.gameAlerts.options(id) : {};
                    app.desktopService.sendAlert("A Sports App", text, id, day, type, !app.daily.desktopAlerts,
                                                 !!options.listen, !!options.record);
                    return;
                }
            }
            app.notify(text, id, day, type);
        });
    }
    // Save only navigation choices in case a desktop page unloads.
    // Both retained and rebuilt rows use the current catalog and spoiler settings.
    readonly property var pageState: ({})
    signal leavingPage(int nextPage)
    function saveView(view, search, choices) {
        return Object.assign(choices, {offset: view.contentY - view.originY, query: search?.text ?? "",
            focus: search?.activeFocus ? "search" : view.activeFocus ? "list" : ""});
    }
    function restoreView(view, search, state) {
        if (!view.visible || compact)
            return;
        view.forceLayout();
        view.contentY = view.originY + Math.max(0, Math.min(state.offset, view.contentHeight - view.height));
        // A page may restore its scroll position after a tab shortcut. Do
        // not let that deferred work pull focus back out of navigation.
        if (overlay || !view.enabled || (activeFocusItem instanceof NavigationTab && activeFocusItem.visualFocus))
            return;
        if (state.focus === "search" && search?.visible)
            search.forceActiveFocus(Qt.TabFocusReason);
        else if (state.focus === "list" && view.count) {
            if (view.focusRow)
                view.focusRow(view.currentIndex);
            else
                view.forceActiveFocus(Qt.TabFocusReason);
        }
    }
    signal focusStationSearch()
    function openStationSearch() {
        if (compact)
            overlay = "Stations";
        else
            navigate(3);
        Qt.callLater(function() { app.focusStationSearch(); });
    }
    property Item navigationOrigin: null
    function focusNavigation() {
        if (activeFocusItem instanceof NavigationTab && navigationOrigin?.visible && navigationOrigin.enabled) {
            navigationOrigin.forceActiveFocus(Qt.TabFocusReason);
            navigationOrigin = null;
            return;
        }
        navigationOrigin = (pageLoader.activeFocus || desktopHeader.activeFocus) && !(activeFocusItem instanceof NavigationTab)
            ? activeFocusItem : null;
        pageLoader.item?.selectTab(pageLoader.item.currentTab);
    }
    function moveTab(index) {
        navigationOrigin = null;
        pageLoader.item?.selectTab(index);
    }
    function navigate(to) {
        finishWelcome();
        agendaOrigin = null;
        pendingMatch = null;
        if (!compact && page !== to) {
            leavingPage(to);
            radioStations.release();
        }
        page = to;
        overlay = "";
        if (!pageLoader.activeFocus && !desktopHeader.activeFocus)
            stage.forceActiveFocus();
    }
    function leagueShortcut(league) {
        if (compact && liveMode)
            switchSize();
        if (!liveMode) {
            chooseGame(league === "nhl" ? session.catalog.hockey : session.catalog.baseball);
            return;
        }
        const id = session.following.concat(session.catalog.allGames).find(key => session.catalog.games[key].league.toLowerCase() === league);
        if (id)
            chooseGame(id);
        else {
            navigate(1);
            notify("No " + league.toUpperCase() + " games on this slate.");
        }
    }
    function chooseGame(id) {
        if (liveMode) {
            if (session.catalog.games[id]) {
                session.feature(id);
                navigate(0);
            }
            return;
        }
        // The offline study opens pregame details for its upcoming fixtures.
        if (!app.session.catalog.games[id].score) {
            previewId = id;
            overlay = "Upcoming";
            return;
        }
        session.feature(id);
        navigate(0);
    }
    function saveWindowPreferences(mode, onTop) {
        if (profile && !profile.saveWindowPreferences(mode, onTop, compact))
            notify(qsTr("Could not save the window preferences."));
    }
    property int fullVisibility: Window.Windowed
    function focusAfterResize(name) {
        if (overlay || !pageLoader.item)
            return;
        // Resolve the equivalent control on the new surface. Never retain
        // the old player or jump to a control that is no longer available.
        const key = name ? pageLoader.item.activePlayer?.playerControl(name) : null;
        if (key?.visible && key.enabled)
            key.forceActiveFocus(Qt.TabFocusReason);
        else if (compact || !pageLoader.activeFocus || activeFocusItem === pageLoader)
            moveTab(pageLoader.item.currentTab);
    }
    // Wayland may still be acknowledging the first resize when the user
    // requests the opposite size. Queue that reversal to avoid conflicting
    // requests. Two more toggles cancel each other.
    Timer {
        id: resizeSettle
        interval: 100
        property bool pending: false
        property bool keyboard: false
        onTriggered: {
            if (pending && !app.overlay && app.visible)
                app.togglePlayerSize(keyboard);
            pending = false;
        }
    }
    function togglePlayerSize(keyboard = false) {
        if (resizeSettle.running) {
            resizeSettle.pending = !resizeSettle.pending;
            resizeSettle.keyboard = keyboard;
            return;
        }
        const name = activeFocusItem?.objectName;
        switchSize();
        if (keyboard)
            Qt.callLater(app.focusAfterResize, name);
    }
    function switchSize(remember = true) {
        resizeSettle.pending = false;
        resizeSettle.stop();
        navigationOrigin = null;
        // Hyprland may report a normal tile as maximized. Let the placement
        // controller restore the original tile or float in that case.
        if (!compact)
            fullVisibility = visibility === Window.FullScreen ? Window.FullScreen
                : !compactPlacement && visibility === Window.Maximized ? Window.Maximized : Window.Windowed;
        if (compact)
            rememberSize();
        else if ((compactPlacement || visibility !== Window.Maximized) && visibility !== Window.FullScreen)
            fullSize = Qt.size(width, height);
        if (visibility === Window.Maximized || visibility === Window.FullScreen)
            showNormal();
        overlay = "";
        if (!compact) {
            leavingPage(-1);
            radioStations.park();
            stage.parkedDesktop = Qt.size(stage.width, stage.height);
        } else {
            compactHeader.slot = null;
        }
        // Unload before changing scale so only the incoming page lays out
        // at the new size. Playback and recording live in the session.
        stage.forceActiveFocus();
        pageLoader.active = false;
        // Qt can render after the native resize but before both dimension
        // bindings update. Lay out the first frame at the requested size.
        const s = compact ? fullSize : fitCompact(smallSize);
        stage.requestedLayout = stage.layoutFor(s.width, s.height, !compact);
        compact = !compact;
        width = s.width;
        height = s.height;
        if (!compact) {
            stage.parkedDesktop = Qt.size(0, 0);
            desktopHeader.active = true;
        }
        pageLoader.active = true;
        // A tiling compositor may choose different bounds or refuse the
        // request. Always resume tracking the actual window next turn.
        Qt.callLater(stage.followWindow);
        if (!compact && fullVisibility === Window.Maximized)
            showMaximized();
        else if (!compact && fullVisibility === Window.FullScreen)
            showFullScreen();
        else
            show();
        compactPlacement?.place(compact, s);
        if (!compactPlacement && Qt.platform.pluginName.startsWith("wayland"))
            resizeSettle.start();
        if (remember && liveMode && profile?.launchMode === "last")
            saveWindowPreferences("last", profile.compactOnTop);
    }
    function clock(seconds) {
        return Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0");
    }
    Timer {
        id: dismiss
        interval: app.noticeGame ? 6500 : 2400
        onTriggered: app.dismissNotice()
    }
    PlaybackShortcuts {}
    Shortcut {
        sequence: "Ctrl+Shift+N"
        enabled: app.liveMode && !app.overlay && (!!app.followingWindow || app.scoreWindows.length < 3)
        onActivated: app.showFollowingWindow()
    }
    Shortcut {
        sequence: "Ctrl+N"
        enabled: app.liveMode && !app.overlay && app.scoreWindows.length < 3
        onActivated: app.newScoreWindow(app.browseLeague)
    }
    Shortcut {
        sequence: "Ctrl+Z"
        enabled: app.liveMode && !!app.session.catalog.undoAction && !app.activeFocusItem?.objectName.startsWith("search")
            && ["", "Following", "Details"].includes(app.overlay)
        onActivated: app.session.catalog.undoLast()
    }
    Shortcut {
        sequence: "F6"
        enabled: !app.overlay
        autoRepeat: false
        onActivated: app.focusNavigation()
    }
    Shortcut {
        sequence: "Ctrl+Tab"
        enabled: !app.overlay
        onActivated: app.moveTab(pageLoader.item.currentTab + 1)
    }
    Shortcut {
        sequence: "Ctrl+Shift+Tab"
        enabled: !app.overlay
        onActivated: app.moveTab(pageLoader.item.currentTab - 1)
    }
    Shortcut {
        sequence: "Ctrl+E"
        enabled: !app.overlay
        autoRepeat: false
        onActivated: app.togglePlayerSize(true)
    }
    Shortcut {
        sequence: "Ctrl+1"
        enabled: !app.overlay
        onActivated: app.leagueShortcut("mlb")
    }
    Shortcut {
        sequence: "Ctrl+2"
        enabled: !app.overlay
        onActivated: app.leagueShortcut("nhl")
    }
    Shortcut {
        sequence: "Ctrl+3"
        enabled: !app.overlay
        onActivated: app.liveMode && app.compact ? app.openStationSearch() : app.navigate(3)
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: app.liveMode && (app.compact || app.page === 3) && !app.overlay
        onActivated: app.openStationSearch()
    }
    Shortcut {
        sequence: "Ctrl+K"
        enabled: app.liveMode && !app.overlay
        onActivated: app.openStationSearch()
    }
    Shortcut {
        sequence: "Ctrl+Q"
        context: Qt.ApplicationShortcut
        onActivated: app.quitApp()
    }
    Shortcut {
        sequences: ["Escape", "Alt+Left", "Back"]
        onActivated: {
            if (app.overlay === "Settings" && app.settingsQuery)
                app.settingsQuery = "";
            else if (app.overlay)
                app.backFromPanel();
            else if (app.compact)
                app.togglePlayerSize();
            else if (pageLoader.item?.activeSubview)
                pageLoader.item.activeSubview.closeSubview();
            else if (app.agendaOrigin)
                app.backToAgenda();
            else
                app.navigate(0);
        }
    }
    Shortcut {
        sequence: "Space"
        enabled: !app.overlay && !(app.activeFocusItem instanceof TextInput)
            && !(app.activeFocusItem instanceof TextEdit)
            && !(app.activeFocusItem instanceof AbstractButton && app.activeFocusItem.visualFocus)
            && app.activeFocusItem?.objectName !== "outputButton"
        autoRepeat: false
        onActivated: app.session.player.togglePlayback()
    }

    Item {
        id: stage
        clip: true
        // Keep the desktop navigation at its last logical size through
        // the native resize and the entire compact visit.
        property size parkedDesktop: Qt.size(0, 0)
        readonly property real desktopWidth: parkedDesktop.width || width
        readonly property real desktopHeight: parkedDesktop.height || height
        readonly property bool narrow: app.liveMode && desktopWidth < 1290
        readonly property bool shortWindow: app.liveMode && desktopHeight < 900
        readonly property int gutter: narrow || shortWindow ? 20 : 36
        readonly property int panelGap: narrow || shortWindow ? 14 : 24
        readonly property int pageHeader: shortWindow ? 84 : Math.min(160, Math.round(height * 0.13))
        // Publish dimensions and scale together. Applying the new bounds
        // with the outgoing scale policy resizes every icon twice.
        property var requestedLayout: null
        function followWindow() { requestedLayout = null; }
        function layoutFor(w, h, mini) {
            // Keep the live desktop readable at the 760 × 560 minimum.
            // Compact controls stop growing at their natural size.
            let scale = Math.min(1, w / 480, h / 320);
            if (!mini) {
                scale = Math.min(w / 1310, h / 990, Math.sqrt(w * h / 1568000));
                if (app.liveMode)
                    scale = Math.max(0.8, scale);
            }
            return {width: w / scale, height: h / scale, scale};
        }
        readonly property var layout: requestedLayout ?? layoutFor(app.width, app.height, app.compact)
        readonly property real unit: layout.scale
        // A one-unit divider can round away when the entire stage shrinks.
        readonly property real ruleWidth: Math.max(1, 1 / (unit * Screen.devicePixelRatio))
        transformOrigin: Item.TopLeft
        scale: unit
        width: layout.width
        height: layout.height
        focus: true
        SceneBackdrop {
            id: backgroundPhotos
            objectName: "sceneBackdrop"
            width: stage.width
            height: stage.height
            requested: app.awaitingFirstShow ? "neutral" : app.scene
            treatment: app.session.sceneTreatment
            cityFallback: !app.compact && app.page < 3 ? Scenes.sportFor(app.session.game?.league) : "neutral"
            motion: app.motion && !app.highContrast && app.visible && app.visibility !== Window.Minimized
            compact: app.compact
            synchronous: app.demoCapture
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop {
                    position: 0
                    color: app.highContrast ? app.design.photoActionShade : app.backdrop.shade(app.compact ? "#a00a1324" : "#55091122")
                }
                GradientStop {
                    position: 0.15
                    color: app.highContrast ? app.design.photoActionShade : app.backdrop.shade(app.compact ? "#6b081726" : "#18081120")
                }
                GradientStop {
                    position: 0.30
                    color: app.backdrop.shade(app.compact ? "#4a08172a" : app.backdrop.overlayTint)
                }
                GradientStop {
                    position: 0.70
                    color: app.backdrop.shade("#370a1824")
                }
                GradientStop {
                    position: 1
                    color: app.backdrop.shade("#60051525")
                }
            }
        }
        // A quick reversal can reuse the desktop station controls. Their
        // visual parent is a slot on Radio, but the window owns this loader.
        // Never keep the player, the glass surface or live sports listings.
        Loader {
            id: radioStations
            objectName: "desktopStations"
            property Item slot: null
            property real parkedScale: 1
            property bool parkedDense: false
            property size parkedSize: Qt.size(0, 0)
            parent: slot || stage
            visible: !!slot
            enabled: visible
            width: slot ? slot.width : parkedSize.width
            height: slot ? slot.height : parkedSize.height
            active: false
            source: "DesktopStations.qml"
            function attach(target) {
                expire.stop();
                slot = target;
                if (item) {
                    item.rowsActive = true;
                    item.restoreSelection();
                } else {
                    active = true;
                }
            }
            function park() {
                if (!slot)
                    return;
                parkedSize = Qt.size(width, height);
                parkedScale = stage.unit;
                parkedDense = slot.dense;
                slot = null;
                expire.restart();
            }
            function release() {
                expire.stop();
                active = false;
                slot = null;
            }
            Timer {
                id: expire
                // Expire before the two-second compact memory reclaim.
                interval: 1000
                onTriggered: {
                    if (radioStations.item?.canParkEmpty)
                        radioStations.item.rowsActive = false;
                    else
                        radioStations.release();
                }
            }
        }
        // Keep compact navigation after first use, but let the page,
        // library and player surfaces unload. The slot preserves tab order.
        Loader {
            id: compactHeader
            property Item slot: null
            parent: slot
            visible: !!slot
            enabled: visible
            width: slot?.width ?? 480
            height: 50
            active: false
            onSlotChanged: if (slot) active = true
            source: "CompactHeader.qml"
        }
        // Keep navigation across player switches. A direct compact
        // launch pays for it on the first visit to a desktop page.
        Loader {
            id: desktopHeader
            objectName: "desktopHeader"
            width: stage.desktopWidth
            height: stage.desktopHeight
            active: !app.initialCompact && !app.awaitingFirstShow
            visible: !app.compact
            enabled: visible && !app.overlay
            source: "DesktopHeader.qml"
        }
        Loader {
            id: pageLoader
            objectName: "pageLoader"
            active: !app.awaitingFirstShow
            anchors.fill: parent
            enabled: !app.overlay
            sourceComponent: app.compact ? compactPage : desktopPage
            Component { id: compactPage; Compact {} }
            Component { id: desktopPage; Desktop {} }
        }
        // Keep the transport and volume controls through a player resize. The
        // session owns playback. The outgoing page and player still unload.
        Loader {
            id: sharedTransport
            readonly property Item slot: pageLoader.item?.activePlayer?.transportSlot ?? null
            parent: slot
            visible: !!slot
            enabled: visible
            active: !!slot || (!pageLoader.active && app.page === 3)
            sourceComponent: TransportRow {
                playSize: sharedTransport.slot?.playSize ?? 62
                skipSize: sharedTransport.slot?.skipSize ?? 32
                skipWidth: sharedTransport.slot?.skipWidth ?? 40
                stationSize: sharedTransport.slot?.stationSize ?? 36
                stations: sharedTransport.slot?.stations ?? false
                spacing: sharedTransport.slot?.spacing ?? 0
            }
        }
        Loader {
            id: sharedVolume
            readonly property Item slot: pageLoader.item?.activePlayer?.volumeSlot ?? null
            parent: slot
            visible: !!slot
            enabled: visible
            active: !!slot || (!pageLoader.active && app.page === 3)
            width: slot?.width ?? 0
            height: slot?.height ?? 0
            sourceComponent: Row {
                spacing: sharedVolume.slot?.gap ?? 0
                IconKey {
                    id: muteKey
                    objectName: "mute"
                    glyph: app.session.volume > 0 ? "volume" : "mute"
                    hint: app.session.volume > 0 ? qsTr("Mute") : qsTr("Unmute")
                    width: app.compact ? 34 : 46
                    height: parent.height
                    iconSize: app.compact ? 19 : 30
                    onClicked: app.session.toggleMute()
                }
                VolumeSlider {
                    objectName: "volume"
                    visible: sharedVolume.slot?.slider ?? false
                    width: Math.max(0, parent.width - muteKey.width - parent.spacing)
                    height: app.compact ? parent.height : 44
                    anchors.verticalCenter: parent.verticalCenter
                    expansion: sharedVolume.slot?.expansion ?? 1
                }
            }
        }
        Loader {
            id: panelLoader
            anchors.fill: parent
            active: app.overlay !== ""
            source: ({"PinnedRadio": "PinnedRadio.qml", "Updates": "Updates.qml", "Notifications": "NotificationCenter.qml", "Settings": app.liveMode ? "SettingsIndex.qml" : "Overlay.qml", "Broadcasts": "GameBroadcasts.qml", "Background": "BackgroundPicker.qml", "Personalization": "Personalization.qml", "Providers": "ProviderStatus.qml", "Outputs": "OutputPicker.qml",
                      "Retention": "RetentionDialog.qml", "Recorder": "RecorderDialog.qml", "Metadata": "MetadataDialog.qml", "TeamRecord": "TeamRecordDialog.qml", "Health": "StationHealthDialog.qml",
                      "StationInfo": "StationInfo.qml",
                      "ProfileBackups": "ProfileBackups.qml",
                      "Import": "ImportDialog.qml", "Record": "RecordDialog.qml", "RecordingWeek": "RecordingWeekDialog.qml", "Storage": "StorageDialog.qml", "Quit": "QuitDialog.qml",
                      "LibraryEdit": "LibraryEdit.qml", "Clip": "ClipDialog.qml", "Following": "Preferences.qml", "Details": "GameDetails.qml", "GameDay": "GameDay.qml",
                      "Schedule": "TeamSchedule.qml", "Calendar": "SportsCalendar.qml", "AgendaDetails": "GameDetails.qml",
                      "CompactSleep": "CompactAction.qml", "CompactRecord": "CompactAction.qml", "CompactStop": "CompactAction.qml",
                      "Shortcuts": "ShortcutHelp.qml", "Stations": "CompactStations.qml", "Diagnostics": "Diagnostics.qml",
                      "Daily": "DailySettings.qml", "Station": "StationEditor.qml", "Playback": "PlaybackOptions.qml"})[app.overlay] || "Overlay.qml"
        }
        ActionKey {
            objectName: "undoScoreEdit"
            visible: app.liveMode && !app.compact && !!app.session.catalog.undoAction
                && ["", "Following", "Details"].includes(app.overlay) && !app.notice
            text: visible ? app.session.catalog.undoAction.message + "   ·   Undo" : ""
            hint: text + "  Ctrl+Z"
            anchors.horizontalCenter: parent.horizontalCenter
            y: app.overlay ? 6 : parent.height - height - 4
            framed: true
            fill: "#fb11283d"
            ink: app.mint
            px: 20
            onClicked: app.session.catalog.undoLast()
        }
        RecordingBanner {
            anchors.horizontalCenter: parent.horizontalCenter
            y: app.compact ? 54 : app.page === 4 ? 164 : 84
        }
        ReminderBanner {
            id: reminder
            anchors.horizontalCenter: parent.horizontalCenter
            y: app.compact ? (pageLoader.item?.reminderY ?? 52) : 84
        }
        ControlSurface {
            visible: app.session.radio.protectionUnsaved || (app.notice !== "" && app.noticeType !== "pregame-reminder"
                && (!app.compact || !app.noticeGame))
            anchors.horizontalCenter: parent.horizontalCenter
            y: app.overlay ? parent.height - height - 24 : app.compact ? 54
                : app.liveMode && app.page === 3 ? (pageLoader.item?.noticeY ?? parent.height * 0.416) - height / 2
                : parent.height * 0.32
            width: Math.min(parent.width - 24, message.implicitWidth + 44)
            height: message.height + 22
            radius: Math.min(height / 2, app.design.panelRadius)
            color: app.design.dialog
            border.color: app.session.radio.protectionUnsaved ? "#ffcf9a" : app.design.stroke
            // A short fade for ordinary confirmations. Privacy warnings are immediate.
            opacity: visible ? 1 : 0
            Behavior on opacity {
                enabled: app.motion && !app.demoCapture && !app.session.radio.protectionUnsaved
                NumberAnimation { duration: app.design.hoverMs }
            }
            ActionKey {
                objectName: "openNotice"
                anchors.fill: parent
                hint: message.text
                enabled: !!app.noticeGame && !app.session.radio.protectionUnsaved
                onClicked: {
                    const id = app.noticeGame, day = app.noticeDay;
                    app.dismissNotice();
                    app.openLiveGame(id, day);
                }
            }
            LabelText {
                id: message
                width: parent.width - 44
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                anchors.centerIn: parent
                text: app.session.radio.protectionUnsaved ? "Spoiler settings haven’t been saved. They may be lost on close." : app.notice + (app.noticeGame ? "   ·   Open game  ›" : "")
                px: app.compact ? 15 : 22
            }
        }
    }
}

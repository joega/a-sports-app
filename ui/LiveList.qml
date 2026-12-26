import QtQuick
import QtQuick.Controls.Basic
import "../scores/model/FollowingGames.js" as FollowingGames
import "../scores/model/ScoreChangePresentation.js" as Changes

GlassCard {
    id: panel
    // Keep the player shortcut from taking Space away from focused buttons.
    component ScoreAction: ActionKey {
        Keys.onShortcutOverride: event => {
            if (event.key === Qt.Key_Space)
                event.accepted = true;
        }
        property bool gameRow: false
        signal listenRequested()
        function handleEnter(event) {
            if (gameRow && (event.modifiers & Qt.ShiftModifier))
                listenRequested();
            else
                clicked();
        }
        Keys.onReturnPressed: event => handleEnter(event)
        Keys.onEnterPressed: event => handleEnter(event)
    }

    property bool allGames: false
    readonly property var dataSource: app.session.catalog
    readonly property string density: app.profile?.settings.scoreDensity ?? "standard"
    property real availableHeight: height
    readonly property real rowHeight: {
        if (allGames)
            return 0;
        const available = games.height / Math.min(3, Math.max(1, games.count));
        if (density === "compact")
            return Math.max(52, Math.min(64, available));
        if (density === "comfortable")
            return Math.max(88, Math.min(96, available));
        return Math.max(52, Math.min(88, available));
    }
    readonly property string stateKey: allGames ? "scores" : "following"
    Connections {
        target: panel.board ? null : app
        function onLeavingPage() {
            if (app.page !== (panel.allGames ? 1 : 0))
                return;
            app.pageState[panel.stateKey] = app.saveView(games, search, {
                league: panel.league, pinned: panel.pinnedOnly, listen: panel.listenOnly,
                live: panel.liveOnly, id: panel.gameIds[games.currentIndex]});
        }
    }
    Component.onCompleted: {
        const state = board ? null : app.pageState[stateKey];
        if (state) {
            selectedLeague = state.league;
            pinnedOnly = state.pinned;
            listenOnly = state.listen;
            liveOnly = state.live && !masked;
            search.text = state.query;
            const index = gameIds.indexOf(state.id);
            if (index >= 0)
                games.currentIndex = index;
            Qt.callLater(restoreScores);
        }
    }
    function restoreScores() {
        app.restoreView(games, search, app.pageState[stateKey]);
    }
    property string selectedLeague: ""
    readonly property bool boardFollowing: !!board?.following
    readonly property string followingFilter: board ? board.followingFilter : dataSource.followingFilter
    readonly property string league: boardFollowing ? followingFilter.split(":")[0]
        : dataSource.enabledLeagues.includes(selectedLeague) ? selectedLeague : ""
    property var board: null
    readonly property var rows: board ? board.rows : app.session.radio.rows
    readonly property var ids: board ? board.ids : allGames ? dataSource.allGames : app.session.following
    readonly property bool masked: app.session.radio.spoilerMode || ids.some(id => rows[id]?.masked)
    property bool pinnedOnly: false
    property bool listenOnly: false
    readonly property var listenable: listenOnly
        ? app.session.radio.listenable(ids, rows, board ? board.slate : dataSource.games) : ({})
    property bool liveOnly: false
    property bool gridMode: allGames && !board && app.scoreGridMode
    function setGrid(enabled) {
        if (board)
            gridMode = enabled;
        else
            app.scoreGridMode = enabled;
    }
    onMaskedChanged: if (masked) liveOnly = false
    readonly property string query: search.text.trim().toLowerCase()
    function matches(id) {
        const team = dataSource.teams[id];
        return ((team?.name ?? "") + " " + (team?.code ?? "")).toLowerCase().includes(query);
    }
    // A new clock or score should update the existing delegate, keeping its
    // keyboard focus, scroll position and change baseline intact.
    readonly property string keys: {
        const filtered = ids.filter(id => {
            const g = rows[id];
            return g && (!league || id.startsWith(league + ":"))
                && (!pinnedOnly || dataSource.scorePins.includes(id))
                && (!listenOnly || listenable[id])
                && (!liveOnly || masked || (g.live && !g.stale))
                && (!query || matches(g.a) || matches(g.b));
        });
        return JSON.stringify(allGames && !boardFollowing && app.profile?.settings.favoriteOrder
            ? FollowingGames.favoritesFirst(filtered, rows, dataSource.favoriteTeams) : filtered);
    }
    readonly property var gameIds: JSON.parse(keys)
    // Reserve the same situation line across cards. A change of possession
    // should not move one score out of alignment with the other games.
    readonly property bool situationLine: gridMode && gameIds.some(id => {
        const game = rows[id];
        return game?.liveDetail && !game.masked && !game.stale && !basketball(game);
    })
    function basketball(game) {
        return ["NBA", "MENS-COLLEGE-BASKETBALL"].includes(game.league);
    }
    function open(id, details) {
        if (!id)
            return;
        if (board && app.overlay) {
            app.restoreMain();
            app.notify("Close the current dialog to open another game.");
        } else if (board) {
            app.openLiveGame(id, board.dateKey, gridMode && !details ? "gameDay" : details);
        } else if (details) {
            app.previewId = id;
            app.overlay = "Details";
        } else if (gridMode) {
            app.openGameDay(id);
        } else {
            app.chooseGame(id);
        }
    }
    function moveDay(offset) {
        if (board) {
            board.moveDay(offset);
        } else {
            app.agendaOrigin = null;
            dataSource.moveDay(offset);
        }
    }
    // Only the main Following and Scores lists own these keys. Radio uses G
    // for Go live and a detached scoreboard must not navigate the main window.
    readonly property bool sportsKeys: visible && enabled && !board && !app.overlay
        && !picker.popup.visible && !picker.activeFocus
        && !(app.activeFocusItem instanceof TextInput) && !(app.activeFocusItem instanceof TextEdit)
    Shortcut {
        sequence: "S"
        enabled: panel.sportsKeys
        autoRepeat: false
        onActivated: app.navigate(2)
    }
    Shortcut {
        sequence: "G"
        enabled: panel.sportsKeys
        autoRepeat: false
        onActivated: app.overlay = "Calendar"
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: panel.allGames && panel.visible && (!!panel.board || !app.overlay)
        onActivated: {
            search.forceActiveFocus(Qt.ShortcutFocusReason);
            search.selectAll();
        }
    }
    Shortcut {
        sequence: "Down"
        enabled: panel.visible && panel.enabled && games.count > 0 && !games.activeFocus && !search.activeFocus && !picker.activeFocus && !picker.popup.visible
            && (!!panel.board || !app.overlay)
        onActivated: games.focusRow(games.currentIndex)
    }
    readonly property bool narrow: width < 1100
    readonly property bool headerOnly: !allGames && (!ids.length || (ids.length === 1 && ids[0] === app.session.gameId))
    // Compact the controls before spending another whole row on filters.
    // The league labels remain intact. The pin has a tooltip and accessible name.
    readonly property bool tightFilters: narrow && !boardFollowing && dataSource.enabledLeagues.length >= 4
    readonly property bool wrapFilters: allGames && !boardFollowing && leagues.width + filters.width + 62 > width
    // Keep date navigation, filters and the first score visually distinct.
    readonly property int headerGap: narrow ? app.design.inset : 16
    readonly property int filterY: 2 * headerGap + 48
    readonly property int topInset: allGames ? filterY + (wrapFilters ? 2 : 1) * (48 + headerGap) : 70
    readonly property int preferredHeight: {
        if (headerOnly)
            return topInset;
        if (!allGames)
            return topInset + 14 + gameIds.length * (density === "compact" ? 64 : density === "comfortable" ? 96 : 88);
        return games.y + 14 + (games.count ? games.rowCount * games.cellHeight : 208);
    }
    readonly property bool problems: board ? board.unavailable : dataSource.unavailable
    Row {
        id: tools
        anchors.right: parent.right
        anchors.rightMargin: 20
        y: panel.allGames ? panel.headerGap : 11
        spacing: panel.narrow ? 8 : 18
        ControlSurface {
            visible: panel.allGames
            width: 152
            height: 48
            Row {
                anchors.centerIn: parent
                Repeater {
                    model: [qsTr("List"), qsTr("Grid")]
                    ScoreAction {
                        required property int index
                        required property string modelData
                        readonly property bool selected: panel.gridMode === (index === 1)
                        objectName: index ? "scoreGridMode" : "scoreListMode"
                        width: 73
                        height: 42
                        px: 18
                        text: modelData
                        Accessible.role: Accessible.RadioButton
                        Accessible.checked: selected
                        ink: selected ? app.design.ink : app.design.text
                        fill: selected ? app.mint : "transparent"
                        onClicked: panel.setGrid(index === 1)
                    }
                }
            }
        }
        ScoreAction {
            objectName: "boardFollowing"
            visible: !!panel.board
            text: qsTr("Following")
            glyph: "heart"
            framed: true
            px: 18
            Accessible.role: Accessible.CheckBox
            Accessible.checked: panel.boardFollowing
            ink: panel.boardFollowing ? "#10263c" : "white"
            fill: panel.boardFollowing ? app.mint : "transparent"
            onClicked: panel.board.following = !panel.boardFollowing
        }
        FilterPicker {
            id: picker
            objectName: "favoritePicker"
            visible: (!panel.allGames || panel.boardFollowing) && count > 1
            Accessible.name: qsTr("Filter by league or favorite team")
            model: panel.allGames && !panel.boardFollowing ? [] : panel.dataSource.followingChoices
            currentIndex: model.indexOf(panel.followingFilter)
            onActivated: index => {
                if (panel.board)
                    panel.board.followingFilter = model[index];
                else
                    panel.dataSource.followingFilter = model[index];
            }
            width: panel.narrow || app.agendaOrigin ? 168 : 210
            height: 48
            displayText: panel.dataSource.filterLabel(panel.followingFilter, true)
            optionText: value => panel.dataSource.filterLabel(value)
            popup.width: 320
        }
        ActionKey {
            visible: !panel.allGames && !!panel.dataSource.followingTeam
            objectName: "followingTeamPage"
            text: qsTr("Team page")
            ink: app.mint
            px: 18
            onClicked: app.openTeam(panel.dataSource.followingTeam)
        }
        ActionKey {
            visible: !panel.board
            objectName: "manageTeams"
            glyph: "heart"
            text: panel.narrow && (app.agendaOrigin || (!panel.allGames && panel.dataSource.followingTeam)) ? "" : "Teams"
            hint: qsTr("Manage teams and leagues")
            px: 19
            ink: app.mint
            onClicked: app.overlay = "Following"
        }
        ActionKey {
            visible: panel.allGames && !panel.board
            objectName: "openProviders"
            text: panel.problems ? "Check feeds" : "Providers"
            hint: "Provider status"
            ink: panel.problems ? "#ffcf9a" : "#dce5f2"
            px: 18
            onClicked: app.overlay = "Providers"
        }
        ScoreAction {
            visible: panel.allGames && !panel.board
            objectName: "newScoreWindow"
            text: panel.narrow ? "" : "New window"
            hint: enabled ? "New scores window  ·  Ctrl+N" : "Close a scores window to open another"
            glyph: "window"
            px: 18
            enabled: app.scoreWindows.length < 3
            opacity: enabled ? 1 : 0.55
            onClicked: app.newScoreWindow(panel.league)
        }
    }
    LabelText {
        x: days.x + days.width + 12
        width: Math.max(0, tools.x - x - 12)
        height: days.y * 2 + days.height
        color: panel.problems ? "#ffcf9a" : "#dce5f2"
        px: 19
        visible: (panel.allGames || !!app.session.gameId) && (panel.problems || !!panel.board)
        text: panel.board ? panel.board.summary : panel.league ? panel.dataSource.status(panel.league) : panel.dataSource.summary
        objectName: "leagueStatus"
        horizontalAlignment: Text.AlignHCenter
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 18
    }
    Row {
        id: days
        x: 18
        y: tools.y
        spacing: panel.narrow ? 4 : 8
        ActionKey {
            visible: !panel.board && !!app.agendaOrigin
            objectName: "backToAgenda"
            text: panel.narrow ? "Agenda" : "Back to agenda"
            glyph: "left"
            ink: app.mint
            px: 20
            onClicked: app.backToAgenda()
        }
        ActionKey {
            visible: !panel.board
            text: "Calendar"
            objectName: "openCalendar"
            px: 20
            onClicked: app.overlay = "Calendar"
        }
        ActionKey {
            glyph: "left"
            objectName: "previousDay"
            hint: "Previous day"
            onClicked: panel.moveDay(-1)
        }
        ActionKey {
            readonly property bool differentDate: !!panel.board && panel.board.dateKey !== panel.dataSource.dateKey
            ink: differentDate || (panel.board ? panel.board.dateKey : panel.dataSource.dateKey) ? app.mint : "white"
            fill: differentDate ? app.accentFill(0x34, "#343ab49e") : "transparent"
            emphatic: true
            text: panel.board ? panel.board.dayLabel : panel.dataSource.dayLabel
            hint: "Return to today"
            objectName: "today"
            onClicked: panel.moveDay(0)
        }
        ActionKey {
            glyph: "right"
            hint: "Next day"
            objectName: "nextDay"
            onClicked: panel.moveDay(1)
        }
    }
    Row {
        id: leagues
        visible: panel.allGames && !panel.boardFollowing
        x: 18
        y: panel.filterY
        spacing: panel.tightFilters ? 4 : panel.narrow ? 8 : 12
        Repeater {
            model: panel.allGames ? [""].concat(panel.dataSource.enabledLeagues) : []
            ActionKey {
                required property string modelData
                objectName: "filter-" + modelData
                readonly property bool selected: modelData === panel.league
                highlighted: selected
                Accessible.role: Accessible.RadioButton
                Accessible.checked: selected
                text: modelData ? panel.dataSource.leagueName(modelData) : "All leagues"
                px: panel.dataSource.enabledLeagues.length > 6 ? 18 : 19
                width: Math.max(56, implicitWidth + (panel.tightFilters ? 0 : panel.narrow ? 4 : 12))
                emphatic: selected
                onClicked: panel.selectedLeague = modelData
            }
        }
    }
    component ScoreFilter: ScoreAction {
        // Leave room for Clear pins at tiled widths without moving the rows.
        width: implicitWidth - (panel.narrow ? 16 : 0)
        height: 48
        framed: true
        px: app.design.body
        Accessible.role: Accessible.CheckBox
        ink: highlighted ? app.design.ink : app.design.text
        fill: highlighted ? app.mint : "transparent"
    }
    Row {
        id: filters
        visible: panel.allGames
        anchors.right: parent.right
        anchors.rightMargin: 25
        y: panel.filterY + (panel.wrapFilters ? 48 + panel.headerGap : 0)
        spacing: panel.tightFilters ? 6 : panel.narrow ? 10 : 14
        ScoreFilter {
            objectName: "pinnedOnly"
            text: panel.tightFilters ? "" : qsTr("Pinned")
            width: panel.tightFilters ? height : implicitWidth - (panel.narrow ? 16 : 0)
            hint: qsTr("Show pinned games only")
            glyph: "pin"
            iconSize: 18
            Accessible.checked: panel.pinnedOnly
            highlighted: panel.pinnedOnly
            onClicked: panel.pinnedOnly = !panel.pinnedOnly
        }
        ScoreAction {
            objectName: "clearScorePins"
            visible: panel.pinnedOnly
            enabled: panel.dataSource.scorePins.length > 0
            opacity: enabled ? 1 : 0.55
            text: qsTr("Clear pins")
            hint: qsTr("Clear all game pins across dates and windows")
            px: 18
            onClicked: panel.dataSource.clearScorePins()
        }
        ScoreFilter {
            id: live
            objectName: "liveOnly"
            text: "Live only"
            hint: panel.masked ? "Reveal protected scores to filter live games" : "Show live games only"
            enabled: !panel.masked
            opacity: enabled ? 1 : 0.5
            Accessible.checked: panel.liveOnly
            highlighted: panel.liveOnly
            onClicked: panel.liveOnly = !panel.liveOnly
        }
        ScoreFilter {
            objectName: "listenOnly"
            text: qsTr("Has radio")
            glyph: panel.narrow ? "" : "headphones"
            iconSize: 18
            hint: qsTr("Only games with a matching station. Online programming may differ.")
            Accessible.checked: panel.listenOnly
            highlighted: panel.listenOnly
            onClicked: panel.listenOnly = !panel.listenOnly
        }
        TextField {
            id: search
            objectName: "searchScores"
            width: panel.tightFilters ? 148 : panel.narrow ? 168 : 232
            height: 48
            placeholderText: panel.narrow ? "Find team" : "Find team   Ctrl+F"
            color: "white"
            font.family: app.typeface
            font.pixelSize: 19
            placeholderTextColor: "#c4d5e2"
            leftPadding: 14
            rightPadding: text ? 44 : 14
            background: ControlSurface { focused: search.activeFocus }
            ActionKey {
                anchors.right: parent.right
                visible: search.text !== ""
                glyph: "close"
                iconSize: 18
                objectName: "clearScoreSearch"
                hint: "Clear team filter"
                onClicked: search.clear()
            }
            Keys.onDownPressed: games.focusRow(0)
            onAccepted: games.focusRow(0)
        }
    }
    Rectangle {
        x: games.x
        visible: !panel.headerOnly && !panel.gridMode
        y: panel.topInset - 1
        width: games.width
        height: 1
        color: app.design.divider
    }
    LabelText {
        id: emptyStatus
        objectName: "scoreEmptyStatus"
        readonly property var relevantLeagues: !visible ? [] : panel.board ? panel.board.selected
            : panel.league ? [panel.league] : panel.dataSource.enabledLeagues
        readonly property var statuses: !visible ? ({})
            : panel.board ? panel.board.statuses : panel.dataSource.source.statusByLeague
        readonly property string issue: !visible || !panel.allGames || !panel.problems ? ""
            : panel.dataSource.recovery(relevantLeagues, statuses)
        readonly property bool checking: visible && !issue && FollowingGames.checking(relevantLeagues, statuses)
        visible: !panel.headerOnly && !games.count
        y: panel.topInset
        width: parent.width
        height: Math.max(0, parent.height - y - (resetFilters.visible ? 76 : 12))
        horizontalAlignment: Text.AlignHCenter
        px: panel.narrow ? app.design.action : app.design.section
        leftPadding: 24
        rightPadding: 24
        wrapMode: Text.Wrap
        text: issue ? issue : checking ? qsTr("Checking scores…") : panel.pinnedOnly && !panel.dataSource.scorePins.length
            ? qsTr("No pinned games. Turn off Pinned to see all games.")
            : panel.listenOnly ? qsTr("No matching broadcasts. Turn off Has radio to see more games.")
            : panel.pinnedOnly ? qsTr("No pinned games match this date and filters.")
            : panel.query ? "No teams match this filter" : panel.liveOnly ? "No live games in this view"
            : panel.board ? panel.board.emptyTitle
            : panel.league ? (panel.dataSource.health(panel.league).state === "fresh"
            ? "No games scheduled" : panel.dataSource.status(panel.league)) : panel.allGames || !panel.dataSource.allGames.length ? panel.dataSource.emptyTitle : "Follow teams, a league or a game to see it here."
        color: "#e2ebf5"
    }
    ScoreAction {
        id: resetFilters
        objectName: "resetScoreFilters"
        z: 1
        visible: emptyStatus.visible && panel.allGames && !panel.boardFollowing && !emptyStatus.issue && !emptyStatus.checking
            && !!(panel.query || panel.liveOnly || panel.listenOnly || panel.pinnedOnly || panel.league)
            && panel.height - panel.topInset >= 144
        anchors.horizontalCenter: parent.horizontalCenter
        y: emptyStatus.y + emptyStatus.height / 2 + 38
        px: app.design.body
        framed: true
        text: qsTr("Reset filters")
        hint: qsTr("Show all games for this date. Keep pinned games and favorites.")
        onClicked: {
            panel.selectedLeague = "";
            panel.liveOnly = panel.listenOnly = panel.pinnedOnly = false;
            search.clear();
            if (games.count)
                games.focusRow(0);
            else
                search.forceActiveFocus(Qt.TabFocusReason);
        }
    }
    ScoreView {
        id: games
        objectName: "scoreRows"
        gridMode: panel.gridMode
        density: panel.density
        rowHeight: panel.rowHeight
        availableHeight: Math.max(0, panel.availableHeight - y - 14)
        anchors.horizontalCenter: parent.horizontalCenter
        y: panel.topInset + (panel.gridMode ? 4 : 0)
        width: Math.min(parent.width - 48, panel.gridMode ? Math.max(1, count) * 640 : 1520)
        height: Math.max(0, parent.height - y - 14)
        model: panel.headerOnly ? [] : panel.gameIds
        // Keep the active button focused when GridView changes currentIndex.
        delegate: FocusScope {
            id: row
            required property string modelData
            required property int index
            readonly property var game: panel.rows[modelData] || panel.dataSource.empty
            readonly property string dateKey: panel.board ? panel.board.dateKey : panel.dataSource.dateKey
            readonly property var available: app.scoreActions(modelData, dateKey, !panel.gridMode)
            readonly property bool featured: !panel.allGames && app.session.gameId === modelData
            function openRadio() {
                if (available.listen)
                    app.scoreAction("listen", modelData, dateKey, !panel.gridMode);
            }
            readonly property string matchup: panel.dataSource.leagueName(game.league) + ", "
                + (panel.dataSource.teams[game.a]?.name || "") + " at " + (panel.dataSource.teams[game.b]?.name || "")
            // Basketball's normalized clock replaces the provider clock. Other
            // sports add context such as runners or possession below the clock.
            readonly property string liveText: game.masked || game.stale ? "" : game.liveDetail || ""
            readonly property bool replacesClock: !!liveText && panel.basketball(game)
            readonly property bool onField: !game.masked && !game.stale && !!game.live
            readonly property string statusText: replacesClock ? liveText : game.state || ""
            // As in Sportray's GameRow, never read a result or clock into a protected label.
            readonly property string announcement: game.masked ? qsTr("Score protected")
                : [statusText, game.score ? score.text : "", replacesClock ? "" : liveText].filter(Boolean).join(", ")
            function focusKey() { select.forceActiveFocus(Qt.TabFocusReason); }
            readonly property bool inView: visible && y + height > games.contentY
                && y < games.contentY + games.height && (panel.board ? panel.board.visible : app.visible && !app.overlay)
            property var previous: null
            property bool initialized: false
            function observe() {
                if (!initialized)
                    return;
                const change = Changes.observe(previous, game.scoreSample, {
                    visible: inView, stale: game.stale, reducedMotion: !app.motion
                });
                previous = change.snapshot;
                if (!previous.eligible)
                    pulse.stop();
                else if (change.awayChanged || change.homeChanged)
                    pulse.restart();
            }
            Component.onCompleted: { initialized = true; observe(); }
            // Recycled cards start with a fresh score baseline. Pooled
            // delegates can still receive changes from the live feed.
            GridView.onPooled: {
                initialized = false;
                pulse.stop();
                previous = null;
            }
            GridView.onReused: {
                initialized = true;
                observe();
            }
            onGameChanged: observe()
            onInViewChanged: observe()
            Connections {
                target: app
                function onMotionChanged() { row.observe(); }
            }
            Timer { id: pulse; interval: 2200 }
            ControlSurface {
                visible: panel.gridMode
                anchors.fill: parent
                radius: app.design.controlRadius
                color: app.design.surface
                border.color: pin.pinned ? app.mint : app.design.stroke
            }
            ControlSurface {
                objectName: "featured-" + row.modelData
                visible: row.featured
                width: parent.width
                height: parent.height - 8
                anchors.verticalCenter: parent.verticalCenter
                radius: app.design.controlRadius
                color: app.accentFill(app.highContrast ? 48 : 23)
                border.color: app.accentFill(app.highContrast ? 160 : 55)
            }
            Rectangle {
                // Only use the public row. Protected games have no live marker.
                objectName: "liveMarker-" + row.modelData
                visible: row.onField
                // A dot belongs with the grid clock, not beside one of the teams.
                width: panel.gridMode ? 9 : 4
                height: panel.gridMode ? width : Math.min(36, row.height * 0.56)
                x: panel.gridMode ? status.x + status.width - status.paintedWidth - width - 8 : 0
                y: panel.gridMode ? (36 - height) / 2 : (parent.height - height) / 2
                radius: width / 2
                color: app.mint
            }
            Rectangle {
                objectName: "changed-" + row.modelData
                visible: pulse.running && row.inView && !row.game.masked && !row.game.stale && app.motion
                anchors.fill: parent
                radius: 12
                color: app.accentFill(0x32)
            }
            width: games.cellWidth - 12
            height: games.cellHeight - (panel.gridMode ? 12 : 0)
            ScoreAction {
                id: select
                gameRow: true
                onListenRequested: row.openRadio()
                Keys.onPressed: event => {
                    switch (event.key) {
                    case Qt.Key_Down: games.focusRow(row.index + games.columns); break;
                    case Qt.Key_Up: games.focusRow(row.index - games.columns); break;
                    case Qt.Key_Home: games.focusRow(0); break;
                    case Qt.Key_End: games.focusRow(games.count - 1); break;
                    case Qt.Key_PageDown: games.focusRow(row.index + games.pageStep); break;
                    case Qt.Key_PageUp: games.focusRow(row.index - games.pageStep); break;
                    case Qt.Key_D: details.clicked(); break;
                    case Qt.Key_W: if (watch.visible) watch.clicked(); break;
                    case Qt.Key_Left:
                    case Qt.Key_Right: {
                        const step = event.key === Qt.Key_Left ? -1 : 1;
                        if (panel.gridMode && (event.modifiers & Qt.ShiftModifier))
                            games.focusRow(row.index + step);
                        else
                            panel.moveDay(step);
                        break;
                    }
                    default: return;
                    }
                    event.accepted = true;
                }
                onActiveFocusChanged: if (activeFocus) games.currentIndex = row.index
                objectName: "game-" + row.modelData
                hint: panel.gridMode ? qsTr("Game day for %1").arg(row.matchup) : !app.liveMode && !row.game.score ? qsTr("Preview %1").arg(row.matchup) : qsTr("Feature %1").arg(row.matchup)
                Accessible.name: (row.featured ? qsTr("Featured game. ") : "") + hint + ". " + row.announcement
                Accessible.selected: row.featured
                Accessible.description: (panel.gridMode ? qsTr("Enter for Game day. Shift+Left or Shift+Right for adjacent games. ") : "")
                    + qsTr("D for game details.") + (watch.visible ? " " + qsTr("W to toggle Watch.") : "")
                    + (!row.available.listen ? "" : row.available.linked
                        ? qsTr(" Shift+Enter to return to Radio.") : qsTr(" Shift+Enter to listen."))
                readonly property bool card: panel.gridMode
                // Preserve common columns across the slate, including games
                // with no feed. Give names priority over empty clock gutters.
                readonly property real leagueWidth: card ? (panel.narrow ? 72 : 90) : panel.narrow ? 68 : 76
                readonly property real scoreWidth: card ? 64 : panel.narrow ? 100 : 120
                readonly property real statusWidth: card ? width - leagueWidth - 58 : Math.min(178, width * 0.175)
                readonly property real teamWidth: card ? width - 32 : (width - leagueWidth - scoreWidth - statusWidth - 14) / 2
                width: panel.gridMode ? row.width : actions.x - 6
                height: panel.gridMode ? row.height - 46 : row.height
                onClicked: panel.open(row.modelData, false)
                LabelText {
                    x: select.card ? 16 : 12
                    width: select.leagueWidth - x - 6
                    height: select.card ? 36 : parent.height
                    text: panel.dataSource.leagueName(row.game.league)
                    px: app.design.body
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 16
                    color: app.design.muted
                }
                // Keep one set of badges while switching views. Grid stacks
                // each team with its own right-aligned points, as in ScoreSide.
                readonly property real sideHeight: card ? (height - 40 - (panel.situationLine ? 26 : 0)) / 2 : height
                Repeater {
                    model: 2
                    Item {
                        id: side
                        required property int index
                        readonly property string modelData: index ? row.game.b : row.game.a
                        x: select.card ? 16 : select.leagueWidth + index * (select.teamWidth + select.scoreWidth)
                        width: select.teamWidth
                        y: select.card ? 36 + index * height : 0
                        height: select.sideHeight
                        TeamMark {
                            id: logo
                            width: select.card ? Math.min(46, parent.height - 4) : Math.min(panel.narrow ? 38 : 50, parent.height * 0.82)
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                            teamId: side.modelData
                        }
                        LabelText {
                            objectName: "scoreTeam-" + row.modelData + "-" + side.index
                            x: logo.width + (panel.narrow && !select.card ? 6 : 10)
                            width: Math.max(0, outcome.x - x - (outcome.visible ? 6 : 0))
                            height: parent.height
                            readonly property var info: panel.dataSource.teams[side.modelData]
                            text: info?.name || info?.code || ""
                            // Only a confirmed final result can quiet the losing side.
                            bold: outcome.text !== "L"
                            color: outcome.text === "L" ? app.design.muted : app.design.text
                            px: select.card ? app.design.lead : panel.narrow ? app.design.body
                                : select.teamWidth < 280 ? app.design.action : app.design.lead
                            wrapMode: select.card ? Text.NoWrap : Text.WordWrap
                            maximumLineCount: select.card ? 1 : 2
                            fontSizeMode: select.card ? Text.HorizontalFit : Text.Fit
                            minimumPixelSize: 16
                        }
                        LabelText {
                            id: outcome
                            objectName: "outcome-" + row.modelData + "-" + side.index
                            visible: !!text
                            x: points.x - width
                            width: visible ? 25 : 0
                            height: parent.height
                            horizontalAlignment: Text.AlignHCenter
                            text: !row.game.result ? "" : !side.index ? row.game.result : row.game.result === "W" ? "L" : "W"
                            color: text === "W" ? app.mint : "#ffc9b4"
                            bold: true
                            px: app.design.body
                        }
                        LabelText {
                            id: points
                            objectName: "scorePoints-" + row.modelData + "-" + side.index
                            visible: select.card && !!row.game.score
                            x: parent.width - width
                            width: visible ? select.scoreWidth : 0
                            height: parent.height
                            horizontalAlignment: Text.AlignRight
                            text: !visible ? "" : row.game.masked ? "•" : side.index ? row.game.scoreSample.homeScore : row.game.scoreSample.awayScore
                            prominent: outcome.text !== "L"
                            color: outcome.text === "L" ? app.design.muted : app.design.text
                            px: Math.min(app.design.title, height - 2)
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 18
                        }
                    }
                }
                Item {
                    id: score
                    objectName: "score-" + row.modelData
                    readonly property string text: row.game.score || "vs"
                    x: select.card ? select.leagueWidth : select.leagueWidth + select.teamWidth
                    width: select.card ? 24 : select.scoreWidth
                    height: select.card ? 36 : parent.height
                    LabelText {
                        anchors.fill: parent
                        objectName: "dayLabel-" + row.modelData
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: app.design.caption
                        horizontalAlignment: Text.AlignHCenter
                        prominent: !select.card && !!row.game.score
                        px: select.card ? app.design.section : !row.game.score ? app.design.body : panel.narrow ? 27 : app.design.title
                        color: select.card || !row.game.score ? app.design.subtle : app.design.text
                        text: select.card ? "›" : parent.text
                    }
                }
                Glyph {
                    visible: !!row.game.masked
                    name: "hide"
                    width: 19
                    height: width
                    x: select.card ? status.x + status.width - status.paintedWidth - width - 6 : parent.width - select.statusWidth
                    y: select.card ? 9 : (parent.height - height) / 2
                }
                LabelText {
                    id: status
                    x: parent.width - width - (select.card ? 16 : 0)
                    horizontalAlignment: select.card ? Text.AlignRight : Text.AlignLeft
                    width: select.statusWidth - (row.game.masked ? 24 : 0)
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 18
                    height: select.card ? 36 : liveDetail.visible ? parent.height / 2 : parent.height
                    px: app.design.action
                    bold: row.onField || !!row.game.finished && !row.game.masked
                    color: row.game.stale ? "#ffcf9a" : row.onField ? app.mint : row.game.finished ? app.design.text : app.design.muted
                    objectName: "status-" + row.modelData
                    text: row.statusText
                }
                LabelText {
                    id: liveDetail
                    objectName: "liveDetail-" + row.modelData
                    text: row.replacesClock ? "" : row.liveText
                    visible: !!text
                    width: select.card ? parent.width - 24 : select.statusWidth
                    x: select.card ? 12 : parent.width - width
                    height: select.card ? 26 : parent.height / 2
                    anchors.bottom: parent.bottom
                    horizontalAlignment: select.card ? Text.AlignHCenter : Text.AlignLeft
                    color: app.design.muted
                    px: app.design.caption
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: app.design.micro
                }
            }
            Rectangle {
                visible: panel.gridMode
                y: select.height
                x: 12
                width: parent.width - 24
                height: 1
                color: app.design.divider
            }
            Row {
                id: actions
                anchors.right: parent.right
                anchors.rightMargin: panel.gridMode ? 8 : 0
                y: panel.gridMode ? select.height + 2 : (row.height - height) / 2
                spacing: panel.gridMode ? 2 : 4
                ScoreAction {
                    id: details
                    height: 42
                    objectName: "details-" + row.modelData
                    text: panel.narrow && !panel.gridMode ? "" : "Details"
                    glyph: panel.narrow && !panel.gridMode ? "right" : ""
                    hint: qsTr("Game details (D)")
                    Accessible.name: qsTr("Game details for %1").arg(row.matchup)
                    Accessible.description: row.announcement
                    px: panel.gridMode ? 17 : 20
                    width: panel.gridMode ? 66 : panel.narrow ? 42 : 84
                    onClicked: panel.open(row.modelData, true)
                }
                // Reserve the same column even for games without radio so that
                // the score and both teams line up as listings arrive.
                Item {
                    visible: !panel.gridMode || !!row.available.listen
                    width: panel.gridMode ? 60 : panel.narrow ? 44 : 108
                    height: 42
                    ScoreAction {
                        objectName: "listen-" + row.modelData
                        anchors.fill: parent
                        visible: !!row.available.listen
                        readonly property string label: row.available.linked ? qsTr("Radio") : qsTr("Listen")
                        glyph: panel.gridMode ? "" : row.available.linked ? "bars" : "headphones"
                        iconSize: 22
                        px: panel.gridMode ? 17 : app.design.body
                        text: panel.gridMode || !panel.narrow ? label : ""
                        ink: row.available.linked ? app.design.ink : app.mint
                        fill: row.available.linked ? app.mint : panel.gridMode ? "transparent" : app.design.selected
                        hint: [qsTr("%1 · %2 (Shift+Enter)").arg(label).arg(row.matchup), row.available.listenHint].filter(Boolean).join("\n")
                        onClicked: row.openRadio()
                    }
                }
                Repeater {
                    model: panel.gridMode ? ["record", "replay"] : []
                    ScoreAction {
                        required property string modelData
                        visible: !!row.available[modelData]
                        objectName: modelData + "-" + row.modelData
                        width: modelData === "record" ? 68 : 76
                        height: 42
                        px: 17
                        ink: app.mint
                        text: modelData === "record" ? qsTr("Record") : row.available.replayLabel || qsTr("Replay")
                        hint: qsTr("%1 · %2").arg(text).arg(row.matchup)
                        onClicked: app.scoreAction(modelData, row.modelData, row.dateKey)
                    }
                }
                ScoreAction {
                    id: watch
                    readonly property bool iconOnly: panel.gridMode || panel.width < 1260
                    width: iconOnly ? 44 : 130
                    height: 42
                    visible: !row.game.masked && panel.dataSource.canWatch(row.modelData, row.game)
                    objectName: "watch-" + row.modelData
                    readonly property bool watched: !!panel.dataSource.watches[row.modelData]
                    ink: watched ? app.mint : "#deeaf8"
                    text: iconOnly ? "" : watched ? "Watching" : "Watch"
                    hint: watched ? qsTr("Stop watching this game (W)") : qsTr("Watch game (W)")
                    Accessible.name: watched ? qsTr("Stop watching %1").arg(row.matchup) : qsTr("Watch %1").arg(row.matchup)
                    px: 20
                    glyph: watched ? "watched" : "watch"
                    iconSize: 19
                    onClicked: panel.dataSource.watch(row.modelData, row.game)
                }
                Item {
                    // Suppressing Watch on protected rows must not shift the score.
                    visible: !panel.gridMode && !watch.visible
                    width: watch.width
                    height: watch.height
                }
                ScoreAction {
                    id: pin
                    visible: panel.allGames
                    objectName: "pin-" + row.modelData
                    readonly property bool pinned: panel.allGames && panel.dataSource.scorePins.includes(row.modelData)
                    width: 42
                    height: 42
                    glyph: pinned ? "pinned" : "pin"
                    iconSize: 21
                    ink: pinned ? app.mint : "#deeaf8"
                    hint: pinned ? qsTr("Unpin game") : qsTr("Pin game")
                    Accessible.name: pinned ? qsTr("Unpin %1").arg(row.matchup) : qsTr("Pin %1").arg(row.matchup)
                    Accessible.role: Accessible.CheckBox
                    Accessible.checked: pinned
                    onClicked: panel.dataSource.toggleScorePin(row.modelData)
                }
            }
            Rectangle {
                width: parent.width
                height: stage.ruleWidth
                visible: !panel.gridMode && row.index > 0
                color: app.design.divider
            }
        }
    }
}

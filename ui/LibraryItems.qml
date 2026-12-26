import QtQuick
import QtQuick.Controls.Basic
import "RecordingReliability.js" as Reliability
import "ListeningProgress.js" as Progress

Item {
    id: page
    readonly property var dvr: app.dvr
    readonly property bool schedules: dvr.tab === "Schedules"
    readonly property bool showAvailability: !dvr.available && emptyCollection
    readonly property bool clips: dvr.tab === "Clips"
    readonly property bool bookmarks: dvr.tab === "Bookmarks"
    readonly property string kind: clips ? "clip" : "recording"
    readonly property var rows: {
        if (schedules || clips)
            return clips ? dvr.clips : [];
        if (!bookmarks)
            return dvr.recordings;
        // Keep each mark tied to its exact file, even for interrupted shows.
        const marks = [];
        for (const file of dvr.recordings) {
            for (const mark of file.bookmarks || []) {
                marks.push({id: file.id + "/" + mark.id, file, mark, label: dvr.masked ? "Bookmark" : mark.name,
                    stationName: file.stationName, playable: canPlayBookmark(file, mark)});
            }
        }
        return marks;
    }
    // Only an empty collection can shrink. Keep the results viewport stable
    // while editing a query, resetting filters or browsing missed captures.
    readonly property bool emptyCollection: schedules ? !dvr.schedules.length
        && !dvr.recordings.some(r => r.status === "missed") : !rows.length
    implicitHeight: list.y + 304
    function rowTitle(row) {
        return row?.mark ? row.label : dvr.title(row);
    }
    function groupKey(row) { return Progress.groupKey(row); }
    readonly property bool shows: dvr.tab === "Recordings"
    readonly property var index: shows ? filters.progress : Progress.index(rows)
    readonly property var unfinished: filters.progress.resume[0]?.row ?? null
    function matchesPart(row, term) {
        return !term || [rowTitle(row), row.stationName, stateText(row), row.file ? dvr.title(row.file) : "",
            dvr.masked ? "" : row.sourceTitle, games.byShow.get(groupKey(row))?.search].join(" ").toLowerCase().includes(term);
    }
    readonly property var matches: {
        const term = search.text.trim().toLowerCase();
        const result = [];
        const keys = index.byKey ? index[filters.filter].map(entry => entry.key) : index.groups.keys();
        for (const key of keys) {
            if (games.accepts(key) && (!term || index.groups.get(key)?.some(r => matchesPart(r, term))))
                result.push(key);
        }
        return {term, keys: result};
    }
    // The ListView tracks stable groups. The detail pane tracks one exact file.
    property var ids: []
    property string appliedTerm: ""
    property string selectedId: ""
    property string pendingRemoval: ""
    onSelectedIdChanged: pendingRemoval = ""
    function canPlayBookmark(file, mark) {
        if (!Number.isFinite(mark.position) || mark.position < 0)
            return false;
        // A recovered tail mark can land exactly on EOF. Keep it visible
        // without jumping to another part when the listener chooses Play.
        return file.status === "recording" ? file.growingFrames > 0 && mark.position < file.growingFrames / 48000
            : !!file.playable && mark.position < file.durationSeconds;
    }
    function playBookmark(file, mark) {
        if (dvr.busy || !canPlayBookmark(file, mark))
            return;
        dvr.send(file.status === "recording" ? "playGrowing" : "playSaved", {
            kind: "recording", id: file.id, positionMs: Math.floor(mark.position * 1000),
            speed: file.id === dvr.savedId ? dvr.speed : 1});
    }
    function removeBookmark(fileId, markId) {
        if (dvr.busy)
            return;
        const key = fileId + "/" + markId;
        if (pendingRemoval !== key) {
            pendingRemoval = key;
            return;
        }
        pendingRemoval = "";
        dvr.send("removeBookmark", {kind: "recording", id: fileId, bookmarkId: markId});
    }
    readonly property var selected: index.byId.get(selectedId) ?? null
    readonly property var parts: index.groups.get(groupKey(selected)) ?? []
    readonly property int partIndex: parts.findIndex(r => r.id === selectedId)
    readonly property var player: app.session.player
    readonly property var loadedPart: parts.length > 1 ? parts.find(r => r.id === dvr.savedId) : null
    readonly property bool atEnd: !!loadedPart && player.durationMs > 0 && player.positionMs >= player.durationMs
    readonly property var showTarget: loadedPart && !atEnd ? loadedPart : parts.find(r => r.id === selected?.showResumeId)
    readonly property bool hasShowAction: parts.length > 1 && !!showTarget?.playable
    readonly property string showAction: loadedPart && !atEnd ? (player.playing ? "Pause show" : "Resume show")
        : selected?.showResumeState === "replay" ? "Replay show"
        : selected?.showResumeState === "resume" ? "Resume show" : "Play show"
    readonly property real showPosition: loadedPart && !atEnd ? player.positionMs / 1000 : selected?.showResumePosition || 0
    readonly property string showHint: hasShowAction ? "Part " + (showTarget.showPart || parts.findIndex(r => r.id === showTarget.id) + 1)
        + (showPosition > 0 ? " at " + lengthText(showPosition) : " from start") : ""

    function initialPart(key) {
        const group = index.groups.get(key);
        if (!group)
            return "";
        const current = group.find(r => r.id === dvr.savedId || r.status === "recording");
        const preferred = current || index.byId.get(group[0].showResumeId) || group[group.length - 1];
        return matchesPart(preferred, matches.term) ? preferred.id : group.find(r => matchesPart(r, matches.term))?.id || preferred.id;
    }
    function selectPart(id) {
        const i = ids.indexOf(groupKey(index.byId.get(id)));
        if (i < 0)
            return;
        selectedId = id;
        list.currentIndex = i;
        list.positionViewAtIndex(i, ListView.Contain);
    }
    onMatchesChanged: {
        const keys = matches.keys;
        if (ids.length !== keys.length || ids.some((key, i) => key !== keys[i]))
            ids = keys;
        let key = groupKey(index.byId.get(selectedId));
        if (!ids.includes(key)) {
            const playing = groupKey(index.byId.get(dvr.savedId));
            key = ids.includes(playing) ? playing : ids[0];
            selectedId = initialPart(key);
        } else if (appliedTerm !== matches.term && !matchesPart(index.byId.get(selectedId), matches.term)) {
            // Open the matching file on search, but allow manual navigation
            // to its neighbors during subsequent playback progress updates.
            selectedId = initialPart(key);
        }
        appliedTerm = matches.term;
        list.currentIndex = ids.indexOf(key);
    }
    function playShow() {
        if (!hasShowAction || dvr.busy)
            return;
        const target = showTarget.id;
        if (loadedPart && !atEnd) {
            player.togglePlayback();
            selectPart(target);
        } else if (dvr.send("playSaved", {kind: "recording", id: target, positionMs: Math.round(showPosition * 1000)})) {
            selectPart(target);
        }
    }
    function playSelection() {
        if (bookmarks) {
            const r = selected;
            if (r?.mark)
                playBookmark(r.file, r.mark);
            return;
        }
        if (selected?.status === "recording") {
            if (selected.id === dvr.savedId)
                player.togglePlayback();
            else if (selected.growingFrames)
                dvr.listenGrowing(selected);
            return;
        }
        if (hasShowAction) {
            playShow();
            return;
        }
        if (!selected?.playable || selected.status === "recording" || dvr.busy)
            return;
        if (selected.id === dvr.savedId)
            player.togglePlayback();
        else
            dvr.send("playSaved", {id: selected.id, kind});
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: page.visible && !app.overlay && !page.schedules
        onActivated: {
            search.forceActiveFocus();
            search.selectAll();
        }
    }
    function saveLibrary() {
        if (!schedules)
            app.pageState[dvr.tab] = app.saveView(list, search, {id: selectedId,
                filter: filters.filter, league: games.league, team: games.team, game: games.game});
    }
    Connections {
        target: app
        function onLeavingPage() { page.saveLibrary(); }
    }
    Component.onCompleted: restoreLibrary()
    function restoreLibrary() {
        const state = app.pageState[dvr.tab];
        if (!state)
            return;
        if (shows) {
            filters.filter = state.filter;
            if (games.choices.leagues.some(entry => entry[0] === state.league))
                games.league = state.league;
            if (games.choices.teams.some(entry => entry[0] === state.team))
                games.team = state.team;
            if (games.choices.games.some(entry => entry[0] === state.game))
                games.game = state.game;
        }
        search.text = state.query;
        selectPart(state.id);
        Qt.callLater(restoreLibraryView);
    }
    function restoreLibraryView() {
        const state = app.pageState[dvr.tab];
        if (state && state.id === selectedId && state.query === search.text)
            app.restoreView(list, search, state);
    }
    function resetFilters() {
        filters.filter = "all";
        games.reset();
        search.clear();
    }
    Connections {
        target: page.dvr
        ignoreUnknownSignals: true
        function onTabChanged() { page.resetFilters(); page.pendingRemoval = ""; }
        function onOriginalOpened(id) {
            page.dvr.tab = "Recordings";
            page.resetFilters();
            page.selectPart(id);
            list.forceActiveFocus();
        }
        function onLibraryOpened(id) {
            page.resetFilters();
            page.selectPart(page.index.byId.has(id) ? id : page.initialPart(page.ids[0]));
        }
    }
    function stateText(row) {
        if (row.mark)
            return row.playable ? lengthText(row.mark.position) : "Unavailable";
        if (row.status === "recording")
            return "Recording";
        if (clips)
            return row.playable ? "Clip" : "Missing";
        if (Reliability.stopped(row))
            return qsTr("Stopped");
        return ({missed: "Missed", complete: row.playbackCompleted ? "Played" : "Saved",
            partial: "Partial", missing: "Missing", error: "Failed"})[row.status] || "";
    }
    function lengthText(seconds) {
        const n = Math.max(0, Math.floor(seconds || 0));
        const hours = Math.floor(n / 3600);
        const minutes = String(Math.floor(n / 60) % 60);
        return (hours ? hours + ":" + minutes.padStart(2, "0") : minutes) + ":" + String(n % 60).padStart(2, "0");
    }
    function dateText(row) {
        const stamp = row.createdAt || row.startedAt || row.plannedStart;
        return stamp ? Qt.formatDateTime(new Date(stamp), "MMM d, yyyy  HH:mm") : "";
    }
    Row {
        id: tabs
        spacing: app.design.gap
        Repeater {
            model: ["Recordings", "Bookmarks", "Clips", "Schedules"]
            ActionKey {
                required property string modelData
                objectName: "library" + modelData
                text: modelData
                highlighted: page.dvr.tab === text
                emphatic: highlighted
                Accessible.role: Accessible.PageTab
                Accessible.selected: highlighted
                width: Math.min(172, (page.width - search.width - 3 * tabs.spacing - app.design.inset) / 4)
                px: page.width < 810 ? app.design.caption : page.width < 1050 ? app.design.body : app.design.lead
                onClicked: {
                    if (page.dvr.tab !== text) {
                        page.saveLibrary();
                        page.dvr.tab = text;
                        page.restoreLibrary();
                    }
                }
            }
        }
    }
    ActionKey {
        objectName: "openTeamRecord"
        visible: page.schedules
        enabled: page.dvr.available && !page.dvr.busy
        opacity: enabled ? 1 : 0.5
        anchors.right: parent.right
        text: "Record by team"
        px: page.width < 880 ? app.design.body : app.design.action
        framed: true
        dot: true
        onClicked: page.dvr.openTeams()
    }
    TextField {
        id: search
        objectName: "searchLibrary"
        visible: !page.schedules
        enabled: !page.showAvailability
        opacity: enabled ? 1 : 0.5
        anchors.right: parent.right
        width: Math.min(440, page.width * 0.31)
        height: app.design.controlHeight
        leftPadding: 44
        rightPadding: 52
        font.family: app.typeface
        font.pixelSize: page.width < 880 ? app.design.body : app.design.action
        Keys.onDownPressed: if (list.count) list.forceActiveFocus()
        onAccepted: page.playSelection()
        placeholderText: page.width < 880 ? "Search" : "Search " + page.dvr.tab.toLowerCase()
        placeholderTextColor: app.design.muted
        Accessible.name: placeholderText
        color: app.design.text
        selectByMouse: true
        background: ControlSurface { focused: search.activeFocus }
        Glyph {
            x: 13
            width: app.design.lead
            height: width
            ink: app.design.muted
            name: "search"
            anchors.verticalCenter: parent.verticalCenter
        }
        ActionKey {
            visible: !!search.text
            anchors.right: parent.right
            hint: "Clear search"
            glyph: "close"
            iconSize: app.design.body
            onClicked: search.clear()
        }
    }
    RecordingFilters {
        id: filters
        small: games.visible && page.width < 1160
        y: 73 + (38 - height) / 2
        visible: page.shows && page.rows.length > 0
        recordings: page.dvr.recordings
    }
    RecordingGames {
        id: games
        objectName: "recordingGames"
        groups: page.shows ? filters.progress.groups : []
        anchors.right: parent.right
        width: Math.max(0, Math.min(680, page.width - filters.width - 16))
        y: 73
    }
    readonly property bool filtered: filters.filtered || games.filtered
    Rectangle { y: 64; width: parent.width; height: stage.ruleWidth; color: app.design.divider }
    Loader {
        active: page.schedules && !page.showAvailability
        y: 74
        width: parent.width
        height: parent.height - y
        sourceComponent: Component { Schedules {} }
    }
    // A fast recorder handshake should never flash a full empty state.
    // Leave the header, tabs and search in place while the index arrives.
    Timer {
        id: connectionGrace
        interval: 220
        running: page.visible && page.showAvailability && page.dvr.loading
    }
    Column {
        id: emptyState
        readonly property bool connecting: page.showAvailability && page.dvr.loading
        readonly property bool offline: page.showAvailability && !page.dvr.loading
        visible: (page.showAvailability || (!page.schedules && !list.count))
            && !(connecting && connectionGrace.running)
        width: Math.min(parent.width, 720)
        anchors.horizontalCenter: parent.horizontalCenter
        y: list.y + Math.max(0, (list.height - height) / 2)
        spacing: list.height < 240 ? app.design.gap : app.design.inset
        Rectangle {
            visible: list.height >= 260 || (emptyState.connecting && list.height >= 140)
            anchors.horizontalCenter: parent.horizontalCenter
            width: 64
            height: width
            radius: width / 2
            color: emptyState.offline ? "#28ffbc80" : app.design.selected
            Glyph {
                anchors.centerIn: parent
                name: emptyState.offline ? "alert" : page.clips ? "clip" : search.text ? "search" : "bars"
                ink: emptyState.offline && !app.highContrast ? "#ffccaa" : app.mint
                width: 34
                height: width
            }
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            objectName: "libraryEmptyTitle"
            text: page.showAvailability ? page.dvr.availabilityText
                : search.text ? qsTr("No matches")
                : filters.filter === "resume" && !games.filtered ? qsTr("Nothing to resume")
                : filters.filter === "active" && !games.filtered ? qsTr("Nothing recording now")
                : page.filtered ? qsTr("No matches") : page.bookmarks ? qsTr("No bookmarks yet")
                : page.clips ? qsTr("No clips yet") : qsTr("No recordings yet")
            px: emptyState.connecting ? app.design.lead : list.height < 240 ? app.design.section : app.design.title
            bold: !emptyState.connecting
            color: emptyState.connecting ? app.design.muted : app.design.text
            Accessible.role: Accessible.StaticText
            Accessible.name: text
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            objectName: "libraryEmptyReason"
            visible: !page.showAvailability || !page.dvr.loading
            width: parent.width
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            maximumLineCount: list.height < 240 ? 2 : 4
            text: page.showAvailability ? page.dvr.unavailableReason
                : !search.text && !games.filtered && filters.filter === "resume" ? qsTr("Start listening to a recording and pick up here later.")
                : !search.text && !games.filtered && filters.filter === "active" ? qsTr("Open Schedules to see what’s coming up.")
                : page.filtered ? qsTr("Try another filter or show all recordings.")
                : search.text ? "Try a different title or station."
                : page.bookmarks ? "Play a recording and press Ctrl+B to save a bookmark."
                : page.clips ? "Save a highlight from live history or a recording."
                : "Record a station now or schedule a show for later."
            color: app.design.muted
            px: app.design.action
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: app.design.inset
            ActionKey {
                framed: true
                fill: app.mint
                ink: app.design.ink
                px: app.design.action
                objectName: "libraryEmptyAction"
                emphatic: true
                glyph: page.showAvailability ? (page.dvr.reachable ? "settings" : "refresh")
                    : page.filtered || search.text ? "close" : page.clips ? "headphones" : ""
                dot: page.shows && !page.showAvailability && !page.filtered && !search.text
                visible: !page.showAvailability || (!page.dvr.loading && page.dvr.hasRecorder)
                text: page.showAvailability ? (page.dvr.reachable ? qsTr("Recording settings") : qsTr("Retry"))
                    : page.filtered ? qsTr("Show all recordings") : search.text ? "Clear search" : page.bookmarks ? "Open Recordings" : page.clips ? "Open Radio" : "Record now"
                enabled: page.showAvailability ? !page.dvr.busy
                    : page.filtered || !!search.text || page.bookmarks || page.clips || (page.dvr.available && !page.dvr.busy)
                opacity: enabled ? 1 : 0.5
                onClicked: {
                    if (page.showAvailability) {
                        if (page.dvr.reachable)
                            app.overlay = "Recorder";
                        else
                            page.dvr.refreshLibrary();
                    } else if (page.filtered) {
                        page.resetFilters();
                    } else if (search.text)
                        search.clear();
                    else if (page.bookmarks)
                        page.dvr.tab = "Recordings";
                    else if (page.clips)
                        app.navigate(3);
                    else
                        page.dvr.openRecord("now", app.session.stationId, "");
                }
            }
            ActionKey {
                objectName: "libraryEmptySchedule"
                glyph: page.filtered ? "clock" : "plus"
                visible: page.shows && !page.showAvailability && !search.text && !games.filtered
                    && (!page.filtered || filters.filter === "active")
                enabled: page.dvr.available && !page.dvr.busy
                framed: true
                px: app.design.action
                text: page.filtered ? qsTr("View schedules") : qsTr("New schedule")
                onClicked: page.filtered ? page.dvr.showLibrary("Schedules") : page.dvr.openRecord("once", app.session.stationId, "")
            }
        }
    }
    ListView {
        id: list
        objectName: "libraryList"
        visible: !page.schedules && count > 0
        y: filters.visible ? 120 : 78
        width: Math.min(page.width * 0.49, Math.max(page.width * 0.41, page.width - 590))
        height: parent.height - y
        clip: true
        spacing: 5
        model: page.ids
        reuseItems: true
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        Keys.onReturnPressed: page.playSelection()
        Keys.onEnterPressed: page.playSelection()
        Keys.onDownPressed: {
            incrementCurrentIndex();
            page.selectedId = page.initialPart(page.ids[currentIndex]);
        }
        Keys.onUpPressed: {
            if (currentIndex <= 0) {
                search.forceActiveFocus();
                return;
            }
            decrementCurrentIndex();
            page.selectedId = page.initialPart(page.ids[currentIndex]);
        }
        ScrollBar.vertical: ScrollBar {}
        delegate: ActionKey {
            id: entry
            required property int index
            required property string modelData
            readonly property var group: page.index.groups.get(modelData) ?? []
            readonly property var game: games.byShow.get(modelData)
            readonly property var row: group[0] || ({})
            readonly property bool active: page.groupKey(page.selected) === modelData
            readonly property bool recording: group.some(r => r.status === "recording")
            readonly property bool playable: group.some(r => r.playable)
            readonly property int missing: group.filter(r => r.status === "missing").length
            readonly property bool inPlayer: group.some(r => r.id === page.dvr.savedId)
            readonly property bool multi: group.length > 1
            readonly property var progress: page.shows ? page.index.byKey?.get(modelData) : null
            readonly property real resumeAt: inPlayer ? page.player.positionMs / 1000 : progress?.position ?? 0
            readonly property string stationId: (row.file || row).stationId || ""
            readonly property int inset: artwork.active ? 84 : 16
            objectName: "libraryRow-" + (multi ? modelData : row.id)
            width: list.width - 18
            height: game ? 126 : 94
            highlighted: active
            Accessible.selected: active
            framed: list.activeFocus && active
            activeFocusOnTab: false
            hint: (game ? game.label + " · " : "") + page.rowTitle(row) + " · " + status.text + (multi ? " · " + group.length + " parts" : "")
            onClicked: {
                page.selectedId = page.initialPart(modelData);
                list.currentIndex = index;
                list.forceActiveFocus();
            }
            Loader {
                id: artwork
                active: entry.width >= 470 && !!app.session.catalog.stations[entry.stationId]?.art
                x: 14
                y: 12
                width: 56
                height: width
                sourceComponent: Artwork { stationId: entry.stationId }
            }
            LabelText {
                x: entry.inset
                y: 10
                width: Math.max(0, parent.width - x - status.width - 33)
                px: entry.width < 400 ? 19 : 22
                bold: true
                color: entry.active ? app.mint : app.design.text
                text: page.rowTitle(entry.row)
            }
            LabelText {
                id: status
                anchors.right: parent.right
                anchors.rightMargin: 16
                y: 12
                objectName: "libraryState-" + entry.row.id
                px: entry.width < 400 ? 16 : 18
                bold: entry.inPlayer || !!entry.row.mark
                color: entry.recording ? "#ff9898" : entry.missing || !entry.playable ? "#ffccaa"
                    : bold ? app.mint : app.design.muted
                text: entry.recording ? "Recording" : entry.inPlayer ? (page.player.playing ? qsTr("Playing") : qsTr("Paused"))
                    : !entry.progress || !entry.playable ? page.stateText(entry.row)
                    : entry.missing ? entry.missing + " missing"
                    : entry.progress.state === "played" ? qsTr("Played")
                    : entry.progress.state === "resume" ? qsTr("Continue")
                    : entry.row.status === "partial" ? page.stateText(entry.row) : qsTr("Unplayed")
            }
            LabelText {
                x: entry.inset
                y: 46
                width: parent.width - x - 16
                px: entry.width < 560 ? 16 : 18
                color: app.design.muted
                text: entry.row.file ? page.dvr.title(entry.row.file) + "   ·   " + page.dateText(entry.row.file)
                    : [entry.multi ? entry.group.length + " parts" : "",
                    entry.row.stationName !== page.dvr.title(entry.row) ? entry.row.stationName : "",
                    !entry.multi && entry.row.durationSeconds ? page.lengthText(entry.row.durationSeconds) : "",
                    page.dateText(entry.row)].filter(Boolean).join("  ·  ")
            }
            Row {
                x: 16
                y: 75
                spacing: 6
                visible: !!entry.game
                Repeater {
                    model: entry.game ? 2 : 0
                    TeamMark {
                        required property int index
                        teamId: (index ? entry.game?.b : entry.game?.a) ?? ""
                        width: 27
                        height: width
                    }
                }
                LabelText {
                    width: Math.max(0, entry.width - x - 32)
                    height: 27
                    px: 16
                    color: app.mint
                    text: entry.game ? app.session.catalog.leagueName(entry.game.league) + " · " + entry.game.label : ""
                }
            }
            Rectangle {
                visible: !!entry.progress && entry.resumeAt > 0 && !!entry.progress.row.durationSeconds
                x: 16
                y: parent.height - 16
                width: parent.width - 32
                height: 3
                color: "#48ffffff"
                Rectangle {
                    width: parent.width * Math.min(1, entry.resumeAt / (entry.progress?.row.durationSeconds || 1))
                    height: parent.height
                    color: app.mint
                }
            }
        }
    }
    Rectangle {
        visible: list.visible
        x: list.width + 5
        y: list.y
        width: stage.ruleWidth
        height: list.height
        color: app.design.divider
    }
    LibraryDetail {
        visible: !page.bookmarks && !!page.selected && list.visible
        x: list.width + 30
        y: list.y
        width: parent.width - x
        height: list.height
        library: page
    }
    Flickable {
        id: bookmarkDetail
        readonly property var entry: page.selected?.mark ? page.selected : null
        readonly property var file: entry?.file
        visible: page.bookmarks && !!entry
        x: list.width + 30
        y: list.y
        width: parent.width - x
        objectName: "bookmarkDetail"
        height: list.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: bookmarkContent.height
        ScrollBar.vertical: ScrollBar {}
        // Recorder checkpoints can republish the same mark while its actions have focus.
        readonly property string markId: entry?.id || ""
        onMarkIdChanged: contentY = 0

        component BookmarkAction: ActionKey {
            onVisualFocusChanged: {
                if (!visualFocus)
                    return;
                const top = mapToItem(bookmarkContent, 0, 0).y;
                if (top < bookmarkDetail.contentY)
                    bookmarkDetail.contentY = top;
                else if (top + height > bookmarkDetail.contentY + bookmarkDetail.height)
                    bookmarkDetail.contentY = top + height - bookmarkDetail.height;
            }
        }
        Column {
            id: bookmarkContent
            width: bookmarkDetail.width - 16
            spacing: 12
            LabelText {
                width: parent.width
                objectName: "bookmarkTitle"
                wrapMode: Text.Wrap
                maximumLineCount: 2
                text: bookmarkDetail.entry?.label || ""
                px: 26
                bold: true
            }
            LabelText {
                width: parent.width
                text: bookmarkDetail.file ? page.dvr.title(bookmarkDetail.file) : ""
                px: 21
            }
            LabelText {
                width: parent.width
                color: app.design.muted
                text: {
                    const f = bookmarkDetail.file;
                    return f ? [f.stationName, f.showPart ? "Part " + f.showPart : "",
                        page.lengthText(bookmarkDetail.entry.mark.position)].filter(Boolean).join("   ·   ") : "";
                }
                px: 18
            }
            Flow {
                width: parent.width
                spacing: 8
                BookmarkAction {
                    objectName: "playBookmark"
                    text: bookmarkDetail.entry?.playable ? "Play from here" : "Audio unavailable"
                    enabled: !!bookmarkDetail.entry?.playable && !page.dvr.busy
                    opacity: enabled ? 1 : 0.6
                    fill: app.mint
                    framed: true
                    glyph: enabled ? "play" : ""
                    iconSize: 17
                    ink: app.design.ink
                    px: 18
                    onClicked: page.playSelection()
                }
                BookmarkAction {
                    objectName: "showBookmarkRecording"
                    text: "Show recording"
                    framed: true
                    px: 18
                    onClicked: {
                        const id = bookmarkDetail.file.id;
                        page.dvr.tab = "Recordings";
                        page.selectPart(id);
                        list.forceActiveFocus();
                    }
                }
                BookmarkAction {
                    objectName: "deleteBookmark"
                    text: page.pendingRemoval === bookmarkDetail.entry?.id ? "Confirm removal" : "Remove bookmark"
                    px: 18
                    ink: "#ff9898"
                    enabled: !page.dvr.busy
                    onClicked: page.removeBookmark(bookmarkDetail.file.id, bookmarkDetail.entry.mark.id)
                }
            }
        }
    }
}

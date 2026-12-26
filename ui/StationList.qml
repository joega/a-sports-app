import QtQuick
import QtQuick.Controls.Basic
import "StationSearch.js" as StationSearch

Item {
    id: directory
    property bool pairing: false
    property bool compact: false
    property bool dense: false
    property real artworkScale: stage.unit
    property bool rowsActive: true
    readonly property bool narrow: !compact && !pairing && width < 1190
    required property string selected
    signal chosen(string id)
    readonly property var catalog: app.session.catalog
    property string filter: "All"
    property bool favoritesOnly: false
    readonly property bool recent: filter === "Recent"
    property bool clearing: false
    onFilterChanged: clearing = false
    readonly property bool ordering: favoritesOnly && !pairing && filter === "All" && !search.text.trim()
    readonly property real orderWidth: ordering ? (compact ? 78 : 96) : 0
    readonly property var orderedIds: favoritesOnly ? app.session.presets
        : !app.session.presets.length ? catalog.stationIds
        : app.session.presets.concat(catalog.stationIds.filter(id => !app.session.favorites.includes(id)))
    // Construct the indexes only while searching. Subsequent keystrokes
    // and live score refreshes reuse the same normalized station fields.
    readonly property bool searching: !!search.text.trim()
    readonly property var searchIndex: searching ? StationSearch.indexStations(catalog.stations) : null
    readonly property var usualTeams: searching ? StationSearch.teamsByStation(catalog.teams) : ({})
    readonly property var teamHits: searching ? StationSearch.teamMatches(catalog.teams, usualTeams, search.text,
        !pairing && !compact && app.session.radio?.showContext ? app.session.radio.onAir : []) : ({})
    // Keep the current delegate and its keyboard focus across score refreshes.
    // The default directory has no search dependencies. Bind the existing
    // array directly instead of round-tripping every ID through JSON.
    readonly property string matchKeys: !searching && filter === "All" ? "" : JSON.stringify(recent
        ? StationSearch.matches(catalog.stations, app.session.recentStations, "All", search.text, [], false, teamHits, searchIndex)
        : StationSearch.matches(catalog.stations, orderedIds, filter, search.text, app.session.favorites, favoritesOnly, teamHits, searchIndex))
    readonly property var matches: matchKeys ? JSON.parse(matchKeys) : orderedIds
    function choose(id) {
        if (id)
            chosen(id);
    }
    function focusSearch() {
        search.forceActiveFocus();
        search.selectAll();
    }
    function move(id, step) {
        if (ordering && app.session.movePreset(id, step)) {
            list.currentIndex = matches.indexOf(id);
            list.forceActiveFocus();
        }
    }
    function favorite(id) {
        const index = matches.indexOf(id);
        if (index < 0)
            return;
        app.session.toggleFavorite(id);
        // Follow a reordered station. Only a filtered-out row needs a neighbor.
        const next = matches.indexOf(id);
        list.currentIndex = next >= 0 ? next : Math.min(index, matches.length - 1);
        if (matches.length)
            list.forceActiveFocus();
        else
            search.forceActiveFocus();
    }
    Connections {
        target: directory.pairing ? null : app
        function onFocusStationSearch() { if (directory.visible) directory.focusSearch(); }
        function onLeavingPage() {
            if (directory.compact || !directory.visible)
                return;
            list.cancelFlick();
            const offset = Math.max(0, list.contentY - list.originY) / list.rowHeight;
            const first = Math.floor(offset);
            app.pageState.radio = app.saveView(list, search, {filter: directory.filter,
                favorites: directory.favoritesOnly, id: directory.matches[list.currentIndex],
                firstId: directory.matches[first], fraction: offset - first});
        }
    }
    onMatchesChanged: if (list) list.currentIndex = matches.length ? 0 : -1
    Component.onCompleted: restoreSelection()
    function restoreSelection() {
        if (compact) {
            focusSearch();
        } else if (!pairing && app.pageState.radio) {
            const state = app.pageState.radio;
            filter = state.filter;
            favoritesOnly = state.favorites;
            search.text = state.query;
            const index = matches.indexOf(state.id);
            if (index >= 0)
                list.currentIndex = index;
            // A fresh list is already at its first row. Forcing another
            // layout on restore is only needed for scroll or focus recovery.
            if (state.offset || state.focus || index > 0 || state.firstId !== matches[0])
                Qt.callLater(restoreDirectory);
        }
    }
    function restoreDirectory() {
        // The number and height of visible rows can change while away.
        // Keep the same station at the top, including a partially shown row.
        const state = app.pageState.radio;
        const index = matches.indexOf(state.firstId);
        app.restoreView(list, search, index < 0 ? state : Object.assign({}, state,
            {offset: (index + state.fraction) * list.rowHeight}));
    }
    Row {
        x: 4
        y: directory.compact ? 47 : directory.dense ? 0 : 4
        spacing: directory.compact || directory.narrow ? 4 : 8
        LabelText {
            visible: !directory.pairing && !directory.compact && !directory.narrow
            text: "Stations"
            bold: true
            px: app.design.title
            width: 135
            height: 48
        }
        Repeater {
            model: directory.pairing ? ["All","Favorites"] : ["All","Favorites","Recent","Sports","News","Custom"]
            TextKey {
                required property string modelData
                objectName: modelData === "Favorites" ? "filter" : "filter" + modelData
                text: modelData
                px: directory.compact ? 14 : directory.narrow ? 17 : 21
                height: directory.compact ? 34 : 48
                readonly property bool selected: text === "Favorites" ? directory.favoritesOnly : directory.filter === text
                Accessible.checked: selected
                highlighted: selected
                Accessible.role: modelData === "Favorites" ? Accessible.CheckBox : Accessible.RadioButton
                width: directory.compact ? (directory.width - 28) / 6 : implicitWidth + (directory.narrow ? 6 : 12)
                onClicked: {
                    if (text === "Favorites") {
                        if (directory.recent)
                            directory.filter = "All";
                        directory.favoritesOnly = !directory.favoritesOnly;
                    } else {
                        if (text === "Recent")
                            directory.favoritesOnly = false;
                        directory.filter = text;
                    }
                }
            }
        }
        ActionKey {
            visible: !directory.pairing && !directory.compact && !directory.recent
            glyph: "plus"
            text: "Add"
            px: 21
            iconSize: 19
            objectName: "addStation"
            onClicked: {
                app.editingStation = "";
                app.overlay = "Station";
            }
        }
    }
    ControlSurface {
        id: searchBox
        anchors.right: parent.right
        anchors.rightMargin: directory.compact ? 48 : 8
        y: directory.compact ? 0 : directory.dense ? 1 : 5
        width: (directory.compact ? parent.width - 52 : directory.pairing ? 356
            : directory.narrow ? Math.min(340, parent.width * 0.34) : 342) - (clearRecent.visible ? clearRecent.width + 8 : 0)
        height: directory.compact ? 40 : 46
        focused: search.activeFocus
        Glyph {
            x: 14
            width: 23
            height: width
            anchors.verticalCenter: parent.verticalCenter
            name: "search"
        }
        TextField {
            id: search
            objectName: directory.pairing ? "pairingSearch" : "searchStations"
            x: 43
            width: parent.width - (text ? 88 : 51)
            height: parent.height
            font.pixelSize: directory.compact ? 17 : 20
            font.family: app.typeface
            color: "white"
            Accessible.name: qsTr("Search stations, teams or locations")
            placeholderTextColor: "#cfdfec"
            placeholderText: directory.recent ? (width < 150 ? qsTr("Search") : qsTr("Search recent"))
                : directory.narrow ? qsTr("Station or team") : qsTr("Station, team or location")
            background: null
            onAccepted: directory.choose(directory.matches[list.currentIndex])
            Keys.onDownPressed: if (list.count) list.forceActiveFocus()
            Keys.onUpPressed: if (list.currentIndex > 0) list.decrementCurrentIndex()
            Keys.onEscapePressed: {
                clear();
                stage.forceActiveFocus();
            }
        }
        Loader {
            active: !!search.text
            anchors.right: parent.right
            height: parent.height
            sourceComponent: IconKey {
                glyph: "close"
                iconSize: 18
                objectName: "clearStationSearch"
                hint: qsTr("Clear search")
                onClicked: {
                    search.clear();
                    search.forceActiveFocus();
                }
            }
        }
    }
    Loader {
        id: clearRecent
        anchors.right: searchBox.left
        anchors.rightMargin: 8
        y: searchBox.y
        height: searchBox.height
        width: directory.compact ? 112 : 126
        active: directory.recent && app.session.recentStations.length > 0
        visible: active
        onActiveChanged: if (!active) directory.clearing = false
        sourceComponent: TextKey {
            objectName: "clearRecent"
            text: directory.clearing ? qsTr("Clear all?") : qsTr("Clear recent")
            hint: qsTr("Clear recent stations from this profile")
            px: directory.compact ? 15 : 17
            fill: directory.clearing ? "#8854252c" : "#25122131"
            onClicked: {
                directory.clearing = !directory.clearing;
                if (!directory.clearing)
                    app.session.setRecentStations([]);
            }
            Timer {
                running: directory.clearing
                interval: 4000
                onTriggered: directory.clearing = false
            }
        }
    }
    ListView {
        id: list
        objectName: directory.pairing ? "pairingList" : "stationsList"
        // A restored selection must not start a scroll from row zero that
        // competes with the stored viewport. Keep short keyboard moves fluid.
        highlightMoveDuration: activeFocus && app.motion ? 100 : 0
        y: directory.compact ? 86 : directory.dense ? 54 : 64
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        // Selecting a game can unload the entire Radio page this frame.
        // Keep offscreen delegates from outliving the page or picker.
        readonly property real rowHeight: directory.compact ? 53 : directory.pairing ? 62
            // Use a third full target as soon as it fits. Keep each
            // row at least 52 units high, including at fractional scales.
            : Math.max(52, height / Math.max(height >= 156 ? 3 : 2,
                Math.round(height / (directory.narrow ? 60 : 72))))
        cacheBuffer: 0
        reuseItems: true
        model: directory.rowsActive ? directory.matches : null
        // Qt cannot remove the current focus item from Tab traversal.
        // Hand focus back before dropping an empty list from the chain.
        activeFocusOnTab: activeFocus || count > 0
        onCountChanged: if (!count && activeFocus && visible && !directory.matches.length)
            search.forceActiveFocus(Qt.TabFocusReason)
        Keys.onDownPressed: event => {
            if (directory.ordering && event.modifiers === Qt.AltModifier)
                directory.move(directory.matches[currentIndex], 1);
            else
                event.accepted = false;
        }
        Keys.onUpPressed: event => {
            if (directory.ordering && event.modifiers === Qt.AltModifier)
                directory.move(directory.matches[currentIndex], -1);
            else if (currentIndex <= 0)
                search.forceActiveFocus();
            else
                decrementCurrentIndex();
        }
        Keys.onPressed: event => {
            if (!directory.pairing && event.key === Qt.Key_F && event.modifiers === Qt.NoModifier) {
                directory.favorite(directory.matches[currentIndex]);
                event.accepted = true;
            }
        }
        Keys.onReturnPressed: directory.choose(directory.matches[currentIndex])
        Keys.onEnterPressed: directory.choose(directory.matches[currentIndex])
        ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff }
        delegate: Item {
            id: row
            required property int index
            required property string modelData
            readonly property var info: directory.catalog.stations[modelData]
            readonly property string teamHit: directory.teamHits[modelData] || ""
            readonly property string problem: app.stationHealth?.failed(modelData) ? app.stationHealth.label(modelData) : ""
            readonly property bool selected: modelData === directory.selected
            width: list.width - 16
            height: list.rowHeight
            ControlSurface {
                anchors.fill: parent
                anchors.margins: 1
                color: row.selected ? app.design.selected
                    : row.index % 2 ? "#0bffffff" : "transparent"
                outlined: row.selected
                border.color: focused ? app.mint : app.design.selectedStroke
                focused: list.currentIndex === row.index && (list.activeFocus || search.activeFocus)
            }
            Rectangle {
                visible: row.selected
                anchors.verticalCenter: parent.verticalCenter
                x: directory.compact ? 4 : 6
                width: 3
                height: Math.min(30, parent.height / 2)
                radius: 1.5
                color: app.mint
            }
            PressKey {
                objectName: directory.pairing ? "pairingStation" + row.index : "station-" + row.modelData
                width: parent.width - directory.orderWidth - (directory.compact ? 50 : directory.pairing ? 0 : row.info?.custom ? 212 : 148)
                height: parent.height
                hint: (directory.pairing || app.session.player.state === "idle" ? "Choose " : "Listen to ") + (row.info?.name ?? "")
                    + (row.teamHit ? "  ·  " + row.teamHit : "")
                    + (row.problem ? "  ·  " + row.problem : "")
                onClicked: directory.choose(row.modelData)
                Artwork {
                    x: directory.compact ? 7 : 14
                    anchors.verticalCenter: parent.verticalCenter
                    stationId: row.modelData
                    decodeWidth: Math.max(1, Math.ceil(width * directory.artworkScale))
                    height: Math.min(52, parent.height - 10)
                    width: height
                }
                LabelText {
                    x: directory.compact ? 62 : 85
                    width: parent.width * (directory.compact ? 1 : directory.pairing ? 0.63 : 0.42) - x - 10
                    height: directory.compact ? 30 : parent.height
                    bold: true
                    text: row.info?.name || ""
                    color: row.selected ? app.mint : app.design.text
                    px: directory.compact ? 17 : app.design.lead
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 17
                }
                LabelText {
                    visible: !directory.pairing && !directory.compact && !row.teamHit
                    x: parent.width * 0.42
                    width: parent.width * 0.25
                    height: parent.height
                    text: row.info?.call || ""
                    bold: row.selected
                    color: row.selected ? app.design.text : app.design.muted
                    px: app.design.body
                }
                LabelText {
                    x: directory.compact ? 62 : parent.width * (directory.pairing ? 0.63 : row.teamHit ? 0.42 : 0.685)
                    y: directory.compact ? 27 : 0
                    height: directory.compact ? 21 : parent.height
                    width: parent.width - x - 10
                    objectName: "stationContext-" + row.modelData
                    text: row.problem || row.teamHit || [directory.ordering ? qsTr("Preset %1").arg(row.index + 1) : "",
                        directory.compact ? row.info?.call : "", row.info?.location || row.info?.city].filter(Boolean).join("   ·   ")
                    color: row.problem ? "#ffccaa" : row.teamHit ? app.mint : app.design.muted
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: directory.compact ? 14 : 17
                    px: directory.compact ? app.design.micro : app.design.body
                }
            }
            Loader {
                active: !directory.pairing && !directory.compact && !!row.info?.custom
                x: row.width - 208 - directory.orderWidth
                width: 60
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: TextKey {
                    objectName: "edit-" + row.modelData
                    text: qsTr("Edit")
                    px: 19
                    onClicked: {
                        app.editingStation = row.modelData;
                        app.overlay = "Station";
                    }
                }
            }
            TextKey {
                visible: !directory.pairing && !directory.compact
                objectName: "stationInfo-" + row.modelData
                anchors.right: parent.right
                anchors.rightMargin: 52 + directory.orderWidth
                anchors.verticalCenter: parent.verticalCenter
                width: 92
                text: qsTr("Details")
                hint: qsTr("Station details for %1").arg(row.info?.name || "")
                px: 18
                ink: app.mint
                Keys.onShortcutOverride: event => {
                    if (event.key === Qt.Key_Space)
                        event.accepted = true;
                }
                Keys.onReturnPressed: clicked()
                Keys.onEnterPressed: clicked()
                onClicked: app.openStationInfo(row.modelData)
            }
            Loader {
                active: directory.ordering
                anchors.right: parent.right
                anchors.rightMargin: 52
                anchors.verticalCenter: parent.verticalCenter
                sourceComponent: Row {
                    Repeater {
                        model: [-1, 1]
                        IconKey {
                            required property int modelData
                            readonly property bool up: modelData < 0
                            objectName: (up ? "presetUp-" : "presetDown-") + row.modelData
                            width: directory.orderWidth / 2
                            height: Math.min(width, row.height)
                            enabled: up ? row.index > 0 : row.index < list.count - 1
                            opacity: enabled ? 1 : 0.3
                            glyph: "down"
                            rotation: up ? 180 : 0
                            iconSize: directory.compact ? 17 : 21
                            hint: (up ? qsTr("Move %1 up") : qsTr("Move %1 down")).arg(row.info?.name || "")
                            onClicked: directory.move(row.modelData, modelData)
                        }
                    }
                }
            }
            IconKey {
                visible: !directory.pairing
                objectName: "heart-" + row.modelData
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                readonly property bool favorite: app.session.favorites.includes(row.modelData)
                glyph: favorite ? "heart" : "outline"
                Accessible.role: Accessible.CheckBox
                Accessible.checked: favorite
                hint: "Toggle favorite " + (row.info?.name || "")
                iconSize: directory.compact ? 23 : 29
                ink: favorite ? app.mint : app.design.muted
                onClicked: directory.favorite(row.modelData)
            }
        }
    }
    Loader {
        active: !directory.matches.length
        width: parent.width
        y: list.y + Math.max(0, (list.height - height) / 2)
        sourceComponent: Column {
            spacing: 8
            LabelText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: search.text.trim() ? qsTr("No matching stations")
                    : directory.recent ? qsTr("Stations appear here after you listen.")
                    : directory.favoritesOnly ? qsTr("No favorites in this view")
                    : !directory.compact && directory.filter === "Custom" ? qsTr("Add a direct stream to see it here.")
                    : qsTr("No matching stations")
                px: directory.compact ? 16 : 20
            }
            TextKey {
                objectName: "resetStationFilters"
                visible: list.height >= 78
                anchors.horizontalCenter: parent.horizontalCenter
                height: 38
                px: directory.compact ? 15 : 18
                ink: app.mint
                framed: true
                text: qsTr("Show all stations")
                onClicked: {
                    directory.filter = "All";
                    directory.favoritesOnly = false;
                    search.clear();
                    directory.focusSearch();
                }
            }
        }
    }
}

import QtQuick
import QtQuick.Controls.Basic

Item {
    id: page
    readonly property var dvr: app.dvr
    readonly property bool schedules: dvr.tab === "Schedules"
    readonly property bool clips: dvr.tab === "Clips"
    readonly property string kind: clips ? "clip" : "recording"
    readonly property var rows: schedules ? [] : clips ? dvr.clips : dvr.recordings
    readonly property var byId: {
        const index = {};
        for (const row of rows)
            index[row.id] = row;
        return index;
    }
    readonly property var matches: {
        const term = search.text.trim().toLowerCase();
        return rows.filter(r => !term || [dvr.title(r), r.stationName, stateText(r)].join(" ").toLowerCase().includes(term))
            .map(r => r.id);
    }
    // Progress and disk checks update the snapshot even when all rows stay put.
    // Avoid rebuilding delegates or losing the current selection on every tick.
    property var ids: []
    property string selectedId: ""
    readonly property var selected: byId[selectedId] || null
    onMatchesChanged: {
        if (ids.length === matches.length && ids.every((key, i) => key === matches[i]))
            return;
        ids = matches;
        if (!ids.includes(selectedId))
            selectedId = ids.includes(dvr.savedId) ? dvr.savedId : ids[0] || "";
        list.currentIndex = ids.indexOf(selectedId);
    }

    function playSelection() {
        if (!selected?.playable || selected.status === "recording" || dvr.busy)
            return;
        if (selected.id === dvr.savedId)
            app.session.player.togglePlayback();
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
    Connections {
        target: page.dvr
        ignoreUnknownSignals: true
        function onTabChanged() { search.clear(); }
        function onOriginalOpened(id) {
            page.dvr.tab = "Recordings";
            search.clear();
            page.selectedId = id;
            list.currentIndex = page.ids.indexOf(id);
            list.positionViewAtIndex(list.currentIndex, ListView.Contain);
            list.forceActiveFocus();
        }
        function onLibraryOpened(id) {
            search.clear();
            page.selectedId = page.ids.includes(id) ? id : page.ids[0] || "";
            list.currentIndex = page.ids.indexOf(page.selectedId);
            if (list.currentIndex >= 0)
                list.positionViewAtIndex(list.currentIndex, ListView.Contain);
        }
    }
    function stateText(row) {
        if (row.status === "recording")
            return "Recording";
        if (clips)
            return row.playable ? "Clip" : "Missing";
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
        spacing: 10
        Repeater {
            model: ["Recordings", "Clips", "Schedules"]
            ActionKey {
                required property string modelData
                objectName: "library" + modelData
                text: modelData
                framed: page.dvr.tab === text
                width: Math.min(172, (page.width * 0.62 - 36) / 3)
                px: page.width < 930 ? 19 : 23
                ink: framed ? app.mint : "white"
                fill: framed ? "#303fcfbd" : "transparent"
                onClicked: page.dvr.tab = text
            }
        }
    }
    TextField {
        id: search
        objectName: "searchLibrary"
        visible: !page.schedules
        anchors.right: parent.right
        width: Math.min(440, page.width * 0.38)
        height: 48
        leftPadding: 46
        rightPadding: 48
        font.family: app.typeface
        font.pixelSize: 20
        Keys.onDownPressed: if (list.count) list.forceActiveFocus()
        onAccepted: page.playSelection()
        placeholderText: "Search " + page.dvr.tab.toLowerCase()
        placeholderTextColor: "#c4d5e2"
        color: "white"
        selectByMouse: true
        background: Rectangle {
            radius: 12
            color: "#42122131"
            border.color: search.activeFocus ? app.mint : "#70ffffff"
        }
        Glyph { x: 13; width: 22; height: 22; name: "search"; anchors.verticalCenter: parent.verticalCenter }
        ActionKey {
            visible: !!search.text
            anchors.right: parent.right
            hint: "Clear search"
            glyph: "close"
            iconSize: 18
            onClicked: search.clear()
        }
    }
    Rectangle { y: 64; width: parent.width; height: 1; color: "#4affffff" }
    Loader {
        active: page.schedules
        y: 74
        width: parent.width
        height: parent.height - y
        sourceComponent: Component { Schedules {} }
    }
    Column {
        visible: !page.schedules && !list.count
        anchors.centerIn: parent
        spacing: 14
        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            name: page.clips ? "clip" : "bars"
            ink: app.mint
            width: 46
            height: width
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: search.text ? "No matches" : page.clips ? "No clips yet" : "No recordings yet"
            px: 30
            bold: true
        }
        LabelText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: search.text ? "Try a different title or station."
                : page.clips ? "Save a highlight from live history or a recording."
                : "Record a station now or schedule a show for later."
            color: "#dce5f2"
            px: 21
        }
        ActionKey {
            anchors.horizontalCenter: parent.horizontalCenter
            framed: true
            text: search.text ? "Clear search" : page.clips ? "Open Radio" : "Record now"
            enabled: !!search.text || page.clips || !!page.dvr.available
            onClicked: {
                if (search.text)
                    search.clear();
                else if (page.clips)
                    app.navigate(3);
                else
                    page.dvr.openRecord("now", app.session.stationId, "");
            }
        }
    }
    ListView {
        id: list
        objectName: "libraryList"
        visible: !page.schedules && count > 0
        y: 78
        width: Math.min(page.width * 0.49, Math.max(page.width * 0.41, page.width - 590))
        height: parent.height - y
        clip: true
        spacing: 5
        model: page.ids
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        Keys.onReturnPressed: page.playSelection()
        Keys.onEnterPressed: page.playSelection()
        Keys.onDownPressed: {
            incrementCurrentIndex();
            page.selectedId = page.ids[currentIndex];
        }
        Keys.onUpPressed: {
            if (currentIndex <= 0) {
                search.forceActiveFocus();
                return;
            }
            decrementCurrentIndex();
            page.selectedId = page.ids[currentIndex];
        }
        ScrollBar.vertical: ScrollBar {}
        delegate: ActionKey {
            id: entry
            required property int index
            required property string modelData
            readonly property var row: page.byId[modelData] || ({})
            readonly property bool active: page.selectedId === modelData
            readonly property bool recording: row.status === "recording"
            objectName: "libraryRow-" + modelData
            width: list.width - 18
            height: 94
            fill: active ? "#367ae6c7" : "transparent"
            framed: list.activeFocus && active
            activeFocusOnTab: false
            hint: page.dvr.title(row) + " · " + page.stateText(row)
            onClicked: {
                page.selectedId = modelData;
                list.currentIndex = index;
                list.forceActiveFocus();
            }
            LabelText {
                x: 16
                y: 10
                width: parent.width - x - status.width - 33
                px: 22
                bold: true
                color: entry.active ? app.mint : "white"
                text: page.dvr.title(entry.row)
            }
            LabelText {
                id: status
                anchors.right: parent.right
                anchors.rightMargin: 16
                y: 12
                px: 18
                color: entry.recording ? "#ff9898" : !entry.row.playable ? "#ffccaa" : "#d2e2f0"
                text: entry.modelData === page.dvr.savedId ? "In player" : page.stateText(entry.row)
            }
            LabelText {
                x: 16
                y: 46
                width: parent.width - x - 16
                px: 18
                color: "#dce5f2"
                text: [page.dateText(entry.row),
                    entry.row.stationName !== page.dvr.title(entry.row) ? entry.row.stationName : "",
                    entry.row.durationSeconds ? page.lengthText(entry.row.durationSeconds) : ""].filter(Boolean).join("   ·   ")
            }
            Rectangle {
                visible: !!entry.row.resumePosition && !!entry.row.durationSeconds
                x: 16
                y: 78
                width: parent.width - 32
                height: 3
                color: "#48ffffff"
                Rectangle {
                    width: parent.width * Math.min(1, (entry.row.resumePosition || 0) / (entry.row.durationSeconds || 1))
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
        width: 1
        height: list.height
        color: "#4affffff"
    }
    LibraryDetail {
        visible: !!page.selected && list.visible
        x: list.width + 30
        y: list.y
        width: parent.width - x
        height: list.height
        library: page
    }
}

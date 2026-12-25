import QtQuick

Item {
    id: library
    readonly property var dvr: app.dvr
    readonly property int header: stage.pageHeader
    property bool reliability: false
    function closeSubview() {
        reliability = false;
        health.forceActiveFocus(Qt.TabFocusReason);
    }
    readonly property bool hasSubview: reliability
    Connections {
        target: library.dvr
        function onLibraryOpened(id) { library.reliability = false; }
        function onReliabilityOpened() { library.reliability = true; }
        function onOriginalOpened(id) { library.reliability = false; }
    }
    LabelText {
        y: (library.header - height - libraryStatus.height - 6) / 2
        id: title
        text: "Library"
        bold: true
        shadow: true
        px: library.header < 95 ? app.design.title : app.design.display
    }
    LabelText {
        id: libraryStatus
        y: title.y + title.height + 6
        width: Math.max(0, actions.x - 14)
        px: library.header < 95 ? 17 : 19
        color: healthSummary.warning && !library.dvr.loading && !items.showAvailability ? "#ffccaa" : app.design.muted
        wrapMode: Text.Wrap
        maximumLineCount: library.header < 110 ? 1 : 2
        shadow: true
        objectName: "libraryStatus"
        // The empty panel already explains connection problems.
        text: items.visible && items.showAvailability
            ? qsTr("Recordings and schedules") : healthSummary.status
    }
    Row {
        id: actions
        readonly property bool condensed: library.width < 1430
        readonly property bool iconsOnly: library.width < 940
        anchors.right: parent.right
        y: (library.header - height) / 2
        spacing: actions.condensed ? 6 : 12
        ActionKey {
            objectName: "libraryWeek"
            text: actions.iconsOnly ? qsTr("Week") : qsTr("Week ahead")
            hint: qsTr("Week ahead")
            px: actions.condensed ? 18 : 22
            framed: true
            ink: library.dvr.week.conflicts.length ? "#ffccaa" : "white"
            onClicked: app.overlay = "RecordingWeek"
        }
        ActionKey {
            id: health
            objectName: "libraryReliability"
            px: actions.condensed ? 18 : 22
            framed: true
            text: library.reliability ? qsTr("Back to library") : qsTr("Reliability")
            hint: library.reliability ? text : qsTr("Recording reliability")
            ink: library.reliability ? app.mint : "white"
            onClicked: library.reliability = !library.reliability
        }
        ActionKey {
            px: actions.condensed ? 19 : 23
            objectName: "recordNow"
            text: actions.iconsOnly ? "" : "Record now"
            hint: "Record now"
            emphatic: true
            fill: actions.iconsOnly ? app.design.surface : app.mint
            ink: actions.iconsOnly ? app.design.text : app.design.ink
            dot: true
            framed: true
            enabled: library.dvr.available && !library.dvr.busy
            opacity: enabled ? 1 : 0.5
            onClicked: library.dvr.openRecord("now", app.session.stationId, "")
        }
        ActionKey {
            px: actions.condensed ? 19 : 23
            objectName: "newSchedule"
            glyph: "plus"
            text: actions.iconsOnly ? "" : "New schedule"
            hint: "New schedule"
            framed: true
            enabled: library.dvr.available && !library.dvr.busy
            opacity: enabled ? 1 : 0.5
            onClicked: library.dvr.openRecord("once", app.session.stationId, "")
        }
        ActionKey {
            px: actions.condensed ? 19 : 23
            objectName: "openRecorder"
            text: actions.condensed ? "" : "Recording settings"
            hint: "Recording settings"
            glyph: "settings"
            framed: true
            ink: library.dvr.managed ? app.mint : "white"
            onClicked: {
                library.dvr.problem = "";
                app.overlay = "Recorder";
            }
        }
        ActionKey {
            px: actions.condensed ? 19 : 23
            objectName: "libraryRefresh"
            hint: "Refresh library"
            glyph: "refresh"
            enabled: library.dvr.canRefresh
            opacity: enabled ? 1 : 0.5
            onClicked: library.dvr.refreshLibrary()
        }
    }
    GlassCard {
        objectName: "libraryPanel"
        y: library.header
        width: parent.width
        height: parent.height - y
        LibraryHealth {
            id: healthSummary
            unfinished: items.unfinished
            x: 22
            y: 14
            width: parent.width - 44
            // Keep the tabs and search field stationary as the index arrives.
            visible: !library.reliability
            enabled: !placeholder
        }
        LibraryItems {
            id: items
            visible: !library.reliability
            anchors.fill: parent
            anchors.margins: 22
            anchors.topMargin: healthSummary.visible ? healthSummary.height + 26 : 22
        }
        Loader {
            active: library.reliability
            anchors.fill: parent
            anchors.margins: 22
            sourceComponent: Component { RecordingReliability {} }
            onLoaded: item.forceActiveFocus()
        }
    }
}

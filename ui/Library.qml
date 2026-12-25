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
        px: library.header < 95 ? app.design.body : app.design.action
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
        spacing: actions.condensed ? app.design.gap : app.design.inset
        ControlSurface {
            height: app.design.controlHeight
            width: reports.implicitWidth + 12
            outlined: false
            color: app.design.surface
            Row {
                id: reports
                anchors.centerIn: parent
                spacing: app.design.gap
                ActionKey {
                    objectName: "libraryWeek"
                    text: actions.iconsOnly ? qsTr("Week") : qsTr("Week ahead")
                    hint: qsTr("Week ahead")
                    px: actions.condensed ? app.design.body : app.design.lead
                    ink: library.dvr.week.conflicts.length ? "#ffccaa" : "white"
                    onClicked: app.overlay = "RecordingWeek"
                }
                ActionKey {
                    id: health
                    objectName: "libraryReliability"
                    px: actions.condensed ? app.design.body : app.design.lead
                    text: library.reliability ? qsTr("Back to library") : qsTr("Reliability")
                    hint: library.reliability ? text : qsTr("Recording reliability")
                    ink: library.reliability ? app.mint : "white"
                    onClicked: library.reliability = !library.reliability
                }
            }
        }
        ActionKey {
            px: actions.condensed ? app.design.body : app.design.lead
            objectName: "recordNow"
            text: actions.iconsOnly ? qsTr("Record") : qsTr("Record now")
            hint: "Record now"
            emphatic: true
            fill: app.mint
            ink: app.design.ink
            dot: true
            framed: true
            enabled: library.dvr.available && !library.dvr.busy
            opacity: enabled ? 1 : 0.5
            onClicked: library.dvr.openRecord("now", app.session.stationId, "")
        }
        ActionKey {
            px: actions.condensed ? app.design.body : app.design.lead
            objectName: "newSchedule"
            glyph: "plus"
            text: actions.iconsOnly ? "" : "New schedule"
            hint: "New schedule"
            framed: true
            enabled: library.dvr.available && !library.dvr.busy
            opacity: enabled ? 1 : 0.5
            onClicked: library.dvr.openRecord("once", app.session.stationId, "")
        }
        ControlSurface {
            height: app.design.controlHeight
            width: tools.implicitWidth + 8
            Row {
                id: tools
                anchors.centerIn: parent
                spacing: 2
                ActionKey {
                    px: actions.condensed ? app.design.body : app.design.lead
                    objectName: "openRecorder"
                    hint: "Recording settings"
                    glyph: "settings"
                    ink: library.dvr.managed ? app.mint : "white"
                    onClicked: {
                        library.dvr.problem = "";
                        app.overlay = "Recorder";
                    }
                }
                ActionKey {
                    px: actions.condensed ? app.design.body : app.design.lead
                    objectName: "libraryRefresh"
                    hint: "Refresh library"
                    glyph: "refresh"
                    enabled: library.dvr.canRefresh
                    opacity: enabled ? 1 : 0.5
                    onClicked: library.dvr.refreshLibrary()
                }
            }
        }
    }
    GlassCard {
        objectName: "libraryPanel"
        y: library.header
        width: parent.width
        // Reserve the same space for the handshake, Retry and first-use actions.
        // Searching a populated list and opening Reliability keep the full pane.
        readonly property int contentTop: healthSummary.y + healthSummary.height + app.design.inset
        height: library.reliability || !items.emptyCollection ? parent.height - y
            : Math.min(parent.height - y, contentTop + items.implicitHeight + app.design.padding)
        LibraryHealth {
            id: healthSummary
            unfinished: items.unfinished
            x: app.design.padding
            y: app.design.inset
            width: parent.width - 2 * x
            // Keep the tabs and search field stationary as the index arrives.
            visible: !library.reliability
            enabled: !placeholder
        }
        LibraryItems {
            id: items
            visible: !library.reliability
            anchors.fill: parent
            anchors.margins: app.design.padding
            anchors.topMargin: parent.contentTop
        }
        Loader {
            active: library.reliability
            anchors.fill: parent
            anchors.margins: app.design.padding
            sourceComponent: Component { RecordingReliability {} }
            onLoaded: item.forceActiveFocus()
        }
    }
}

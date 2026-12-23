import QtQuick
import "RecordForms.js" as Forms

Item {
    id: library
    readonly property var dvr: app.dvr
    readonly property int header: stage.pageHeader
    property bool reliability: false
    Connections {
        target: library.dvr
        function onLibraryOpened(id) { library.reliability = false; }
        function onOriginalOpened(id) { library.reliability = false; }
    }
    LabelText {
        y: (library.header - height - libraryStatus.height - 6) / 2
        id: title
        text: "Library"
        bold: true
        shadow: true
        px: library.header < 95 ? 33 : 42
    }
    LabelText {
        id: libraryStatus
        y: title.y + title.height + 6
        width: Math.max(0, actions.x - 14)
        px: library.header < 95 ? 17 : 19
        color: library.dvr.error ? "#ffccaa" : "#e3edf7"
        wrapMode: Text.Wrap
        maximumLineCount: library.header < 110 ? 1 : 2
        shadow: true
        objectName: "libraryStatus"
        readonly property var active: library.dvr.recordings.find(r => r.status === "recording")
        readonly property var next: library.dvr.nextSchedule
        text: !library.dvr.available ? library.dvr.availabilityText : library.dvr.error || (
            active ? qsTr("Recording · %1").arg(active.stationName)
                + (library.dvr.activeCount > 1 ? qsTr(" + %1 more").arg(library.dvr.activeCount - 1) : "")
            : next ? qsTr("Next · %1 · %2").arg(next.stationName)
                .arg(Qt.formatDateTime(new Date(next.nextCaptureStart || next.nextStart), "MMM d h:mm AP"))
            : library.dvr.activeCount + " of " + library.dvr.settings.concurrency + " slots in use   ·   "
              + Math.ceil(library.dvr.state.usedBytes / Forms.MiB) + " MiB used")
    }
    Row {
        id: actions
        readonly property bool condensed: library.width < 1190
        readonly property bool iconsOnly: library.width < 895
        anchors.right: parent.right
        y: (library.header - height) / 2
        spacing: actions.condensed ? 6 : 12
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
        LibraryItems {
            visible: !library.reliability
            anchors.fill: parent
            anchors.margins: 22
        }
        Loader {
            active: library.reliability
            anchors.fill: parent
            anchors.margins: 22
            sourceComponent: Component { RecordingReliability {} }
            onLoaded: item.forceActiveFocus()
            Keys.onEscapePressed: {
                library.reliability = false;
                health.forceActiveFocus();
            }
        }
    }
}

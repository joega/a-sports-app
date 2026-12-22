import QtQuick
import "RecordForms.js" as Forms

Item {
    id: library
    readonly property var dvr: app.dvr
    readonly property int header: stage.pageHeader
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
        maximumLineCount: 2
        shadow: true
        objectName: "libraryStatus"
        readonly property var active: library.dvr.recordings.find(r => r.status === "recording")
        readonly property var next: library.dvr.nextSchedule
        text: library.dvr.error || (!library.dvr.available ? "Recorder unavailable"
            : active ? qsTr("Recording · %1").arg(active.stationName)
                + (library.dvr.activeCount > 1 ? qsTr(" + %1 more").arg(library.dvr.activeCount - 1) : "")
            : next ? qsTr("Next · %1 · %2").arg(next.stationName)
                .arg(Qt.formatDateTime(new Date(next.nextCaptureStart || next.nextStart), "MMM d h:mm AP"))
            : library.dvr.activeCount + " of " + library.dvr.settings.concurrency + " slots in use   ·   "
              + Math.ceil(library.dvr.state.usedBytes / Forms.MiB) + " MiB used")
    }
    Row {
        id: actions
        anchors.right: parent.right
        y: (library.header - height) / 2
        spacing: library.width < 1050 ? 6 : 12
        ActionKey {
            px: library.width < 1050 ? 19 : 23
            objectName: "recordNow"
            text: "Record now"
            dot: true
            framed: true
            enabled: library.dvr.available
            opacity: enabled ? 1 : 0.5
            onClicked: library.dvr.openRecord("now", app.session.stationId, "")
        }
        ActionKey {
            px: library.width < 1050 ? 19 : 23
            objectName: "newSchedule"
            glyph: "plus"
            text: "New schedule"
            framed: true
            enabled: library.dvr.available
            opacity: enabled ? 1 : 0.5
            onClicked: library.dvr.openRecord("once", app.session.stationId, "")
        }
        ActionKey {
            px: library.width < 1050 ? 19 : 23
            objectName: "openRecorder"
            text: library.width < 1050 ? "Settings" : "Recording settings"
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
            px: library.width < 1050 ? 19 : 23
            objectName: "libraryRefresh"
            hint: "Refresh library"
            glyph: "refresh"
            enabled: !library.dvr.busy
            onClicked: library.dvr.send("refresh", {})
        }
    }
    GlassCard {
        objectName: "libraryPanel"
        y: library.header
        width: parent.width
        height: parent.height - y
        LibraryItems {
            anchors.fill: parent
            anchors.margins: 22
        }
    }
}

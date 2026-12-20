import QtQuick
import "RecordForms.js" as Forms

Item {
    id: library
    readonly property var dvr: app.dvr
    readonly property int gap: 30
    readonly property int header: Math.max(100, Math.min(134, height * 0.15))
    LabelText {
        x: library.gap
        y: 6
        height: library.header - 12
        text: "Library"
        bold: true
        shadow: true
        px: 42
    }
    LabelText {
        x: 216
        width: Math.max(0, actions.x - x - 14)
        height: library.header
        px: 19
        color: library.dvr.error ? "#ffccaa" : "#e3edf7"
        wrapMode: Text.Wrap
        maximumLineCount: 3
        objectName: "libraryStatus"
        text: library.dvr.error || (!library.dvr.available ? "Recorder unavailable"
            : library.dvr.activeCount + " of " + library.dvr.settings.concurrency + " slots in use   ·   "
              + Math.ceil(library.dvr.state.usedBytes / Forms.MiB) + " MiB used")
    }
    Row {
        id: actions
        anchors.right: parent.right
        anchors.rightMargin: library.gap
        y: (library.header - height) / 2
        spacing: 12
        ActionKey {
            objectName: "recordNow"
            text: "Record now"
            dot: true
            framed: true
            enabled: library.dvr.available
            opacity: enabled ? 1 : 0.5
            onClicked: library.dvr.openRecord("now", app.session.stationId, "")
        }
        ActionKey {
            objectName: "newSchedule"
            glyph: "plus"
            text: "New schedule"
            framed: true
            enabled: library.dvr.available
            opacity: enabled ? 1 : 0.5
            onClicked: library.dvr.openRecord("once", app.session.stationId, "")
        }
        ActionKey {
            objectName: "openStorage"
            text: "Storage"
            glyph: "settings"
            framed: true
            enabled: library.dvr.available
            opacity: enabled ? 1 : 0.5
            onClicked: app.overlay = "Storage"
        }
        ActionKey {
            objectName: "openRecorder"
            text: "Recorder"
            framed: true
            ink: library.dvr.managed ? app.mint : "white"
            onClicked: {
                library.dvr.problem = "";
                app.overlay = "Recorder";
            }
        }
        ActionKey {
            objectName: "libraryRefresh"
            hint: "Refresh library"
            glyph: "refresh"
            enabled: !library.dvr.busy
            onClicked: library.dvr.send("refresh", {})
        }
    }
    GlassCard {
        x: library.gap
        y: library.header
        width: parent.width - 2 * x
        height: parent.height - y - 10
        LibraryItems {
            anchors.fill: parent
            anchors.margins: 22
        }
    }
}

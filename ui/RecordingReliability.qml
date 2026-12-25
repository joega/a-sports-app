import QtQuick
import QtQuick.Controls.Basic
import "RecordingReliability.js" as Reliability
import "RecordForms.js" as Forms

ListView {
    id: dashboard
    objectName: "recordingReliability"
    readonly property var dvr: app.dvr
    readonly property var history: Reliability.history(dvr.recordings)
    readonly property var plan: dvr.weekComplete
        ? {next: dvr.nextSchedule, conflicts: dvr.week.scheduled.filter(rule => rule.conflict)}
        : Reliability.bookings(dvr.schedules, dvr.recordings, dvr.settings.concurrency)
    readonly property var labels: ({complete: qsTr("Complete"), stopped: qsTr("Stopped"), partial: qsTr("Partial"),
        missed: qsTr("Missed"), error: qsTr("Failed"), missing: qsTr("Missing"), recording: qsTr("Active")})
    readonly property bool narrow: width < 900
    readonly property int lineWidth: width - 18
    clip: true
    spacing: 8
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}
    activeFocusOnTab: true
    model: history.rows.length
    currentIndex: -1
    Keys.onDownPressed: incrementCurrentIndex()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Home) {
            currentIndex = -1;
            positionViewAtBeginning();
            event.accepted = true;
        }
    }
    Keys.onReturnPressed: if (currentItem) currentItem.clicked()
    Keys.onEnterPressed: if (currentItem) currentItem.clicked()
    Keys.onUpPressed: {
        if (currentIndex > 0)
            decrementCurrentIndex();
        else {
            currentIndex = -1;
            positionViewAtBeginning();
        }
    }

    function booking(rule) {
        return dvr.title(rule) + " · " + Qt.formatDateTime(new Date(rule.nextCaptureStart || rule.nextStart), "ddd MMM d HH:mm t");
    }
    function timing(entry) {
        const planned = Reliability.duration(entry.planned);
        const actual = entry.status === "recording" ? qsTr("in progress") : Reliability.duration(entry.seconds);
        let line = qsTr("Planned %1  ·  Recorded %2").arg(planned).arg(actual);
        if (entry.parts > 1)
            line += qsTr("  ·  %1 parts").arg(entry.parts) + (entry.gap > 0
                ? qsTr("  ·  About %1 between captures").arg(Reliability.duration(entry.gap))
                : qsTr("  ·  Gap unknown"));
        if (entry.early)
            line += qsTr("  ·  Capture ended %1 early").arg(Reliability.duration(entry.early));
        return line;
    }
    component Note: LabelText {
        width: parent.width
        px: dashboard.narrow ? 16 : 18
        wrapMode: Text.Wrap
        color: "#dce5f2"
    }
    component Link: ActionKey {
        px: dashboard.narrow ? 16 : 18
        framed: true
        height: 40
        onActiveFocusChanged: if (activeFocus) dashboard.positionViewAtBeginning()
    }
    header: Column {
        width: dashboard.lineWidth
        spacing: 10
        Row {
            spacing: 12
            LabelText {
                width: dashboard.lineWidth - storage.width - schedules.width - 24
                height: storage.height
                text: qsTr("Recording reliability")
                bold: true
                px: dashboard.narrow ? 22 : 28
            }
            Link {
                id: storage
                objectName: "reliabilityStorage"
                text: qsTr("Storage")
                enabled: dashboard.dvr.available && !dashboard.dvr.busy
                opacity: enabled ? 1 : 0.5
                onClicked: app.overlay = "Storage"
            }
            Link {
                id: schedules
                objectName: "reliabilitySchedules"
                text: qsTr("Schedules")
                onClicked: dashboard.dvr.showLibrary("Schedules")
            }
        }
        Row {
            width: parent.width
            spacing: 6
            Repeater {
                model: ["complete", "stopped", "partial", "missed", "error", "missing", "recording"]
                Rectangle {
                    required property string modelData
                    readonly property int total: dashboard.history.counts[modelData]
                    width: (parent.width - 36) / 7
                    height: 68
                    radius: 10
                    color: "#3917293f"
                    LabelText {
                        width: parent.width
                        y: 4
                        text: parent.total
                        px: 26
                        bold: true
                        horizontalAlignment: Text.AlignHCenter
                        color: !parent.total || parent.modelData === "stopped" ? "#c4d5e2" : ["complete", "recording"].includes(parent.modelData) ? app.mint : "#ffccaa"
                    }
                    LabelText {
                        width: parent.width
                        y: 39
                        text: dashboard.labels[parent.modelData]
                        horizontalAlignment: Text.AlignHCenter
                        px: dashboard.narrow ? 15 : 18
                    }
                }
            }
        }
        Note {
            objectName: "reliabilityCapacity"
            readonly property var settings: dashboard.dvr.settings
            readonly property var state: dashboard.dvr.state
            readonly property bool full: state.usedBytes >= settings.storageCapBytes
            readonly property string warning: full ? qsTr("Storage cap reached")
                : state.schedulerReadiness === "folder" ? qsTr("Check the recording folder in Storage")
                : state.schedulerReadiness === "space" ? qsTr("Free disk space or review the reserve in Storage")
                : state.schedulerReadiness === "history" ? qsTr("Recording history full. Remove unneeded entries.")
                : ""
            color: warning || !dashboard.dvr.available ? "#ffccaa" : "#dce5f2"
            text: !dashboard.dvr.available ? qsTr("Recorder unavailable. Check recording settings.")
                : qsTr("%1 of %2 slots in use  ·  %3 of %4 MiB used  ·  %5 MiB reserved")
                    .arg(state.activeCount).arg(settings.concurrency).arg(Math.ceil(state.usedBytes / Forms.MiB))
                    .arg(Math.ceil(settings.storageCapBytes / Forms.MiB)).arg(Math.ceil(settings.freeSpaceReserveBytes / Forms.MiB))
                  + (warning ? "  ·  " + warning : "")
        }
        Note {
            objectName: "reliabilityNext"
            text: dashboard.plan.next ? qsTr("Next capture  ·  %1").arg(dashboard.booking(dashboard.plan.next))
                : qsTr("No upcoming captures")
        }
        Note {
            objectName: "reliabilityConflict"
            readonly property var conflicts: dashboard.plan.conflicts
            visible: conflicts.length > 0
            color: "#ffccaa"
            text: conflicts.length ? qsTr("Bookings in conflict (%1)  ·  %2. Review timing and padding in Week ahead.")
                .arg(conflicts.length).arg(conflicts.slice(0, 3).map(rule => dashboard.booking(rule)).join("  /  ")) : ""
        }
        Note {
            text: dashboard.count ? qsTr("Library shows  ·  Durations in minutes and seconds, including padding")
                                  : qsTr("No recording history yet")
            bold: true
            height: implicitHeight + 12
        }
    }
    delegate: ActionKey {
        id: entry
        required property int index
        readonly property var dataRow: dashboard.history.rows[index]
        objectName: "reliabilityShow-" + dataRow.row.id
        width: dashboard.lineWidth
        height: details.height + 22
        activeFocusOnTab: false
        framed: dashboard.activeFocus && ListView.isCurrentItem
        fill: "#3017293f"
        hint: qsTr("Open recording") + " · " + heading.text + " · " + length.text + " · " + reason.text
        onClicked: dashboard.dvr.showLibrary("Recordings", dataRow.row.id)
        Column {
            id: details
            x: 14
            y: 11
            width: parent.width - 56
            spacing: 4
            Note {
                id: heading
                bold: true
                color: entry.dataRow.status === "stopped" ? "#dce5f2" : ["recording", "complete"].includes(entry.dataRow.status) ? app.mint : "#ffccaa"
                text: [dashboard.labels[entry.dataRow.status], dashboard.dvr.title(entry.dataRow.row),
                    isFinite(entry.dataRow.start) ? Qt.formatDateTime(new Date(entry.dataRow.start), "MMM d HH:mm t") : ""]
                    .filter(Boolean).join("  ·  ")
            }
            Note { id: length; text: dashboard.timing(entry.dataRow) }
            Note {
                id: reason
                visible: !!text
                text: [entry.dataRow.reason,
                    Reliability.guidance(entry.dataRow.row),
                    dashboard.dvr.available ? Reliability.recurring(entry.dataRow.row, dashboard.dvr.schedules) : ""]
                    .filter(Boolean).join("  ·  ")
            }
        }
        LabelText { anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; text: "›" }
    }
}

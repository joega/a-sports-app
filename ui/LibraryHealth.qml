import QtQuick
import "RecordingReliability.js" as Reliability
import "RecordForms.js" as Forms

Row {
    id: summary
    readonly property var dvr: app.dvr
    readonly property var recent: Reliability.recent(dvr.recordings)
    readonly property var next: dvr.nextSchedule
    readonly property bool placeholder: !dvr.available && !dvr.recordings.length && !dvr.schedules.length
    readonly property bool narrow: width < 1060
    property var unfinished: null
    readonly property var recording: dvr.recordings.find(r => r.status === "recording")
    readonly property int cells: recording && unfinished ? 5 : 4
    readonly property real unit: (width - (cells - 1) * spacing) / cells
    readonly property bool full: dvr.settings.storageCapBytes > 0 && dvr.state.usedBytes >= dvr.settings.storageCapBytes
    readonly property string warning: {
        if (!dvr.available)
            return dvr.availabilityText;
        if (dvr.error)
            return dvr.error;
        const issues = {index: qsTr("Check the recording index"), history: qsTr("Recording history full"),
            attention: qsTr("Check recording settings"), cap: qsTr("Storage cap reached"),
            folder: qsTr("Check recording folder"), space: qsTr("Low disk space"),
            busy: qsTr("All capture slots in use"), unavailable: qsTr("Recorder unavailable")};
        return issues[dvr.state.schedulerReadiness] || (full ? qsTr("Storage cap reached") : "");
    }
    readonly property string status: {
        if (!dvr.available)
            return warning;
        const active = recording;
        if (warning)
            return active ? qsTr("Recording · %1").arg(warning) : warning;
        if (active)
            return qsTr("Recording · %1").arg(active.stationName)
                + (dvr.activeCount > 1 ? qsTr(" + %1 more").arg(dvr.activeCount - 1) : "");
        const owner = dvr.managed ? qsTr("Login recorder") : qsTr("Local recorder");
        const readiness = dvr.state.schedulerReadiness;
        return owner + " · " + (next ? (readiness === "ready" ? qsTr("Next capture ready") : qsTr("Next capture pending"))
            : readiness === "idle" ? qsTr("Idle") : qsTr("Checking schedules…"));
    }
    spacing: narrow ? app.design.gap : app.design.inset
    height: narrow ? 62 : 70

    function time(stamp) {
        return isFinite(stamp) ? Qt.formatDateTime(new Date(stamp), "MMM d HH:mm") : "—";
    }

    component Metric: ActionKey {
        id: metric
        required property string caption
        required property string value
        property bool alert: false
        width: summary.unit
        height: summary.height
        fill: highlighted ? app.design.selected : app.design.surface
        opacity: 1
        hint: caption + " · " + displayedValue
        readonly property string displayedValue: summary.placeholder ? "—" : value
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Keys.onShortcutOverride: event => {
            if (event.key === Qt.Key_Space)
                event.accepted = true;
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            x: summary.narrow ? app.design.gap : app.design.inset
            width: parent.width - 2 * x
            spacing: 3
            LabelText {
                width: parent.width
                px: summary.narrow ? 15 : app.design.caption
                color: metric.alert ? "#ffccaa" : metric.highlighted ? app.mint : app.design.subtle
                text: metric.caption
            }
            LabelText {
                id: valueLine
                width: parent.width
                px: summary.narrow ? app.design.caption : app.design.action
                bold: true
                text: metric.displayedValue
                visible: !summary.placeholder || !summary.dvr.loading
            }
            Item {
                // Match the value line so captions stay still when data arrives.
                visible: summary.placeholder && !!summary.dvr.loading
                width: parent.width
                height: valueLine.implicitHeight
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * 0.55
                    height: 6
                    radius: 3
                    color: app.design.divider
                }
            }
        }
    }
    Metric {
        objectName: "libraryContinue"
        visible: !!summary.unfinished
        highlighted: true
        caption: summary.unit < 190 ? qsTr("Continue") : qsTr("Continue listening")
        value: summary.unfinished ? summary.dvr.title(summary.unfinished) : ""
        onClicked: summary.dvr.showLibrary("Recordings", summary.unfinished.id)
    }
    Metric {
        objectName: "libraryRecordingNow"
        visible: !!summary.recording
        alert: true
        caption: summary.dvr.activeCount > 1 ? qsTr("Recording now · %1").arg(summary.dvr.activeCount) : qsTr("Recording now")
        value: summary.recording ? summary.dvr.title(summary.recording) : ""
        onClicked: summary.dvr.showLibrary("Recordings", summary.recording.id)
    }
    Metric {
        objectName: "libraryLastSuccess"
        visible: !summary.recording && !summary.unfinished
        readonly property var last: summary.recent.success
        caption: last ? qsTr("Last saved · %1").arg(summary.time(last.time)) : qsTr("Last saved")
        value: last ? summary.dvr.title(last.row) : qsTr("None yet")
        enabled: !!last
        onClicked: summary.dvr.showLibrary("Recordings", last.row.id)
    }
    Metric {
        objectName: "libraryNextCapture"
        caption: summary.next ? qsTr("Next · %1").arg(summary.time(Date.parse(summary.next.nextCaptureStart || summary.next.nextStart)))
                              : qsTr("Next recording")
        value: summary.next ? summary.dvr.title(summary.next) : qsTr("View schedules")
        onClicked: summary.dvr.showLibrary("Schedules")
    }
    Metric {
        objectName: "libraryLastIssue"
        readonly property var issue: summary.recent.issue
        readonly property var labels: ({partial: qsTr("Partial"), missed: qsTr("Missed"),
            error: qsTr("Failed"), missing: qsTr("Missing")})
        width: summary.unit * 1.15
        alert: !!issue
        caption: issue ? labels[issue.status] + " · " + summary.time(issue.time) : qsTr("Last issue")
        value: issue ? issue.reason || qsTr("Reason unknown") : qsTr("None reported")
        hint: issue && !summary.placeholder ? caption + " · " + summary.dvr.title(issue.row) + " · " + value : caption + " · " + displayedValue
        enabled: !!issue
        onClicked: summary.dvr.showLibrary("Recordings", issue.row.id)
    }
    Metric {
        objectName: "libraryStorage"
        width: summary.unit * 0.85
        alert: summary.full || ["cap", "space", "folder"].includes(summary.dvr.state.schedulerReadiness)
        caption: summary.full ? qsTr("Storage cap reached") : qsTr("Storage used")
        value: summary.dvr.settings.storageCapBytes > 0 ? qsTr("%1 / %2 MiB")
            .arg(Math.ceil(summary.dvr.state.usedBytes / Forms.MiB))
            .arg(Math.ceil(summary.dvr.settings.storageCapBytes / Forms.MiB)) : qsTr("Unavailable")
        enabled: summary.dvr.available && !summary.dvr.busy
        onClicked: app.overlay = "Storage"
        Rectangle {
            objectName: "storageGauge"
            visible: summary.dvr.available && summary.dvr.settings.storageCapBytes > 0
            x: summary.narrow ? app.design.gap : app.design.inset
            width: parent.width - 2 * x
            y: parent.height - 6
            height: 3
            radius: 1.5
            color: app.design.divider
            Rectangle {
                height: parent.height
                radius: parent.radius
                width: parent.width * Math.min(1, Math.max(0, summary.dvr.state.usedBytes || 0)
                    / Math.max(1, summary.dvr.settings.storageCapBytes || 0))
                color: summary.full ? "#ffccaa" : app.mint
            }
        }
    }
}

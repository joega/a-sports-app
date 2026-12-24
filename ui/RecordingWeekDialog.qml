import QtQuick
import QtQuick.Controls.Basic
import "RecordForms.js" as Forms

SportsDialog {
    id: planner
    objectName: "recordingWeekDialog"
    panelWidth: 910
    panelHeight: Math.max(510, Math.min(785, app.height - 34))
    title: qsTr("Week ahead")
    readonly property var dvr: app.dvr
    readonly property var week: dvr.week
    readonly property bool ready: dvr.available && week.complete
    property bool conflictsOnly: false
    readonly property var rows: ready ? week.rows.filter(r => !conflictsOnly || r.conflict) : []
    // Retain keyboard focus and scroll position across recorder snapshots.
    readonly property var entries: new Map(rows.map(row => [row.occurrenceKey, row]))
    readonly property string keys: JSON.stringify(rows.map(row => row.occurrenceKey))
    function storageText(space) {
        if (!ready || !space.available || !space.projected)
            return "";
        const line = [qsTr("About %1 MiB to record").arg(Math.ceil(space.projected / Forms.MiB))];
        if (space.shortfall) {
            const reason = space.overLibrary && space.overDisk ? qsTr("library limit and disk reserve")
                : space.overLibrary ? qsTr("library limit") : qsTr("disk reserve");
            line.push(qsTr("Short by %1 MiB (%2)").arg(Math.ceil(space.shortfall / Forms.MiB)).arg(reason));
        } else {
            line.push(qsTr("%1 MiB left in library").arg(Math.floor((space.library - space.projected) / Forms.MiB)));
        }
        if (space.disk === null)
            line.push(qsTr("Disk space unknown"));
        return line.join("  ·  ");
    }
    function dateTime(value) { return Qt.formatDateTime(new Date(value), "ddd MMM d  ·  HH:mm"); }
    function interval(row) {
        const start = new Date(row.nextCaptureStart), end = new Date(row.nextCaptureEnd);
        return dateTime(row.nextCaptureStart) + " – " + Qt.formatDateTime(end,
            start.toDateString() === end.toDateString() ? "HH:mm" : "ddd HH:mm");
    }
    function toggle(row) {
        if (!row?.occurrenceKey || !ready || dvr.busy)
            return;
        if (dvr.send(row.skipped ? "restoreAiring" : "skipAiring",
                     {id: row.id, occurrenceKey: row.occurrenceKey}))
            conflictsOnly = false;
    }
    function edit(row) {
        const rule = dvr.schedules.find(r => r.id === row?.id);
        if (rule && !dvr.busy && dvr.available)
            dvr.editSchedule(rule);
    }
    property string selectedKey: ""
    Component.onCompleted: {
        selectedKey = dvr.weekSelection;
        dvr.weekSelection = "";
        if (selectedKey)
            Qt.callLater(positionSelection);
        if (dvr.canRefresh)
            dvr.refreshLibrary();
    }
    function positionSelection() {
        const index = rows.findIndex(row => row.occurrenceKey === selectedKey);
        if (index >= 0)
            list.positionViewAtIndex(index, ListView.Center);
    }

    component Tool: ActionKey {
        px: 17
        height: 40
        framed: true
        opacity: enabled ? 1 : 0.55
    }
    component Note: LabelText {
        px: 17
        color: "#c4d5e2"
    }
    Column {
        id: header
        width: parent.width
        spacing: 9
        Row {
            width: parent.width
            spacing: 9
            LabelText {
                width: parent.width - filter.width - storage.width - refresh.width - 3 * parent.spacing
                height: 40
                bold: true
                px: 20
                text: !planner.ready ? qsTr("Recording forecast")
                    : (planner.week.scheduled.length === 1 ? qsTr("1 booking")
                        : qsTr("%1 bookings").arg(planner.week.scheduled.length)) + "  ·  "
                        + qsTr("%1 in conflict").arg(planner.week.scheduled.filter(r => r.conflict).length)
            }
            Tool {
                id: filter
                objectName: "weekConflicts"
                text: planner.conflictsOnly ? qsTr("Show all") : qsTr("Conflicts")
                enabled: planner.conflictsOnly || planner.week.conflicts.length > 0
                ink: planner.conflictsOnly ? app.mint : "white"
                onClicked: {
                    planner.conflictsOnly = !planner.conflictsOnly;
                    list.positionViewAtBeginning();
                }
            }
            Tool {
                id: storage
                objectName: "weekStorage"
                text: qsTr("Storage")
                enabled: planner.dvr.available && !planner.dvr.busy
                onClicked: app.overlay = "Storage"
            }
            Tool {
                id: refresh
                glyph: "refresh"
                hint: qsTr("Refresh recording forecast")
                enabled: planner.dvr.canRefresh
                onClicked: planner.dvr.refreshLibrary()
            }
        }
        Note {
            width: parent.width
            wrapMode: Text.Wrap
            visible: planner.ready
            text: planner.week.conflicts.length
                ? qsTr("Slot limit %1. Adjust times or padding to resolve overlaps. Editing a weekly rule changes all airings.").arg(planner.dvr.settings.concurrency)
                : qsTr("Today and the next six days · Local capture times include early starts and extra time.")
        }
        Note {
            objectName: "weekCapacity"
            width: parent.width
            wrapMode: Text.Wrap
            text: planner.storageText(planner.dvr.capacity)
            visible: !!text
            color: planner.dvr.capacity.shortfall ? "#ffccaa" : app.mint
        }
        Note {
            width: parent.width
            wrapMode: Text.Wrap
            visible: !!text
            color: "#ffccaa"
            text: planner.dvr.error
        }
    }
    ListView {
        id: list
        objectName: "weekList"
        anchors.top: header.bottom
        anchors.topMargin: 14
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: JSON.parse(planner.keys)
        delegate: Rectangle {
            id: entry
            required property string modelData
            readonly property var row: planner.entries.get(modelData) ?? ({})
            objectName: "weekRow-" + modelData
            width: list.width - 16
            height: content.height + 22
            radius: 12
            border.width: planner.selectedKey === modelData ? 1 : 0
            border.color: app.mint
            color: row.conflict ? "#483e3027" : "#4216283d"
            Column {
                id: content
                anchors.verticalCenter: parent.verticalCenter
                x: 16
                width: actions.x - 30
                spacing: 4
                LabelText {
                    width: parent.width
                    px: 19
                    bold: true
                    text: entry.row.id ? (entry.row.skipped ? qsTr("Skipped  ·  %1").arg(planner.dvr.title(entry.row))
                                                            : planner.dvr.title(entry.row)) : ""
                    color: entry.row.skipped ? "#c4d5e2" : "white"
                }
                Note {
                    width: parent.width
                    text: !entry.row.id ? "" : planner.interval(entry.row)
                        + (planner.dvr.title(entry.row) !== entry.row.stationName ? "  ·  " + entry.row.stationName : "")
                }
                Note {
                    width: parent.width
                    wrapMode: Text.Wrap
                    visible: !!text
                    color: "#ffccaa"
                    text: entry.row.conflict ? qsTr("Overlaps %1 at %2").arg(entry.row.overlap.join(", "))
                        .arg(Qt.formatTime(new Date(entry.row.conflictAt), "HH:mm")) : ""
                }
            }
            Row {
                id: actions
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Tool {
                    objectName: "weekSkip-" + entry.modelData
                    visible: !!entry.row.id && entry.row.kind !== "once" && !entry.row.teamGame
                        && Date.parse(entry.row.nextCaptureStart) > Date.parse(planner.dvr.state.forecast?.from)
                    text: entry.row.skipped ? qsTr("Restore") : qsTr("Skip once")
                    ink: entry.row.skipped ? app.mint : "white"
                    hint: entry.row.id ? text + " · " + planner.dvr.title(entry.row) + " · " + planner.interval(entry.row) : ""
                    enabled: !planner.dvr.busy
                    onClicked: planner.toggle(entry.row)
                }
                Tool {
                    objectName: "weekEdit-" + entry.modelData
                    text: entry.row.teamGame ? qsTr("Team rule") : entry.row.kind === "once" ? qsTr("Edit") : qsTr("Edit rule")
                    enabled: !planner.dvr.busy
                    onClicked: planner.edit(entry.row)
                }
            }
        }
    }
    Note {
        anchors.centerIn: list
        width: list.width - 48
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        visible: !list.count
        text: !planner.dvr.available ? planner.dvr.unavailableReason
            : !planner.week.complete ? qsTr("This recorder only provides the next airing. Update the recorder to see all seven days.")
            : planner.conflictsOnly ? qsTr("No remaining slot conflicts.")
            : qsTr("No bookings in the next seven days.")
    }
}

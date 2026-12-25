import QtQuick
import QtQuick.Controls.Basic
import "RecordForms.js" as Forms
import "ScheduleChanges.js" as Changes

Item {
    id: page
    function padding(seconds) {
        return seconds % 60 ? seconds + " sec" : (seconds || 0) / 60 + " min";
    }
    function captureRange(start, end) {
        const from = new Date(start);
        const to = new Date(end);
        const clock = from.getSeconds() || to.getSeconds() ? "HH:mm:ss" : "HH:mm";
        // Keep both zone labels if the clock changes during a recording.
        if (from.toDateString() !== to.toDateString() || from.getTimezoneOffset() !== to.getTimezoneOffset())
            return Qt.formatDateTime(from, "MMM d " + clock + " t") + " – " + Qt.formatDateTime(to, "MMM d " + clock + " t");
        return Qt.formatDateTime(from, "MMM d " + clock) + "–" + Qt.formatDateTime(to, clock + " t");
    }
    function margins(row) {
        const parts = [];
        if (row.preRollSeconds)
            parts.push(qsTr("%1 early").arg(padding(row.preRollSeconds)));
        if (row.postRollSeconds)
            parts.push(qsTr("%1 extra").arg(padding(row.postRollSeconds)));
        return parts.length ? "   ·   " + parts.join(", ") : "";
    }
    // Keep the recorder's exact reason visible alongside a suggested next step.
    function guidance(row) {
        switch (row.reason) {
        case "library storage cap reached":
            return ["Review the library size limit.", "Storage"];
        case "free-space reserve reached":
            return ["Free disk space or review the reserve.", "Storage"];
        case "recording folder is unavailable or unwritable":
        case "cannot inspect recording free space":
            return ["Check the recording drive and folder.", "Storage"];
        case "simultaneous recording limit reached":
            return ["Move the start, reduce padding or review simultaneous recording slots in Storage.", "Edit schedule"];
        case "start time does not exist because of a timezone transition":
        case "end time does not exist or is not after start":
            return ["Check the time zone and clock change.", "Edit schedule"];
        }
        if (row.reason?.includes("app was unavailable") || row.reason?.startsWith("app unavailable")
                || row.reason?.includes("plugin unavailable") || row.reason?.includes("plugin was unavailable"))
            return ["Check recorder availability before the next show.", "Recorder"];
        return ["", "Details"];
    }
    function recover(id) {
        const row = missed.find(r => r.id === id);
        if (!row || app.dvr.busy || !app.dvr.available)
            return;
        const action = guidance(row)[1];
        app.dvr.problem = "";
        if (action === "Storage" || action === "Recorder") {
            app.overlay = action;
            return;
        }
        const rule = app.dvr.schedules.find(s => s.id === row.scheduleId);
        if (action === "Edit schedule" && rule)
            app.dvr.editSchedule(rule);
        else
            app.dvr.showLibrary("Recordings", id);
    }
    property string confirming: ""
    readonly property var missed: app.dvr.recordings.filter(r => r.status === "missed")
    LabelText {
        width: parent.width
        height: Math.max(42, implicitHeight)
        id: notice
        objectName: "schedulesNotice"
        wrapMode: Text.Wrap
        px: app.design?.body ?? 18
        color: app.dvr.teams.problem ? "#ffccaa" : app.design?.muted ?? "#c4d5e2"
        text: app.dvr.teams.problem ? "Team recording · " + app.dvr.teams.problem
            : app.dvr.managed ? "The login recorder runs after Quit. Stay signed in and keep the computer awake."
            : qsTr("Keep the app open and the computer awake. Removing a schedule keeps saved audio.")
    }
    ListView {
        id: list
        objectName: "scheduleList"
        y: notice.height + 10
        width: parent.width
        height: parent.height - y
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        spacing: 6
        model: app.dvr.schedules.concat(page.missed)
        ScrollBar.vertical: ScrollBar {}
        delegate: Item {
            id: line
            required property int index
            required property var modelData
            readonly property var row: modelData
            readonly property bool missed: row.status === "missed"
            readonly property var help: missed ? page.guidance(row) : []
            readonly property var rule: missed ? app.dvr.schedules.find(s => s.id === row.scheduleId) : null
            readonly property var info: !missed ? Changes.inspect(app, row) : null
            readonly property bool review: Changes.needsReview(info)
            readonly property var listings: !missed && row.enabled && row.nextCaptureStart && row.teamGame
                ? app.dvr.listedStations(row.teamGame) : info?.listings ?? []
            readonly property bool differentStation: listings.length > 0 && !listings.includes(row.stationId)
            readonly property bool confirming: page.confirming === row.id
            readonly property bool stacked: width - controls.width < 490
            width: list.width - 20
            height: heading.height + surface.height
            LabelText {
                id: heading
                visible: line.index === 0 || line.index === app.dvr.schedules.length
                height: visible ? 40 : 0
                px: app.design?.action ?? 20
                bold: true
                color: line.missed ? "#ffccaa" : app.design?.text ?? "white"
                text: line.missed ? qsTr("Missed recordings  ·  %1").arg(page.missed.length)
                    : qsTr("Schedules  ·  %1").arg(app.dvr.schedules.length)
            }
            Rectangle {
                id: surface
                y: heading.height
                width: parent.width
                height: Math.max(112, details.height + 24 + (line.stacked ? controls.height + 10 : 0))
                radius: app.design?.controlRadius ?? 12
                color: app.design?.surface ?? "#2717293f"
            }
            Column {
                id: details
                x: 18
                y: surface.y + (line.stacked ? 12 : (surface.height - height) / 2)
                width: parent.width - (line.stacked ? 36 : controls.width + 54)
                spacing: 3
                Row {
                    width: parent.width
                    spacing: 8
                    Glyph {
                        visible: app.dvr.masked
                        name: "hide"
                        width: 22
                        height: width
                    }
                    LabelText {
                        width: parent.width - (app.dvr.masked ? 30 : 0)
                        px: app.design?.lead ?? 22
                        bold: true
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        objectName: "scheduleTitle-" + line.row.id
                        text: {
                            const title = app.dvr.masked ? "Protected game" : app.dvr.title(line.row);
                            return title === line.row.stationName ? title : title + "   ·   " + line.row.stationName;
                        }
                    }
                }
                LabelText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    px: app.design?.action ?? 20
                    color: line.missed ? "#ffccaa" : app.mint
                    objectName: "scheduleStatus-" + line.row.id
                    text: line.missed ? [line.help[0], line.row.reason || "No reason reported"].filter(Boolean).join("  ·  ")
                        : !line.row.enabled ? "Paused"
                        : !line.row.nextCaptureStart ? "No upcoming capture"
                        : (Date.parse(line.row.nextCaptureStart) > Date.now() ? "Next   " : "Started   ")
                          + page.captureRange(line.row.nextCaptureStart, line.row.nextCaptureEnd)
                }
                LabelText {
                    objectName: "scheduleChange-" + line.row.id
                    visible: !!text
                    width: parent.width
                    wrapMode: Text.Wrap
                    px: 18
                    color: "#ffccaa"
                    text: !line.review ? "" : line.info.status === "postponed"
                        ? qsTr("Game postponed. This recording is still scheduled.")
                        : line.info.status === "canceled" ? qsTr("Game canceled. This recording is still scheduled.")
                        : line.info.start === line.info.booked ? ""
                        : qsTr("Game starts %1 · Booked for %2")
                            .arg(Qt.formatDateTime(new Date(line.info.start), "MMM d HH:mm t"))
                            .arg(Qt.formatDateTime(new Date(line.info.booked), "MMM d HH:mm t"))
                }
                LabelText {
                    visible: line.differentStation
                    objectName: "scheduleBroadcast-" + line.row.id
                    width: parent.width
                    wrapMode: Text.Wrap
                    px: 18
                    color: "#ffccaa"
                    text: !visible ? "" : qsTr("Another station is listed for this game (%1). Review the station or keep this schedule.")
                        .arg(app.session.catalog.stations[line.listings[0]]?.name ?? "")
                }
                LabelText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    px: 18
                    color: app.design?.muted ?? "#d3e1ed"
                    text: line.missed ? "Missed   ·   " + Qt.formatDateTime(new Date(line.row.plannedStart), "ddd MMM d, HH:mm t")
                        : (line.row.teamGame ? "Game starts " + Qt.formatDateTime(
                            new Date(line.row.date + "T" + line.row.startTime + ":00Z"), "ddd MMM d, HH:mm t")
                            : Forms.ruleText(line.row)) + page.margins(line.row)
                }
            }
            Row {
                id: controls
                enabled: app.dvr.available && !app.dvr.busy
                opacity: enabled ? 1 : 0.5
                anchors.right: parent.right
                anchors.rightMargin: 16
                y: line.stacked ? details.y + details.height + 10 : surface.y + (surface.height - height) / 2
                spacing: 10
                ActionKey {
                    objectName: "missedAction-" + line.row.id
                    visible: line.missed
                    framed: true
                    px: 18
                    text: !line.missed ? "" : line.help[1] !== "Edit schedule" ? line.help[1]
                        : !line.rule ? "Details" : line.rule.teamGame ? "Team recording" : "Edit schedule"
                    onClicked: page.recover(line.row.id)
                }
                ActionKey {
                    visible: !line.missed && !!line.row.teamGame
                    objectName: "manageTeamGame-" + line.row.id
                    text: "Team recording"
                    framed: true
                    px: 18
                    onClicked: app.dvr.openTeams(line.row.teamGame)
                }
                ActionKey {
                    visible: !line.missed && !line.row.teamGame
                    objectName: "editSchedule-" + line.row.id
                    enabled: visible
                    framed: true
                    px: 18
                    text: line.confirming ? "Cancel" : line.review ? qsTr("Review") : "Edit"
                    onClicked: {
                        if (line.confirming)
                            page.confirming = "";
                        else
                            app.dvr.editSchedule(line.row);
                    }
                }
                ActionKey {
                    visible: !line.missed && !line.row.teamGame
                    objectName: "removeSchedule-" + line.row.id
                    text: line.confirming ? "Confirm removal" : "Remove"
                    enabled: visible
                    px: 20
                    ink: "#ffccaa"
                    onClicked: {
                        if (line.confirming) {
                            page.confirming = "";
                            app.dvr.send("deleteSchedule", {id: line.row.id});
                        } else {
                            page.confirming = line.row.id;
                        }
                    }
                }
            }
        }
        Column {
            anchors.centerIn: parent
            visible: !list.count
            spacing: app.design?.inset ?? 12
            LabelText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("No schedules yet")
                px: list.height < 190 ? app.design?.section ?? 24 : app.design?.title ?? 30
                bold: true
            }
            LabelText {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: list.height >= 170
                text: qsTr("Choose a station and time, or follow a team’s games.")
                px: app.design?.action ?? 20
                color: app.design?.muted ?? "#d3e1ed"
            }
            ActionKey {
                anchors.horizontalCenter: parent.horizontalCenter
                text: qsTr("New schedule")
                framed: true
                px: app.design?.action ?? 20
                fill: app.mint
                ink: app.design?.ink ?? "#10263c"
                glyph: "plus"
                enabled: app.dvr.available && !app.dvr.busy
                opacity: enabled ? 1 : 0.5
                onClicked: app.dvr.openRecord("once", app.session.stationId, "")
            }
        }
    }
}

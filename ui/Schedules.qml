import QtQuick
import QtQuick.Controls.Basic
import "RecordForms.js" as Forms

Item {
    id: page
    function padding(seconds) {
        return seconds % 60 ? seconds + " sec" : (seconds || 0) / 60 + " min";
    }
    property string confirming: ""
    readonly property var missed: app.dvr.recordings.filter(r => r.status === "missed")
    LabelText {
        width: parent.width
        height: Math.max(42, implicitHeight)
        id: notice
        wrapMode: Text.Wrap
        px: 20
        color: "#c4d5e2"
        text: app.dvr.managed ? "The login recorder runs after Quit. Stay signed in and keep the computer awake."
            : "Keep the app running and the computer awake. Removing a schedule leaves its recordings intact."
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
        delegate: Rectangle {
            id: line
            required property var modelData
            readonly property var row: modelData
            readonly property bool missed: row.status === "missed"
            readonly property bool confirming: page.confirming === row.id
            width: list.width - 20
            height: Math.max(112, details.height + 24)
            radius: 14
            color: "#2717293f"
            Column {
                id: details
                x: 18
                width: parent.width - (line.missed ? 36 : controls.width + 54)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                LabelText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    px: 21
                    bold: true
                    color: line.missed ? "#ffccaa" : app.mint
                    objectName: "scheduleStatus-" + line.row.id
                    text: line.missed ? line.row.reason || "No reason reported"
                        : !line.row.enabled ? "Paused"
                        : !line.row.nextCaptureStart ? "No upcoming capture"
                        : "Next   " + Qt.formatDateTime(new Date(line.row.nextCaptureStart), "MMM d HH:mm:ss t")
                          + " – " + Qt.formatDateTime(new Date(line.row.nextCaptureEnd), "MMM d HH:mm:ss t")
                }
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
                        px: 20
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
                    px: 18
                    color: "#dce5f2"
                    text: line.missed ? "Missed   ·   " + Qt.formatDateTime(new Date(line.row.plannedStart), "ddd MMM d, HH:mm t")
                        : Forms.ruleText(line.row) + "   ·   " + page.padding(line.row.preRollSeconds) + " early, "
                            + page.padding(line.row.postRollSeconds) + " extra"
                }
            }
            Row {
                id: controls
                visible: !line.missed
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                ActionKey {
                    objectName: "editSchedule-" + line.row.id
                    framed: true
                    px: 18
                    text: line.confirming ? "Cancel" : "Edit"
                    onClicked: {
                        if (line.confirming)
                            page.confirming = "";
                        else
                            app.dvr.editSchedule(line.row);
                    }
                }
                ActionKey {
                    objectName: "removeSchedule-" + line.row.id
                    text: line.confirming ? "Confirm removal" : "Remove"
                    enabled: !app.dvr.busy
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
            spacing: 14
            LabelText { text: "No schedules yet"; px: 28; bold: true }
            ActionKey {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "New schedule"
                framed: true
                glyph: "plus"
                enabled: !!app.dvr.available
                onClicked: app.dvr.openRecord("once", app.session.stationId, "")
            }
        }
    }
}

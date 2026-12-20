import QtQuick
import QtQuick.Controls.Basic
import "RecordForms.js" as Forms

Item {
    id: page
    property string confirming: ""
    readonly property var missed: app.dvr.recordings.filter(r => r.status === "missed")
    LabelText {
        width: parent.width
        height: 42
        px: 20
        color: "#c4d5e2"
        text: app.dvr.managed ? "The login recorder runs after Quit. Stay signed in and keep the computer awake."
            : "Keep the app running and the computer awake. Removing a schedule leaves its recordings intact."
    }
    ListView {
        id: list
        objectName: "scheduleList"
        y: 52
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
                width: parent.width - (line.missed ? 36 : 344)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                LabelText {
                    width: parent.width
                    px: 22
                    bold: true
                    text: app.dvr.title(line.row) + "   ·   " + line.row.stationName
                }
                LabelText {
                    width: parent.width
                    px: 19
                    text: line.missed ? "Missed   ·   " + Qt.formatDateTime(new Date(line.row.plannedStart), "ddd MMM d, HH:mm t")
                                      : Forms.ruleText(line.row)
                }
                LabelText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    px: 18
                    color: line.missed ? "#ffccaa" : app.mint
                    objectName: "scheduleStatus-" + line.row.id
                    text: line.missed ? line.row.reason || "No reason reported"
                        : !line.row.enabled ? "Paused"
                        : !line.row.nextCaptureStart ? "No upcoming capture"
                        : "Next with padding (local)   " + Qt.formatDateTime(new Date(line.row.nextCaptureStart), "MMM d HH:mm:ss")
                          + " – " + Qt.formatDateTime(new Date(line.row.nextCaptureEnd), "MMM d HH:mm:ss")
                }
            }
            Row {
                visible: !line.missed
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                ActionKey {
                    objectName: "editSchedule-" + line.row.id
                    framed: true
                    px: 20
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
        LabelText {
            anchors.centerIn: parent
            visible: !list.count
            text: "No schedules yet. Choose New schedule to record once or weekly."
            px: 22
        }
    }
}

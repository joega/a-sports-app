import QtQuick

SportsDialog {
    id: form
    compactHeader: true
    panelWidth: 446
    panelHeight: content.height + 74
    readonly property bool sleep: app.overlay === "CompactSleep"
    readonly property bool stopping: app.overlay === "CompactStop"
    // Freeze the target so a remote station change cannot redirect a recording.
    property string station: ""
    property string recording: ""
    property int minutes: app.dvr.recordMinutes
    property string pending: ""
    property string error: ""
    readonly property bool ended: stopping && !app.dvr.recordings.some(r => r.id === recording && r.status === "recording")
    Component.onCompleted: {
        station = app.session.stationId;
        recording = app.dvr.recordings.find(r => r.stationId === station && r.status === "recording")?.id ?? "";
    }
    title: sleep ? qsTr("Sleep timer") : stopping ? qsTr("Stop recording?") : qsTr("Record now")
    Connections {
        target: app.dvr
        function onCompleted(action, success) {
            if (form.pending !== action)
                return;
            form.pending = "";
            if (success)
                app.overlay = "";
            else
                form.error = app.dvr.error;
        }
    }
    Column {
        id: content
        width: parent.width
        spacing: 12
        LabelText {
            width: parent.width
            text: form.sleep ? qsTr("Stop playback after…") : app.session.catalog.stations[form.station]?.name ?? ""
            bold: !form.sleep
            px: 17
        }
        Row {
            width: parent.width
            spacing: 6
            visible: !form.stopping
            Repeater {
                model: form.sleep ? [0, 15, 30, 45, 60] : [15, 30, 60, 180]
                ActionKey {
                    required property int modelData
                    objectName: (form.sleep ? "sleep-" : "minutes-") + modelData
                    width: (content.width + 6) / (form.sleep ? 5 : 4) - 6
                    height: 38
                    px: 15
                    framed: true
                    text: modelData ? qsTr("%1 min").arg(modelData) : qsTr("Off")
                    readonly property bool selected: (form.sleep ? app.session.sleepDuration : form.minutes) === modelData
                    ink: selected ? app.mint : "white"
                    fill: selected ? app.accentFill(0x35) : "transparent"
                    onClicked: {
                        if (form.sleep) {
                            app.session.setSleep(modelData);
                            app.overlay = "";
                        } else
                            form.minutes = modelData;
                    }
                }
            }
        }
        LabelText {
            visible: !!text
            text: form.ended ? qsTr("This recording has ended.") : form.error
            width: parent.width
            wrapMode: Text.Wrap
            px: 15
            color: "#ffcf9a"
        }
        Row {
            visible: !form.sleep && !form.ended
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 18
            ActionKey {
                text: qsTr("Cancel")
                px: 16
                height: 38
                enabled: !form.pending
                onClicked: app.overlay = ""
            }
            ActionKey {
                objectName: "compactConfirm"
                text: form.stopping ? qsTr("Stop recording") : qsTr("Record %1 min").arg(form.minutes)
                px: 16
                height: 38
                framed: true
                dot: true
                enabled: !form.pending && !app.dvr.busy && app.dvr.available && !!form.station
                opacity: enabled ? 1 : 0.5
                onClicked: {
                    form.pending = form.stopping ? "stopRecord" : "record";
                    const fields = form.stopping ? {id: form.recording, kind: "recording"}
                        : {schedule: {stationId: form.station, label: ""}, durationMinutes: form.minutes};
                    if (!app.dvr.send(form.pending, fields)) {
                        form.pending = "";
                        form.error = app.dvr.error;
                    }
                }
            }
        }
    }
}

import QtQuick

SportsDialog {
    title: "Listening options"
    panelWidth: 770
    panelHeight: 518
    Column {
        width: parent.width
        spacing: 20
        LabelText { text: "Rewind history"; bold: true }
        Row {
            spacing: 12
            Repeater {
                model: [0, 5, 15, 30]
                ActionKey {
                    required property int modelData
                    objectName: "rewindMinutes" + modelData
                    width: 158
                    text: modelData ? modelData + " min" : "Live only"
                    framed: true
                    ink: app.session.rewindMinutes === modelData ? app.mint : "white"
                    fill: app.session.rewindMinutes === modelData ? "#323fcfbd" : "transparent"
                    onClicked: app.session.setRewind(modelData)
                }
            }
        }
        LabelText {
            width: parent.width
            height: 68
            color: "#c4d5e2"
            wrapMode: Text.Wrap
            px: 20
            text: "Reducing history can discard older audio. In live-only mode, pausing opens a temporary buffer until you return to live."
        }
        LabelText { text: "Sleep timer"; bold: true }
        Row {
            spacing: 12
            Repeater {
                model: [0, 15, 30, 45, 60]
                ActionKey {
                    required property int modelData
                    objectName: "sleep" + modelData
                    width: 127
                    text: modelData ? modelData + " min" : "Off"
                    framed: true
                    ink: app.session.sleepDuration === modelData ? app.mint : "white"
                    onClicked: app.session.setSleep(modelData)
                }
            }
        }
        LabelText {
            color: "#c4d5e2"
            px: 20
            text: app.session.sleepUntil ? "Playback stops at " + Qt.formatTime(new Date(app.session.sleepUntil), "h:mm AP") : "The timer stops playback without closing the app."
        }
    }
}

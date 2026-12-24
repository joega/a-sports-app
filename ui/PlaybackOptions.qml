import QtQuick

SportsDialog {
    title: "Listening options"
    panelWidth: 770
    panelHeight: app.fromSettings ? 650 : 726
    component Minutes: Row {
        id: control
        required property string name
        required property string caption
        required property int limit
        required property int initial
        required property string action
        signal apply(int minutes)
        spacing: 16
        RecordField {
            id: field
            width: 470
            fieldName: control.name
            caption: control.caption + " in minutes (1–" + control.limit + ")"
            placeholder: "Whole minutes"
            text: control.initial ? String(control.initial) : ""
        }
        ActionKey {
            objectName: "apply" + control.name
            anchors.bottom: parent.bottom
            width: 184
            framed: true
            text: control.action
            enabled: /^[0-9]{1,3}$/.test(field.text) && Number(field.text) >= 1 && Number(field.text) <= control.limit
            opacity: enabled ? 1 : 0.48
            onClicked: control.apply(Number(field.text))
        }
    }
    Column {
        width: parent.width
        spacing: 13
        ActionKey {
            objectName: "gameContext"
            text: app.session.radio.showContext ? qsTr("Game links on Radio · On") : qsTr("Game links on Radio · Off")
            hint: qsTr("Show a Game day link for a paired game or a single listed broadcast")
            Accessible.checked: app.session.radio.showContext
            ink: app.session.radio.showContext ? app.mint : "white"
            framed: true
            px: 19
            onClicked: app.session.save({hideGameContext:app.session.radio.showContext})
        }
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
                    fill: app.session.rewindMinutes === modelData ? app.accentFill(0x32, "#323fcfbd") : "transparent"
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
        Minutes {
            name: "CustomSleep"
            caption: "Custom timer"
            limit: 240
            initial: app.session.sleepDuration
            action: "Set timer"
            onApply: minutes => app.session.setSleep(minutes)
        }
        LabelText {
            color: "#c4d5e2"
            px: 20
            text: app.session.sleepUntil ? "Playback stops at " + Qt.formatTime(new Date(app.session.sleepUntil), "h:mm AP") : "The timer stops playback without closing the app."
        }
        Rectangle { visible: !app.fromSettings; width: parent.width; height: 1; color: "#4affffff" }
        Row {
            visible: !app.fromSettings
            spacing: 14
            ActionKey {
                objectName: "listeningOutput"
                text: "Output & delay  ·  " + (app.outputs.delayMs / 1000).toFixed(1) + " s"
                glyph: "headphones"
                framed: true
                px: 19
                onClicked: app.overlay = "Outputs"
            }
            ActionKey {
                objectName: "listeningRecorder"
                text: "Recording settings  ·  " + app.dvr.recordMinutes + " min"
                framed: true
                px: 19
                onClicked: {
                    app.dvr.problem = "";
                    app.overlay = "Recorder";
                }
            }
        }
    }
}

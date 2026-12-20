import QtQuick

SportsDialog {
    id: settings
    title: "Desktop and alerts"
    panelWidth: 820
    panelHeight: 780

    component Toggle: ActionKey {
        required property string option
        required property string caption
        readonly property bool selected: app.daily[option]
        objectName: "toggle-" + option
        width: parent.width
        height: 56
        opacity: enabled ? 1 : 0.6
        hint: caption + (selected ? " · On" : " · Off")
        onClicked: app.daily.setOption(option, !selected)
        LabelText { x: 2; height: parent.height; text: parent.caption }
        LabelText {
            anchors.right: parent.right
            height: parent.height
            text: parent.selected ? "On" : "Off"
            color: parent.selected ? app.mint : "#c4d5e2"
            bold: true
        }
    }

    component TimeControl: Row {
        required property string option
        required property string caption
        readonly property int minute: app.daily[option]
        spacing: 8
        LabelText { width: 70; text: parent.caption; height: 48; px: 21 }
        ActionKey {
            objectName: parent.option + "Earlier"
            text: "−"
            hint: parent.caption + " 30 minutes earlier"
            framed: true
            onClicked: app.daily.setOption(parent.option, (parent.minute + 1410) % 1440)
        }
        LabelText {
            width: 130
            height: 48
            text: Qt.formatTime(new Date(2000, 0, 1, 0, parent.minute), "h:mm AP")
            horizontalAlignment: Text.AlignHCenter
            color: app.mint
        }
        ActionKey {
            objectName: parent.option + "Later"
            text: "+"
            hint: parent.caption + " 30 minutes later"
            framed: true
            onClicked: app.daily.setOption(parent.option, (parent.minute + 30) % 1440)
        }
    }

    Column {
        width: parent.width
        spacing: 8
        Toggle { option: "ticker"; caption: "Floating ticker for Following" }
        Toggle { option: "background"; caption: "Keep running when I close the window"; enabled: app.daily.available }
        LabelText {
            width: parent.width
            height: 55
            wrapMode: Text.Wrap
            px: 20
            color: "#c4d5e2"
            text: app.daily.available ? "Reopen from the tray or launcher. Ctrl+Q always quits."
                : "No system tray detected. Closing the window quits the app. Alerts appear in the app."
        }
        Rectangle { width: parent.width; height: 1; color: "#50ffffff" }
        Toggle { option: "alerts"; caption: "Alerts for games in Following" }
        LabelText {
            width: parent.width
            height: 52
            wrapMode: Text.Wrap
            px: 20
            color: app.gameAlerts.saveFailed ? "#ffbb88" : "#c4d5e2"
            text: app.gameAlerts.saveFailed ? "Couldn’t save alert history. Delivery is paused until the next successful save."
                : "Only today’s fresh scores can trigger alerts. Protected games stay silent. Turn off duplicate alerts in Sportray if both apps are open."
        }
        Row {
            spacing: 36
            Toggle { option: "scoreAlerts"; caption: "Score changes"; width: 360 }
            Toggle { option: "finalAlerts"; caption: "Final scores"; width: 360 }
        }
        LabelText { text: "Pregame reminder"; height: 38; px: 22 }
        Row {
            spacing: 12
            Repeater {
                model: [0, 5, 15, 30]
                ActionKey {
                    required property int modelData
                    objectName: "reminder" + modelData
                    text: modelData ? modelData + " min" : "Off"
                    width: 180
                    framed: true
                    ink: app.daily.reminderMinutes === modelData ? app.mint : "white"
                    fill: app.daily.reminderMinutes === modelData ? "#323fcfbd" : "transparent"
                    onClicked: app.daily.setOption("reminderMinutes", modelData)
                }
            }
        }
        Toggle { option: "quietHours"; caption: "Quiet hours  ·  Local time" }
        Row {
            spacing: 62
            TimeControl { option: "quietStart"; caption: "From" }
            TimeControl { option: "quietEnd"; caption: "Until" }
        }
        LabelText {
            visible: app.daily.quietStart === app.daily.quietEnd
            text: "Matching times silence alerts all day when quiet hours are on."
            color: "#ffbb88"
            px: 20
        }
    }
}

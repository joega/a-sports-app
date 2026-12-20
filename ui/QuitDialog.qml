import QtQuick

SportsDialog {
    title: !app.dvr.managed && app.dvr.activeCount ? "Stop recording and quit?" : "Quit A Sports App?"
    panelWidth: 780
    panelHeight: 350
    Column {
        width: parent.width
        spacing: 30
        LabelText {
            width: parent.width
            px: 23
            wrapMode: Text.Wrap
            text: app.dvr.managed ? "Quitting interrupts local work such as clip export. The login recorder continues independently."
                : "Quitting ends active recordings and saves the audio captured so far. Scheduled recordings need A Sports App running and your computer awake."
        }
        Row {
            spacing: 18
            ActionKey {
                text: "Keep running"
                objectName: "keepRunning"
                framed: true
                ink: app.mint
                onClicked: app.overlay = ""
            }
            ActionKey {
                text: "Quit"
                objectName: "confirmQuit"
                onClicked: app.quitApp(true)
            }
        }
    }
}

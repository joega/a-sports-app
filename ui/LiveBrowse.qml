import QtQuick

Item {
    LabelText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.height * 0.036
        px: 44
        bold: true
        shadow: true
        text: app.page === 1 ? "Scores" : app.page === 2 ? "Standings" : "Library"
    }
    Loader {
        active: app.page === 1 || app.page === 2
        x: 29
        width: parent.width - 58
        y: stage.height * 0.132
        height: stage.height * 0.61
        sourceComponent: app.page === 2 ? standings : scoreboard
    }
    Component { id: scoreboard; LiveList { allGames: true } }
    Component { id: standings; LiveStandings {} }
    GlassCard {
        visible: app.page === 4
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 72, 820)
        y: stage.height * 0.265
        height: 242
        Column {
            anchors.centerIn: parent
            spacing: 26
            LabelText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Recording isn’t available yet."
                px: 30
                bold: true
            }
            ActionKey {
                anchors.horizontalCenter: parent.horizontalCenter
                framed: true
                text: "Open Radio"
                onClicked: app.navigate(3)
            }
        }
    }
}

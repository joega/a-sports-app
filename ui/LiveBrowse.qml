import QtQuick

Item {
    LabelText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.height * 0.036
        px: 44
        bold: true
        shadow: true
        text: app.page === 1 ? "Scores" : "Standings"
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
}

import QtQuick

Item {
    Binding {
        target: app
        property: "browseLeague"
        value: browser.item?.league ?? ""
    }
    ActionKey {
        objectName: "openProviders"
        x: 32
        y: stage.height * 0.04
        framed: true
        text: "Provider status"
        px: 20
        onClicked: app.overlay = "Providers"
    }
    ActionKey {
        anchors.right: parent.right
        anchors.rightMargin: 32
        y: stage.height * 0.04
        objectName: "newScoreWindow"
        text: "New scores window"
        hint: enabled ? "New scores window  ·  Ctrl+N" : "Close a scores window to open another"
        glyph: "plus"
        framed: true
        px: 20
        enabled: app.scoreWindows.length < 3
        opacity: enabled ? 1 : 0.55
        onClicked: app.newScoreWindow(app.browseLeague)
    }
    LabelText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: stage.height * 0.036
        px: 44
        bold: true
        shadow: true
        text: app.page === 1 ? "Scores" : "Standings"
    }
    Loader {
        id: browser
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

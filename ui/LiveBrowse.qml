import QtQuick

Item {
    Binding {
        target: app
        property: "browseLeague"
        value: browser.item?.league ?? ""
    }
    ActionKey {
        objectName: "openProviders"
        y: (stage.pageHeader - height) / 2
        framed: true
        text: "Provider status"
        px: 20
        onClicked: app.overlay = "Providers"
    }
    ActionKey {
        anchors.right: parent.right
        y: (stage.pageHeader - height) / 2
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
        height: stage.pageHeader
        px: 42
        bold: true
        shadow: true
        text: app.page === 1 ? "Scores" : "Standings"
    }
    Loader {
        id: browser
        active: app.page === 1 || app.page === 2
        objectName: "browsePanel"
        width: parent.width
        y: stage.pageHeader
        height: parent.height - y
        sourceComponent: app.page === 2 ? standings : scoreboard
    }
    Component { id: scoreboard; LiveList { allGames: true } }
    Component { id: standings; LiveStandings {} }
}

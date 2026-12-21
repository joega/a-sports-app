import QtQuick

Item {
    Binding {
        target: app
        property: "browseLeague"
        value: browser.item?.league ?? ""
    }
    Loader {
        id: browser
        active: app.page === 1 || app.page === 2
        objectName: "browsePanel"
        anchors.fill: parent
        sourceComponent: app.page === 2 ? standings : scoreboard
    }
    Component { id: scoreboard; LiveList { allGames: true } }
    Component { id: standings; LiveStandings {} }
}

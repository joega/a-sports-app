import QtQuick

Item {
    // A retained Scores filter must not steer Following or a detached board.
    Binding {
        target: app
        property: "browseLeague"
        value: browser.visible ? browser.item?.league ?? "" : ""
    }
    Loader {
        id: browser
        active: app.page <= 2
        objectName: "browsePanel"
        anchors.fill: parent
        sourceComponent: app.page === 2 ? standings : scoreboard
    }
    Component { id: scoreboard; LiveList { allGames: true } }
    Component { id: standings; LiveStandings {} }
}

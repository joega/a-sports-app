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
    Component {
        id: scoreboard
        Item {
            readonly property alias league: scores.league
            LiveList {
                id: scores
                allGames: true
                width: parent.width
                availableHeight: parent.height
                height: Math.min(availableHeight, preferredHeight)
            }
        }
    }
    Component { id: standings; LiveStandings {} }
}

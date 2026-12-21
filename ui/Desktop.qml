import QtQuick

Item {
    id: desktop
    readonly property real noticeY: page.y + (page.item?.noticeY ?? 0)
    readonly property bool condensed: stage.narrow || stage.shortWindow
    Row {
        visible: !app.liveMode || app.overlay !== "Background"
        x: stage.gutter
        y: desktop.condensed ? 9 : 18
        spacing: 24
        ActionKey {
            glyph: "panel"
            framed: true
            width: 58
            height: 50
            hint: app.liveMode ? "Manage teams and leagues" : "Choose a scene"
            objectName: "scenes"
            onClicked: app.overlay = app.liveMode ? "Following" : "Scenes"
        }
        LabelText {
            visible: !stage.narrow
            text: "A Sports App"
            px: 28
            bold: true
            height: 50
            shadow: true
        }
    }
    Row {
        visible: !app.liveMode || app.overlay !== "Background"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: stage.narrow ? -50 : 28
        spacing: stage.narrow ? 4 : stage.width < 1370 ? 10 : 18
        Repeater {
            model: ["Following", "Scores", "Standings", "Radio", "Library"]
            ActionKey {
                required property string modelData
                required property int index
                objectName: "tab" + index
                y: desktop.condensed ? 4 : 10
                height: desktop.condensed ? 54 : 60
                width: implicitWidth + (stage.narrow ? 14 : 24)
                dot: index === 4 && app.dvr.activeCount > 0
                text: modelData
                px: stage.narrow ? 22 : 25
                onClicked: app.navigate(index)
                Rectangle {
                    visible: app.page === parent.index
                    width: parent.width - 8
                    height: 4
                    radius: 2
                    color: "white"
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }
        }
    }
    Row {
        visible: !app.liveMode || app.overlay !== "Background"
        anchors.right: parent.right
        anchors.rightMargin: stage.gutter
        y: desktop.condensed ? 9 : 18
        spacing: stage.narrow ? 8 : 14
        ActionKey {
            glyph: "refresh"
            width: 56
            height: 50
            framed: true
            hint: app.liveMode ? "Refresh scores" : "Switch sample matchup"
            objectName: "refresh"
            onClicked: app.liveMode ? app.session.catalog.source.refresh() : app.chooseGame(app.session.alternateGameId)
        }
        ActionKey {
            glyph: "settings"
            width: 56
            height: 50
            framed: true
            objectName: "settings"
            hint: "Settings"
            onClicked: app.overlay = "Settings"
        }
        ActionKey {
            glyph: "compact"
            width: 56
            height: 50
            framed: true
            hint: "Compact mode  ·  Ctrl+E"
            objectName: "compactButton"
            onClicked: app.switchSize()
        }
    }
    Loader {
        id: page
        objectName: "desktopPage"
        anchors.fill: parent
        anchors.leftMargin: stage.gutter
        anchors.rightMargin: stage.gutter
        anchors.topMargin: desktop.condensed ? 68 : 82
        anchors.bottomMargin: stage.gutter + (dock.visible ? dock.height + stage.panelGap : 0)
        source: app.liveMode && app.page === 4 ? "Library.qml" : app.liveMode && ![0,3].includes(app.page) ? "LiveBrowse.qml" : ["Following.qml", "Browse.qml", "Browse.qml", "Radio.qml", "Browse.qml"][app.page]
    }
    Player {
        id: dock
        objectName: "playerStrip"
        visible: app.page !== 3 && (app.session.player.hasSession || app.dvr.activeCount > 0)
        mode: "strip"
        x: stage.gutter
        width: parent.width - 2 * x
        height: stage.shortWindow ? 108 : Math.min(140, Math.max(120, parent.height * 0.115))
        anchors.bottom: parent.bottom
        anchors.bottomMargin: stage.gutter
    }
}

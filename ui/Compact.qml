import QtQuick

Item {
    MouseArea {
        anchors.fill: parent
        onPressed: app.startSystemMove()
        onDoubleClicked: app.switchSize()
    }
    Glyph {
        x: 13
        y: 7
        width: 17
        height: 17
        ink: app.mint
        name: "bars"
    }
    LabelText {
        x: 39
        y: 5
        px: 15
        text: app.sampleMode ? "A Sports App   ·   Demo scores" : "A Sports App"
        bold: true
        shadow: true
    }
    ActionKey {
        x: parent.width - 63
        width: 30
        height: 30
        iconSize: 17
        glyph: "expand"
        hint: "Full window"
        objectName: "restore"
        onClicked: app.switchSize()
    }
    ActionKey {
        x: parent.width - 32
        width: 30
        height: 30
        iconSize: 17
        glyph: "close"
        hint: "Close"
        onClicked: app.close()
    }
    Row {
        y: parent.height * 0.093
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 13
        Image {
            source: "image://badges/" + app.session.game.a
            width: 51
            height: 51
            mipmap: true
            sourceSize: Qt.size(Math.ceil(width * stage.unit), Math.ceil(width * stage.unit))
        }
        LabelText {
            text: app.session.catalog.teams[app.session.game.a].code
            px: 22
            bold: true
            shadow: true
            height: 51
        }
        LabelText {
            text: app.session.game.score ? (app.session.hiddenScore ? "• – •" : app.session.game.score) : "vs"
            px: 40
            bold: true
            shadow: true
            height: 51
        }
        LabelText {
            text: app.session.catalog.teams[app.session.game.b].code
            px: 22
            bold: true
            shadow: true
            height: 51
        }
        Image {
            source: "image://badges/" + app.session.game.b
            width: 51
            height: 51
            mipmap: true
            sourceSize: Qt.size(Math.ceil(width * stage.unit), Math.ceil(width * stage.unit))
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.26
        spacing: 7
        Rectangle {
            width: 9
            height: 9
            radius: 5
            color: app.mint
            anchors.verticalCenter: parent.verticalCenter
            visible: !!app.session.game.score
        }
        LabelText {
            text: app.session.game.detail || app.session.game.time
            px: 16
            bold: true
            shadow: true
        }
    }
    Player {
        mode: "compact"
        x: 6
        width: parent.width - 12
        height: 134
        y: parent.height - height - 7
    }
    MouseArea {
        width: 14
        height: 14
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        cursorShape: Qt.SizeFDiagCursor
        onPressed: app.startSystemResize(Qt.RightEdge | Qt.BottomEdge)
    }
}

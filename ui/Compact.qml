import QtQuick

Item {
    readonly property bool empty: app.liveMode && !app.session.gameId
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
        visible: !app.dvr.activeCount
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
    LabelText {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: parent.empty
        y: parent.height * 0.128
        px: 23
        bold: true
        shadow: true
        text: app.liveMode ? app.session.catalog.emptyTitle : ""
    }
    component TeamCode: LabelText {
        width: Math.min(implicitWidth, 68)
        horizontalAlignment: Text.AlignHCenter
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 15
        px: 22
        bold: true
        shadow: true
        height: 51
    }
    Row {
        objectName: "compactMatchup"
        visible: !parent.empty
        y: parent.height * 0.108
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 13
        TeamMark {
            teamId: app.session.game.a
            width: 51
            height: 51
        }
        TeamCode {
            text: app.session.catalog.teams[app.session.game.a]?.code || ""
        }
        LabelText {
            objectName: "compactScore"
            width: Math.min(implicitWidth, 162)
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 24
            horizontalAlignment: Text.AlignHCenter
            text: app.session.game.score ? (app.session.hiddenScore ? "• – •" : app.session.game.score) : "vs"
            px: 40
            bold: true
            shadow: true
            height: 51
        }
        TeamCode {
            text: app.session.catalog.teams[app.session.game.b]?.code || ""
        }
        TeamMark {
            teamId: app.session.game.b
            width: 51
            height: 51
        }
    }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.278
        spacing: 7
        Rectangle {
            width: 9
            height: 9
            radius: 5
            color: app.mint
            anchors.verticalCenter: parent.verticalCenter
            visible: app.liveMode ? !!app.session.game.live && !app.session.game.stale : !!app.session.game.score
        }
        LabelText {
            objectName: "compactStatus"
            width: Math.min(implicitWidth, 430)
            text: app.liveMode && !app.session.gameId ? app.session.catalog.dayLabel : app.liveMode && app.session.game.stale ? app.session.catalog.status(app.session.game.league.toLowerCase()) : app.liveMode ? app.session.catalog.dayLabel + "   ·   " + app.session.game.detail : app.session.game.detail || app.session.game.time
            px: 16
            bold: true
            shadow: true
        }
    }
    ActionKey {
        visible: app.liveMode && !parent.empty
        objectName: "compactProtection"
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.37
        height: 33
        px: 15
        iconSize: 17
        framed: true
        fill: "#90102134"
        glyph: app.session.hiddenScore ? "eye" : "hide"
        text: app.session.hiddenScore ? "Reveal score" : "Hide score"
        onClicked: app.session.toggleScore()
    }
    Player {
        mode: "compact"
        objectName: "compactPlayer"
        x: 12
        width: parent.width - 2 * x
        height: 134
        y: parent.height - height - 12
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

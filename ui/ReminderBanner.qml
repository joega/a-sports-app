import QtQuick

Rectangle {
    id: banner
    readonly property bool small: app.compact
    readonly property bool current: app.noticeType === "pregame-reminder" && !!app.noticeGame
        && !app.session.radio.protectionUnsaved
        && app.gameAlerts.canDeliver(app.noticeGame, app.noticeType, app.noticeDay)
    readonly property var options: current ? app.gameAlerts.options(app.noticeGame) : ({})
    function activate(action) {
        app.gameAlerts.activate(app.noticeGame, app.noticeDay, action);
    }
    visible: current
    width: Math.min(parent.width - 24, Math.max(actions.implicitWidth, title.implicitWidth + 64) + (small ? 32 : 48))
    height: actions.y + actions.height + (small ? 12 : 18)
    radius: small ? 16 : 22
    color: "#fc11283d"
    border.color: "#6688b0cb"
    // Keep taps in the gaps from reaching controls underneath the reminder.
    MouseArea { anchors.fill: parent }
    LabelText {
        id: title
        x: banner.small ? 14 : 20
        y: banner.small ? 11 : 16
        width: parent.width - x * 2
        text: banner.current ? app.notice : ""
        horizontalAlignment: Text.AlignHCenter
        px: banner.small ? 17 : 23
        bold: true
        wrapMode: Text.Wrap
        maximumLineCount: 2
    }
    Row {
        id: actions
        anchors.horizontalCenter: parent.horizontalCenter
        y: title.y + title.height + (banner.small ? 8 : 14)
        spacing: banner.small ? 7 : 12
        ActionKey {
            objectName: "reminderListen"
            visible: !!banner.options.listen
            text: qsTr("Listen")
            glyph: "play"
            iconSize: px
            fill: app.mint
            ink: "#10263c"
            framed: true
            px: banner.small ? 15 : 20
            height: banner.small ? 36 : 44
            onClicked: banner.activate("listen")
        }
        ActionKey {
            objectName: "reminderRecord"
            visible: !!banner.options.record || !!banner.options.booked
            enabled: !!banner.options.record
            text: banner.options.booked ? qsTr("Scheduled") : qsTr("Record")
            hint: enabled ? qsTr("Review a recording for this game") : qsTr("Already scheduled by team")
            dot: enabled
            framed: enabled
            ink: enabled ? "white" : app.mint
            px: banner.small ? 15 : 20
            height: banner.small ? 36 : 44
            onClicked: banner.activate("record")
        }
        ActionKey {
            objectName: "reminderDetails"
            text: qsTr("Game details")
            framed: true
            px: banner.small ? 15 : 20
            height: banner.small ? 36 : 44
            onClicked: banner.activate("details")
        }
    }
}

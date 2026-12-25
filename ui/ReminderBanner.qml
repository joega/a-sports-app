import QtQuick

ControlSurface {
    id: banner
    objectName: "reminderBanner"
    readonly property bool small: app.compact
    readonly property bool current: app.noticeType === "pregame-reminder" && !!app.noticeGame
        && !app.session.radio.protectionUnsaved
        && app.gameAlerts.canDeliver(app.noticeGame, app.noticeType, app.noticeDay)
    readonly property var options: current ? app.gameAlerts.options(app.noticeGame) : ({})
    function activate(action) {
        app.gameAlerts.activate(app.noticeGame, app.noticeDay, action);
    }
    visible: current
    width: small ? Math.min(parent.width, 560) - 26
        : Math.min(parent.width - 24, Math.max(actions.implicitWidth, title.implicitWidth + 64) + 48)
    height: actions.y + actions.height + (small ? 6 : 18)
    radius: small ? 16 : 22
    color: "#fc11283d"
    border.color: "#6688b0cb"
    // Keep taps in the gaps from reaching controls underneath the reminder.
    MouseArea { anchors.fill: parent }
    LabelText {
        id: title
        x: banner.small ? 38 : 48
        y: banner.small ? 5 : 16
        width: parent.width - x * 2
        text: banner.current ? app.notice : ""
        horizontalAlignment: Text.AlignHCenter
        px: banner.small ? 17 : 23
        bold: true
        wrapMode: Text.Wrap
        maximumLineCount: banner.small ? 1 : 2
    }
    ActionKey {
        objectName: "dismissReminder"
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: title.verticalCenter
        width: height
        height: banner.small ? 32 : 40
        glyph: "close"
        iconSize: banner.small ? 15 : 19
        hint: qsTr("Dismiss reminder")
        ink: "#c4d5e2"
        onClicked: app.dismissNotice()
    }
    LabelText {
        objectName: "reminderStation"
        visible: banner.small
        width: parent.width - 76
        anchors.horizontalCenter: parent.horizontalCenter
        y: title.y + title.height
        height: 19
        horizontalAlignment: Text.AlignHCenter
        px: 14
        color: app.mint
        text: {
            if (!visible)
                return "";
            if (app.dvr.saved) {
                const row = app.dvr.playingRow;
                const name = app.dvr.title(row);
                return [qsTr("Saved"), row?.stationName, name !== row?.stationName ? name : ""].filter(Boolean).join("  ·  ");
            }
            return qsTr("Current station · %1").arg(app.session.station.name);
        }
    }
    Row {
        id: actions
        anchors.horizontalCenter: parent.horizontalCenter
        y: title.y + title.height + (banner.small ? 23 : 14)
        spacing: banner.small ? 4 : 12
        readonly property real compactWidth: Math.min(100, (banner.width - 24) / 4)
        ActionKey {
            objectName: "reminderListen"
            visible: !!banner.options.listen
            text: qsTr("Listen")
            glyph: banner.small ? "" : "play"
            width: banner.small ? actions.compactWidth : implicitWidth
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
            dot: enabled && !banner.small
            width: banner.small ? actions.compactWidth : implicitWidth
            framed: enabled
            ink: enabled ? "white" : app.mint
            px: banner.small ? (enabled ? 15 : 13) : 20
            height: banner.small ? 36 : 44
            onClicked: banner.activate("record")
        }
        ActionKey {
            objectName: "reminderGameDay"
            text: qsTr("Game Day")
            width: banner.small ? actions.compactWidth : implicitWidth
            framed: true
            px: banner.small ? 14 : 20
            height: banner.small ? 36 : 44
            onClicked: banner.activate("gameDay")
        }
        ActionKey {
            objectName: "reminderDetails"
            text: banner.small ? qsTr("Details") : qsTr("Game details")
            width: banner.small ? actions.compactWidth : implicitWidth
            framed: true
            px: banner.small ? 15 : 20
            height: banner.small ? 36 : 44
            onClicked: banner.activate("details")
        }
    }
}

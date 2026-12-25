import QtQuick

Item {
    id: badge
    required property string teamId
    readonly property var info: app.session.catalog.teams[teamId]
    property string abbreviation: ""
    readonly property bool hasLogo: logo.status === Image.Ready && logo.implicitWidth > 1
    Image {
        id: logo
        anchors.fill: parent
        source: badge.teamId ? "image://badges/" + badge.teamId.replace(":", "-") : ""
        mipmap: true
        sourceSize: Qt.size(Math.ceil(width * stage.unit), Math.ceil(height * stage.unit))
    }
    ControlSurface {
        visible: !badge.hasLogo
        anchors.fill: parent
        anchors.margins: parent.width * 0.05
        color: badge.info?.color || "#203a54"
        border.color: "#bbffffff"
        border.width: Math.max(1.5, width * 0.016)
        radius: width / 2
        Rectangle {
            anchors.fill: parent
            anchors.margins: parent.border.width
            radius: width / 2
            color: "#6606152a"
        }
        LabelText {
            anchors.centerIn: parent
            width: parent.width * 0.84
            text: badge.info?.code || badge.abbreviation || "–"
            horizontalAlignment: Text.AlignHCenter
            bold: true
            px: Math.round(parent.width * 0.345)
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 8
        }
    }
}

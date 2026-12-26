import QtQuick

Item {
    id: badge
    required property string teamId
    readonly property var info: app.session.catalog.teams[teamId]
    property string abbreviation: ""
    // Square marks can change width and height in separate layout passes.
    // Request one square raster, never a transient width by old height.
    property real decodeSize: Math.min(width, height)
    readonly property int pixels: Math.max(1, Math.ceil(decodeSize * stage.unit))
    readonly property bool hasLogo: logo.status === Image.Ready && logo.implicitWidth > 1
    Image {
        id: logo
        anchors.fill: parent
        source: badge.teamId ? "image://badges/" + badge.teamId.replace(":", "-") : ""
        mipmap: true
        sourceSize: Qt.size(badge.pixels, badge.pixels)
    }
    Loader {
        // A missing badge is a transparent 1px image. Build the fallback
        // only for that case, an empty team or an unavailable provider.
        active: !badge.teamId || logo.status === Image.Error || (logo.status === Image.Ready && !badge.hasLogo)
        anchors.fill: parent
        anchors.margins: parent.width * 0.05
        sourceComponent: ControlSurface {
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
                objectName: "teamFallback"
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
}

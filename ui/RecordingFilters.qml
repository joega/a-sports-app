import QtQuick
import "ListeningProgress.js" as Progress

Row {
    id: bar
    required property var recordings
    property bool small: false
    property string filter: "all"
    readonly property var player: app.session.player
    readonly property bool atEnd: !!app.dvr.savedId && player.durationMs > 0 && player.positionMs >= player.durationMs
    readonly property var progress: Progress.recordings(recordings, app.dvr.savedId, atEnd)
    readonly property var entries: progress[filter]
    readonly property bool filtered: filter !== "all"
    spacing: small ? 3 : 8
    height: small ? 29 : 38
    Repeater {
        model: [["all", qsTr("All")], ["resume", qsTr("Continue")], ["unplayed", qsTr("Unplayed")],
                ["played", qsTr("Played")], ["active", qsTr("Recording")]]
        ActionKey {
            required property var modelData
            readonly property string key: modelData[0]
            readonly property int count: bar.progress[key].length
            readonly property bool selected: bar.filter === key
            objectName: "shows-" + key
            visible: key !== "active" || count > 0 || selected
            Accessible.checked: selected
            text: bar.small ? (key === "active" ? qsTr("Rec") : modelData[1]) : modelData[1] + "  " + count
            hint: qsTr("%1 · %2 shows").arg(modelData[1]).arg(count)
            px: bar.small ? 14 : 18
            width: implicitWidth + (bar.small ? 0 : 10)
            height: bar.height
            dot: key === "active" && count > 0
            ink: selected ? app.mint : count ? "white" : "#b2bfca"
            fill: selected ? app.accentFill(0x38, "#383ab49e") : "transparent"
            onClicked: bar.filter = key
        }
    }
}

import QtQuick

ActionKey {
    id: last
    readonly property var station: app.session.catalog.stations[app.session.lastStation]
    objectName: "lastStation"
    visible: app.liveMode && !!station && !app.dvr.saved
    text: app.compact ? qsTr("Last") : qsTr("Last station")
    hint: qsTr("Return to %1 (L)").arg(station?.name ?? "")
    height: app.compact ? 23 : 40
    px: app.compact ? 14 : 19
    ink: app.mint
    fill: "#a010263c"
    framed: !app.compact
    onClicked: app.session.returnToStation()
}

import QtQuick

Loader {
    id: last
    readonly property var station: app.session.catalog.stations[app.session.lastStation]
    property string text: app.compact ? qsTr("Last") : qsTr("Last station")
    active: app.liveMode && !!station && !app.dvr.saved
    visible: active
    height: app.compact ? 23 : 40
    sourceComponent: TextKey {
        objectName: "lastStation"
        text: last.text
        hint: qsTr("Return to %1 (L)").arg(last.station?.name ?? "")
        px: app.compact ? 14 : 19
        ink: app.mint
        fill: "#a010263c"
        framed: !app.compact
        onClicked: app.session.returnToStation()
    }
}

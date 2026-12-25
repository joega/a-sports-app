import QtQuick

Item {
    id: strip
    readonly property var stations: app.session.presets
    readonly property int capacity: Math.max(1, Math.floor((width - 60) / (height + 25)))
    readonly property int lastPage: Math.max(0, Math.ceil(stations.length / capacity) - 1)
    property int page: 0
    function revealSelection() {
        const index = stations.indexOf(app.session.stationId);
        page = index < 0 ? Math.min(page, lastPage) : Math.floor(index / capacity);
    }
    onCapacityChanged: revealSelection()
    onStationsChanged: revealSelection()
    onVisibleChanged: if (visible) revealSelection()
    Connections {
        target: app.session
        function onStationIdChanged() { strip.revealSelection(); }
    }

    Row {
        anchors.centerIn: parent
        spacing: 4
        ActionKey {
            visible: strip.lastPage > 0
            enabled: strip.page > 0
            opacity: enabled ? 1 : 0.3
            glyph: "left"
            width: 26
            height: strip.height
            iconSize: 17
            hint: qsTr("Previous presets")
            onClicked: --strip.page
        }
        Repeater {
            model: strip.visible ? strip.stations.slice(strip.page * strip.capacity, (strip.page + 1) * strip.capacity) : []
            ActionKey {
                required property string modelData
                required property int index
                readonly property int slot: strip.page * strip.capacity + index
                readonly property bool selected: app.session.stationId === modelData
                readonly property string name: app.session.catalog.stations[modelData]?.name || ""
                objectName: "preset-" + modelData
                width: height + 21
                height: strip.height
                fill: selected ? app.accentFill(0x60, "#6066bfa8") : "#aa10263c"
                highlighted: selected
                outlined: selected || app.highContrast
                Accessible.checked: selected
                hint: qsTr("Preset %1 · %2").arg(slot + 1).arg(name)
                onClicked: app.session.choosePreset(slot)
                LabelText {
                    width: 23
                    height: parent.height
                    horizontalAlignment: Text.AlignHCenter
                    text: parent.slot === 9 ? "0" : String(parent.slot + 1)
                    px: 13
                    bold: true
                    color: parent.selected ? app.mint : "white"
                }
                Artwork {
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    stationId: parent.modelData
                    decodeWidth: 40
                    width: parent.height - 7
                    height: width
                }
            }
        }
        ActionKey {
            visible: strip.lastPage > 0
            enabled: strip.page < strip.lastPage
            opacity: enabled ? 1 : 0.3
            glyph: "right"
            width: 26
            height: strip.height
            iconSize: 17
            hint: qsTr("Next presets")
            onClicked: ++strip.page
        }
    }
}

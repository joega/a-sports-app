import QtQuick
import QtQuick.Controls.Basic

SportsDialog {
    id: dialog
    title: qsTr("Station health")
    panelWidth: 1010
    panelHeight: Math.min(842, Math.max(600, stage.height - 28))
    readonly property var health: app.stationHealth
    readonly property var catalog: app.session.catalog
    readonly property string selected: app.session.stationId
    property string filter: "all"
    readonly property var scanIds: ids.filter(id => health.bundled.includes(id))
    readonly property var ids: {
        const favorites = app.session.favorites;
        const rows = catalog.stationIds.filter(id => filter === "favorites" ? favorites.includes(id)
            : filter === "issues" ? health.failed(id) : true);
        const rank = id => id === selected ? 0 : favorites.includes(id) ? 1 : 2;
        return rows.sort((a, b) => rank(a) - rank(b));
    }

    LabelText {
        id: intro
        width: parent.width
        text: qsTr("Checks download a short audio sample without playing it. Custom streams are checked only when you select Check.")
        color: "#c4d5e2"
        wrapMode: Text.Wrap
        px: 20
    }
    Rectangle {
        id: automation
        y: intro.height + 16
        width: parent.width
        height: 92
        color: app.accentFill(0x12, "#127df4d2")
        radius: 14
        Column {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 5
            LabelText { text: qsTr("Automatic checks"); bold: true; px: 22 }
            LabelText {
                text: qsTr("Check bundled favorites every six hours while idle. Retry failures after 30 minutes.")
                color: "#c4d5e2"
                px: 18
                width: automation.width - toggle.width - 64
                wrapMode: Text.Wrap
            }
        }
        ActionKey {
            id: toggle
            objectName: "automaticStationChecks"
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 94
            framed: true
            text: dialog.health.automatic ? qsTr("On") : qsTr("Off")
            hint: qsTr("Automatic checks of bundled favorites")
            Accessible.checked: dialog.health.automatic
            ink: dialog.health.automatic ? app.mint : "white"
            px: 20
            onClicked: app.session.save({checkFavoriteStations: !dialog.health.automatic})
        }
    }
    Item {
        id: controls
        width: parent.width
        y: automation.y + automation.height + 20
        height: 48
        Row {
            spacing: 8
            Repeater {
                model: ["all", "favorites", "issues"]
                ActionKey {
                    required property string modelData
                    objectName: "healthFilter-" + modelData
                    readonly property bool selected: dialog.filter === modelData
                    text: modelData === "all" ? qsTr("All stations") : modelData === "favorites"
                        ? qsTr("Favorites") : qsTr("Issues · %1").arg(dialog.health.issues.length)
                    Accessible.checked: selected
                    ink: selected ? app.mint : "white"
                    fill: selected ? app.accentFill(0x34, "#343ab49e") : "transparent"
                    px: 21
                    width: implicitWidth + 18
                    onClicked: dialog.filter = modelData
                }
            }
        }
        ActionKey {
            objectName: "checkBundled"
            anchors.right: parent.right
            framed: true
            px: 20
            ink: dialog.health.busy ? "white" : app.mint
            glyph: dialog.health.busy ? "stop" : "pulse"
            text: dialog.health.scanning ? qsTr("Stop · %1 / %2").arg(dialog.health.total - dialog.health.queue.length).arg(dialog.health.total)
                : dialog.health.busy ? qsTr("Stop check")
                : dialog.filter === "issues" ? qsTr("Retry bundled · %1").arg(dialog.scanIds.length)
                : dialog.filter === "favorites" ? qsTr("Check bundled · %1").arg(dialog.scanIds.length)
                : qsTr("Check all %1 bundled").arg(dialog.scanIds.length)
            enabled: dialog.health.ready && (dialog.health.busy || dialog.scanIds.length > 0)
            opacity: enabled ? 1 : 0.45
            onClicked: dialog.health.busy ? dialog.health.stop() : dialog.health.checkAll(dialog.scanIds)
        }
    }
    ListView {
        id: list
        objectName: "healthList"
        y: controls.y + controls.height + 12
        width: parent.width
        height: parent.height - y - 42
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: dialog.ids
        ScrollBar.vertical: ScrollBar {}
        delegate: Item {
            id: row
            required property string modelData
            readonly property var station: dialog.catalog.stations[modelData]
            readonly property bool failed: dialog.health.failed(modelData)
            readonly property bool checking: dialog.health.current === modelData
            width: list.width - 17
            height: list.height / Math.max(2, Math.round(list.height / 84))
            Rectangle { width: parent.width; height: 1; color: app.divider }
            Artwork {
                x: 4
                anchors.verticalCenter: parent.verticalCenter
                width: 56
                height: width
                stationId: row.modelData
            }
            Column {
                x: 76
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                LabelText {
                    width: 328
                    text: row.station?.name ?? ""
                    bold: true
                    px: 21
                }
                LabelText {
                    width: 328
                    text: row.station?.custom ? [qsTr("Custom"), row.station.location].filter(Boolean).join("  ·  ")
                        : row.station?.call?.length > 12 ? row.station.location || row.station.city
                        : [row.station?.call, row.station?.city].filter(Boolean).join("  ·  ")
                    px: 18
                    color: "#b9cbdb"
                }
            }
            Column {
                x: 420
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                LabelText {
                    objectName: "healthStatus-" + row.modelData
                    text: dialog.health.label(row.modelData)
                    px: 20
                    width: 200
                    color: row.checking ? "white" : row.failed ? "#ffccaa"
                        : dialog.health.results[row.modelData]?.status === "ok" ? app.mint : "#b9cbdb"
                }
                LabelText {
                    text: dialog.health.age(row.modelData)
                    visible: !!text
                    color: "#b9cbdb"
                    px: 17
                }
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                ActionKey {
                    visible: row.failed && !!app.session.radio.alternativeGame(row.modelData)
                    objectName: "healthFeeds-" + row.modelData
                    text: qsTr("Other feeds")
                    px: 19
                    ink: app.mint
                    framed: true
                    onClicked: app.session.radio.openAlternatives(row.modelData)
                }
                ActionKey {
                    objectName: "healthCheck-" + row.modelData
                    text: qsTr("Check")
                    hint: qsTr("Check %1 without playback").arg(row.station?.name ?? "")
                    px: 19
                    framed: true
                    enabled: dialog.health.ready && !dialog.health.busy
                    opacity: enabled ? 1 : 0.45
                    onClicked: dialog.health.check(row.modelData)
                }
            }
        }
        LabelText {
            anchors.centerIn: parent
            visible: !list.count
            text: dialog.filter === "issues" ? qsTr("No recent failures") : qsTr("No favorite stations")
            color: "#c4d5e2"
        }
    }
    LabelText {
        anchors.bottom: parent.bottom
        width: parent.width
        px: 18
        color: "#c4d5e2"
        text: !dialog.health.ready ? qsTr("The audio helper is unavailable. Retry it from Radio.")
            : dialog.health.scanning ? qsTr("Closing this panel stops the scan.")
            : qsTr("Results are temporary. Online programming may differ from a local game broadcast.")
    }
}

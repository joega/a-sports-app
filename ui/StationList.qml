import QtQuick
import QtQuick.Controls.Basic

Item {
    id: directory
    property bool pairing: false
    required property string selected
    signal chosen(string id)
    readonly property var catalog: app.session.catalog
    property string filter: "All"
    readonly property var matches: {
        const query = search.text.trim().toLowerCase();
        const ids = filter === "Favorites" ? app.session.favorites : catalog.stationIds;
        return ids.filter(id => {
            const s = catalog.stations[id];
            return s && (["All", "Favorites"].includes(filter) || s.category === filter.toLowerCase())
                && [s.name, s.call, s.city, s.country, s.category].join(" ").toLowerCase().includes(query);
        });
    }
    function choose(id) {
        if (id)
            chosen(id);
    }
    onMatchesChanged: if (list) list.currentIndex = 0
    Row {
        x: 4
        y: 4
        spacing: 8
        LabelText {
            visible: !directory.pairing
            text: "Stations"
            bold: true
            px: 29
            width: 150
            height: 48
        }
        Repeater {
            model: directory.pairing ? ["All","Favorites"] : ["All","Favorites","Sports","News","Custom"]
            ActionKey {
                required property string modelData
                objectName: modelData === "Favorites" ? "filter" : "filter" + modelData
                text: modelData
                px: 21
                ink: directory.filter === text ? app.mint : "#ebf3ff"
                fill: directory.filter === text ? "#343ab49e" : "transparent"
                width: implicitWidth + 18
                onClicked: directory.filter = text
            }
        }
        ActionKey {
            visible: !directory.pairing
            glyph: "plus"
            text: "Add"
            px: 21
            iconSize: 19
            objectName: "addStation"
            onClicked: {
                app.editingStation = "";
                app.overlay = "Station";
            }
        }
    }
    Rectangle {
        anchors.right: parent.right
        anchors.rightMargin: 8
        y: 5
        width: directory.pairing ? 356 : 342
        height: 46
        color: "#42122131"
        radius: 12
        border.color: search.activeFocus ? app.mint : "#70ffffff"
        Glyph {
            x: 14
            width: 23
            height: width
            anchors.verticalCenter: parent.verticalCenter
            name: "search"
        }
        TextField {
            id: search
            objectName: directory.pairing ? "pairingSearch" : "searchStations"
            x: 43
            width: parent.width - 88
            height: parent.height
            font.pixelSize: 20
            font.family: app.typeface
            color: "white"
            placeholderTextColor: "#cfdfec"
            placeholderText: "Station, city or country"
            background: null
            onAccepted: directory.choose(directory.matches[list.currentIndex])
            Keys.onDownPressed: list.incrementCurrentIndex()
            Keys.onUpPressed: list.decrementCurrentIndex()
            Keys.onEscapePressed: {
                clear();
                stage.forceActiveFocus();
            }
        }
        ActionKey {
            visible: !!search.text
            anchors.right: parent.right
            glyph: "close"
            iconSize: 18
            hint: "Clear search"
            onClicked: search.clear()
        }
    }
    ListView {
        id: list
        objectName: directory.pairing ? "pairingList" : "stationsList"
        y: 64
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: directory.matches
        activeFocusOnTab: true
        Keys.onReturnPressed: directory.choose(directory.matches[currentIndex])
        Keys.onEnterPressed: directory.choose(directory.matches[currentIndex])
        ScrollBar.vertical: ScrollBar { policy: list.contentHeight > list.height ? ScrollBar.AlwaysOn : ScrollBar.AsNeeded }
        delegate: Item {
            id: row
            required property int index
            required property string modelData
            readonly property var info: directory.catalog.stations[modelData]
            readonly property bool selected: modelData === directory.selected
            width: list.width - 16
            height: directory.pairing ? 62 : Math.max(60, Math.min(78, list.height / 3))
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                color: row.selected ? "#367ae6c7" : "transparent"
                radius: 10
                border.width: list.currentIndex === row.index && (list.activeFocus || search.activeFocus) ? 2 : 0
                border.color: app.mint
            }
            ActionKey {
                objectName: directory.pairing ? "pairingStation" + row.index : "station-" + row.modelData
                width: parent.width - (directory.pairing ? 0 : 156)
                height: parent.height
                hint: (directory.pairing ? "Choose " : "Listen to ") + (row.info?.name ?? "")
                onClicked: directory.choose(row.modelData)
                Artwork {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    stationId: row.modelData
                    height: Math.min(52, parent.height - 10)
                    width: height
                }
                LabelText {
                    x: 85
                    width: parent.width * (directory.pairing ? 0.63 : 0.42) - x - 10
                    height: parent.height
                    bold: true
                    text: row.info?.name || ""
                    color: row.selected ? app.mint : "white"
                    px: 22
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 17
                }
                LabelText {
                    visible: !directory.pairing
                    x: parent.width * 0.42
                    width: parent.width * 0.25
                    height: parent.height
                    text: row.info?.call || ""
                    color: "#dae6f2"
                    px: 20
                }
                LabelText {
                    x: parent.width * (directory.pairing ? 0.63 : 0.685)
                    height: parent.height
                    width: parent.width - x - 10
                    text: [row.info?.city, row.info?.country].filter(Boolean).join("   ·   ")
                    px: 20
                }
            }
            ActionKey {
                visible: !directory.pairing && !!row.info?.custom
                objectName: "edit-" + row.modelData
                x: parent.width - 150
                anchors.verticalCenter: parent.verticalCenter
                text: "Edit"
                px: 19
                onClicked: {
                    app.editingStation = row.modelData;
                    app.overlay = "Station";
                }
            }
            ActionKey {
                visible: !directory.pairing
                objectName: "heart-" + row.modelData
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                glyph: app.session.favorites.includes(row.modelData) ? "heart" : "outline"
                hint: "Toggle favorite " + (row.info?.name || "")
                iconSize: 29
                ink: app.mint
                onClicked: app.session.toggleFavorite(row.modelData)
            }
        }
    }
    LabelText {
        visible: !list.count
        width: parent.width
        y: 64
        height: list.height
        horizontalAlignment: Text.AlignHCenter
        text: directory.filter === "Custom" && !search.text ? "Add a direct stream to see it here." : "No matching stations"
        px: 22
    }
}

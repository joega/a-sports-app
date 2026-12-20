import QtQuick

Column {
    id: pairing
    spacing: 12
    readonly property var catalog: app.session.catalog
    readonly property string gameId: app.session.radio.pairingId
    readonly property var game: catalog.games[gameId]
    readonly property bool protectedAlready: app.session.radio.protectedGame(gameId)
    property bool protect: true
    property string stationId: app.session.radio.recommendedStation(gameId)
    property string scope: "game"

    LabelText {
        width: pairing.width
        text: pairing.game ? pairing.catalog.teams[pairing.game.a]?.name + " vs " + pairing.catalog.teams[pairing.game.b]?.name : "This game is no longer available."
        px: 24
        bold: true
    }
    Row {
        spacing: 12
        Repeater {
            model: pairing.catalog.stationIds
            ActionKey {
                id: station
                required property string modelData
                required property int index
                readonly property bool selected: pairing.stationId === modelData
                objectName: "pairingStation" + index
                width: (pairing.width - 12) / 2
                height: 76
                framed: true
                fill: selected ? "#285d63" : "transparent"
                hint: pairing.catalog.stations[modelData].name
                Accessible.role: Accessible.RadioButton
                Accessible.checked: selected
                onClicked: pairing.stationId = modelData
                Artwork {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    stationId: station.modelData
                    width: 54
                    height: width
                }
                LabelText {
                    x: 78
                    width: parent.width - x - 10
                    height: parent.height
                    text: station.hint
                    color: station.selected ? app.mint : "white"
                    px: 22
                    bold: station.selected
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 17
                }
            }
        }
    }
    LabelText {
        width: pairing.width
        text: "Online programming may differ. The station may not carry this game."
        px: 19
        color: "#c4d5e2"
    }
    LabelText {
        text: "Remember this station for"
        px: 21
        bold: true
    }
    Column {
        spacing: 4
        Repeater {
            model: pairing.game ? 3 : 0
            Row {
                id: choice
                required property int index
                readonly property string key: !index ? pairing.gameId : index === 1 ? pairing.game?.a ?? "" : pairing.game?.b ?? ""
                readonly property string scope: !index ? "game" : key
                readonly property string label: !index ? "This game only" : pairing.catalog.teams[key]?.name ?? ""
                readonly property string saved: (index ? app.session.radio.teamStations : app.session.radio.gameStations)[key] || ""
                readonly property string suffix: !index ? "Game" : "Team" + (index - 1)
                readonly property bool selected: pairing.scope === scope
                ActionKey {
                    objectName: "pairing" + choice.suffix
                    width: pairing.width - (clear.visible ? clear.width : 0)
                    height: 48
                    hint: choice.label
                    fill: choice.selected ? "#207df4d2" : "transparent"
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: choice.selected
                    onClicked: pairing.scope = choice.scope
                    LabelText {
                        x: 12
                        height: parent.height
                        width: parent.width - 24 - savedLabel.width
                        text: (choice.selected ? "◉   " : "○   ") + choice.label
                        color: choice.selected ? app.mint : "white"
                        px: 21
                    }
                    LabelText {
                        id: savedLabel
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        height: parent.height
                        text: pairing.catalog.stations[choice.saved]?.name || ""
                        color: "#c4d5e2"
                        px: 19
                    }
                }
                ActionKey {
                    id: clear
                    visible: !!choice.saved
                    objectName: "pairingClear" + choice.suffix
                    text: "Clear"
                    hint: "Clear saved station for " + choice.label
                    px: 19
                    width: 84
                    onClicked: app.session.radio.clearStationPreference(choice.key, choice.index !== 0)
                }
            }
        }
    }
    Row {
        spacing: 12
        ActionKey {
            objectName: "pairingProtect"
            width: pairing.width - listen.width - 12
            framed: true
            enabled: !pairing.protectedAlready
            Accessible.role: Accessible.CheckBox
            Accessible.checked: pairing.protectedAlready || pairing.protect
            glyph: Accessible.checked ? "hide" : "eye"
            ink: Accessible.checked ? app.mint : "white"
            text: pairing.protectedAlready ? "Game already protected" : "Protect this game from the start  ·  " + (pairing.protect ? "On" : "Off")
            px: 20
            onClicked: pairing.protect = !pairing.protect
        }
        ActionKey {
            id: listen
            objectName: "pairingListen"
            enabled: !!pairing.game && !!pairing.stationId
            opacity: enabled ? 1 : 0.5
            text: "Listen"
            glyph: "play"
            framed: true
            fill: app.mint
            ink: "#10263c"
            width: 162
            onClicked: {
                if (app.session.radio.listen(pairing.gameId, pairing.stationId, pairing.scope, pairing.protectedAlready || pairing.protect))
                    app.overlay = "";
            }
        }
    }
    LabelText {
        width: pairing.width
        text: "Pausing or rewinding also hides this game’s score until you reveal it."
        color: "#c4d5e2"
        px: 19
    }
}

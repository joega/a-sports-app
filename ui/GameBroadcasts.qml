import QtQuick

SportsDialog {
    id: dialog
    readonly property var radio: app.session.radio
    readonly property string gameId: radio.pairingId
    readonly property var game: radio.games[gameId]
    readonly property var choices: radio.available(gameId)
    title: "Listen"
    panelWidth: 720
    panelHeight: body.height + 122
    Column {
        id: body
        width: parent.width
        spacing: 14
        Repeater {
            model: dialog.choices
            ActionKey {
                id: option
                required property var modelData
                readonly property string station: modelData.station
                readonly property string side: modelData.side
                readonly property string team: side === "home" ? dialog.game?.b ?? "" : dialog.game?.a ?? ""
                readonly property string description: (side ? (side === "home" ? "Home" : "Away")
                    + "  ·  " + (app.session.catalog.teams[team]?.name ?? "") + "  ·  " : "") + modelData.reason
                objectName: "broadcast-" + station
                width: body.width
                height: 104
                framed: true
                hint: stationTitle.text + "  ·  " + description
                onClicked: dialog.radio.playBroadcast(dialog.gameId, station)
                Artwork {
                    stationId: option.station
                    width: 64
                    height: width
                    x: 20
                    anchors.verticalCenter: parent.verticalCenter
                }
                Column {
                    x: 102
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 60
                    spacing: 5
                    LabelText {
                        id: stationTitle
                        width: parent.width
                        text: app.session.catalog.stations[option.station]?.name ?? ""
                        px: 25
                        bold: true
                    }
                    LabelText {
                        width: parent.width
                        text: option.description
                        px: 19
                        color: "#c4d5e2"
                    }
                }
                Glyph {
                    anchors.right: parent.right
                    anchors.rightMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: width
                    name: "play"
                    ink: app.mint
                }
            }
        }
        LabelText {
            width: parent.width
            text: dialog.choices.length ? "Online programming may differ from the local broadcast."
                                         : "No matching radio broadcast is available."
            px: 20
            color: "#c4d5e2"
            wrapMode: Text.Wrap
        }
        ActionKey {
            text: "Game radio settings"
            visible: !!dialog.game
            px: 20
            ink: app.mint
            glyph: "settings"
            onClicked: dialog.radio.preferences(dialog.gameId)
        }
    }
}

import QtQuick

// Never display a game's progress here. The same picker works at both
// compact heights and in full Radio, without changing the score calendar.
SportsDialog {
    id: picker
    objectName: "pinnedRadioPicker"
    readonly property var radio: app.session.radio
    readonly property var catalog: app.session.catalog
    readonly property var entries: catalog.scorePins.map(id => radio.pinnedEntry(id)).filter(Boolean)
    title: qsTr("Pinned games · Today")
    compactHeader: app.compact
    panelWidth: app.compact ? 454 : 670
    panelHeight: content.implicitHeight + (app.compact ? 64 : 118)

    Column {
        id: content
        width: parent.width
        spacing: app.compact ? 8 : 14
        LabelText {
            visible: !picker.entries.length
            width: parent.width
            text: qsTr("No broadcasts for today’s pins. Pin a matchup in Scores to find it here.")
            wrapMode: Text.Wrap
            px: app.compact ? 16 : 21
        }
        Repeater {
            model: picker.entries
            Column {
                id: match
                required property var modelData
                readonly property var game: modelData.game
                width: content.width
                spacing: 5
                Row {
                    height: app.compact ? 32 : 42
                    spacing: 8
                    Repeater {
                        model: [match.game.a, match.game.b]
                        TeamMark {
                            required property string modelData
                            width: parent.height
                            height: width
                            teamId: modelData
                            abbreviation: picker.catalog.teams[modelData]?.code ?? ""
                        }
                    }
                    LabelText {
                        height: parent.height
                        width: match.width - parent.height * 2 - 26
                        text: [match.game.a, match.game.b].map(id => picker.catalog.teams[id]?.code || id)
                            .join(qsTr(" at ")) + "   ·   " + picker.catalog.leagueName(match.game.league)
                        px: app.compact ? 17 : 22
                        bold: true
                    }
                }
                Repeater {
                    model: match.modelData.feeds
                    ActionKey {
                        id: option
                        required property var modelData
                        objectName: "pinFeed-" + match.game.id + "-" + modelData.station
                        readonly property bool current: picker.radio.linkedId === match.game.id
                            && app.session.player.stationId === modelData.station
                        framed: true
                        width: match.width
                        height: app.compact ? 58 : 76
                        fill: current ? app.accentFill(0x33) : "#121c3650"
                        hint: [modelData.name, modelData.description, modelData.note].filter(Boolean).join(" · ")
                        onClicked: picker.radio.tunePinned(match.game.id, modelData.station)
                        Artwork {
                            id: artwork
                            x: 10
                            anchors.verticalCenter: parent.verticalCenter
                            stationId: option.modelData.station
                            width: parent.height - 16
                            height: width
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            x: artwork.x + artwork.width + 12
                            width: parent.width - x - 48
                            LabelText {
                                width: parent.width
                                text: option.modelData.name
                                px: app.compact ? 16 : 21
                                bold: true
                            }
                            LabelText {
                                width: parent.width
                                text: option.modelData.description
                                px: app.compact ? 13 : 17
                                color: "#c9daea"
                            }
                        }
                        Glyph {
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            width: 20
                            height: width
                            name: option.current ? "headphones" : "play"
                            ink: app.mint
                        }
                    }
                }
            }
        }
        LabelText {
            visible: picker.entries.length > 0
            text: qsTr("Online programming may differ from the local broadcast.")
            color: "#c9daea"
            width: parent.width
            wrapMode: Text.Wrap
            px: app.compact ? 14 : 17
        }
    }
}

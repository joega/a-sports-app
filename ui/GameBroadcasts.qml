import QtQuick

SportsDialog {
    id: dialog
    readonly property var radio: app.session.radio
    readonly property string gameId: radio.pairingId
    readonly property var game: radio.games[gameId]
    readonly property var report: radio.report(gameId)
    readonly property string alternative: report.feeds.some(feed => feed.failed || feed.issue)
        ? report.feeds.find(feed => !feed.review && !feed.failed)?.station ?? "" : ""
    property string feedbackStation: ""
    onGameIdChanged: feedbackStation = ""
    onReportChanged: {
        if (feedbackStation && !report.feeds.some(row => row.station === feedbackStation && !row.issue))
            feedbackStation = "";
    }
    readonly property string matchup: game ? [radio.catalog.teams[game.a]?.code,
        radio.catalog.teams[game.b]?.code].filter(Boolean).join(" vs ") : ""
    title: matchup ? qsTr("Listen · %1").arg(matchup) : qsTr("Listen")
    panelWidth: 720
    panelHeight: body.height + 122
    Column {
        id: body
        width: parent.width
        spacing: 14
        Repeater {
            model: dialog.report.feeds
            ActionKey {
                id: option
                required property var modelData
                readonly property string station: modelData.station
                readonly property string actionLabel: modelData.failed ? qsTr("Retry %1").arg(modelData.name) : modelData.name
                objectName: "broadcast-" + station
                width: body.width
                height: Math.max(104, info.height + 30)
                framed: true
                fill: station === dialog.alternative ? "#3056cfb7" : "transparent"
                hint: [actionLabel, evidence.text, modelData.description, modelData.note].filter(Boolean).join("\n")
                onClicked: dialog.radio.playBroadcast(dialog.gameId, station)
                Artwork {
                    stationId: option.station
                    width: 64
                    height: width
                    x: 20
                    anchors.verticalCenter: parent.verticalCenter
                }
                Column {
                    id: info
                    x: 102
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 60
                    spacing: 5
                    Row {
                        width: parent.width
                        spacing: 12
                        LabelText {
                            width: parent.width - evidence.width - parent.spacing
                            text: option.actionLabel
                            px: 25
                            bold: true
                        }
                        LabelText {
                            id: evidence
                            anchors.verticalCenter: parent.verticalCenter
                            text: dialog.radio.confidence(option.modelData)
                            color: option.modelData.failed || option.modelData.review ? "#f8dcb1" : app.mint
                            px: 18
                            bold: true
                        }
                    }
                    LabelText {
                        width: parent.width
                        text: option.modelData.description
                        wrapMode: Text.Wrap
                        px: 19
                        color: "#c4d5e2"
                    }
                    LabelText {
                        width: parent.width
                        visible: text.length > 0
                        text: option.modelData.note
                        wrapMode: Text.Wrap
                        px: 18
                        color: "#f8dcb1"
                    }
                    BroadcastFeedback {
                        width: parent.width
                        gameId: dialog.gameId
                        expanded: dialog.feedbackStation === feed.station
                        onEdit: station => dialog.feedbackStation = station
                        feed: option.modelData
                    }
                    ActionKey {
                        objectName: "check-broadcast-" + option.station
                        visible: option.modelData.failed
                        text: qsTr("Check again")
                        framed: true
                        px: 18
                        ink: app.mint
                        onClicked: app.stationHealth.check(option.station)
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
            text: [dialog.report.missing, dialog.report.feeds.length
                   ? "Online programming may differ from the local broadcast."
                   : "No matching radio broadcast is available."].filter(Boolean).join("\n")
            px: 20
            color: "#c4d5e2"
            wrapMode: Text.Wrap
        }
        ActionKey {
            objectName: "broadcastSettings"
            text: "Game radio settings"
            visible: !!dialog.game
            px: 20
            ink: app.mint
            glyph: "settings"
            onClicked: dialog.radio.preferences(dialog.gameId)
        }
    }
}

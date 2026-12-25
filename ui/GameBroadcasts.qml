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
    panelWidth: 760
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
                readonly property string teamId: modelData.side === "home" ? (dialog.game?.b ?? "")
                    : modelData.side === "away" ? (dialog.game?.a ?? "") : ""
                readonly property string side: modelData.side === "home" ? qsTr("Home")
                    : modelData.side === "away" ? qsTr("Away") : modelData.side === "national" ? qsTr("National") : ""
                readonly property string contextLabel: modelData.reason === "Team radio" ? qsTr("Unconfirmed")
                    : modelData.reason === "UK radio slot" ? qsTr("UK time slot · unconfirmed")
                    : modelData.reason === "Saved for team" || modelData.reason === "Saved for this game"
                        ? qsTr("Saved choice") : ""
                objectName: "broadcast-" + station
                width: body.width
                height: info.height + 28
                framed: true
                fill: station === dialog.alternative ? app.design.selected : app.highContrast ? app.design.surface : "#152e48"
                hint: [action.text + " " + modelData.name, modelData.description, modelData.note].filter(Boolean).join("\n")
                onClicked: dialog.radio.playBroadcast(dialog.gameId, station)
                Keys.onPressed: event => {
                    if (activeFocus && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                        event.accepted = true;
                        clicked();
                    }
                }

                Column {
                    id: info
                    x: 20
                    y: 16
                    width: parent.width - 2 * x
                    spacing: 8
                    Item {
                        width: parent.width
                        height: Math.max(68, identity.height)
                        TeamMark {
                            visible: !!teamId
                            teamId: option.teamId
                            width: 64
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Artwork {
                            visible: !option.teamId
                            stationId: option.station
                            width: 64
                            height: width
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Column {
                            id: identity
                            x: 80
                            width: listen.x - x - 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3
                            LabelText {
                                width: parent.width
                                text: option.modelData.name
                                px: 26
                                bold: true
                                wrapMode: Text.Wrap
                            }
                            LabelText {
                                objectName: "broadcastSide-" + option.station
                                width: parent.width
                                text: [option.side, dialog.radio.catalog.teams[option.teamId]?.name,
                                       option.contextLabel].filter(Boolean).join(" · ")
                                color: app.design.muted
                                px: 18
                                wrapMode: Text.Wrap
                            }
                        }
                        // The entire card is one Listen target and one tab stop.
                        Rectangle {
                            id: listen
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: contents.width + 36
                            height: 48
                            radius: height / 2
                            antialiasing: true
                            color: app.mint
                            Row {
                                id: contents
                                anchors.centerIn: parent
                                spacing: 8
                                Glyph {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 20
                                    height: width
                                    name: "play"
                                    ink: app.design.ink
                                }
                                LabelText {
                                    id: action
                                    objectName: "broadcastAction-" + option.station
                                    text: option.modelData.failed ? qsTr("Retry") : qsTr("Listen")
                                    px: 20
                                    bold: true
                                    color: app.design.ink
                                }
                            }
                        }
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

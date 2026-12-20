import QtQuick
import QtQuick.Controls.Basic

SportsDialog {
    id: detail
    readonly property var catalog: app.session.catalog
    property string gameId
    Component.onCompleted: gameId = app.previewId
    readonly property var game: app.session.radio.rows[gameId] ?? catalog.empty
    readonly property bool protectedScore: !game.id || !!game.masked
    readonly property var teams: [game.a, game.b]
    readonly property bool showOdds: app.profile?.settings.showOdds ?? false
    function code(side) {
        return catalog.teams[side === "away" ? game.a : game.b]?.code ?? "";
    }
    title: game.id ? catalog.leagueName(game.league) + "   ·   " + game.detail : "Game no longer on this slate"
    panelHeight: Math.min(900, content.height + 136)
    Flickable {
        anchors.fill: parent
        contentHeight: content.height
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: ScrollBar {}
        Column {
            id: content
            width: parent.width - 14
            spacing: 19
            Item {
                width: parent.width
                height: 168
                visible: !!detail.game.id
                LabelText {
                    objectName: "detailScore"
                    anchors.centerIn: parent
                    text: detail.game.score || "vs"
                    px: 53
                    bold: true
                }
                Repeater {
                    model: detail.teams
                    ActionKey {
                        id: team
                        required property int index
                        required property string modelData
                        objectName: "teamSchedule-" + modelData
                        width: parent.width * 0.35
                        height: parent.height
                        x: index ? parent.width - width : 0
                        hint: "View " + name.text + " schedule"
                        onClicked: {
                            app.previewId = modelData;
                            app.overlay = "Schedule";
                        }
                        TeamMark {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 86
                            height: width
                            teamId: team.modelData
                        }
                        LabelText {
                            id: name
                            y: 94
                            width: parent.width
                            text: detail.catalog.teams[team.modelData]?.name ?? ""
                            bold: true
                            horizontalAlignment: Text.AlignHCenter
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 16
                        }
                        LabelText {
                            y: 130
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Team schedule  ›"
                            color: app.mint
                            px: 19
                        }
                    }
                }
            }
            LabelText {
                visible: !!detail.game.id
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: [detail.game.venue, detail.game.tv, detail.catalog.status(detail.game.league.toLowerCase(), false)].filter(Boolean).join("    ·    ")
                px: 20
                color: detail.game.stale ? "#ffcf9a" : "#cad9ea"
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: !!detail.game.id
                spacing: 14
                ActionKey {
                    objectName: "detailProtection"
                    framed: true
                    text: detail.protectedScore ? "Reveal score" : "Hide score"
                    onClicked: app.session.radio.toggleScore(detail.gameId)
                }
                ActionKey {
                    visible: !detail.protectedScore
                    objectName: "toggleOdds"
                    text: detail.showOdds ? "Odds on" : "Odds off"
                    ink: detail.showOdds ? app.mint : "white"
                    framed: true
                    onClicked: detail.catalog.save({showOdds: !detail.showOdds})
                }
                ActionKey {
                    visible: app.dvr.available
                    objectName: "recordGame"
                    text: "Record game"
                    framed: true
                    dot: true
                    onClicked: app.dvr.openRecord("once", "", detail.gameId)
                }
                ActionKey {
                    text: "Feature game"
                    framed: true
                    onClicked: app.chooseGame(detail.gameId)
                }
            }
            Loader {
                width: parent.width
                active: !detail.protectedScore
                sourceComponent: Column {
                    spacing: 14
                    readonly property var lines: detail.game.lines
                    readonly property var stats: detail.game.stats
                    readonly property var situation: detail.game.situation
                    readonly property var odds: detail.showOdds ? detail.game.odds : null
                    LabelText {
                        objectName: "oddsLine"
                        visible: detail.showOdds
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        px: 21
                        text: parent.odds ? [parent.odds.provider, parent.odds.details,
                            parent.odds.overUnder != null ? "O/U " + parent.odds.overUnder : ""].filter(Boolean).join("   ·   ") : "Odds unavailable"
                    }
                    LabelText {
                        visible: !!parent.situation
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: {
                            const s = parent.situation;
                            if (!s)
                                return "";
                            const bases = [s.onFirst && "1st", s.onSecond && "2nd", s.onThird && "3rd"].filter(Boolean);
                            return s.balls + " balls   ·   " + s.strikes + " strikes   ·   " + s.outs + " outs   ·   "
                                + (bases.length ? "On " + bases.join(", ") : "Bases empty") + (s.lastPlay ? "\n" + s.lastPlay : "");
                        }
                        px: 21
                    }
                    Rectangle {
                        id: innings
                        objectName: "lineScore"
                        readonly property var lines: parent.lines
                        visible: !!lines
                        width: parent.width
                        height: 132
                        radius: 14
                        color: "#17ffffff"
                        Column {
                            anchors.centerIn: parent
                            Repeater {
                                model: innings.lines ? ["", "away", "home"] : []
                                Row {
                                    id: line
                                    required property string modelData
                                    LabelText {
                                        width: 120
                                        height: 40
                                        text: line.modelData ? detail.code(line.modelData) :
                                            ({"MLB":"Inning", "NBA":"Quarter", "NFL":"Quarter", "COLLEGE-FOOTBALL":"Quarter",
                                                "MENS-COLLEGE-BASKETBALL":"Half"})[detail.game.league] || "Period"
                                        color: line.modelData ? "white" : app.mint
                                        px: 21
                                        bold: true
                                    }
                                    Repeater {
                                        model: innings.lines?.away ?? []
                                        LabelText {
                                            required property var modelData
                                            width: (innings.width - 160) / Math.max(1, innings.lines?.away.length ?? 0)
                                            height: 40
                                            text: line.modelData ? innings.lines?.[line.modelData]?.find(e => e.period === modelData.period)?.value ?? "–" : modelData.period
                                            horizontalAlignment: Text.AlignHCenter
                                            color: line.modelData ? "white" : app.mint
                                            px: 21
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Repeater {
                        model: parent.stats?.away ?? []
                        Row {
                            id: stat
                            required property var modelData
                            required property int index
                            width: parent.width
                            Repeater {
                                model: [stat.modelData.value, stat.modelData.label, detail.game.stats?.home[stat.index]?.value ?? "–"]
                                LabelText {
                                    required property var modelData
                                    required property int index
                                    objectName: "stat-" + stat.modelData.key + "-" + index
                                    width: parent.width / 3
                                    text: modelData
                                    horizontalAlignment: Text.AlignHCenter
                                    color: index === 1 ? "#bdcee3" : "white"
                                    px: 21
                                }
                            }
                        }
                    }
                    Repeater {
                        model: (detail.game.goals?.goals ?? []).concat(detail.game.leaders ?? [])
                        LabelText {
                            required property var modelData
                            width: parent.width
                            wrapMode: Text.Wrap
                            px: 21
                            text: detail.code(modelData.side) + "   ·   " + (modelData.scorer ?
                                [modelData.periodLabel, modelData.time, modelData.scorer].join("   ") :
                                modelData.name + "   ·   " + modelData.value + " " + modelData.key)
                        }
                    }
                    LabelText {
                        visible: !!detail.game.goals?.shootoutWinner
                        text: "Shootout winner   ·   " + detail.code(detail.game.goals?.shootoutWinner)
                        px: 21
                    }
                }
            }
        }
    }
}

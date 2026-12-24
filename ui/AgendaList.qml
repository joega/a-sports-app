import QtQuick
import "../scores/model/GameTime.js" as GameTime
import QtQuick.Controls.Basic
import "../scores/model/DateModel.js" as Dates

ListView {
    id: list
    required property var games
    required property var context
    required property var table
    property string team: ""
    property bool singleDay: false
    property var restore: null
    readonly property var catalog: app.session.catalog
    readonly property int stride: 86

    // Keep the selected game at the same screen position even if a refresh
    // has inserted another game before it or the window has been resized.
    function restoreRow() {
        if (!restore)
            return;
        const index = games.findIndex(g => g.id === restore.gameId);
        if (index < 0)
            return;
        currentIndex = index;
        positionViewAtIndex(index, ListView.Contain);
        contentY = originY + Math.max(0, Math.min(contentHeight - height,
            index * stride - restore.offset));
        const details = restore.details;
        restore = null;
        if (details)
            currentItem?.focusDetails();
        else
            currentItem?.forceActiveFocus(Qt.TabFocusReason);
    }
    onGamesChanged: Qt.callLater(restoreRow)
    onRestoreChanged: Qt.callLater(restoreRow)
    function open(index, details = false) {
        const game = games[index];
        if (!game || app.session.radio.standingsHidden(game.id.split(":")[0]))
            return;
        const origin = Object.assign({}, context, {details,
            gameId: game.id, date: game.dateKey.replace(/-/g, ""), offset: index * stride - (contentY - originY)
        });
        if (details)
            app.showAgendaDetails(game, origin, {stale: table.stale, partial: table.partial, updated: table.lastSuccessAt});
        else
            app.openAgendaGame(game, origin);
    }
    function focusRow(index) {
        currentIndex = Math.max(0, Math.min(count - 1, index));
        positionViewAtIndex(currentIndex, ListView.Contain);
        currentItem?.forceActiveFocus(Qt.TabFocusReason);
    }

    model: games
    clip: true
    spacing: 6
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar {}
    delegate: ActionKey {
        id: row
        required property var modelData
        required property int index
        readonly property var game: modelData
        readonly property bool away: game.awayTeam.id === list.team
        readonly property var opponent: away ? game.homeTeam : game.awayTeam
        readonly property string broadcasts: list.team ? (game.broadcasts ?? []).join(", ") : ""
        readonly property bool live: ["live", "intermission"].includes(game.status)
        readonly property string league: list.catalog.leagueName(game.id.split(":")[0])
        readonly property string result: {
            if ((live || game.status === "final") && Number.isFinite(game.awayScore) && Number.isFinite(game.homeScore)) {
                const reverse = list.team && !away;
                return (live ? qsTr("Live") : qsTr("Final")) + "   " +
                    (reverse ? game.homeScore + " – " + game.awayScore : game.awayScore + " – " + game.homeScore);
            }
            if (game.status === "scheduled")
                return (game.timeKnown && GameTime.format(game.startTime)) || qsTr("Time TBD");
            const status = game.statusDetail || game.status || qsTr("Pending");
            return status.charAt(0).toUpperCase() + status.slice(1);
        }
        function name(side) {
            return list.catalog.teams[side.id]?.name || side.name || side.abbreviation || side.id;
        }
        function focusDetails() { detailsButton.forceActiveFocus(Qt.TabFocusReason); }
        objectName: "scheduleGame-" + game.id
        width: list.width - 14
        height: list.stride - list.spacing
        fill: activeFocus ? app.accentFill(0x28) : index % 2 ? "#0affffff" : "#14ffffff"
        hint: [Dates.shortDateLabel(game.dateKey), league, name(game.awayTeam), qsTr("at"), name(game.homeTeam), result, broadcasts].filter(Boolean).join(" ")
        onClicked: list.open(index)
        Keys.onUpPressed: list.focusRow(index - 1)
        Keys.onDownPressed: list.focusRow(index + 1)
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
                list.focusRow(event.key === Qt.Key_Home ? 0 : list.count - 1);
                event.accepted = true;
            }
        }
        Keys.onReturnPressed: list.open(index)
        Keys.onEnterPressed: list.open(index)
        LabelText {
            x: 18
            height: parent.height
            width: list.singleDay ? 83 : 140
            text: list.singleDay ? row.league : Dates.shortDateLabel(row.game.dateKey)
                + (list.team ? "" : "\n" + row.league)
            color: "#ccdeef"
            px: list.singleDay ? 17 : 20
            bold: true
        }
        Item {
            x: list.singleDay ? 106 : 169
            width: resultLabel.x - x - 10
            height: parent.height
            Repeater {
                model: list.team ? [row.opponent] : [row.game.awayTeam, row.game.homeTeam]
                Item {
                    id: side
                    required property int index
                    required property var modelData
                    width: parent.width
                    height: list.team ? parent.height : 36
                    y: list.team ? 0 : 4 + index * height
                    TeamMark {
                        teamId: side.modelData.id
                        abbreviation: side.modelData.abbreviation || ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: list.team ? 48 : 33
                        height: width
                    }
                    LabelText {
                        x: list.team ? 65 : 43
                        width: parent.width - x
                        height: parent.height - networks.height
                        text: (list.team ? row.away ? qsTr("at ") : qsTr("vs ") : "") + row.name(side.modelData)
                        px: list.team ? 23 : 20
                        bold: list.catalog.favoriteTeams.includes(side.modelData.id)
                    }
                    LabelText {
                        id: networks
                        objectName: "teamBroadcasts-" + row.game.id
                        anchors.bottom: parent.bottom
                        x: 65
                        width: parent.width - x
                        height: text ? 31 : 0
                        text: row.broadcasts
                        color: "#c6d9ec"
                        px: 17
                    }
                }
            }
        }
        LabelText {
            id: resultLabel
            objectName: "result-" + row.game.id
            anchors.right: parent.right
            anchors.rightMargin: 122
            horizontalAlignment: Text.AlignRight
            height: parent.height
            width: list.singleDay ? 136 : 220
            text: row.result
            color: row.live ? app.mint : "white"
            px: list.singleDay ? 19 : 22
            bold: true
        }
        ActionKey {
            id: detailsButton
            objectName: "agendaDetails-" + row.game.id
            anchors.right: parent.right
            anchors.rightMargin: 6
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Details")
            ink: app.mint
            px: 18
            width: 86
            fill: "#16ffffff"
            onClicked: list.open(row.index, true)
            Keys.onReturnPressed: list.open(row.index, true)
            Keys.onEnterPressed: list.open(row.index, true)
        }
        Glyph {
            name: "right"
            ink: "#a5bfd7"
            width: 19
            height: width
            anchors.right: parent.right
            anchors.rightMargin: 98
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}

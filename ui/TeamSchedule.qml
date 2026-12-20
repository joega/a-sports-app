import QtQuick
import QtQuick.Controls.Basic

SportsDialog {
    id: page
    readonly property var catalog: app.session.catalog
    readonly property var service: catalog.source.schedule
    readonly property string team: app.previewId
    readonly property bool hidden: app.session.radio.standingsHidden(team.split(":")[0])
    readonly property var table: hidden ? null : service.table(team)
    property bool recent: false
    readonly property var games: {
        const all = table?.games ?? [];
        const results = all.filter(game => (game.status === "final" ||
            game.dateKey < service.today) === recent);
        return recent ? results.reverse() : results;
    }
    function dateLabel(key) {
        return Qt.formatDate(catalog.dateFor(key.replace(/-/g, "")), "ddd, MMM d");
    }
    function load() {
        if (hidden)
            service.cancel();
        else
            service.load(team);
    }
    title: (catalog.teams[team]?.name ?? team) + "   ·   Schedule"
    Component.onCompleted: Qt.callLater(load)
    Component.onDestruction: service?.cancel()
    onHiddenChanged: Qt.callLater(load)
    Connections {
        target: page.service
        function onTodayChanged() { Qt.callLater(page.load); }
    }
    Row {
        spacing: 12
        visible: !page.hidden
        ActionKey {
            framed: true
            text: "Upcoming & live"
            objectName: "upcomingGames"
            ink: page.recent ? "white" : app.mint
            onClicked: page.recent = false
        }
        ActionKey {
            framed: true
            text: "Recent results"
            objectName: "recentGames"
            ink: page.recent ? app.mint : "white"
            onClicked: page.recent = true
        }
        ActionKey {
            glyph: "refresh"
            text: "Refresh"
            enabled: !!page.table?.canRefresh
            opacity: enabled ? 1 : 0.45
            onClicked: page.service.load(page.team, true)
        }
    }
    LabelText {
        objectName: "scheduleStatus"
        width: parent.width
        y: 65
        text: page.hidden ? "Schedule hidden to protect scores in this league." :
            [page.table?.message, page.table?.lastSuccessAt ? "Updated " +
                Qt.formatDateTime(new Date(page.table.lastSuccessAt), "MMM d h:mm AP") : ""].filter(Boolean).join("   ·   ")
        color: page.table?.stale || page.table?.partial ? "#ffcf9a" : "#d5e6f7"
        px: 20
        wrapMode: Text.Wrap
    }
    LabelText {
        visible: !!page.table
        y: 126
        text: page.table ? page.dateLabel(page.table.startDate) + "  –  " + page.dateLabel(page.table.endDate)
            + "     ·     Select a game to open that day’s scores" : ""
        px: 20
        color: "#bed4e9"
    }
    LabelText {
        visible: !page.hidden && !!page.table?.hasData && !page.games.length
        anchors.centerIn: parent
        text: page.recent ? "No recent results in this schedule" : "No upcoming games in this schedule"
    }
    ListView {
        id: list
        y: 178
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: page.games
        delegate: ActionKey {
            id: row
            required property var modelData
            required property int index
            readonly property bool away: modelData.awayTeam.id === page.team
            readonly property var opponent: away ? modelData.homeTeam : modelData.awayTeam
            readonly property string result: {
                const g = modelData;
                if (["live", "intermission", "final"].includes(g.status) && Number.isFinite(g.awayScore) && Number.isFinite(g.homeScore))
                    return (g.status === "final" ? "Final" : "Live") + "   " +
                        (away ? g.awayScore + " – " + g.homeScore : g.homeScore + " – " + g.awayScore);
                if (g.status === "scheduled")
                    return g.timeKnown ? Qt.formatTime(new Date(g.startTime), "h:mm AP") : "Time TBD";
                return g.statusDetail || g.status || "Pending";
            }
            objectName: "scheduleGame-" + modelData.id
            width: list.width - 15
            height: 76
            fill: index % 2 ? "transparent" : "#14ffffff"
            hint: date.text + " " + matchup.text + " " + result
            onClicked: {
                page.catalog.selectDate(modelData.dateKey.replace(/-/g, ""));
                app.navigate(1);
            }
            LabelText {
                id: date
                x: 15
                height: parent.height
                text: page.dateLabel(row.modelData.dateKey)
                px: 21
            }
            TeamMark {
                teamId: row.opponent.id
                abbreviation: row.opponent.abbreviation ?? ""
                anchors.verticalCenter: parent.verticalCenter
                x: 195
                width: 45
                height: width
            }
            LabelText {
                id: matchup
                x: 255
                width: 370
                height: parent.height
                text: (row.away ? "at " : "vs ") + (page.catalog.teams[row.opponent.id]?.name ?? row.opponent.name ?? row.opponent.id)
                px: 22
            }
            LabelText {
                objectName: "result-" + row.modelData.id
                anchors.right: parent.right
                anchors.rightMargin: 16
                horizontalAlignment: Text.AlignRight
                height: parent.height
                width: 230
                text: row.result
                px: 22
                bold: true
            }
        }
    }
}

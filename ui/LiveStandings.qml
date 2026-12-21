import QtQuick
import QtQuick.Controls.Basic
import "StandingsRows.js" as Rows
import "StandingsPresentation.js" as Presentation

GlassCard {
    id: page
    readonly property var catalog: app.session.catalog
    readonly property var service: catalog.source.standings
    readonly property var leagues: service.leagues
    property string selection: ""
    readonly property string league: leagues.includes(selection) ? selection : leagues[0] ?? ""
    readonly property bool hidden: app.session.radio.standingsHidden(league)
    readonly property var table: league && !hidden ? service.table(league) : null
    readonly property var columns: Presentation.columnsForLeague(league)
    readonly property var rows: table?.groups.length ? Rows.flatten({groups: table.groups}, []) : []
    function load() {
        service.release(page);
        if (league && !hidden)
            service.load(league, false, page);
    }
    Component.onCompleted: Qt.callLater(load)
    Component.onDestruction: service?.release(page)
    onLeagueChanged: Qt.callLater(load)
    onHiddenChanged: Qt.callLater(load)
    Row {
        x: 24
        y: 18
        spacing: 13
        Repeater {
            model: page.leagues
            ActionKey {
                required property string modelData
                objectName: "standings-" + modelData
                readonly property bool selected: modelData === page.league
                width: implicitWidth + 22
                fill: selected ? "#343ab49e" : "transparent"
                Accessible.role: Accessible.RadioButton
                Accessible.checked: selected
                text: page.catalog.leagueName(modelData)
                ink: selected ? app.mint : "#ebf3ff"
                onClicked: page.selection = modelData
            }
        }
    }
    ActionKey {
        anchors.right: parent.right
        anchors.rightMargin: 26
        y: 18
        text: "Leagues"
        glyph: "heart"
        onClicked: app.overlay = "Following"
    }
    LabelText {
        objectName: "standingsStatus"
        x: 32
        y: 75
        width: parent.width - 225
        height: 54
        px: 21
        color: page.table?.stale ? "#ffcf9a" : "#e4efff"
        text: !page.league ? "Enable NHL, MLB, NBA, NFL, Premier League or MLS to see standings."
            : page.hidden ? "Standings hidden to protect scores in this league."
            : [page.table?.message, page.table?.lastSuccessAt ? "Updated " +
                Qt.formatDateTime(new Date(page.table.lastSuccessAt), "MMM d h:mm AP") : "",
                page.table?.hasData ? "Select a team for results and upcoming games" : ""].filter(Boolean).join("   ·   ")
    }
    ActionKey {
        anchors.right: parent.right
        anchors.rightMargin: 26
        y: 76
        text: "Refresh"
        glyph: "refresh"
        px: 20
        visible: !!page.table
        enabled: !!page.table?.canRefresh
        opacity: enabled ? 1 : 0.5
        onClicked: page.service.load(page.league, true, page)
    }
    ListView {
        id: list
        x: 24
        y: 139
        width: parent.width - 48
        height: parent.height - y - 18
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: page.rows
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property var standing: modelData.standing
            readonly property var team: standing?.team
            readonly property bool favorite: !!team && page.catalog.favoriteTeams.includes(team.id)
            width: list.width - 14
            height: standing ? 70 : 53
            radius: 10
            color: !standing ? "#730e283f" : favorite ? "#247df4d2" : index % 2 ? "#12ffffff" : "transparent"
            LabelText {
                x: 20
                height: parent.height
                visible: !row.standing
                text: row.modelData.label ?? ""
                bold: true
                px: 22
            }
            ActionKey {
                height: parent.height
                width: parent.width - 80
                visible: !!row.team
                objectName: "standing-" + row.team?.id
                hint: "View schedule for " + teamName.text
                onClicked: {
                    app.previewId = row.team.id;
                    app.overlay = "Schedule";
                }
                LabelText {
                    width: 74
                    height: parent.height
                    horizontalAlignment: Text.AlignHCenter
                    text: row.standing?.rank ?? "–"
                    color: "#cbdcea"
                }
                TeamMark {
                    x: 80
                    anchors.verticalCenter: parent.verticalCenter
                    width: 50
                    height: width
                    teamId: row.team?.id ?? ""
                    abbreviation: row.team?.abbreviation ?? ""
                }
                LabelText {
                    id: teamName
                    x: 150
                    width: parent.width - x - metrics.width
                    height: parent.height
                    text: page.catalog.teams[row.team?.id]?.name ?? row.team?.name ?? row.team?.abbreviation ?? ""
                    bold: row.favorite
                }
            }
            Row {
                id: metrics
                x: parent.width - width - 80
                height: parent.height
                Repeater {
                    model: page.columns
                    LabelText {
                        required property var modelData
                        width: 105
                        height: parent.height
                        text: row.standing ? Presentation.metricValue(row.standing, modelData.key) : modelData.label
                        horizontalAlignment: Text.AlignHCenter
                        color: !row.standing ? app.mint : "white"
                        px: row.standing ? 24 : 20
                        bold: !row.standing || modelData.key === "points"
                    }
                }
            }
            ActionKey {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                visible: !!row.team
                glyph: row.favorite ? "heart" : "outline"
                ink: row.favorite ? app.mint : "#cfdeeb"
                hint: "Toggle favorite for " + teamName.text
                onClicked: page.catalog.favorite(row.team.id)
            }
        }
    }
}

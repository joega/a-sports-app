import QtQuick
import QtQuick.Controls.Basic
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
    readonly property bool narrow: width < 1100
    readonly property real metricWidth: Math.min(105, width * 0.078)
    // A named role lets ListView pin each division while the rows scroll.
    property bool favoritesOnly: false
    readonly property var groups: {
        const all = table?.groups ?? [];
        return favoritesOnly ? all.map(group => ({
            label: group.label, rows: group.rows.filter(row => catalog.favoriteTeams.includes(row.team.id))
        })) : all;
    }
    ListModel { id: standings }
    function populate() {
        standings.clear();
        groups.forEach((group, g) => group.rows.forEach((row, r) => {
            if (row.team)
                standings.append({groupName: group.label || "Standings", groupIndex: g, rowIndex: r});
        }));
    }
    onGroupsChanged: populate()
    Connections {
        target: app
        function onLeavingPage() {
            app.pageState.standings = app.saveView(list, null, {league: page.league, favorites: page.favoritesOnly});
        }
    }
    Component.onCompleted: {
        const state = app.pageState.standings;
        if (state) {
            selection = state.league;
            favoritesOnly = state.favorites;
        }
        populate();
        Qt.callLater(load);
        if (state && state.league === league)
            Qt.callLater(restoreStandings);
    }
    function restoreStandings() {
        app.restoreView(list, null, app.pageState.standings);
    }
    function load() {
        service.release(page);
        if (league && !hidden)
            service.load(league, false, page);
    }
    Component.onDestruction: service?.release(page)
    onLeagueChanged: Qt.callLater(load)
    onHiddenChanged: Qt.callLater(load)
    Row {
        x: 24
        y: 10
        spacing: page.narrow ? 4 : 13
        Repeater {
            model: page.leagues
            ActionKey {
                required property string modelData
                objectName: "standings-" + modelData
                readonly property bool selected: modelData === page.league
                px: page.narrow ? 19 : 22
                width: implicitWidth + (page.narrow ? 8 : 22)
                highlighted: selected
                Accessible.role: Accessible.RadioButton
                Accessible.checked: selected
                text: page.catalog.leagueName(modelData)
                emphatic: selected
                onClicked: page.selection = modelData
            }
        }
    }
    ActionKey {
        anchors.right: parent.right
        anchors.rightMargin: 26
        y: 10
        px: 19
        text: "Leagues"
        glyph: "heart"
        onClicked: app.overlay = "Following"
    }
    ActionKey {
        id: providers
        objectName: "openProviders"
        visible: !recovery.visible || !recovery.opensProviders
        x: 24
        y: 62
        text: "Providers"
        hint: "Provider status"
        px: 18
        onClicked: app.overlay = "Providers"
    }
    ActionKey {
        id: filter
        objectName: "standingFavorites"
        x: providers.x + providers.width + 12
        y: 62
        visible: !!page.table?.hasData
        text: qsTr("Favorites")
        glyph: page.favoritesOnly ? "heart" : "outline"
        checkable: true
        checked: page.favoritesOnly
        ink: checked ? app.mint : "white"
        px: 18
        onClicked: page.favoritesOnly = checked
    }
    LabelText {
        id: status
        objectName: "standingsStatus"
        readonly property bool empty: !standings.count && !page.hidden && !!text
        x: empty ? 32 : filter.x + (filter.visible ? filter.width + 16 : 0)
        y: empty ? Math.max(120, (page.height - height) / 2) : 62
        width: empty ? page.width - 64 : Math.max(0, updated.x - x - 16)
        height: empty ? 76 : 48
        wrapMode: empty ? Text.Wrap : Text.NoWrap
        horizontalAlignment: empty ? Text.AlignHCenter : Text.AlignLeft
        px: empty ? app.design.section : 19
        color: page.table?.stale ? "#ffcf9a" : "#e4efff"
        text: !page.league ? "Enable NHL, MLB, NBA, NFL, Premier League or MLS to see standings."
            : page.hidden ? "Standings hidden to protect scores in this league."
            : page.favoritesOnly && page.table?.hasData && !standings.count
                ? qsTr("No favorites in this table.") : page.table?.message ?? ""
    }
    LabelText {
        id: updated
        anchors.right: refresh.left
        anchors.rightMargin: 14
        y: 62
        height: 48
        px: 18
        color: "#d5e6f7"
        text: page.table?.lastSuccessAt ? "Updated " +
            Qt.formatDateTime(new Date(page.table.lastSuccessAt), "MMM d h:mm AP") : ""
    }
    ActionKey {
        anchors.right: parent.right
        anchors.rightMargin: 26
        id: refresh
        y: 62
        text: "Refresh"
        glyph: "refresh"
        px: 20
        visible: !!page.table?.hasData
        enabled: !!page.table?.canRefresh
        opacity: enabled ? 1 : 0.5
        onClicked: page.service.load(page.league, true, page)
    }
    ActionKey {
        id: recovery
        objectName: "standingsRecovery"
        readonly property bool opensProviders: !!page.league && !(page.favoritesOnly && page.table?.hasData)
            && !page.table?.canRefresh
        visible: status.empty && y + height < page.height && !page.hidden && !page.table?.loading
        anchors.horizontalCenter: parent.horizontalCenter
        y: status.y + status.height + 4
        framed: true
        fill: app.mint
        ink: app.design.ink
        px: app.design.body
        text: !page.league ? qsTr("Choose leagues") : page.favoritesOnly && page.table?.hasData
            ? qsTr("Show all teams") : page.table?.canRefresh ? qsTr("Try again") : qsTr("Check providers")
        onClicked: {
            if (!page.league)
                app.overlay = "Following";
            else if (page.favoritesOnly && page.table?.hasData)
                page.favoritesOnly = false;
            else if (page.table?.canRefresh)
                page.service.load(page.league, true, page);
            else
                app.overlay = "Providers";
        }
    }
    ListView {
        id: list
        visible: count > 0
        x: 24
        y: 118
        width: parent.width - 48
        height: parent.height - y - 18
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: standings
        section.property: "groupName"
        section.labelPositioning: ViewSection.InlineLabels | ViewSection.CurrentLabelAtStart
        section.delegate: Rectangle {
            required property string section
            width: list.width - 14
            height: 48
            radius: 8
            color: app.design.dialog
            LabelText {
                x: 20
                width: headings.x - x - 8
                height: parent.height
                text: parent.section
                bold: true
                px: 21
            }
            Row {
                id: headings
                x: parent.width - width - 64
                height: parent.height
                Repeater {
                    model: page.columns
                    LabelText {
                        required property var modelData
                        width: page.metricWidth
                        height: parent.height
                        text: modelData.label
                        horizontalAlignment: Text.AlignHCenter
                        color: app.mint
                        px: 19
                        bold: true
                    }
                }
            }
        }
        delegate: Rectangle {
            id: row
            required property int groupIndex
            required property int rowIndex
            readonly property var standing: page.groups[groupIndex]?.rows[rowIndex]
            readonly property var team: standing?.team
            readonly property string context: Presentation.context(standing)
            readonly property bool favorite: !!team && page.catalog.favoriteTeams.includes(team.id)
            width: list.width - 14
            height: page.narrow ? 58 : 66
            radius: 10
            color: favorite ? app.design.selected : rowIndex % 2 ? "#0dffffff" : "transparent"
            ActionKey {
                height: parent.height
                width: metrics.x
                visible: !!row.team
                objectName: "standing-" + row.team?.id
                hint: [qsTr("Open %1 team page").arg(teamName.text), row.context].filter(Boolean).join(" · ")
                onClicked: app.openTeam(row.team.id)
                LabelText {
                    width: 60
                    height: parent.height
                    horizontalAlignment: Text.AlignHCenter
                    text: row.standing?.rank ?? "–"
                    color: "#cbdcea"
                }
                TeamMark {
                    x: 62
                    anchors.verticalCenter: parent.verticalCenter
                    width: page.narrow ? 40 : 50
                    height: width
                    teamId: row.team?.id ?? ""
                    abbreviation: row.team?.abbreviation ?? ""
                }
                LabelText {
                    id: teamName
                    x: page.narrow ? 114 : 128
                    width: parent.width - x - 42
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 18
                    height: parent.height - contextLabel.height
                    text: page.catalog.teams[row.team?.id]?.name ?? row.team?.name ?? row.team?.abbreviation ?? ""
                    bold: row.favorite
                }
                LabelText {
                    id: contextLabel
                    x: teamName.x
                    width: parent.width - x - 6
                    height: text ? 24 : 0
                    anchors.bottom: parent.bottom
                    text: row.context
                    color: "#c6d9ec"
                    px: 16
                }
                Glyph {
                    name: "right"
                    ink: app.mint
                    width: 18
                    height: width
                    x: teamName.x + Math.min(teamName.contentWidth, teamName.width) + 8
                    anchors.verticalCenter: teamName.verticalCenter
                }
            }
            Row {
                id: metrics
                x: parent.width - width - 64
                height: parent.height
                Repeater {
                    model: page.columns
                    LabelText {
                        required property var modelData
                        width: page.metricWidth
                        height: parent.height
                        text: row.standing ? Presentation.metricValue(row.standing, modelData.key) : ""
                        horizontalAlignment: Text.AlignHCenter
                        px: page.narrow ? 21 : 24
                        bold: modelData.key === "points"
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

import QtQuick
import QtQuick.Controls.Basic
import "StandingsPresentation.js" as Presentation

Item {
    id: page
    readonly property var catalog: app.session.catalog
    readonly property var service: catalog.source.standings
    readonly property var leagues: service.leagues
    property string selection: ""
    readonly property string league: leagues.includes(selection) ? selection : leagues[0] ?? ""
    readonly property bool hidden: service.masked || app.session.radio.standingsHidden(league)
    readonly property var table: league && !hidden ? service.table(league) : null
    readonly property var columns: Presentation.tableColumns(league, table?.groups ?? [])
    readonly property bool narrow: width < 1100
    readonly property real metricWidth: Presentation.unitWidth(columns, width * (narrow ? 0.47 : 0.52))
    // A named role lets ListView pin each division while the rows scroll.
    property bool favoritesOnly: false
    readonly property var groups: {
        const all = table?.groups ?? [];
        return favoritesOnly ? all.map(group => ({
            label: group.label, rows: group.rows.filter(row => catalog.favoriteTeams.includes(row.team?.id))
        })) : all;
    }
    ListModel { id: standings }
    readonly property bool empty: !standings.count
    GlassCard {
        id: sheet
        objectName: "standingsSurface"
        width: page.width
        height: page.empty ? (providers.visible || filter.visible ? 120 : 68) : page.height
    }
    GlassCard {
        id: notice
        objectName: "standingsPlaceholder"
        visible: page.empty
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(page.width - 32, 590)
        // Reserve the retry row during the request so a failure keeps its
        // heading, message and retry target in the same place.
        height: page.hidden ? 158 : 210
        y: 120 + Math.max(10, (page.height - 120 - height) * 0.4)
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 24
            spacing: app.design.gap
            Glyph {
                width: app.design.lead
                height: width
                anchors.verticalCenter: parent.verticalCenter
                name: page.hidden ? "hide" : page.favoritesOnly ? "heart" : "pulse"
                ink: app.mint
            }
            LabelText {
                text: page.league ? qsTr("%1 standings").arg(page.catalog.leagueName(page.league)) : qsTr("Standings")
                px: app.design.lead
                color: app.mint
                bold: true
            }
        }
    }
    function populate() {
        // Keep delegates and keyboard focus when only freshness or values change.
        let index = 0;
        groups.forEach((group, g) => group.rows.forEach((row, r) => {
            if (!row.team)
                return;
            const name = group.label || qsTr("Standings");
            const previous = index < standings.count ? standings.get(index) : null;
            if (!previous || previous.groupName !== name || previous.groupIndex !== g || previous.rowIndex !== r)
                standings.set(index, {groupName: name, groupIndex: g, rowIndex: r});
            ++index;
        }));
        if (standings.count > index)
            standings.remove(index, standings.count - index);
    }
    onGroupsChanged: populate()
    Connections {
        target: app
        function onLeavingPage() {
            app.pageState.standings = app.saveView(list, null, {league: page.league, favorites: page.favoritesOnly, team: list.currentItem?.team?.id});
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
        const state = app.pageState.standings;
        for (let i = 0; state.team && i < standings.count; ++i) {
            const ref = standings.get(i);
            if (groups[ref.groupIndex]?.rows[ref.rowIndex]?.team?.id === state.team) {
                list.currentIndex = i;
                break;
            }
        }
        app.restoreView(list, null, state);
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
                onClicked: {
                    page.selection = modelData;
                    list.positionViewAtBeginning();
                }
                Keys.onDownPressed: list.focusRow(0)
                Keys.onReturnPressed: click()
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
        visible: !page.empty || (!page.table?.loading && (!recovery.visible || !recovery.opensProviders))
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
        onClicked: {
            page.favoritesOnly = checked;
            list.positionViewAtBeginning();
        }
        Keys.onDownPressed: list.focusRow(0)
        Keys.onReturnPressed: click()
    }
    LabelText {
        id: status
        objectName: "standingsStatus"
        readonly property bool empty: page.empty
        x: empty ? notice.x + 24 : filter.x + (filter.visible ? filter.width + 16 : 0)
        y: empty ? notice.y + 55 : 62
        width: empty ? notice.width - 48 : Math.max(0, updated.x - x - 16)
        height: empty ? 76 : 48
        wrapMode: empty ? Text.Wrap : Text.NoWrap
        horizontalAlignment: empty ? Text.AlignHCenter : Text.AlignLeft
        px: empty ? app.design.section : 19
        color: page.table?.stale ? "#ffcf9a" : "#e4efff"
        text: !page.league ? "Enable NHL, MLB, NBA, NFL, Premier League or MLS to see standings."
            : page.hidden ? "Standings hidden to protect scores in this league."
            : page.favoritesOnly && page.table?.hasData && !standings.count
                ? qsTr("No favorites in this table.") : page.table?.message || (empty ? qsTr("No standings available yet.") : "")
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
        visible: status.empty && !page.hidden && !page.table?.loading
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
        function focusRow(index, heart = false) {
            if (!count || page.hidden)
                return;
            if (index < 0) {
                filter.forceActiveFocus(Qt.BacktabFocusReason);
                return;
            }
            currentIndex = Math.min(index, count - 1);
            positionViewAtIndex(currentIndex, ListView.Contain);
            currentItem?.focusAction(heart);
        }
        model: standings
        reuseItems: true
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
                        width: Math.round(page.metricWidth * (modelData.weight || 1))
                        height: parent.height
                        text: modelData.label
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 15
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
            required property int index
            required property int groupIndex
            required property int rowIndex
            readonly property var standing: page.groups[groupIndex]?.rows[rowIndex]
            readonly property var team: standing?.team
            readonly property string context: Presentation.context(standing, false)
            readonly property bool favorite: !!team && page.catalog.favoriteTeams.includes(team.id)
            function focusAction(heart) {
                (heart ? favoriteKey : openKey).forceActiveFocus(Qt.TabFocusReason);
            }
            Keys.onUpPressed: list.focusRow(index - 1, favoriteKey.activeFocus)
            Keys.onDownPressed: list.focusRow(index + 1, favoriteKey.activeFocus)
            Keys.onLeftPressed: focusAction(false)
            Keys.onRightPressed: focusAction(true)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
                    list.focusRow(event.key === Qt.Key_Home ? 0 : list.count - 1, favoriteKey.activeFocus);
                    event.accepted = true;
                }
            }
            width: list.width - 14
            height: page.narrow ? 58 : 66
            radius: 10
            color: favorite ? app.design.selected : rowIndex % 2 ? "#0dffffff" : "transparent"
            Rectangle {
                visible: row.favorite
                anchors.verticalCenter: parent.verticalCenter
                width: 4
                height: row.height * 0.56
                radius: width / 2
                color: app.mint
            }
            PressKey {
                id: openKey
                height: parent.height
                width: parent.width - 64
                onActiveFocusChanged: if (activeFocus) list.currentIndex = row.index
                Keys.onReturnPressed: click()
                Keys.onEnterPressed: click()
                visible: !!row.team
                objectName: "standing-" + row.team?.id
                hint: [qsTr("Open %1 team page").arg(teamName.text), Presentation.context(row.standing)]
                    .filter(Boolean).join(" · ")
                Accessible.description: page.columns.map(c =>
                    c.label + " " + Presentation.metricValue(row.standing, c.key)).join(", ")
                onClicked: app.openTeam(row.team.id)
                LabelText {
                    width: page.narrow ? 46 : 60
                    height: parent.height
                    horizontalAlignment: Text.AlignHCenter
                    text: row.standing?.rank ?? "–"
                    color: row.favorite ? app.mint : app.design.muted
                    bold: row.favorite
                }
                TeamMark {
                    x: page.narrow ? 48 : 62
                    anchors.verticalCenter: parent.verticalCenter
                    width: page.narrow ? 40 : 50
                    height: width
                    teamId: row.team?.id ?? ""
                    abbreviation: row.team?.abbreviation ?? ""
                }
                LabelText {
                    id: teamName
                    x: page.narrow ? 102 : 128
                    width: metrics.x - x - 33
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 17
                    height: parent.height - contextLabel.height
                    text: page.catalog.teams[row.team?.id]?.name ?? row.team?.name ?? row.team?.abbreviation ?? ""
                    bold: row.favorite
                }
                LabelText {
                    id: contextLabel
                    x: teamName.x
                    width: teamName.width
                    height: text ? 24 : 0
                    anchors.bottom: parent.bottom
                    text: row.context
                    color: app.design.muted
                    px: app.design.caption
                }
                Glyph {
                    name: "right"
                    ink: openKey.hovered || openKey.visualFocus ? app.mint : app.design.subtle
                    width: 18
                    height: width
                    x: metrics.x - width - 8
                    anchors.verticalCenter: parent.verticalCenter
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
                        width: Math.round(page.metricWidth * (modelData.weight || 1))
                        height: parent.height
                        text: row.standing ? Presentation.metricValue(row.standing, modelData.key) : ""
                        horizontalAlignment: Text.AlignHCenter
                        px: page.narrow ? 19 : 23
                        bold: modelData.key === "points"
                    }
                }
            }
            IconKey {
                id: favoriteKey
                objectName: "standingFavorite-" + row.team?.id
                onActiveFocusChanged: if (activeFocus) list.currentIndex = row.index
                Keys.onReturnPressed: click()
                Keys.onEnterPressed: click()
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                visible: !!row.team
                Accessible.role: Accessible.CheckBox
                Accessible.checked: row.favorite
                glyph: row.favorite ? "heart" : "outline"
                ink: row.favorite ? app.mint : "#cfdeeb"
                hint: "Toggle favorite for " + teamName.text
                onClicked: {
                    const index = row.index;
                    const restore = activeFocus && page.favoritesOnly;
                    page.catalog.favorite(row.team.id);
                    if (restore) {
                        if (standings.count)
                            list.focusRow(index, true);
                        else
                            filter.forceActiveFocus(Qt.TabFocusReason);
                    }
                }
            }
        }
    }
}

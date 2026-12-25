import QtQuick
import "TeamSummary.js" as Summary
import "../scores/model/DateModel.js" as Dates

SportsDialog {
    id: page
    readonly property var catalog: app.session.catalog
    readonly property var service: catalog.source.schedule
    property string team: ""
    readonly property string league: team.split(":")[0]
    readonly property bool favorite: catalog.favoriteTeams.includes(team)
    property string section: "schedule"
    readonly property bool showingSchedule: !team || section === "schedule"
    property int rangePage: 0
    property bool recent: false
    property string selectedDay: ""
    readonly property string centerDay: selectedDay || games[0]?.dateKey ||
        (rangePage ? Dates.addDays(table?.startDate ?? "", 17) : service.today)
    readonly property var favorites: catalog.favoriteTeams.filter(id =>
        catalog.enabledLeagues.includes(id.split(":")[0]))
    readonly property var selection: team ? [team] : favorites
    readonly property var allowed: selection.filter(id =>
        !app.session.radio.standingsHidden(id.split(":")[0]))
    readonly property var eligible: allowed.filter(id => catalog.source.teamCatalog.some(t => t.id === id))
    readonly property var scope: team || eligible.slice(0, service.favoriteLimit)
    readonly property var table: allowed.length ? service.table(scope, rangePage) : null
    readonly property bool showTeam: !!team && !!eligible.length && !service.masked && showingSchedule
    readonly property var summary: showTeam && !rangePage
        ? Summary.summary(team, table, catalog.source.standings.table(league), service.today, catalog.teams) : null
    readonly property string recording: showTeam ? Summary.recording(team, app.dvr) : ""
    readonly property var dayCounts: {
        const counts = {};
        if (showingSchedule && !service.masked) {
            for (const game of table?.games ?? [])
                counts[game.dateKey] = (counts[game.dateKey] ?? 0) + 1;
        }
        return counts;
    }
    readonly property var games: {
        const all = table?.games ?? [];
        if (selectedDay)
            return all.filter(game => game.dateKey === selectedDay);
        // This window spans both sides of midnight. A past date alone
        // cannot establish a result, and a live game can run overnight.
        if (recent)
            return all.filter(game => game.status === "final" && game.dateKey <= service.today).reverse();
        return all.filter(game => game.status === "live" || game.status === "intermission"
            || (game.dateKey >= service.today && ["scheduled", "postponed"].includes(game.status)));
    }

    function load() {
        if (!showingSchedule || !allowed.length)
            service.cancel();
        else
            service.load(scope, false, rangePage);
    }
    function changeRange(next, day = "") {
        selectedDay = day;
        list.restore = null;
        rangePage = next;
        recent = next < 0;
        load();
        list.positionViewAtBeginning();
    }
    function selectDay(day, targetPage) {
        if (targetPage !== rangePage) {
            changeRange(targetPage, day);
            return;
        }
        // Selecting a day already in this window only filters the cached list.
        selectedDay = selectedDay === day ? "" : day;
        list.restore = null;
        list.positionViewAtBeginning();
    }
    function showResults(results, game = null) {
        selectedDay = "";
        list.restore = null;
        recent = results;
        section = "schedule";
        // Other windows contain either past or future dates. Return to the
        // current window when switching sides instead of showing an empty list.
        if ((rangePage < 0 && !results) || (rangePage > 0 && results)) {
            rangePage = 0;
            load();
        }
        list.positionViewAtBeginning();
        if (game) {
            const index = games.findIndex(g => g.id === game.id);
            if (index >= 0)
                list.focusRow(index);
        }
    }
    Component.onCompleted: {
        team = app.previewId;
        const back = app.agendaReturn;
        if (back?.overlay === "Schedule" && back.team === team) {
            rangePage = back.page;
            recent = back.recent;
            selectedDay = back.selectedDay ?? "";
            list.restore = back;
            app.agendaReturn = null;
        }
        Qt.callLater(load);
    }
    Component.onDestruction: service?.cancel()
    onShowingScheduleChanged: Qt.callLater(load)
    onAllowedChanged: Qt.callLater(load)
    Connections {
        target: page.service
        function onTodayChanged() { Qt.callLater(page.load); }
    }

    title: team ? catalog.teams[team]?.name || team : qsTr("Favorites schedule")
    panelWidth: 1060
    panelHeight: Math.min(878, Math.max(690, stage.height - 36))
    customHeading: team ? teamHeader : null
    Component {
        id: teamHeader
        Item {
            TeamMark {
                teamId: page.team
                width: 56
                height: width
                anchors.verticalCenter: parent.verticalCenter
            }
            LabelText {
                objectName: "teamTitle"
                x: 72
                width: buttons.x - x - 16
                height: parent.height
                text: page.title
                px: 30
                minimumPixelSize: 20
                fontSizeMode: Text.HorizontalFit
                bold: true
            }
            Row {
                id: buttons
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14
                LabelText {
                    text: page.catalog.leagueName(page.league)
                    height: 48
                    color: "#b7cbde"
                    px: 20
                }
                ActionKey {
                    objectName: "teamFavorite"
                    glyph: page.favorite ? "heart" : "outline"
                    text: page.favorite ? qsTr("Favorited") : qsTr("Favorite")
                    hint: page.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites")
                    ink: page.favorite ? app.mint : "white"
                    px: 19
                    onClicked: page.catalog.favorite(page.team)
                }
                ActionKey {
                    objectName: "teamRecord"
                    visible: app.dvr.available && !!page.eligible.length
                    text: qsTr("Record by team")
                    px: 18
                    dot: true
                    framed: true
                    onClicked: app.dvr.openTeams("", page.team)
                }
            }
        }
    }
    component Tab: ActionKey {
        required property bool selected
        px: 20
        height: 48
        ink: selected ? app.mint : "white"
        fill: selected ? app.accentFill(0x30, "#303ab49e") : "transparent"
        Accessible.checked: selected
        width: implicitWidth + 16
        Keys.onReturnPressed: click()
        Keys.onEnterPressed: click()
        Keys.onDownPressed: event => {
            event.accepted = selected && page.showingSchedule && list.count > 0;
            if (event.accepted)
                list.focusRow(0);
        }
    }
    Row {
        spacing: 6
        Tab {
            visible: !!page.table || !!page.team
            text: page.team ? qsTr("Upcoming") : qsTr("Upcoming & live")
            objectName: "upcomingGames"
            selected: page.showingSchedule && !page.selectedDay && !page.recent
            onClicked: page.showResults(false)
        }
        Tab {
            visible: !!page.table || !!page.team
            text: page.team ? qsTr("Results") : qsTr("Recent results")
            objectName: "recentGames"
            selected: page.showingSchedule && !page.selectedDay && page.recent
            onClicked: page.showResults(true)
        }
        Tab {
            visible: !!page.team && page.catalog.source.standings.leagues.includes(page.league)
            objectName: "teamTabStandings"
            text: qsTr("Standings")
            selected: page.section === "standings"
            onClicked: page.section = "standings"
        }
        Tab {
            visible: !!page.team
            objectName: "teamTabRadio"
            text: qsTr("Radio")
            selected: page.section === "radio"
            onClicked: page.section = "radio"
        }
    }
    Row {
        anchors.right: parent.right
        spacing: 12
        ActionKey {
            px: 18
            objectName: "scheduleFavorites"
            visible: !!page.team
            text: qsTr("Favorites schedule")
            ink: app.mint
            onClicked: {
                page.section = "schedule";
                page.team = "";
                page.changeRange(0);
            }
        }
        ActionKey {
            px: 19
            objectName: "scheduleCalendar"
            text: qsTr("Calendar")
            onClicked: app.overlay = "Calendar"
        }
        ActionKey {
            visible: page.showingSchedule && !!page.table
            glyph: "refresh"
            hint: qsTr("Refresh schedule")
            enabled: !!page.table?.canRefresh
            opacity: enabled ? 1 : 0.45
            onClicked: page.service.load(page.scope, true, page.rangePage)
        }
    }
    Loader {
        anchors.fill: parent
        anchors.topMargin: 64
        active: !page.showingSchedule
        sourceComponent: page.section === "standings" ? standingsTab : radioTab
    }
    Component { id: standingsTab; TeamStandings { team: page.team } }
    Component { id: radioTab; TeamRadio { team: page.team } }

    Rectangle {
        id: coverage
        y: 66
        visible: page.showingSchedule && !!page.table
        width: parent.width
        height: 106
        radius: 15
        color: "#800a1e32"
        ActionKey {
            x: 9
            y: 9
            glyph: "left"
            objectName: "previousSchedule"
            hint: qsTr("Previous 35 days")
            enabled: page.rangePage > -52
            onClicked: page.changeRange(page.rangePage - 1)
        }
        LabelText {
            x: 57
            y: 9
            width: 377
            height: 48
            horizontalAlignment: Text.AlignHCenter
            px: 22
            bold: true
            text: page.table ? Qt.formatDate(Dates.parseDateKey(page.table.startDate), "MMM d, yyyy")
                + "  –  " + Qt.formatDate(Dates.parseDateKey(page.table.endDate), "MMM d, yyyy") : ""
        }
        ActionKey {
            x: 440
            y: 9
            glyph: "right"
            objectName: "nextSchedule"
            hint: qsTr("Next 35 days")
            enabled: page.rangePage < 52
            onClicked: page.changeRange(page.rangePage + 1)
        }
        ActionKey {
            x: 494
            y: 9
            ink: app.mint
            px: 20
            text: qsTr("Today")
            objectName: "scheduleToday"
            onClicked: page.changeRange(0)
        }
        LabelText {
            objectName: "scheduleCoverage"
            anchors.right: parent.right
            anchors.rightMargin: 18
            y: 9
            height: 48
            color: page.table?.partial ? "#ffcf9a" : "#c6d9ec"
            px: stage.narrow ? 17 : 19
            text: qsTr("%1 of %2 days complete").arg(page.table?.coveredDays ?? 0).arg(page.table?.totalDays ?? 35)
        }
        Row {
            x: 18
            y: 60
            spacing: 6
            Repeater {
                model: page.table ? Dates.carouselDates(page.centerDay, 3) : []
                ActionKey {
                    id: segment
                    required property var modelData
                    readonly property string day: modelData.key
                    readonly property string stateName: page.table?.coverage?.[day] ?? "unknown"
                    readonly property int targetPage: page.rangePage + (day < page.table?.startDate ? -1 :
                        day > page.table?.endDate ? 1 : 0)
                    width: (coverage.width - 36 - 6 * 6) / 7
                    height: 42
                    enabled: Math.abs(targetPage) <= 52
                    opacity: enabled ? 1 : 0.5
                    objectName: "scheduleDay-" + day
                    readonly property int gameCount: page.dayCounts[day] ?? 0
                    readonly property bool selected: day === page.selectedDay
                    Accessible.checked: selected
                    fill: selected ? app.mint : day === page.centerDay ? app.accentFill(0x38) : "#16ffffff"
                    ink: selected ? "#10263c" : stateName === "partial" ? "#ffcf9a"
                        : stateName === "complete" ? app.mint : "#d5e6f7"
                    text: modelData.weekday + " " + modelData.day
                    px: 18
                    emphatic: gameCount > 0
                    hint: [Dates.shortDateLabel(day), gameCount === 1 ? qsTr("1 game")
                        : gameCount ? qsTr("%1 games").arg(gameCount) : "",
                        stateName, selected ? qsTr("Select again to clear the date filter") : ""].filter(Boolean).join(" · ")
                    onClicked: page.selectDay(day, targetPage)
                    Keys.onReturnPressed: click()
                    Rectangle {
                        visible: segment.gameCount > 0
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 22
                        height: 3
                        radius: 1.5
                        color: segment.selected ? segment.ink : app.mint
                    }
                }
            }
        }
    }
    Item {
        id: overview
        y: 180
        width: parent.width
        objectName: "teamSummary"
        height: page.summary?.season || page.summary?.latest || page.summary?.next || page.recording ? 56 : 0
        visible: height > 0
        Row {
            spacing: 10
            anchors.verticalCenter: parent.verticalCenter
            ActionKey {
                visible: !!page.summary?.season
                text: qsTr("Season %1").arg(page.summary?.season ?? "")
                hint: qsTr("See the season record in standings")
                px: 18
                emphatic: true
                onClicked: page.section = "standings"
                Keys.onReturnPressed: click()
            }
            ActionKey {
                objectName: "teamRecentSummary"
                visible: !!page.summary?.latest
                text: qsTr("Recent   %1").arg(page.summary?.form ?? "")
                hint: qsTr("Jump to the latest result. Recent results run from oldest to newest.")
                px: 18
                ink: app.mint
                framed: true
                onClicked: page.showResults(true, page.summary.latest)
                Keys.onReturnPressed: click()
            }
            ActionKey {
                objectName: "teamUpcomingSummary"
                visible: !!page.summary?.next
                width: Math.min(implicitWidth, overview.width - x - (library.visible ? library.width + 10 : 0))
                text: page.summary?.next ? qsTr("Next   %1  ·  %2")
                    .arg(Dates.shortDateLabel(page.summary.next.dateKey)).arg(page.summary.opponents[0]) : ""
                hint: qsTr("Jump to the next scheduled game. Upcoming opponents: %1")
                    .arg(page.summary?.opponents.join(", ") ?? "")
                px: 18
                ink: app.mint
                framed: true
                onClicked: page.showResults(false, page.summary.next)
                Keys.onReturnPressed: click()
            }
        }
        ActionKey {
            id: library
            objectName: "teamLibrary"
            anchors.verticalCenter: parent.verticalCenter
            visible: !!page.recording
            anchors.right: parent.right
            text: qsTr("Latest recording")
            hint: qsTr("Open this team’s latest recording in Library")
            px: 18
            framed: true
            onClicked: if (page.recording) app.dvr.showLibrary("Recordings", page.recording)
        }
    }
    LabelText {
        objectName: "scheduleStatus"
        visible: page.showingSchedule
        width: parent.width
        y: page.table ? overview.y + overview.height : 78
        height: 62
        text: !page.selection.length ? qsTr("Favorite a team in an enabled league to see its schedule.")
            : !page.allowed.length ? qsTr("Schedule hidden to protect scores in this league.")
            : !page.eligible.length ? qsTr("No team schedule available for this selection.")
            : [page.allowed.length < page.selection.length ? qsTr("Protected leagues hidden") : "",
                page.eligible.length > page.service.favoriteLimit ? qsTr("First %1 eligible favorites").arg(page.service.favoriteLimit)
                    : page.eligible.length < page.allowed.length ? qsTr("Some team schedules unavailable") : "",
                page.table?.message, page.table?.lastSuccessAt ? qsTr("Updated %1").arg(
                    Qt.formatDateTime(new Date(page.table.lastSuccessAt), "MMM d h:mm AP")) : ""].filter(Boolean).join("   ·   ")
        color: page.table?.stale || page.table?.partial ? "#ffcf9a" : "#d5e6f7"
        px: 19
        wrapMode: Text.Wrap
    }
    LabelText {
        visible: page.showingSchedule && !!page.table?.hasData && !page.table?.loading && !page.games.length
        anchors.centerIn: list
        text: page.selectedDay ? qsTr("No games listed on %1").arg(Dates.shortDateLabel(page.selectedDay))
            : page.recent ? qsTr("No recent results listed in this range") : qsTr("No upcoming games listed in this range")
    }
    AgendaList {
        id: list
        visible: page.showingSchedule
        objectName: "agendaList"
        table: page.table
        y: 248 + overview.height
        width: parent.width
        height: parent.height - y
        team: page.team
        games: page.games
        context: ({overlay: "Schedule", team: page.team, page: page.rangePage, recent: page.recent, selectedDay: page.selectedDay})
    }
}

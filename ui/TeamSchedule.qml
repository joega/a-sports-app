import QtQuick
import "../scores/model/DateModel.js" as Dates

SportsDialog {
    id: page
    readonly property var catalog: app.session.catalog
    readonly property var service: catalog.source.schedule
    property string team: ""
    property int rangePage: 0
    property bool recent: false
    readonly property var favorites: catalog.favoriteTeams.filter(id =>
        catalog.enabledLeagues.includes(id.split(":")[0]))
    readonly property var selection: team ? [team] : favorites
    readonly property var allowed: selection.filter(id =>
        !app.session.radio.standingsHidden(id.split(":")[0]))
    readonly property var eligible: allowed.filter(id => catalog.source.teamCatalog.some(t => t.id === id))
    readonly property var scope: team || eligible.slice(0, service.favoriteLimit)
    readonly property var table: allowed.length ? service.table(scope, rangePage) : null
    readonly property var games: {
        const all = table?.games ?? [];
        const results = all.filter(game => (game.status === "final" ||
            game.dateKey < service.today) === recent);
        return recent ? results.reverse() : results;
    }

    function load() {
        if (!allowed.length)
            service.cancel();
        else
            service.load(scope, false, rangePage);
    }
    function changeRange(next) {
        list.restore = null;
        rangePage = next;
        recent = next < 0;
        load();
        list.positionViewAtBeginning();
    }
    function showResults(results) {
        list.restore = null;
        recent = results;
        list.positionViewAtBeginning();
    }
    Component.onCompleted: {
        team = app.previewId;
        const back = app.agendaReturn;
        if (back?.overlay === "Schedule" && back.team === team) {
            rangePage = back.page;
            recent = back.recent;
            list.restore = back;
            app.agendaReturn = null;
        }
        Qt.callLater(load);
    }
    Component.onDestruction: service?.cancel()
    onAllowedChanged: Qt.callLater(load)
    Connections {
        target: page.service
        function onTodayChanged() { Qt.callLater(page.load); }
    }

    title: team ? (catalog.teams[team]?.name ?? team) + qsTr("   ·   Schedule") : qsTr("Favorites schedule")
    panelWidth: 1060
    panelHeight: 858
    Row {
        spacing: 8
        visible: !!page.table
        ActionKey {
            text: qsTr("Upcoming & live")
            objectName: "upcomingGames"
            width: 222
            ink: page.recent ? "white" : "#10263c"
            fill: page.recent ? "#14ffffff" : app.mint
            onClicked: page.showResults(false)
        }
        ActionKey {
            text: qsTr("Recent results")
            objectName: "recentGames"
            width: 202
            ink: page.recent ? "#10263c" : "white"
            fill: page.recent ? app.mint : "#14ffffff"
            onClicked: page.showResults(true)
        }
    }
    Row {
        anchors.right: parent.right
        spacing: 20
        ActionKey {
            objectName: "scheduleFavorites"
            visible: !!page.team
            glyph: "heart"
            text: qsTr("Favorites")
            ink: app.mint
            onClicked: {
                page.team = "";
                page.changeRange(0);
            }
        }
        ActionKey {
            objectName: "scheduleCalendar"
            text: qsTr("Calendar")
            onClicked: app.overlay = "Calendar"
        }
        ActionKey {
            visible: !!page.table
            glyph: "refresh"
            text: qsTr("Refresh")
            enabled: !!page.table?.canRefresh
            opacity: enabled ? 1 : 0.45
            onClicked: page.service.load(page.scope, true, page.rangePage)
        }
    }

    Rectangle {
        id: coverage
        y: 66
        visible: !!page.table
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
            x: 508
            y: 9
            ink: app.mint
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
            px: 19
            text: qsTr("%1 of %2 days complete").arg(page.table?.coveredDays ?? 0).arg(page.table?.totalDays ?? 35)
        }
        Row {
            x: 18
            y: 65
            spacing: 4
            Repeater {
                model: page.table ? 35 : 0
                Rectangle {
                    id: segment
                    required property int index
                    readonly property string day: Dates.addDays(page.table?.startDate || "", index)
                    readonly property string stateName: page.table?.coverage?.[day] ?? "unknown"
                    width: (coverage.width - 36 - 34 * 4) / 35
                    height: 26
                    radius: 5
                    color: stateName === "complete" ? "#397df4d2" : stateName === "partial" ? "#51ffba72" : "#16ffffff"
                    border.color: day === page.service.today ? app.mint : "transparent"
                    LabelText {
                        anchors.centerIn: parent
                        text: Number(segment.day.slice(-2))
                        px: 15
                        bold: segment.day === page.service.today
                        color: segment.stateName === "complete" ? app.mint : segment.stateName === "partial" ? "#ffcf9a" : "#b5c5d6"
                    }
                }
            }
        }
    }
    LabelText {
        objectName: "scheduleStatus"
        width: parent.width
        y: page.table ? 174 : 78
        height: 69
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
        visible: !!page.table?.hasData && !page.table?.loading && !page.games.length
        anchors.centerIn: list
        text: page.recent ? qsTr("No recent results listed in this range") : qsTr("No upcoming games listed in this range")
    }
    AgendaList {
        id: list
        objectName: "agendaList"
        y: 248
        width: parent.width
        height: parent.height - y
        team: page.team
        games: page.games
        context: ({overlay: "Schedule", team: page.team, page: page.rangePage, recent: page.recent})
    }
}

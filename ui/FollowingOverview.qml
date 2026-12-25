import QtQuick
import "../scores/model/GameTime.js" as GameTime
import "../scores/model/DateModel.js" as Dates
import "DailyAgenda.js" as Agenda
import "ListeningProgress.js" as Progress

// Use the current week even when Following is browsing another date.
// The agenda button also exposes this summary when the strip cannot fit.
Row {
    id: overview
    readonly property var catalog: app.session.catalog
    readonly property var radio: app.session.radio
    readonly property var dvr: app.dvr
    readonly property double now: catalog.source.nowMs
    readonly property var service: catalog.source.schedule
    readonly property string today: service?.today ?? Dates.localDateKey(now)
    readonly property var scope: service && !radio.spoilerMode ? Agenda.teamScope(catalog, radio).teams : []
    readonly property var table: scope.length ? service.table(scope) : null
    readonly property var scheduled: Agenda.scheduleRows(catalog, table, today)
    readonly property var games: Agenda.weekGames(radio.liveRows, scheduled, today)
    readonly property var game: {
        if (radio.spoilerMode)
            return null;
        let next = null;
        for (const row of Object.values(games)) {
            if (row.masked || row.stale || row.status !== "scheduled" || !(row.start > now)
                    || (next && row.start >= next.start))
                continue;
            if (!catalog.favoriteTeams.includes(row.a) && !catalog.favoriteTeams.includes(row.b)
                    && !(catalog.watches[row.id] > now))
                continue;
            if (!row.sourceGame && catalog.source.liveGames.some(g => g.id === row.id && g.timeKnown === false))
                continue;
            next = row;
        }
        return next;
    }
    readonly property var player: app.session.player
    readonly property bool atEnd: !!dvr.savedId && player.durationMs > 0 && player.positionMs >= player.durationMs
    readonly property var progress: Progress.recordings(dvr.recordings, dvr.savedId, atEnd)
    readonly property var recording: progress.active[0]?.row
    readonly property var unfinished: progress.resume[0]?.row
    readonly property var booking: Progress.schedules(dvr.week.scheduled, now).next
    readonly property bool changed: !dvr.masked && !!dvr.reviews?.length
    readonly property bool conflict: !!dvr.week.conflicts.length
    readonly property bool shortfall: dvr.capacity?.shortfall > 0
    readonly property string attention: [changed ? qsTr("Game changed") : "",
        conflict ? qsTr("Recording conflict") : "", shortfall ? qsTr("Low storage") : ""].filter(Boolean).join(" · ")
    readonly property string summary: [nextGame.hint, activeShow.hint, resumeShow.hint, nextBooking.hint, review.hint].filter(Boolean).join("\n")
    readonly property int count: Number(!!game) + Number(!!recording) + Number(!!unfinished)
        + Number(!!booking) + Number(!!attention)
    readonly property real cellWidth: (width - spacing * (count - 1)) / Math.max(1, count)
    spacing: 8
    function team(id) { return catalog.teams[id]?.code || catalog.teams[id]?.name || id; }
    function time(ms) {
        const clock = GameTime.format(ms);
        return Dates.localDateKey(ms) === Dates.localDateKey(now) ? clock
            : qsTr("%1 %2").arg(Qt.formatDate(new Date(ms), "ddd d")).arg(clock);
    }
    function broadcast(row) {
        const option = !row.sourceGame && radio.reminderFeeds(row.id).find(feed => !feed.note);
        if (!option)
            return row.tv ? qsTr("TV · %1").arg(row.tv) : qsTr("Check broadcasts");
        const station = catalog.stations[option.station];
        const name = station?.shortName || station?.name || option.station;
        return ["Team radio", "UK radio slot"].includes(option.reason)
            ? qsTr("%1 (unconfirmed)").arg(name) : name;
    }
    component SummaryAction: ActionKey {
        id: action
        required property string heading
        required property string detail
        // Keep complete names, times and broadcast evidence in the agenda,
        // accessible name and tooltip even when all five actions share a row.
        property string displayHeading: heading
        property string displayDetail: detail
        property var matchup: null
        property string symbol: ""
        readonly property bool wide: width >= 620
        readonly property int inset: width < 220 ? 9 : 16
        width: overview.cellWidth
        height: 58
        visible: !!heading
        fill: app.highContrast ? "#fa102134" : "#bb102134"
        ink: app.mint
        hint: heading ? [heading, detail].join(" · ") : ""
        Keys.onShortcutOverride: event => {
            if (event.key === Qt.Key_Space)
                event.accepted = true;
        }
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        // Collapse decoration before shortening the action or its subject.
        Loader {
            id: marks
            active: !!action.matchup && action.width >= 400 && !!app.liveMode
            x: action.inset
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Row {
                spacing: 4
                Repeater {
                    model: action.matchup ? [action.matchup.a, action.matchup.b] : []
                    TeamMark {
                        required property string modelData
                        teamId: modelData
                        width: 36
                        height: width
                    }
                }
            }
        }
        Glyph {
            id: symbol
            visible: !!action.symbol && action.width >= 280
            x: action.inset
            anchors.verticalCenter: parent.verticalCenter
            width: 24
            height: width
            name: action.symbol
            ink: action.ink
        }
        Glyph {
            id: arrow
            visible: action.width >= 240
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 20
            height: width
            name: "right"
            ink: action.ink
        }
        Item {
            x: action.inset + (marks.active ? marks.width + 14 : symbol.visible ? symbol.width + 12 : 0)
            width: Math.max(0, parent.width - x - (arrow.visible ? 42 : action.inset))
            height: parent.height
            TextMetrics {
                id: headingMetrics
                font: title.font
                text: action.displayHeading
            }
            LabelText {
                id: title
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: action.wide ? 0 : -11
                width: action.wide ? Math.min(Math.ceil(headingMetrics.advanceWidth) + 2, parent.width * 0.48) : parent.width
                text: action.displayHeading
                color: action.ink
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 13
                px: action.wide ? 19 : 16
                bold: true
            }
            Rectangle {
                visible: action.wide
                x: title.width + 18
                anchors.verticalCenter: parent.verticalCenter
                width: 1
                height: 24
                color: app.design?.divider ?? "#36dbeaff"
            }
            LabelText {
                x: action.wide ? title.width + 36 : 0
                width: Math.max(0, parent.width - x)
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: action.wide ? 0 : 11
                text: action.displayDetail
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: action.wide ? 16 : 14
                px: action.wide ? 20 : 17
            }
        }
    }
    SummaryAction {
        id: nextGame
        matchup: overview.game
        objectName: "followingNextGame"
        readonly property string start: overview.game ? overview.time(overview.game.start) : ""
        readonly property string teams: overview.game ? qsTr("%1 at %2").arg(overview.team(overview.game.a))
            .arg(overview.team(overview.game.b)) : ""
        heading: start ? qsTr("Next game · %1").arg(start) : ""
        detail: overview.game ? qsTr("%1 · %2").arg(teams).arg(overview.broadcast(overview.game)) : ""
        displayHeading: width < 220 ? qsTr("Next · %1").arg(start) : heading
        displayDetail: width < 280 ? teams : detail
        onClicked: Agenda.openGame(app, overview.game, overview.table)
    }
    SummaryAction {
        id: activeShow
        symbol: "pulse"
        objectName: "followingRecording"
        heading: overview.recording ? qsTr("Recording now") : ""
        displayHeading: width < 180 ? qsTr("Recording") : heading
        detail: overview.recording ? overview.dvr.title(overview.recording) : ""
        onClicked: overview.dvr.showLibrary("Recordings", overview.recording.id)
    }
    SummaryAction {
        id: resumeShow
        symbol: "headphones"
        objectName: "followingContinue"
        heading: overview.unfinished ? qsTr("Continue listening") : ""
        displayHeading: width < 200 ? qsTr("Continue") : heading
        detail: overview.unfinished ? overview.dvr.title(overview.unfinished) : ""
        onClicked: overview.dvr.showLibrary("Recordings", overview.unfinished.id)
    }
    SummaryAction {
        id: nextBooking
        symbol: "clock"
        objectName: "followingNextBooking"
        readonly property string start: overview.booking
            ? overview.time(Date.parse(overview.booking.nextCaptureStart || overview.booking.nextStart)) : ""
        heading: start ? qsTr("Next recording · %1").arg(start) : ""
        displayHeading: width < 290 ? qsTr("Booked · %1").arg(start) : heading
        detail: overview.booking?.stationName || (overview.booking ? qsTr("Recording schedule") : "")
        onClicked: app.overlay = "RecordingWeek"
    }
    SummaryAction {
        id: review
        symbol: "alert"
        objectName: "followingAttention"
        heading: overview.attention
        displayDetail: width < 190 && overview.changed ? qsTr("Review") : detail
        detail: overview.changed ? qsTr("Review schedules") : qsTr("Review week")
        ink: "#ffcf9a"
        onClicked: {
            if (overview.changed)
                overview.dvr.showLibrary("Schedules");
            else
                app.overlay = "RecordingWeek";
        }
    }
}

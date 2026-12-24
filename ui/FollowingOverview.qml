import QtQuick
import "../scores/model/GameTime.js" as GameTime
import "../scores/model/DateModel.js" as Dates
import "ListeningProgress.js" as Progress

// Use today's in-memory projection even when Following is browsing another date.
// The agenda button also exposes this summary when the strip cannot fit.
Row {
    id: overview
    signal openAgenda()
    readonly property var catalog: app.session.catalog
    readonly property var radio: app.session.radio
    readonly property var dvr: app.dvr
    readonly property double now: catalog.source.nowMs
    readonly property var game: {
        if (radio.spoilerMode)
            return null;
        let next = null;
        for (const row of Object.values(radio.liveRows)) {
            if (row.masked || row.stale || row.status !== "scheduled" || !(row.start > now)
                    || (next && row.start >= next.start))
                continue;
            if (!catalog.favoriteTeams.includes(row.a) && !catalog.favoriteTeams.includes(row.b)
                    && !(catalog.watches[row.id] > now))
                continue;
            if (catalog.source.liveGames.some(g => g.id === row.id && g.timeKnown === false))
                continue;
            next = row;
        }
        return next;
    }
    readonly property var booking: Progress.schedules(dvr.week.scheduled, now).next
    readonly property bool changed: !dvr.masked && !!dvr.reviews?.length
    readonly property bool conflict: !!dvr.week.conflicts.length
    readonly property bool shortfall: dvr.capacity?.shortfall > 0
    readonly property string attention: [changed ? qsTr("Game changed") : "",
        conflict ? qsTr("Recording conflict") : "", shortfall ? qsTr("Low storage") : ""].filter(Boolean).join(" · ")
    readonly property string summary: [nextGame.hint, nextBooking.hint, review.hint].filter(Boolean).join("\n")
    readonly property int count: Number(!!game) + Number(!!booking) + Number(!!attention)
    readonly property real cellWidth: (width - spacing * (count - 1)) / Math.max(1, count)
    spacing: 8
    function team(id) { return catalog.teams[id]?.code || catalog.teams[id]?.name || id; }
    function time(ms) {
        const clock = GameTime.format(ms);
        return Dates.localDateKey(ms) === Dates.localDateKey(now) ? clock
            : qsTr("%1 %2").arg(Qt.formatDate(new Date(ms), "ddd d")).arg(clock);
    }
    function broadcast(row) {
        const option = radio.reminderFeeds(row.id).find(feed => !feed.note);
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
        width: overview.cellWidth
        height: 58
        visible: !!heading
        fill: "#a0102134"
        ink: app.mint
        hint: heading ? [heading, detail].join(" · ") : ""
        Keys.onShortcutOverride: event => {
            if (event.key === Qt.Key_Space)
                event.accepted = true;
        }
        Keys.onReturnPressed: clicked()
        Keys.onEnterPressed: clicked()
        Column {
            anchors.centerIn: parent
            width: parent.width - 28
            spacing: 2
            LabelText {
                width: parent.width
                text: action.heading
                color: action.ink
                px: 15
                bold: true
            }
            LabelText {
                width: parent.width
                text: action.detail
                px: 17
            }
        }
    }
    SummaryAction {
        id: nextGame
        objectName: "followingNextGame"
        heading: overview.game ? qsTr("Next game · %1").arg(overview.time(overview.game.start)) : ""
        detail: overview.game ? qsTr("%1 at %2 · %3").arg(overview.team(overview.game.a))
            .arg(overview.team(overview.game.b)).arg(overview.broadcast(overview.game)) : ""
        onClicked: overview.openAgenda()
    }
    SummaryAction {
        id: nextBooking
        objectName: "followingNextBooking"
        heading: !overview.booking ? "" : (width < 290 ? qsTr("Booked · %1") : qsTr("Next recording · %1"))
            .arg(overview.time(Date.parse(overview.booking.nextCaptureStart || overview.booking.nextStart)))
        detail: overview.booking?.stationName || (overview.booking ? qsTr("Recording schedule") : "")
        onClicked: app.overlay = "RecordingWeek"
    }
    SummaryAction {
        id: review
        objectName: "followingAttention"
        heading: overview.attention
        detail: overview.changed ? qsTr("Review schedules ›") : qsTr("Review week ›")
        ink: "#ffcf9a"
        onClicked: {
            if (overview.changed)
                overview.dvr.showLibrary("Schedules");
            else
                app.overlay = "RecordingWeek";
        }
    }
}

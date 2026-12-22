import QtQuick
import QtQuick.Controls.Basic
import "DailyAgenda.js" as Agenda

Item {
    id: agenda
    signal closed()
    readonly property var catalog: app.session.catalog
    readonly property var radio: app.session.radio
    readonly property var dvr: app.dvr
    readonly property double now: catalog.source.nowMs
    readonly property bool narrow: width < 920
    readonly property var entries: Agenda.timeline(radio.liveRows, catalog.favoriteTeams,
        catalog.watches, dvr.schedules, dvr.recordings, now)
    readonly property var byId: new Map(entries.map(entry => [entry.id, entry]))
    // Keep list delegates and scroll position through clock and score ticks.
    readonly property string keys: JSON.stringify(entries.map(entry => entry.id))

    function time(ms) { return ms ? Qt.formatTime(new Date(ms), "h:mm AP") : qsTr("Time TBD"); }
    function matchup(game) {
        return qsTr("%1 at %2").arg(catalog.teams[game.a]?.name || game.a).arg(catalog.teams[game.b]?.name || game.b);
    }
    function openGame(game) {
        if (catalog.dateKey)
            app.openLiveGame(game.id, "", true);
        else
            app.openGameDay(game.id);
    }
    function broadcast(game) {
        if (!game || game.masked || !(game.live || game.status === "scheduled"))
            return "";
        const feeds = radio.resolveToday(game.id).feeds;
        const station = feeds.find(row => !radio.failed(row.station));
        return station ? qsTr("Radio option · %1").arg(catalog.stations[station.station]?.name || station.station)
            : feeds.length ? qsTr("Radio unavailable") : qsTr("No radio listed");
    }
    function description(game) {
        if (game.masked)
            return qsTr("Score protected");
        const reminder = radio.spoilerMode ? 0 : Agenda.reminder(game, catalog, app.daily, now);
        return [catalog.leagueName(game.league), game.stale ? qsTr("Stale") : "", catalog.watches[game.id] > now ? qsTr("Watching") : "",
            broadcast(game), game.tv ? "TV · " + game.tv : "", reminder ? qsTr("Reminder %1").arg(time(reminder)) : ""]
            .filter(Boolean).join("   ·   ");
    }
    function recordingStatus(row) {
        return ({recording: qsTr("Recording now"), complete: qsTr("Recorded"), partial: qsTr("Partial recording"),
            missed: qsTr("Missed"), error: qsTr("Failed"), missing: qsTr("Missing audio")})[row.status];
    }
    component Button: ActionKey {
        px: agenda.narrow ? 16 : 19
        framed: true
        height: 42
    }
    Row {
        id: tools
        anchors.right: parent.right
        spacing: 8
        Button {
            objectName: "dailyAgendaAlerts"
            text: qsTr("Alerts")
            onClicked: app.overlay = "Daily"
        }
        Button {
            objectName: "dailyAgendaSchedules"
            text: qsTr("Schedules")
            onClicked: agenda.dvr.showLibrary("Schedules")
        }
        Button {
            objectName: "closeDailyAgenda"
            text: qsTr("Back to Following")
            ink: app.mint
            onClicked: agenda.closed()
            Component.onCompleted: forceActiveFocus(Qt.TabFocusReason)
            Keys.onDownPressed: if (list.count) list.forceActiveFocus(Qt.TabFocusReason)
        }
    }
    LabelText {
        text: qsTr("Daily agenda")
        width: tools.x - 12
        height: tools.height
        bold: true
        px: agenda.narrow ? 24 : 32
    }
    LabelText {
        id: caption
        y: tools.height + 12
        width: parent.width
        px: agenda.narrow ? 16 : 19
        color: "#c4d5e2"
        wrapMode: Text.Wrap
        text: qsTr("Today’s favorites, watched games and bookings  ·  Recordings from the last 24 hours")
    }
    LabelText {
        visible: !list.count
        anchors.centerIn: parent
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        px: 21
        text: agenda.catalog.unavailable ? qsTr("Scores unavailable. Check the feeds in Scores.")
            : agenda.catalog.waiting ? qsTr("Checking scores…") : qsTr("Nothing on the agenda. Follow a team or schedule a recording.")
    }
    ListView {
        id: list
        objectName: "dailyAgendaList"
        y: caption.y + caption.height + 18
        width: parent.width
        height: parent.height - y
        model: JSON.parse(agenda.keys)
        activeFocusOnTab: true
        clip: true
        spacing: 8
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        Keys.onReturnPressed: if (currentItem) currentItem.clicked()
        Keys.onEnterPressed: if (currentItem) currentItem.clicked()
        delegate: ActionKey {
            id: item
            required property string modelData
            readonly property var entry: agenda.byId.get(modelData)
            readonly property var game: entry?.game
            readonly property var recording: entry?.recording
            readonly property var rule: entry?.schedule
            readonly property string activity: recording ? agenda.recordingStatus(recording)
                : rule && game ? qsTr("Booked %1").arg(agenda.time(Date.parse(rule.nextCaptureStart || rule.nextStart)))
                : rule ? qsTr("Scheduled recording") : ""
            objectName: "agenda-" + modelData
            width: list.width - 18
            height: Math.max(86, labels.height + 24)
            framed: list.activeFocus && ListView.isCurrentItem
            activeFocusOnTab: false
            fill: "#3615253c"
            hint: [when.text, title.text, summary.text, destination.text].filter(Boolean).join(" · ")
            onClicked: {
                if (game)
                    agenda.openGame(game);
                else if (recording)
                    agenda.dvr.showLibrary("Recordings", recording.id);
                else if (rule)
                    agenda.dvr.showLibrary("Schedules");
            }
            LabelText {
                id: when
                x: 14
                width: agenda.narrow ? 105 : 136
                height: parent.height
                px: agenda.narrow ? 17 : 20
                bold: true
                color: app.mint
                text: item.game?.masked ? qsTr("Protected") : item.game?.stale ? qsTr("Stale")
                    : item.game?.live ? qsTr("Live") : item.game?.finished ? qsTr("Final")
                    : item.game && item.game.status !== "scheduled" ? item.game.detail
                    : !item.game && item.recording?.status === "recording" ? qsTr("Now")
                    : !item.game && item.entry?.time && new Date(item.entry.time).toDateString() !== new Date(agenda.now).toDateString()
                        ? qsTr("Yesterday") + "\n" + agenda.time(item.entry.time) : agenda.time(item.entry?.time)
            }
            Column {
                id: labels
                x: when.x + when.width + 8
                width: destination.x - x - 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5
                LabelText {
                    id: title
                    width: parent.width
                    bold: true
                    px: agenda.narrow ? 19 : 23
                    text: item.game ? agenda.matchup(item.game) : agenda.dvr.title(item.recording || item.rule)
                }
                LabelText {
                    id: summary
                    width: parent.width
                    wrapMode: Text.Wrap
                    px: agenda.narrow ? 16 : 18
                    color: "#dce5f2"
                    text: [item.game ? agenda.description(item.game) : "", item.activity,
                        item.game ? (item.recording || item.rule)?.stationName : "",
                        item.game?.masked || agenda.dvr.masked ? "" : item.recording?.reason].filter(Boolean).join("   ·   ")
                }
            }
            LabelText {
                id: destination
                anchors.right: parent.right
                anchors.rightMargin: 16
                height: parent.height
                px: agenda.narrow ? 16 : 19
                color: app.mint
                text: item.game ? qsTr("Game ›") : item.recording ? qsTr("Library ›") : qsTr("Schedules ›")
            }
        }
    }
}

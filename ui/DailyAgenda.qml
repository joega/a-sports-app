import QtQuick
import QtQuick.Controls.Basic
import "DailyAgenda.js" as Agenda
import "../scores/model/GameTime.js" as GameTime
import "GameIdentity.js" as Identity
import "../scores/model/DateModel.js" as Dates

Item {
    id: agenda
    signal closed()
    readonly property var catalog: app.session.catalog
    readonly property var radio: app.session.radio
    readonly property var dvr: app.dvr
    readonly property double now: catalog.source.nowMs
    readonly property bool narrow: width < 920
    property bool weekly: false
    readonly property var service: catalog.source.schedule
    readonly property string today: service?.today ?? Dates.localDateKey(now)
    readonly property var favorites: weekly ? catalog.favoriteTeams.filter(id =>
        catalog.enabledLeagues.includes(id.split(":")[0]) && catalog.source.teamCatalog.some(t => t.id === id)) : []
    readonly property var allowed: favorites.filter(id => !radio.standingsHidden(id.split(":")[0]))
    readonly property var scope: allowed.slice(0, service?.favoriteLimit ?? 0)
    readonly property var table: scope.length ? service.table(scope) : null
    readonly property var scheduled: (table?.games ?? []).filter(g =>
        g.dateKey >= today && g.dateKey < Dates.addDays(today, 7)).map(g => {
            const date = Dates.providerDateKey(g.dateKey);
            const row = catalog.row(g, false, {date, state: table.stale ? "stale" : "fresh"});
            return Object.assign(row, {sourceGame: g, day: g.dateKey, start: g.timeKnown ? row.start : 0});
        })
    readonly property var games: weekly ? Agenda.weekGames(radio.liveRows, scheduled, today) : radio.liveRows
    readonly property var entries: Agenda.timeline(games, catalog.favoriteTeams,
        catalog.watches, weekly ? (dvr.weekSchedules ?? dvr.schedules) : dvr.schedules, dvr.recordings, now, weekly)
    // Share the foreground schedule service with Calendar and Team Schedule.
    // Only cancel the batch started by this view, never a successor's load.
    property var batch: null
    function release() {
        if (batch && service?.run === batch)
            service.cancel();
        batch = null;
    }
    function load() {
        if (!scope.length || app.overlay || !visible) {
            release();
            return;
        }
        service.load(scope);
        batch = service.run;
    }
    onScopeChanged: Qt.callLater(load)
    onTodayChanged: if (weekly) Qt.callLater(load)
    onVisibleChanged: if (weekly) Qt.callLater(load)
    Component.onDestruction: release()
    Connections {
        target: app
        function onOverlayChanged() {
            if (agenda.weekly && app.overlay !== "AgendaDetails")
                Qt.callLater(agenda.load);
        }
    }
    readonly property var byId: new Map(entries.map(entry => [entry.id, entry]))
    // Keep list delegates and scroll position through clock and score ticks.
    readonly property string keys: JSON.stringify(entries.map(entry => entry.id))

    function time(ms) { return GameTime.format(ms) || qsTr("Time TBD"); }
    function matchup(game) {
        return qsTr("%1 at %2").arg(catalog.teams[game.a]?.name || game.a).arg(catalog.teams[game.b]?.name || game.b);
    }
    function openGame(game) {
        if (game.sourceGame) {
            app.showAgendaDetails(game.sourceGame, {overlay: "", date: game.gameDay},
                {stale: table.stale, partial: table.partial, updated: table.lastSuccessAt});
            return;
        }
        if (catalog.dateKey)
            app.openLiveGame(game.id, "", true);
        else
            app.openGameDay(game.id);
    }
    function broadcast(game) {
        if (!game || game.masked || !(game.live || game.status === "scheduled"))
            return "";
        let report;
        if (game.sourceGame) {
            const slate = Object.values(games).filter(row => !row.masked && row.gameDay === game.gameDay);
            const key = Identity.matchingKeys(game.id, games, Object.keys(radio.overrides))[0];
            report = radio.resolveOn(game, slate, catalog.source.clubs.matches(slate), radio.overrides[key]);
        } else {
            report = radio.resolveToday(game.id);
        }
        const feeds = report.feeds;
        const station = feeds.find(row => !row.issue && !radio.failed(row.station) && !report.shared.includes(row.station)
            && !report.conflicts.includes(row.station));
        if (station && weekly && ["Team radio", "UK radio slot"].includes(station.reason))
            return qsTr("Usual radio · %1 (unconfirmed)").arg(catalog.stations[station.station]?.name || station.station);
        return station ? qsTr("Radio option · %1").arg(catalog.stations[station.station]?.name || station.station)
            : feeds.length ? qsTr("Radio unavailable") : qsTr("No radio listed");
    }
    function description(game) {
        if (game.masked)
            return qsTr("Score protected");
        const reminder = radio.spoilerMode || game.sourceGame ? 0 : Agenda.reminder(game, catalog, app.daily, now);
        return [catalog.leagueName(game.league), game.stale ? qsTr("Stale") : "", catalog.watches[game.id] > now ? qsTr("Watching") : "",
            broadcast(game), game.tv ? qsTr("TV · %1").arg(game.tv) : "", reminder ? qsTr("Reminder %1").arg(time(reminder)) : ""]
            .filter(Boolean).join("   ·   ");
    }
    function booking(rule, day) {
        const start = Date.parse(rule.nextCaptureStart || rule.nextStart);
        const end = Date.parse(rule.nextCaptureEnd || rule.nextEnd);
        const clock = ms => Dates.localDateKey(ms) === day ? time(ms)
            : qsTr("%1 %2").arg(Qt.formatDate(new Date(ms), "ddd")).arg(time(ms));
        const range = end > start ? qsTr("%1 – %2").arg(clock(start)).arg(clock(end)) : clock(start);
        return [rule.conflict ? qsTr("Recording conflict") : "", qsTr("Booked %1").arg(range)]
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
            objectName: "agendaRange"
            text: agenda.weekly ? qsTr("Today") : qsTr("7 days")
            onClicked: {
                agenda.weekly = !agenda.weekly;
                list.currentIndex = 0;
                list.positionViewAtBeginning();
            }
            Keys.onDownPressed: if (list.count) list.forceActiveFocus(Qt.TabFocusReason)
        }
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
            text: agenda.narrow ? qsTr("Back") : qsTr("Back to Following")
            ink: app.mint
            onClicked: agenda.closed()
            Component.onCompleted: forceActiveFocus(Qt.TabFocusReason)
            Keys.onDownPressed: if (list.count) list.forceActiveFocus(Qt.TabFocusReason)
        }
    }
    LabelText {
        text: agenda.weekly ? qsTr("Weekly agenda") : qsTr("Daily agenda")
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
        objectName: "agendaCaption"
        text: !agenda.weekly ? qsTr("Today’s favorites, watched games and bookings  ·  Recordings from the last 24 hours")
            : [qsTr("%1 – %2").arg(Dates.shortDateLabel(agenda.today)).arg(Dates.shortDateLabel(Dates.addDays(agenda.today, 6))),
                agenda.dvr.weekSchedules == null ? qsTr("Favorites and next bookings") : qsTr("Favorites and bookings"),
                agenda.dvr.weekComplete === false ? qsTr("Some bookings may be missing") : "",
                agenda.allowed.length < agenda.favorites.length ? qsTr("Some schedules hidden to protect scores") : "",
                agenda.allowed.length > agenda.scope.length ? qsTr("First %1 teams").arg(agenda.scope.length) : "",
                agenda.table?.message].filter(Boolean).join("  ·  ")
    }
    LabelText {
        visible: !list.count
        anchors.centerIn: parent
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        px: 21
        text: agenda.weekly ? (agenda.table?.loading ? qsTr("Loading schedule…") : qsTr("No games or bookings to show this week."))
            : agenda.catalog.unavailable ? qsTr("Scores unavailable. Check the feeds in Scores.")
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
        delegate: Column {
            id: group
            required property string modelData
            required property int index
            readonly property string day: agenda.byId.get(modelData)?.day ?? ""
            readonly property string hint: card.hint
            function clicked() { card.clicked(); }
            width: list.width - 18
            spacing: 6
            LabelText {
                visible: agenda.weekly && group.day !== "" && (group.index === 0
                    || group.day !== agenda.entries[group.index - 1]?.day)
                objectName: visible ? "agendaDay-" + group.day : ""
                text: card.dayLabel
                width: parent.width
                px: agenda.narrow ? 17 : 20
                bold: true
                color: app.mint
            }
            AgendaCard {
                id: card
                width: parent.width
                modelData: group.modelData
                framed: list.activeFocus && group.ListView.isCurrentItem
            }
        }
        component AgendaCard: ActionKey {
            id: item
            required property string modelData
            readonly property string dayLabel: !entry?.day ? "" : entry.day === agenda.today
                ? qsTr("Today · %1").arg(Dates.shortDateLabel(entry.day)) : Dates.shortDateLabel(entry.day)
            readonly property var entry: agenda.byId.get(modelData)
            readonly property var game: entry?.game
            readonly property var recording: entry?.recording
            readonly property var rule: entry?.schedule
            readonly property string activity: recording ? agenda.recordingStatus(recording)
                : agenda.weekly ? ""
                : rule && game ? qsTr("Booked %1").arg(agenda.time(Date.parse(rule.nextCaptureStart || rule.nextStart)))
                : rule ? qsTr("Scheduled recording") : ""
            objectName: "agenda-" + modelData
            height: Math.max(86, labels.height + 24)
            activeFocusOnTab: false
            fill: "#3615253c"
            hint: [dayLabel, when.text, title.text, summary.text, bookingLabel.text, destination.text].filter(Boolean).join(" · ")
            onClicked: {
                if (game)
                    agenda.openGame(game);
                else if (recording)
                    agenda.dvr.showLibrary("Recordings", recording.id);
                else if (rule?.occurrenceKey) {
                    agenda.dvr.weekSelection = rule.occurrenceKey;
                    app.overlay = "RecordingWeek";
                } else if (rule)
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
                readonly property bool yesterday: !item.game && !!item.recording && item.recording.status !== "recording"
                    && item.entry.time > 0 && Dates.localDateKey(item.entry.time) < agenda.today
                readonly property string day: yesterday ? qsTr("Yesterday") : ""
                readonly property string status: item.game?.masked ? qsTr("Protected") : item.game?.stale ? qsTr("Stale")
                    : item.game?.live ? qsTr("Live") : item.game?.finished ? qsTr("Final")
                    : item.game ? item.game.detail || agenda.time(item.game.start)
                    : item.recording?.status === "recording" ? qsTr("Now") : agenda.time(item.entry?.time)
                text: day ? day + "\n" + status : status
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
                    visible: text !== ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    px: agenda.narrow ? 16 : 18
                    color: "#dce5f2"
                    text: [item.game ? agenda.description(item.game) : "", item.activity,
                        item.game && item.activity ? (item.recording || item.rule)?.stationName : "",
                        item.game?.masked || agenda.dvr.masked ? "" : item.recording?.reason].filter(Boolean).join("   ·   ")
                }
                LabelText {
                    id: bookingLabel
                    visible: text !== ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    px: agenda.narrow ? 16 : 18
                    color: item.rule?.conflict ? "#ffbf87" : app.mint
                    text: agenda.weekly && item.rule ? [agenda.booking(item.rule, item.entry.day),
                        item.rule.stationName !== title.text ? item.rule.stationName : ""].filter(Boolean).join("   ·   ") : ""
                }
            }
            LabelText {
                id: destination
                anchors.right: parent.right
                anchors.rightMargin: 16
                height: parent.height
                px: agenda.narrow ? 16 : 19
                color: app.mint
                text: item.game?.sourceGame ? qsTr("Details ›") : item.game ? qsTr("Game ›") : item.recording ? qsTr("Library ›") : item.rule?.occurrenceKey ? qsTr("Week ›") : qsTr("Schedules ›")
            }
        }
    }
}

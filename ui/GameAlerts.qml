import QtQuick
import "../scores/model/GameTime.js" as GameTime
import "../scores/model/TransitionDetector.js" as Transitions
import "../scores/model/TransitionDedupe.js" as Dedupe
import "../scores/model/PregameReminderPolicy.js" as Reminders
import "../scores/model/CloseGamePolicy.js" as CloseGame
import "../scores/model/NotificationModel.js" as Notifications

// Follow the live slate independently of the calendar. Defer checks so the
// score and spoiler projections settle before any messages are constructed.
QtObject {
    id: alerts
    required property var owner
    readonly property NoticeHistory notices: NoticeHistory { owner: alerts.owner }
    readonly property var catalog: owner.liveMode ? owner.session.catalog : null
    readonly property var source: catalog?.source ?? null
    readonly property var favorites: catalog?.favoriteTeams ?? []
    readonly property var watches: catalog?.watches ?? ({})
    readonly property string reminderPolicy: [owner.daily?.reminderMinutes, owner.daily?.reminders,
        JSON.stringify(owner.daily?.prefs.teamAlerts)].join("/")
    property var previous: ({})
    property var history: Dedupe.createDefaults()
    property bool saveFailed: false
    property double nextReminder: Infinity
    property bool ready: false
    // Fetch listings shortly before a reminder, even when another day is
    // visible. Keep the demand until kickoff only for an actual reminder.
    readonly property var upcomingIds: Object.values(previous).filter(row => row.nearby
        && Notifications.gameEventEnabled("pregame-reminder", row.game, favorites, watches, owner.daily, row.time)
        && owner.session.radio.canAnnounce(row.game.id)).map(row => row.game.id)

    Component.onCompleted: {
        if (!catalog)
            return;
        // Qt exposes a QVariantList as an array-like sequence. Materialize it
        // before passing it to Sportray's strict Array.isArray validation.
        const saved = owner.profile?.settings.alertHistory;
        history = Dedupe.normalizeState({schemaVersion: saved?.schemaVersion,
            fingerprints: Array.from(saved?.fingerprints ?? [])}, source.nowMs).state;
        ready = true;
        Qt.callLater(check);
    }
    onReminderPolicyChanged: Qt.callLater(check)
    onFavoritesChanged: Qt.callLater(check)
    onWatchesChanged: Qt.callLater(check)
    readonly property Connections updates: Connections {
        target: alerts.source
        function onLiveGamesChanged() { Qt.callLater(alerts.check); }
        function onLiveStatusByLeagueChanged() { Qt.callLater(alerts.check); }
        function onEnabledChanged() { alerts.reset(); }
        function onNowMsChanged() {
            if (alerts.source.nowMs >= alerts.nextReminder)
                Qt.callLater(alerts.check);
        }
    }

    function reset() {
        previous = {};
        nextReminder = Infinity;
        Qt.callLater(check);
    }

    function check() {
        if (!ready || !source)
            return;
        const now = source.nowMs;
        const rows = {};
        const events = [];
        let deadline = Infinity;
        for (const game of source.liveGames) {
            const status = source.liveStatusByLeague[game.league];
            if (status?.state !== "fresh" || status.errorCode
                    || !Notifications.isAdmittedGame(game, favorites, watches, now))
                continue;
            // A provider switch may leave an MLB game with a stable published
            // ID and a different raw ID. Compare the published identities.
            const snapshot = Object.assign({}, game);
            if (game.league === "mlb" && game.id.startsWith("mlb:"))
                snapshot.providerGameId = game.id.slice(4);
            if (!Transitions.isUsableGame(snapshot))
                continue;
            const prior = previous[game.id];
            const before = prior?.day === status.date ? prior.game : null;
            const lead = Notifications.reminderLead(game, favorites, watches, owner.daily, now);
            rows[game.id] = {day: status.date, game: snapshot, lead, time: now};
            for (const event of Transitions.detect(before, snapshot)) {
                if (event.type === "game-final" || event.type === "game-start" || (event.type === "score-change"
                        && ["live", "intermission"].includes(snapshot.status)))
                    events.push(event);
            }
            const close = CloseGame.detect(before, snapshot, source.today);
            if (close)
                events.push(close);
            if (lead && game.status === "scheduled" && game.timeKnown !== false) {
                const start = Date.parse(game.startTime);
                const due = start - lead * 60000;
                const prepare = due - 3 * 60000;
                const row = rows[game.id];
                if (prepare > now) {
                    deadline = Math.min(deadline, prepare);
                } else if (due > now) {
                    row.nearby = true;
                    deadline = Math.min(deadline, due);
                } else if (start > now && before?.status === "scheduled" && before.timeKnown !== false
                        && before.startTime === game.startTime && prior.lead === lead
                        && before.awayTeam.id === game.awayTeam.id && before.homeTeam.id === game.homeTeam.id
                        && (prior.time < due || prior.reminded)) {
                    row.nearby = row.reminded = true;
                    deadline = Math.min(deadline, start);
                    if (prior.time < due)
                        events.push(...Reminders.eligibleEvents([game], lead, now, source.today));
                }
            }
        }
        previous = rows;
        nextReminder = deadline;
        if (events.length)
            deliver(events, now);
    }

    function deliver(events, now) {
        const accepted = Dedupe.acceptEvents(history, events, now);
        if (!accepted.events.length)
            return;
        history = accepted.state;
        // Write before queueing, including suppressed fingerprints. A failed
        // write still mutes the event in memory and retries with the next one.
        saveFailed = !owner.profile?.save({alertHistory: history});
        if (saveFailed)
            return;
        for (const event of accepted.events) {
            const id = event.gameId;
            const row = previous[id];
            if (!canDeliver(id, event.type, row.day))
                continue;
            const game = row.game;
            const away = game.awayTeam.abbreviation || game.awayTeam.name || game.awayTeam.id;
            const home = game.homeTeam.abbreviation || game.homeTeam.name || game.homeTeam.id;
            let message;
            if (event.type === "pregame-reminder") {
                message = qsTr("%1 at %2   ·   %3").arg(away).arg(home)
                    .arg(GameTime.format(event.startTimeMs));
            } else if (event.type === "game-start") {
                message = qsTr("Game started   ·   %1 at %2").arg(away).arg(home);
            } else {
                const title = event.type === "game-final" ? qsTr("Final")
                    : event.type === "close-game" ? qsTr("Close game") : qsTr("Score");
                message = qsTr("%1   ·   %2 %3 – %4 %5").arg(title).arg(away)
                    .arg(event.awayScore ?? "–").arg(event.homeScore ?? "–").arg(home);
            }
            owner.queueGameNotice(id, message, true, event.type, row.day);
        }
    }

    function options(id) {
        const radio = owner.session.radio;
        const feeds = radio.reminderFeeds(id);
        const dvr = owner.dvr;
        const game = radio.liveGames[id];
        const booked = dvr.teams.owned.some(s => s.enabled && (s.teamGame === id
            || s.teamGame === game?.providerId || (game?.league === "MLB"
                && catalog.recordingData.games.some(g => g.key === s.teamGame && g.a === game.a
                    && g.b === game.b && g.start === game.start))));
        return {listen: !!feeds.length && radio.linkedId !== id && owner.session.player.ready,
                record: !!feeds.length && dvr.available && !booked, booked};
    }

    function activate(id, day, action) {
        if (owner.noticeGame === id && owner.noticeDay === day && owner.noticeType === "pregame-reminder")
            owner.dismissNotice();
        if (!owner.visible || !owner.active)
            owner.restoreMain();
        if (!canDeliver(id, "pregame-reminder", day)) {
            owner.notify(qsTr("This reminder is no longer current."));
            return;
        }
        // A notification can arrive while a form contains unsaved edits.
        if (!["", "Details", "Broadcasts"].includes(owner.overlay) || owner.dvr.pending === "freeze") {
            owner.notify(qsTr("Finish the open dialog before switching games."));
            return;
        }
        if (action === "open" || action === "details" || action === "gameDay") {
            owner.openLiveGame(id, day, action === "gameDay" ? "gameDay" : true);
            return;
        }
        const choices = options(id);
        if (!(action === "listen" && choices.listen) && !(action === "record" && choices.record)) {
            owner.openLiveGame(id, day, true);
            owner.notify(action === "record" && choices.booked ? qsTr("Already scheduled by team.")
                : qsTr("That broadcast action is no longer available."));
            return;
        }
        // These actions require the current live row. Never act on the game
        // featured behind the alert or fall back to the last tuned station.
        if (owner.compact)
            owner.switchSize();
        owner.navigate(1);
        catalog.dateKey = "";
        const radio = owner.session.radio;
        const feeds = radio.reminderFeeds(id);
        if (catalog.games[id]?.gameDay !== day || !feeds.length) {
            owner.notify(qsTr("This broadcast is no longer available."));
            return;
        }
        if (action === "record") {
            owner.dvr.openRecord("once", feeds[0].station, id);
        } else if (feeds.length === 1 && !feeds[0].note && !owner.session.player.hasSession
                   && !["Team radio", "UK radio slot"].includes(feeds[0].reason)) {
            radio.playBroadcast(id, feeds[0].station);
        } else {
            radio.pairingId = id;
            owner.overlay = "Broadcasts";
        }
    }

    // Recheck the live projection and preferences when a queued notice leaves.
    function canDeliver(id, type, day) {
        const game = source?.liveGames.find(item => item.id === id);
        const status = game && source.liveStatusByLeague[game.league];
        if (type === "pregame-reminder") {
            const row = previous[id];
            if (!row?.reminded || game?.status !== "scheduled" || game.timeKnown === false
                    || row.day !== day || row.game.startTime !== game.startTime
                    || row.lead !== Notifications.reminderLead(game, favorites, watches, owner.daily, source.nowMs)
                    || row.game.awayTeam.id !== game.awayTeam.id || row.game.homeTeam.id !== game.homeTeam.id
                    || Date.parse(game.startTime) <= source.nowMs)
                return false;
        }
        return status?.state === "fresh" && !status.errorCode && status.date === day
            && Notifications.gameEventEnabled(type, game, favorites, watches, owner.daily, source.nowMs)
            && owner.session.radio.canAnnounce(id);
    }
}

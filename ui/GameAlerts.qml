import QtQuick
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
    readonly property var catalog: owner.liveMode ? owner.session.catalog : null
    readonly property var source: catalog?.source ?? null
    readonly property var favorites: catalog?.favoriteTeams ?? []
    readonly property var watches: catalog?.watches ?? ({})
    readonly property int lead: owner.daily?.reminderMinutes ?? 0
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
    onLeadChanged: Qt.callLater(check)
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
        const pending = [];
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
                        pending.push(game);
                }
            }
        }
        previous = rows;
        nextReminder = deadline;
        // Filtering by favorites, watches, freshness and lead time happens above.
        // Leave eligibility enabled even when quiet or muted to consume events.
        if (pending.length)
            events.push(...Reminders.eligibleEvents(pending, lead, now, source.today));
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
                    .arg(Qt.formatTime(new Date(event.startTimeMs), "h:mm AP"));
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

    // Recheck the live projection and preferences when a queued notice leaves.
    function canDeliver(id, type, day) {
        const game = source?.liveGames.find(item => item.id === id);
        const status = game && source.liveStatusByLeague[game.league];
        if (type === "pregame-reminder") {
            const row = previous[id];
            if (!row?.reminded || game?.status !== "scheduled" || game.timeKnown === false
                    || row.day !== day || row.game.startTime !== game.startTime
                    || row.game.awayTeam.id !== game.awayTeam.id || row.game.homeTeam.id !== game.homeTeam.id
                    || Date.parse(game.startTime) <= source.nowMs)
                return false;
        }
        return status?.state === "fresh" && !status.errorCode && status.date === day
            && Notifications.gameEventEnabled(type, game, favorites, watches, owner.daily, source.nowMs)
            && owner.session.radio.canAnnounce(id);
    }
}

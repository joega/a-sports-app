import QtQuick
import "../scores/model/TransitionDetector.js" as Transitions
import "../scores/model/TransitionDedupe.js" as Dedupe
import "../scores/model/PregameReminderPolicy.js" as Reminders

// Observe the session scoreboard. No independent clock, requests or archive
// snapshots. Let catalog.following and the spoiler projection settle first.
QtObject {
    id: alerts
    required property var owner
    readonly property var catalog: owner.liveMode ? owner.session.catalog : null
    readonly property var source: catalog?.source ?? null
    readonly property var following: catalog?.following ?? []
    readonly property int lead: owner.daily?.reminderMinutes ?? 0
    readonly property bool current: !!source && !source.dateKey
    property var previous: ({})
    property var history: Dedupe.createDefaults()
    property bool saveFailed: false
    property double nextReminder: Infinity
    property bool ready: false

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
    onCurrentChanged: reset()
    onLeadChanged: Qt.callLater(check)
    onFollowingChanged: Qt.callLater(check)
    readonly property Connections updates: Connections {
        target: alerts.source
        function onGamesChanged() { Qt.callLater(alerts.check); }
        function onStatusByLeagueChanged() { Qt.callLater(alerts.check); }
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
        if (!ready || !current)
            return;
        const now = source.nowMs;
        const ids = new Set(following);
        const rows = {};
        const events = [];
        const pending = [];
        let deadline = Infinity;
        for (const game of source.games) {
            const status = source.statusByLeague[game.league];
            if (!ids.has(game.id) || status?.state !== "fresh" || status.errorCode)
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
                if (event.type === "game-final" || (event.type === "score-change"
                        && ["live", "intermission"].includes(snapshot.status)))
                    events.push(event);
            }
            if (lead && game.status === "scheduled") {
                const due = Date.parse(game.startTime) - lead * 60000;
                if (due > now)
                    deadline = Math.min(deadline, due);
                else if (before?.status === "scheduled" && before.startTime === game.startTime
                         && prior.lead === lead && prior.time < due)
                    pending.push(game);
            }
        }
        previous = rows;
        nextReminder = deadline;
        // Filtering by Following, freshness and lead time happens above.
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
        const prefs = owner.daily;
        if (saveFailed || !prefs?.alerts || prefs.quietAt(now))
            return;
        for (const event of accepted.events) {
            const id = event.gameId;
            if (!owner.session.radio.canAnnounce(id))
                continue;
            const game = previous[id].game;
            const away = game.awayTeam.abbreviation || game.awayTeam.name || game.awayTeam.id;
            const home = game.homeTeam.abbreviation || game.homeTeam.name || game.homeTeam.id;
            let message;
            if (event.type === "pregame-reminder") {
                message = away + " at " + home + "   ·   " + Qt.formatTime(new Date(event.startTimeMs), "h:mm AP");
            } else {
                const isFinal = event.type === "game-final";
                if (isFinal ? !prefs.finalAlerts : !prefs.scoreAlerts)
                    continue;
                message = (isFinal ? "Final" : "Score") + "   ·   " + away + " " + (event.awayScore ?? "–")
                    + " – " + (event.homeScore ?? "–") + " " + home;
            }
            owner.queueGameNotice(id, message, true);
        }
    }
}

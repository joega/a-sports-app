import QtQuick
import "TeamPlans.js" as Planner

// Only the desktop discovers games. Once saved, the ordinary recorder owns
// the timed captures, including when the login service outlives the window.
QtObject {
    id: recorder
    objectName: "teamRecorder"
    required property var controller
    readonly property var owner: controller.owner
    readonly property var session: owner.session
    readonly property var catalog: session?.catalog
    readonly property var profile: owner.liveMode ? owner.profile : null
    readonly property var rules: profile?.settings.teamRecordings ?? ({})
    readonly property var skips: profile?.settings.teamRecordSkips ?? ({})
    readonly property var owned: controller.schedules.filter(row => !!row.teamGame)
    readonly property bool enabled: !!profile && (Object.keys(rules).length > 0 || owned.length > 0)
    readonly property var data: enabled ? catalog.recordingData : null
    readonly property var pages: enabled ? catalog.source.clubs.pages : null
    readonly property bool busy: !!sending
    property var sending: null
    property var failures: ({})
    property var plans: []
    property string problem: ""
    property string summary: ""
    readonly property Timer check: Timer {
        interval: 15000
        repeat: true
        running: recorder.enabled
        onTriggered: recorder.refresh()
    }
    readonly property Timer settle: Timer {
        interval: 120
        onTriggered: recorder.refresh()
    }
    function update() {
        if (enabled || plans.length || summary)
            settle.restart();
    }
    onRulesChanged: update()
    onSkipsChanged: update()
    onOwnedChanged: update()
    onDataChanged: update()
    onPagesChanged: update()
    readonly property Connections events: Connections {
        target: recorder.controller
        function onAvailableChanged() { recorder.update(); }
        function onBusyChanged() { if (!recorder.controller.busy) recorder.update(); }
    }

    function save(changes) {
        if (!profile || !session.save(changes)) {
            problem = profile?.error || "Unable to save team recording preferences.";
            return false;
        }
        failures = {};
        problem = "";
        update();
        return true;
    }
    function saveRule(teamId, rule) {
        const next = Object.assign({}, rules);
        if (rule)
            next[teamId] = rule;
        else
            delete next[teamId];
        return save({teamRecordings:next, teamRecordSkips:Object.keys(next).length ? activeSkips() : {}});
    }
    function activeSkips() {
        const next = {};
        for (const [key, until] of Object.entries(skips))
            if (until > Date.now())
                next[key] = until;
        return next;
    }
    function setSkipped(key, skip) {
        const plan = plans.find(row => row.key === key && row.canSkip);
        if (!plan)
            return false;
        const next = activeSkips();
        if (skip)
            next[key] = Math.max(Date.now(), plan.start) + 7 * 86400000;
        else
            delete next[key];
        return save({teamRecordSkips:next});
    }

    function finish(error) {
        if (!sending)
            return;
        if (error) {
            failures[sending.key] = {error, until:Date.now() + 60000};
            problem = error;
        } else {
            delete failures[sending.key];
        }
        sending = null;
        update();
    }
    function refresh() {
        if (!enabled) {
            plans = [];
            summary = "";
            return;
        }
        if (!session?.loaded || !data || busy)
            return;
        const now = Date.now();
        const radio = session.radio, clubs = catalog.source.clubs;
        const unavailable = new Set(), checking = new Set();
        for (const id of Object.keys(clubs.sources(data.demand))) {
            if (!pages[id])
                for (const game of data.demand)
                    if (game.a === id || game.b === id) {
                        unavailable.add(game.key);
                        if (clubs.pending[id])
                            checking.add(game.key);
                    }
        }
        // A live game from a different league can share the team's station.
        // Reuse that live slate without requesting extra days for unrelated leagues.
        const tracked = Object.keys(rules).map(team => team.split(":")[0]);
        const slate = data.games.concat(Object.values(catalog.liveGames).filter(game =>
            !tracked.includes(game.league.toLowerCase())));
        const result = Planner.reconcile({data, rules, skips, now, unavailable, checking, slate,
            schedules:owned, leagues:catalog.enabledLeagues, favorites:catalog.favoriteTeams,
            names:catalog.teams, stations:catalog.stationIds,
            teamStations:radio.teamStations, overrides:radio.overrides, flags:radio.flags,
            listings:data.radio.concat(clubs.matches(slate)), currentClubs:Object.keys(pages)});
        const errors = {};
        let next = null;
        for (const item of result.actions) {
            const failure = failures[item.key];
            if (failure && failure.until > now) {
                errors[item.key] = failure;
                if (item.plan) {
                    const booked = owned.find(row => row.teamGame === item.key);
                    if (booked)
                        item.plan.stationId = booked.stationId;
                    item.plan.status = booked ? "Update failed · previous booking kept" : "Not scheduled";
                }
            } else if (!next) {
                next = item;
            }
        }
        if (Object.keys(failures).length)
            problem = Object.values(errors)[0]?.error || "";
        failures = errors;
        // Keep a scrolled list and its focused control stable on clock ticks.
        if (JSON.stringify(plans) !== JSON.stringify(result.plans))
            plans = result.plans;
        const count = plans.filter(p => p.scheduled).length;
        const disabled = Object.keys(rules).some(team => !catalog.enabledLeagues.includes(team.split(":")[0]));
        summary = disabled ? "Rules in disabled leagues are paused. Enable the league to resume."
            : !Object.keys(rules).length ? "" : plans.length ? count + " of " + plans.length + (plans.length === 1 ? " game scheduled" : " games scheduled")
            : Object.values(catalog.source.teamFeed.slates).some(days => days.some(day => !day.fresh))
                ? "Waiting for current schedules…" : "No upcoming games in this window.";
        if (!next || !controller.available || controller.busy || owner.quitting || owner.migration?.busy
                || ["Record", "Recorder", "Metadata"].includes(owner.overlay))
            return;
        sending = next;
        if (!controller.send(next.action, next.fields))
            finish(controller.problem || "Recorder unavailable.");
    }
}

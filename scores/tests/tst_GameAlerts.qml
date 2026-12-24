import QtQuick
import QtTest
import "qrc:/scores/model/CloseGamePolicy.js" as CloseGame
import "../../ui" as UI
import "qrc:/scores" as Scores
import "qrc:/scores/model/TransitionDedupe.js" as Dedupe

TestCase {
    id: test
    name: "GameAlerts"
    readonly property double start: new Date(2026, 5, 12, 18, 0).getTime()
    readonly property string id1: "nhl:912"

    Component {
        id: harness
        QtObject {
            id: host
            property bool liveMode: true
            property var messages: []
            property bool blocked: false
            property var favorites: ["nhl:6"]
            property var watches: ({})
            property var leagues: []
            property var saved: ({})
            property int writes: 0
            property bool writable: true
            property var profile: QtObject {
                readonly property var settings: host.saved
                function save(patch) {
                    ++host.writes;
                    if (host.writable)
                        host.saved = patch;
                    return host.writable;
                }
            }
            property var daily: QtObject {
                property var prefs: ({})
                property bool alerts: true
                property bool scoreAlerts: true
                property bool finalAlerts: true
                property int reminderMinutes: 15
                property bool reminders: true
                property bool quietHours: false
                function quietAt(now) { return quietHours; }
            }
            property var session: QtObject {
                property var catalog: QtObject {
                    readonly property var source: host.feed
                    readonly property var favoriteTeams: host.favorites
                    readonly property var watches: host.watches
                    readonly property var followedLeagues: host.leagues
                }
                property var radio: QtObject {
                    function canAnnounce(id) { return !host.blocked; }
                }
            }
            property var feed: Scores.LiveScores { keepLive: true; leagues: ["nhl", "mlb"]; nowMs: test.start + (host.saved.alertHistory ? 10000 : 0) }
            property var service: UI.GameAlerts { owner: host }
            function queueGameNotice(gameId, text, nativeAlert, type, day) {
                host.messages.push({gameId, text, nativeAlert, type, day});
            }
        }
    }

    function init() { failOnWarning(/.*/); }

    function make(saved = {}) {
        const host = createTemporaryObject(harness, this, {saved});
        verify(host !== null);
        wait(0);
        return host;
    }

    function game(score, status = "live") {
        return {id: id1, league: "nhl", providerGameId: "912", isValid: true,
            awayTeam: {id: "nhl:10", abbreviation: "TOR"}, homeTeam: {id: "nhl:6", abbreviation: "BOS"},
            status, awayScore: score, homeScore: score === null ? null : 2,
            period: status === "live" ? 3 : null, clock: status === "live" ? "4:30" : null,
            startTime: new Date(start + 16 * 60000).toISOString()};
    }

    function publish(host, score, status = "live", error = "") {
        host.feed.applyFixture("nhl", [game(score, status)], host.feed.nowMs + 1000, error);
        wait(0);
    }

    function test_transitionsAndRestart() {
        const host = make();
        publish(host, 0);
        compare(host.writes, 0);
        publish(host, 1);
        compare(host.messages.length, 1);
        compare(host.messages[0].gameId, id1);
        verify(host.messages[0].nativeAlert);
        verify(host.messages[0].text.includes("TOR 1"));
        publish(host, 1);
        compare(host.writes, 1);
        publish(host, 3, "final");
        compare(host.messages.length, 2);
        verify(host.messages[1].text.includes("Final"));
        const restart = make(host.saved);
        publish(restart, 0);
        publish(restart, 1);
        publish(restart, 3, "final");
        compare(restart.messages.length, 0);
        compare(restart.writes, 0);
    }

    function test_historyKeepsLatestOccurrenceAndExpiresOldAlerts() {
        const entries = [
            {fingerprint: "1:start", seenAt: 1},
            {fingerprint: "2:final", seenAt: 2},
            {fingerprint: "1:start", seenAt: 3}
        ];
        for (let i = 4; i <= 8; ++i)
            entries.push({fingerprint: "3:score:" + i + ":0", seenAt: i});
        const limits = {maxFingerprints: 4, maxAgeMs: 7};
        const saved = Dedupe.normalizeState({schemaVersion: 1, fingerprints: entries}, 8, limits).state;
        compare(saved.fingerprints.map(e => e.seenAt), [3, 6, 7, 8]);
        compare(Dedupe.normalizeState(saved, 11, limits).state.fingerprints.map(e => e.seenAt), [6, 7, 8]);
    }

    function test_busySlateAndRestart() {
        const host = make();
        host.daily.prefs = {startAlerts: true};
        host.daily.scoreAlerts = false;
        publish(host, null, "scheduled");
        publish(host, 0);
        publish(host, 3, "final");
        compare(host.messages.map(m => m.type), ["game-start", "game-final"]);

        // Even muted scores count toward the shared history limit.
        for (let i = 0; i <= 130; ++i) {
            const other = Object.assign(game(i), {id: "nhl:913", providerGameId: "913"});
            host.feed.applyFixture("nhl", [other], host.feed.nowMs + 1);
            wait(0);
        }
        compare(host.saved.alertHistory.fingerprints.length, 128);
        compare(host.messages.length, 2);
        const restart = make(host.saved);
        compare(restart.service.history.fingerprints.length, 128);
        restart.daily.prefs = host.daily.prefs;
        restart.daily.scoreAlerts = false;
        publish(restart, null, "scheduled");
        publish(restart, 0);
        publish(restart, 3, "final");
        compare(restart.messages.length, 0);
    }

    function test_providerSwitch() {
        const host = make();
        host.favorites = ["mlb:2"];
        const baseball = Object.assign(game(1), {league: "mlb", id: "mlb:710", providerGameId: "710",
            awayTeam: {id: "mlb:10", abbreviation: "NYY"}, homeTeam: {id: "mlb:2", abbreviation: "BOS"}});
        host.feed.applyFixture("mlb", [baseball], start);
        wait(0);
        host.feed.applyFixture("mlb", [Object.assign({}, baseball, {providerGameId: "950", homeScore: 3})],
                               start + 1000);
        wait(0);
        compare(host.messages.length, 1);
        compare(host.messages[0].gameId, "mlb:710");
    }

    function test_suppression() {
        const host = make();
        publish(host, 0);
        host.daily.quietHours = true;
        publish(host, 1);
        host.daily.quietHours = false;
        host.blocked = true;
        publish(host, 2);
        host.blocked = false;
        host.daily.alerts = false;
        publish(host, 3);
        host.daily.alerts = true;
        host.daily.scoreAlerts = false;
        publish(host, 4);
        host.daily.scoreAlerts = true;
        for (let i = 1; i <= 4; ++i)
            publish(host, i);
        host.daily.finalAlerts = false;
        publish(host, 5, "final");
        compare(host.messages.length, 0);
        compare(host.saved.alertHistory.fingerprints.length, 6);
        host.daily.finalAlerts = true;
        publish(host, 5);
        publish(host, 5, "final");
        compare(host.messages.length, 0);
    }

    function test_staleAndHistorical() {
        const host = make();
        publish(host, 0);
        publish(host, 1, "live", "unavailable");
        publish(host, 2);
        compare(host.messages.length, 0);
        host.feed.dateKey = "20260613";
        publish(host, 3);
        publish(host, 4, "final");
        compare(host.writes, 0);
        host.feed.applyFixture("nhl", [game(3)], host.feed.nowMs + 1000, "", true);
        wait(0);
        compare(host.messages.length, 1);
        compare(host.messages[0].day, "20260612");
        compare(host.messages[0].type, "score-change");
        host.feed.dateKey = "";
        wait(0);
        compare(host.writes, 1);
        publish(host, 3);
        compare(host.messages.length, 1);
        host.feed.roll(start + 3600000);
        wait(0);
        publish(host, 6, "final");
        compare(host.messages.length, 1);
    }

    function test_overnightWhileBrowsing() {
        const host = make();
        const midnight = new Date(2026, 5, 13).getTime();
        host.feed.applyFixture("nhl", [game(0)], midnight - 1000);
        wait(0);
        host.feed.dateKey = "20260614";
        host.feed.applyFixture("nhl", [game(1)], midnight + 1000, "", true);
        wait(0);
        compare(host.messages.length, 1);
        compare(host.messages[0].day, "20260612");
        host.blocked = true;
        host.feed.applyFixture("nhl", [game(2)], midnight + 2000, "", true);
        wait(0);
        host.feed.dateKey = "";
        host.blocked = false;
        wait(0);
        compare(host.messages.length, 1);
    }

    function test_following() {
        const host = make();
        host.favorites = [];
        publish(host, 0);
        publish(host, 1);
        compare(host.writes, 0);
        host.watches = {[id1]: start + 4000};
        wait(0);
        publish(host, 2);
        compare(host.messages.length, 1);
        // The watch expires exactly on this update.
        host.leagues = ["nhl"];
        wait(0);
        publish(host, 3);
        compare(host.messages.length, 1);
        compare(host.writes, 1);
    }

    function test_closeThresholds() {
        for (const [league, period, early, late, margin] of [
                ["nhl", 3, "05:01", "05:00", 1],
                ["nfl", 4, "5:01", "5:00", 8],
                ["college-football", 4, "5:01", "5:00", 8],
                ["nba", 4, "3:00.1", "3:00", 5],
                ["mens-college-basketball", 2, "3:01", "23.5", 5],
                ["eng.1", 2, "74'", "75'", 1],
                ["usa.1", 2, "74'", "90'+3'", 1]]) {
            const row = {league, period, status: "live", awayScore: 0, homeScore: margin, clock: late};
            verify(CloseGame.isClose(row), league);
            for (const patch of [{period: period - 1}, {clock: early}, {clock: null}, {clock: "1:61"},
                                 {homeScore: margin + 1}, {awayScore: null}, {status: "final"}])
                verify(!CloseGame.isClose(Object.assign({}, row, patch)), league);
        }
        verify(CloseGame.isClose(Object.assign(game(2), {period: 4, clock: null})));
        const mlb = Object.assign(game(1), {league: "mlb", period: 7, clock: null});
        verify(!CloseGame.isClose(mlb));
        mlb.period = 8;
        verify(CloseGame.isClose(mlb));
        mlb.awayScore = 0;
        verify(!CloseGame.isClose(mlb));
    }

    function test_clockCrossingAndSuppression() {
        for (const mode of ["enabled", "quiet", "protected", "disabled", "override"]) {
            const host = make();
            host.daily.prefs = {closeAlerts: mode !== "disabled", teamAlerts: mode === "override"
                ? {"nhl:6": {closeAlerts: false}} : {}};
            host.daily.quietHours = mode === "quiet";
            host.blocked = mode === "protected";
            for (const clock of ["5:01", "5:00", "4:59"]) {
                const snapshot = Object.assign(game(2), {clock});
                host.feed.applyFixture("nhl", [snapshot], host.feed.nowMs + 1000, "");
                wait(0);
                if (clock === "5:01")
                    compare(host.messages.length, 0);
                if (clock === "5:00") {
                    host.daily.quietHours = host.blocked = false;
                    host.daily.prefs = {closeAlerts: true};
                }
            }
            compare(host.messages.length, mode === "enabled" ? 1 : 0, mode);
            if (mode === "enabled")
                compare(host.messages[0].type, "close-game");
        }
    }

    function test_startAndClose() {
        const host = make();
        host.daily.scoreAlerts = false;
        host.daily.prefs = {startAlerts: true, closeAlerts: true};
        publish(host, null, "scheduled");
        publish(host, 0);
        compare(host.messages.length, 1);
        compare(host.messages[0].type, "game-start");
        publish(host, 1, "intermission");
        compare(host.messages.length, 1);
        publish(host, 1);
        compare(host.messages.length, 2);
        compare(host.messages[1].type, "close-game");
        verify(host.messages[1].text.includes("TOR 1"));
        publish(host, 2);
        publish(host, 4);
        publish(host, 3);
        compare(host.messages.length, 2);

        const restart = make(host.saved);
        restart.daily.prefs = host.daily.prefs;
        restart.daily.scoreAlerts = false;
        publish(restart, null, "scheduled");
        publish(restart, 0);
        publish(restart, 1);
        compare(restart.messages.length, 0);
        compare(restart.writes, 0);
    }

    function test_overlappingFavoritesAndWatch() {
        const host = make();
        host.favorites = ["nhl:10", "nhl:6"];
        host.daily.prefs = {teamAlerts: {
            "nhl:10": {startAlerts: true, scoreAlerts: false, finalAlerts: false},
            "nhl:6": {startAlerts: true, scoreAlerts: false, closeAlerts: true}
        }};
        publish(host, null, "scheduled");
        publish(host, 0);
        publish(host, 1);
        compare(host.messages.length, 2);
        compare(host.messages[0].type, "game-start");
        compare(host.messages[1].type, "close-game");
        host.watches = {[id1]: start + 60000};
        publish(host, 2);
        compare(host.messages.length, 3);
        compare(host.messages[2].type, "score-change");
        host.watches = {};
        publish(host, 3, "final");
        compare(host.messages.length, 4);
        compare(host.messages[3].type, "game-final");
        host.favorites = ["nhl:10"];
        verify(!host.service.canDeliver(id1, "game-final", "20260612"));
    }

    function test_snoozeAndDelayedDelivery() {
        const host = make();
        host.daily.prefs = {snoozedUntilMs: start + 3600000};
        publish(host, 0);
        publish(host, 1);
        compare(host.messages.length, 0);
        host.daily.prefs = {snoozedUntilMs: 0};
        publish(host, 2);
        publish(host, 1);
        compare(host.messages.length, 1);
        const eligible = () => host.service.canDeliver(id1, "score-change", "20260612");
        verify(eligible());
        verify(!host.service.canDeliver(id1, "score-change", "20260613"));
        host.blocked = true;
        verify(!eligible());
        host.blocked = false;
        host.daily.quietHours = true;
        verify(!eligible());
        host.daily.quietHours = false;
        host.daily.prefs = {snoozedUntilMs: host.feed.nowMs + 1000};
        verify(!eligible());
        host.feed.roll(host.feed.nowMs + 1000);
        verify(eligible());
        host.favorites = [];
        verify(!eligible());
    }

    function test_teamLeadsAndWatch() {
        const host = make();
        host.favorites = ["nhl:6", "nhl:10", "nhl:3"];
        host.daily.prefs = {teamAlerts: {
            "nhl:6": {reminders: true, reminderMinutes: 5},
            "nhl:10": {reminders: true, reminderMinutes: 30}
        }};
        const first = game(null, "scheduled");
        first.startTime = new Date(start + 31 * 60000).toISOString();
        const second = Object.assign({}, first, {id:"nhl:913", providerGameId:"913",
            awayTeam:{id:"nhl:4"}, homeTeam:{id:"nhl:3"}});
        host.feed.applyFixture("nhl", [first, second], start);
        wait(0);
        compare(host.service.upcomingIds, [id1]);
        host.feed.roll(start + 60000);
        wait(0);
        compare(host.messages.map(row => row.gameId), [id1]);
        host.feed.roll(start + 16 * 60000);
        wait(0);
        compare(host.messages.map(row => row.gameId), [id1, second.id]);
        host.feed.roll(start + 26 * 60000);
        wait(0);
        compare(host.messages.length, 2);

        const watched = make();
        watched.favorites = ["nhl:6", "nhl:10"];
        watched.daily.prefs = {teamAlerts: {
            "nhl:6": {reminders: true, reminderMinutes: 5},
            "nhl:10": {reminders: false, reminderMinutes: 60}
        }};
        publish(watched, null, "scheduled");
        compare(watched.service.previous[id1].lead, 5);
        watched.watches = {[id1]: start + 3600000};
        wait(0);
        compare(watched.service.previous[id1].lead, 15);
        watched.feed.roll(start + 60000);
        wait(0);
        compare(watched.messages.length, 1);
    }

    function test_editTeamLead() {
        const host = make();
        publish(host, null, "scheduled");
        host.daily.prefs = {teamAlerts: {"nhl:6": {reminders: true, reminderMinutes: 5}}};
        wait(0);
        compare(host.service.upcomingIds, []);
        host.feed.roll(start + 60000);
        wait(0);
        compare(host.messages.length, 0);
        host.feed.roll(start + 11 * 60000);
        wait(0);
        compare(host.messages.length, 1);
        host.daily.prefs = {};
        verify(!host.service.canDeliver(id1, "pregame-reminder", "20260612"));
    }

    function test_hourReminder() {
        const host = make();
        host.daily.reminderMinutes = 60;
        const row = game(null, "scheduled");
        row.startTime = new Date(start + 61 * 60000).toISOString();
        host.feed.applyFixture("nhl", [row], start);
        wait(0);
        host.feed.roll(start + 59999);
        wait(0);
        compare(host.messages.length, 0);
        host.feed.roll(start + 60000);
        wait(0);
        compare(host.messages.length, 1);
        compare(host.messages[0].type, "pregame-reminder");
        host.daily.prefs = {teamAlerts: {"nhl:6": {reminders: false}}};
        verify(!host.service.canDeliver(id1, "pregame-reminder", "20260612"));
        host.daily.prefs = {teamAlerts: {"nhl:6": {reminders: true}}};
        host.daily.reminders = false;
        verify(host.service.canDeliver(id1, "pregame-reminder", "20260612"));
        host.daily.prefs = {};
        verify(!host.service.canDeliver(id1, "pregame-reminder", "20260612"));
        host.daily.reminderMinutes = 0;
        verify(!host.service.canDeliver(id1, "pregame-reminder", "20260612"));
    }

    function test_prepareOnlyForEligibleReminders() {
        const host = make();
        const row = game(null, "scheduled");
        row.startTime = new Date(start + 20 * 60000).toISOString();
        host.feed.applyFixture("nhl", [row], start);
        wait(0);
        compare(host.service.upcomingIds, []);
        host.feed.roll(start + 2 * 60000);
        tryCompare(host.service, "upcomingIds", [id1]);
        host.daily.reminders = false;
        compare(host.service.upcomingIds, []);
        host.daily.prefs = {teamAlerts: {"nhl:6": {reminders: true}}};
        compare(host.service.upcomingIds, [id1]);
        host.blocked = true;
        compare(host.service.upcomingIds, []);
        host.blocked = false;
        host.feed.roll(start + 5 * 60000);
        wait(0);
        compare(host.messages.length, 1);
        const current = () => host.service.canDeliver(id1, "pregame-reminder", "20260612");
        verify(current());
        host.feed.applyFixture("nhl", [Object.assign({}, row, {
            startTime: new Date(start + 40 * 60000).toISOString()
        })], start + 6 * 60000);
        verify(!current());
        wait(0);
        verify(!current());
        compare(host.service.upcomingIds, []);
    }

    function test_tentativeAndExpiredReminders() {
        const host = make();
        const row = game(null, "scheduled");
        host.feed.applyFixture("nhl", [Object.assign({}, row, {timeKnown:false})], start);
        wait(0);
        compare(host.service.upcomingIds, []);
        host.feed.roll(start + 60000);
        wait(0);
        compare(host.messages.length, 0);
        const confirmed = make();
        publish(confirmed, null, "scheduled");
        confirmed.feed.roll(start + 60000);
        wait(0);
        compare(confirmed.messages.length, 1);
        confirmed.feed.roll(Date.parse(row.startTime));
        verify(!confirmed.service.canDeliver(id1, "pregame-reminder", "20260612"));
        tryCompare(confirmed.service, "upcomingIds", []);
    }

    function test_reminders() {
        const host = make();
        publish(host, null, "scheduled");
        host.feed.roll(start + 60000);
        wait(0);
        compare(host.messages.length, 1);
        verify(host.messages[0].text.includes("TOR at BOS"));
        for (let i = 1; i <= 4; ++i)
            host.feed.roll(start + 60000 + i * 1000);
        wait(0);
        compare(host.writes, 1);
        const muted = make();
        publish(muted, null, "scheduled");
        muted.daily.quietHours = true;
        muted.feed.roll(start + 60000);
        wait(0);
        muted.daily.quietHours = false;
        publish(muted, null, "scheduled");
        compare(muted.messages.length, 0);
        compare(muted.writes, 1);
        const inside = make();
        inside.feed.roll(start + 61000);
        publish(inside, null, "scheduled");
        publish(inside, null, "scheduled");
        compare(inside.messages.length, 0);
    }

    function test_writeFailureAndLimit() {
        const host = make();
        publish(host, 0);
        host.writable = false;
        publish(host, 1);
        verify(host.service.saveFailed);
        compare(host.messages.length, 0);
        host.writable = true;
        publish(host, 2);
        compare(host.messages.length, 1);
        compare(host.saved.alertHistory.fingerprints.length, 3);
        const events = Array.from({length: 160}, (_, i) => ({gameId: "nba:" + i, type: "game-final"}));
        compare(Dedupe.acceptEvents({}, events, start).state.fingerprints.length, 128);
    }
}

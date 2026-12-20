import QtQuick
import QtTest
import "../../ui" as UI
import "qrc:/scores" as Scores
import "qrc:/scores/model/TransitionDedupe.js" as Dedupe
import "qrc:/scores/model/FollowingGames.js" as Following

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
            property var watches: []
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
                property bool alerts: true
                property bool scoreAlerts: true
                property bool finalAlerts: true
                property int reminderMinutes: 15
                property bool quietHours: false
                function quietAt(now) { return quietHours; }
            }
            property var session: QtObject {
                property var catalog: QtObject {
                    readonly property var source: host.feed
                    readonly property var following: Following.select(host.feed.games, host.favorites,
                        host.watches, host.leagues).map(game => game.id)
                }
                property var radio: QtObject {
                    function canAnnounce(id) { return !host.blocked; }
                }
            }
            property var feed: Scores.LiveScores { leagues: ["nhl", "mlb"]; nowMs: test.start + (host.saved.alertHistory ? 10000 : 0) }
            property var service: UI.GameAlerts { owner: host }
            function queueGameNotice(gameId, text, nativeAlert) {
                host.messages.push({gameId, text, nativeAlert});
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

    function test_providerSwitch() {
        const host = make();
        host.leagues = ["mlb"];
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
        compare(host.saved.alertHistory.fingerprints.length, 5);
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
        host.feed.dateKey = "20260611";
        publish(host, 3);
        publish(host, 4, "final");
        host.feed.dateKey = "";
        wait(0);
        compare(host.writes, 0);
        publish(host, 5);
        compare(host.messages.length, 1);
        host.feed.roll(start + 3600000);
        wait(0);
        publish(host, 6, "final");
        compare(host.messages.length, 1);
    }

    function test_following() {
        const host = make();
        host.favorites = [];
        publish(host, 0);
        publish(host, 1);
        compare(host.writes, 0);
        host.watches = [{gameId: id1}];
        wait(0);
        publish(host, 2);
        compare(host.messages.length, 1);
        host.watches = [];
        host.leagues = ["nhl"];
        wait(0);
        publish(host, 3);
        compare(host.messages.length, 2);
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
        compare(host.saved.alertHistory.fingerprints.length, 2);
        const events = Array.from({length: 160}, (_, i) => ({gameId: "nba:" + i, type: "game-final"}));
        compare(Dedupe.acceptEvents({}, events, start).state.fingerprints.length, 128);
    }
}

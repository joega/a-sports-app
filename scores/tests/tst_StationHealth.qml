import QtQuick
import QtTest
import "../../ui" as UI

TestCase {
    name: "StationHealth"
    Component {
        id: harness
        QtObject {
            id: host
            property bool liveMode: true
            property var profile: QtObject { property var settings: ({}) }
            property var stationStore: QtObject {
                signal changed()
                function url(id) { return "https://example.invalid/private"; }
            }
            property var audioService: QtObject {
                property bool ready: true
                property string state: "idle"
                property bool stationUnavailable: false
                property string stationId: ""
                property string savedId: ""
                property int canceled: 0
                property var calls: []
                property bool accept: true
                signal stationChecked(string id, string status)
                function checkStation(id, url) {
                    calls.push([id, url]);
                    return accept;
                }
                function cancelStationCheck() { ++canceled; }
            }
            property var session: QtObject {
                property var favorites: ["missing", "custom-test", "b", "a"]
                property var catalog: QtObject {
                    property var stations: ({a: {}, b: {}, "custom-test": {custom:true}})
                    property var stationIds: Object.keys(stations)
                }
            }
            property var dvr: QtObject { property int activeCount: 0 }
            property var health: UI.StationHealth { owner: host }
        }
    }
    function make() {
        failOnWarning(/.*/);
        return createTemporaryObject(harness, this);
    }
    function test_automatic() {
        const host = make(), h = host.health, audio = host.audioService;
        h.poll(Date.now());
        compare(audio.calls.length, 0);
        host.profile.settings = {checkFavoriteStations:true};
        host.dvr.activeCount = 1;
        h.poll(Date.now());
        host.dvr.activeCount = 0;
        audio.state = "connecting";
        h.poll(Date.now());
        compare(audio.calls.length, 0);
        audio.state = "idle";
        h.poll(Date.now());
        h.poll(Date.now());
        compare(audio.calls, [["b", ""]]);
        audio.stationChecked("b", "ok");
        h.poll(Date.now());
        compare(h.current, "a");
        audio.stationChecked("a", "timeout");
        const at = h.results.a.at;
        compare(h.issues, ["a"]);
        h.poll(at + 29 * 60000);
        compare(audio.calls.length, 2);
        h.poll(at + 30 * 60000);
        compare(h.current, "a");
        host.profile.settings = {};
        compare(audio.canceled, 1);
        audio.stationChecked("a", "ok");
        verify(!h.results.a);
        h.poll(at + 6 * 3600000);
        compare(h.results, {});
    }
    function test_manualAndCancel() {
        const host = make(), h = host.health, audio = host.audioService;
        h.checkAll();
        compare(h.total, 2);
        compare(h.current, "a");
        audio.stationChecked("b", "ok");
        compare(h.current, "a");
        audio.stationChecked("a", "restricted");
        verify(h.failed("a"));
        tryCompare(h, "current", "b");
        compare(audio.calls, [["a", ""], ["b", ""]]);
        h.stop();
        compare(audio.canceled, 1);
        verify(!h.busy);
        audio.stationChecked("b", "ok");
        verify(!h.results.b);
        h.check("custom-test");
        compare(audio.calls[2][1], "https://example.invalid/private");
        audio.stationChecked("custom-test", "unsupported");
        verify(h.failed("custom-test"));
        verify(!JSON.stringify(h.results).includes("private"));
        h.check("custom-test");
        audio.stationId = "custom-test";
        host.stationStore.changed();
        compare(audio.canceled, 2);
        audio.state = "playing";
        verify(!h.results["custom-test"]);
        audio.stationId = "";
        audio.state = "connecting";
        audio.stationId = "custom-test";
        audio.state = "playing";
        compare(h.results["custom-test"].status, "ok");
        verify(h.failed("a"));
        h.check("a");
        audio.stationChecked("a", "ok");
        verify(!h.failed("a"));
    }
    function test_scopedRetry() {
        const host = make(), h = host.health, audio = host.audioService;
        const first = Date.now() - 60000;
        h.remember("b", "timeout", first);
        h.remember("custom-test", "restricted", first);
        h.checkAll(["custom-test", "b", "b", "missing"]);
        compare(h.total, 1);
        compare(audio.calls, [["b", ""]]);
        audio.stationChecked("b", "error");
        verify(h.failed("b"));
        compare(h.results.b.at, first);
        compare(h.label("b"), "Recheck failed");
        h.checkAll(h.issues);
        audio.stationChecked("b", "ok");
        compare(h.issues, ["custom-test"]);
        compare(h.label("b"), "Audio detected");
        h.checkAll(h.issues);
        verify(!h.busy);
        compare(audio.calls, [["b", ""], ["b", ""]]);
    }
    function test_issueQueueSurvivesRecovery() {
        const host = make(), h = host.health, audio = host.audioService;
        h.remember("b", "restricted", Date.now());
        h.remember("a", "timeout", Date.now());
        h.checkAll(h.issues);
        audio.stationChecked("b", "ok");
        compare(h.issues, ["a"]);
        tryCompare(h, "current", "a");
        audio.stationChecked("a", "ok");
        verify(!h.busy);
        compare(h.issues, []);
        compare(audio.calls, [["b", ""], ["a", ""]]);
    }
    function test_playbackAndFailure() {
        const host = make(), h = host.health, audio = host.audioService;
        audio.stationId = "b";
        audio.state = "recovering";
        verify(!h.failed("b"));
        audio.stationUnavailable = true;
        audio.state = "error";
        verify(h.failed("b"));
        h.check("b");
        audio.stationChecked("b", "ok");
        audio.stateChanged();
        verify(!h.failed("b"));
        h.check("b");
        audio.stationUnavailable = false;
        audio.state = "playing";
        compare(audio.canceled, 1);
        verify(!h.failed("b"));
        h.check("b");
        compare(audio.calls.length, 2);
        audio.accept = false;
        h.check("a");
        verify(!h.busy);
        verify(!h.failed("a"));
        compare(h.label("a"), "Check failed");
        audio.accept = true;
        h.checkAll();
        audio.ready = false;
        verify(!h.busy);
        compare(audio.canceled, 2);
    }
}

import QtQuick
import QtTest
import "../../ui" as Ui
import "../../ui/UpdateSafety.js" as Safety

Item {
    id: app
    width: 1000
    height: 780
    property string overlay: "Updates"
    property bool fromSettings: true
    property string typeface: Qt.application.font.family
    property color mint: "#7df4d2"
    property color dialogShade: "#ad061020"
    property color dialogSurface: "#fc10263c"
    property color divider: "#39ffffff"
    property bool liveMode: true
    property var profile: ({error: ""})
    property var migration: ({busy: false})
    property var audioService: ({syncing: false, outputBusy: false})
    property var dvr
    property var session
    property QtObject appUpdater: QtObject {
        property string version: "1.0"
        property string availableVersion: "1.1"
        property string installKind: "managed"
        property string state: "idle"
        property bool configured: true
        property bool automatic: false
        property bool busy: false
        property string message: "Check for a newer version."
        property string action: ""
        function check() { action = "check"; }
        function download() { action = "download"; }
        function setAutomatic(value) { automatic = value; }
        function restart() { action = "restart"; }
        function openRelease() { action = "release"; }
    }
    function updateBlockReason() { return Safety.blockReason(app, Date.now()); }

    Loader {
        id: loader
        anchors.fill: parent
        active: false
        sourceComponent: Ui.Updates {}
    }
    TestCase {
        name: "Updates"
        when: windowShown
        function init() {
            failOnWarning(/.*/);
            app.profile = {error: ""};
            app.migration = {busy: false};
            app.audioService = {syncing: false, outputBusy: false};
            app.session = {loaded: true, radio: {}, player: {ready: true, state: "idle"}, flushVolume: function() {}};
            app.dvr = {managed: false, available: true, reachable: true, teams: {}, recordings: [], schedules: [],
                       state: {activeCount: 0, schedules: [], recordings: []}};
            appUpdater.installKind = "managed";
            appUpdater.configured = true;
            appUpdater.state = "idle";
            appUpdater.busy = false;
            appUpdater.automatic = false;
            appUpdater.action = "";
            loader.active = true;
            tryCompare(loader, "status", Loader.Ready);
        }
        function cleanup() { loader.active = false; }
        function control(name) {
            const button = findChild(loader.item, name);
            verify(!!button, name);
            return button;
        }
        function click(name) {
            verify(waitForPolish(app.Window.window));
            const button = control(name);
            verify(button.visible && button.enabled, name);
            mouseClick(button);
        }
        function test_manual() {
            compare(appUpdater.action, "");
            compare(control("automaticUpdates").text, "Off");
            click("automaticUpdates");
            verify(appUpdater.automatic);
            click("checkUpdates");
            compare(appUpdater.action, "check");
            appUpdater.busy = true;
            verify(!control("checkUpdates").enabled);
            appUpdater.busy = false;
            appUpdater.state = "available";
            click("downloadUpdate");
            compare(appUpdater.action, "download");
            appUpdater.state = "staged";
            verify(!control("downloadUpdate").visible);
            app.dvr = Object.assign({}, app.dvr, {busy: true});
            verify(!control("restartUpdate").enabled);
            verify(control("updateBlockReason").visible);
            app.dvr = Object.assign({}, app.dvr, {busy: false});
            compare(appUpdater.action, "download");
            click("restartUpdate");
            compare(appUpdater.action, "restart");
        }
        function test_recheckAtClick() {
            appUpdater.state = "staged";
            verify(control("restartUpdate").enabled);
            // A recorder change after the button became enabled still blocks restart.
            app.dvr.state.activeCount = 1;
            click("restartUpdate");
            compare(appUpdater.action, "");
        }
        function test_portable() {
            appUpdater.installKind = "portable";
            appUpdater.state = "available";
            click("openRelease");
            compare(appUpdater.action, "release");
            click("downloadUpdate");
            compare(appUpdater.action, "download");
            appUpdater.state = "staged";
            verify(!control("restartUpdate").visible);
            click("openRelease");
            compare(appUpdater.action, "release");
        }
        function test_noChannel() {
            appUpdater.configured = false;
            verify(!control("automaticUpdates").visible);
            verify(!control("checkUpdates").visible);
            verify(control("updateStatus").text.includes("no trusted update channel"));
            appUpdater.installKind = "external";
            appUpdater.configured = true;
            appUpdater.state = "available";
            verify(control("updateStatus").text.includes("package manager"));
            verify(!control("downloadUpdate").visible);
            verify(!control("checkUpdates").visible);
        }
        function test_playback() {
            compare(updateBlockReason(), "");
            for (const state of ["playing", "paused", "connecting", "recovering", "interrupted", "buffering"]) {
                session.player.state = state;
                verify(!!updateBlockReason(), state);
            }
            session.player.state = "idle";
            session.player.delay = 5;
            verify(!!updateBlockReason());
            session.player.delay = 0;
            audioService.syncing = true;
            verify(!!updateBlockReason());
            audioService.syncing = false;
            dvr.previewing = true;
            verify(!!updateBlockReason());
        }
        function test_recorder() {
            dvr.managed = true;
            dvr.snapshotTime = Date.now();
            compare(updateBlockReason(), "");
            dvr.state.error = "Login recorder unavailable.";
            verify(!!updateBlockReason());
            dvr.state.error = "";
            dvr.snapshotTime -= 11000;
            verify(!!updateBlockReason());
            dvr.managed = false;
            for (const field of ["available", "reachable"]) {
                dvr[field] = false;
                verify(!!updateBlockReason());
                dvr[field] = true;
            }
            dvr.recordings = [{status: "recording"}];
            verify(!!updateBlockReason());
            dvr.recordings = [];
            delete dvr.state.activeCount;
            verify(!!updateBlockReason());
        }
        function test_profile() {
            migration.busy = true;
            verify(!!updateBlockReason());
            migration.busy = false;
            session.radio.protectionUnsaved = true;
            verify(!!updateBlockReason());
            session.radio.protectionUnsaved = false;
            app.profile = null;
            verify(!!updateBlockReason());
        }
        function test_schedule() {
            const now = Date.UTC(2026, 10, 1, 5, 20);
            const rule = {enabled: true, nextStart: "2026-11-01T01:32:00-04:00", preRollSeconds: 120};
            compare(Safety.scheduleBlockReason([rule], now - 1), "");
            verify(!!Safety.scheduleBlockReason([rule], now));
            rule.nextCaptureStart = "2026-11-01T01:19:00-04:00";
            verify(!!Safety.scheduleBlockReason([rule], now));
            rule.nextCaptureStart = "invalid";
            verify(!!Safety.scheduleBlockReason([rule], now));
            rule.enabled = false;
            compare(Safety.scheduleBlockReason([rule, {enabled: true, kind: "once", nextStart: ""}], now), "");
        }
    }
}

import QtQuick

// Session-only observations. A probe owns neither the player nor a recording.
QtObject {
    id: health
    required property var owner
    readonly property var service: owner.liveMode ? owner.audioService : null
    readonly property var session: owner.session
    readonly property var stations: session.catalog.stations
    readonly property var bundled: owner.liveMode ? session.catalog.stationIds.filter(id => !stations[id]?.custom) : []
    readonly property bool automatic: !!service && owner.profile?.settings.checkFavoriteStations === true
    readonly property bool ready: !!service?.ready
    property var results: ({})
    property string current: ""
    property bool background: false
    property var queue: []
    property int total: 0
    readonly property bool scanning: total > 0
    readonly property bool busy: !!current || scanning
    readonly property var issues: Object.keys(results).filter(failed)
    property double now: Date.now()
    property double resumeAt: 0
    property string editedWhileTuned: ""
    property string observedFailure: ""
    readonly property Timer clock: Timer {
        running: health.automatic || Object.keys(health.results).length > 0
        repeat: true
        interval: 60000
        onTriggered: health.poll(Date.now())
    }
    readonly property Timer next: Timer {
        interval: 650
        onTriggered: health.advance()
    }
    readonly property Connections replies: Connections {
        target: health.service
        function onStationChecked(id, status) { health.finish(id, status); }
        function onStateChanged() { health.observe(); }
    }
    readonly property Connections edits: Connections {
        target: health.service ? health.owner.stationStore : null
        function onChanged() {
            // A custom ID can survive a URL edit. Never carry its old result forward.
            if (health.service.stationId.startsWith("custom-"))
                health.editedWhileTuned = health.service.stationId;
            if (health.current.startsWith("custom-"))
                health.stop();
            const keep = {};
            for (const [id, row] of Object.entries(health.results))
                if (!id.startsWith("custom-"))
                    keep[id] = row;
            health.results = keep;
        }
    }
    onReadyChanged: if (!ready && busy) stop()
    onAutomaticChanged: if (!automatic && background) stop()

    function failed(id) {
        return ["unavailable", "timeout", "restricted", "unsupported", "invalid"].includes(results[id]?.status);
    }
    function label(id) {
        if (id && id === current)
            return qsTr("Checking…");
        if (results[id]?.inconclusive)
            return qsTr("Recheck failed");
        return ({ok: qsTr("Audio detected"), unavailable: qsTr("Unreachable"),
            timeout: qsTr("Timed out"), restricted: qsTr("Access denied"),
            unsupported: qsTr("No playable audio"), invalid: qsTr("Invalid stream"),
            error: qsTr("Check failed")})[results[id]?.status] ?? qsTr("Not checked");
    }
    function age(id) {
        const row = results[id];
        if (!row || current === id)
            return "";
        const minutes = Math.floor((now - row.at) / 60000);
        return minutes < 1 ? qsTr("Just now") : minutes < 60 ? qsTr("%1 min ago").arg(minutes)
            : qsTr("%1 h ago").arg(Math.floor(minutes / 60));
    }
    function remember(id, status, at) {
        if (!stations[id])
            return;
        results = Object.assign({}, results, {[id]: {status, at}});
    }
    function poll(time) {
        now = time;
        const keep = {};
        for (const [id, row] of Object.entries(results)) {
            const ttl = row.status === "ok" ? 6 * 3600000 : 30 * 60000;
            if (time >= row.at && time - row.at < ttl && stations[id])
                keep[id] = row;
        }
        if (Object.keys(keep).length !== Object.keys(results).length)
            results = keep;
        if (!automatic || !ready || busy || time < resumeAt || owner.dvr.activeCount
                || !["idle", "error"].includes(service.state))
            return;
        const id = session.favorites.find(key => bundled.includes(key) && !results[key]);
        if (id)
            begin(id, true);
    }
    function observe() {
        const id = service.stationId;
        // Rewind settings and metadata share the transport notification.
        // Do not reapply an old tune error after a successful recheck.
        if (id && service.stationUnavailable && observedFailure === id)
            return;
        observedFailure = service.stationUnavailable ? id : "";
        if (id !== editedWhileTuned)
            editedWhileTuned = "";
        if (!id || service.savedId || !stations[id] || editedWhileTuned === id)
            return;
        if (service.stationUnavailable || service.state === "playing") {
            const status = service.stationUnavailable ? "unavailable" : "ok";
            if (current === id) {
                service.cancelStationCheck();
                finish(id, status);
            } else if (results[id]?.status !== status)
                remember(id, status, Date.now());
        }
    }
    function begin(id, autoCheck) {
        current = id;
        background = autoCheck;
        if (id === service.stationId && service.state === "playing" && editedWhileTuned !== id) {
            finish(id, "ok");
            return;
        }
        const url = stations[id].custom ? owner.stationStore.url(id) : "";
        if (!service.checkStation(id, url))
            finish(id, "error");
    }
    function finish(id, status) {
        if (!id || current !== id)
            return;
        current = "";
        background = false;
        // A failed probe process tells us nothing about the stream. Keep
        // any existing failure (and its original expiry) for Other feeds.
        if (status === "error" && failed(id))
            results = Object.assign({}, results, {[id]: Object.assign({}, results[id], {inconclusive: true})});
        else
            remember(id, status, Date.now());
        if (queue.length)
            next.restart();
        else
            total = 0;
    }
    function stop() {
        next.stop();
        if (current)
            service?.cancelStationCheck();
        queue = [];
        total = 0;
        background = false;
        current = "";
        resumeAt = Date.now() + 60000;
    }
    function check(id) {
        if (!ready || !stations[id] || id === current)
            return;
        if (busy)
            stop();
        begin(id, false);
    }
    function checkAll(ids = bundled) {
        // Freeze the selection before restored streams disappear from
        // Issues. A bulk check never contacts a custom station.
        const eligible = [...new Set(ids)].filter(id => bundled.includes(id));
        if (!ready || !eligible.length)
            return;
        if (busy)
            stop();
        queue = eligible;
        total = queue.length;
        advance();
    }
    function advance() {
        if (!queue.length || !ready)
            return;
        const id = queue[0];
        queue = queue.slice(1);
        begin(id, false);
    }
}

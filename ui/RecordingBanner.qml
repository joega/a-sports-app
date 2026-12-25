import QtQuick

// Transient notices only. NoticeHistory independently reconciles durable
// outcomes, including those recorded while the desktop was closed.
ControlSurface {
    id: banner
    objectName: "recordingBanner"
    readonly property var dvr: app.dvr
    readonly property bool listening: !!dvr.recordingNotifications && dvr.reachable
    readonly property var snapshot: listening ? dvr.state : null
    property var previous: null
    property var event: null
    readonly property var titles: ({
        recording: qsTr("Recording started"), complete: qsTr("Recording saved"),
        partial: qsTr("Partial recording saved"), missed: qsTr("Recording missed"),
        error: qsTr("Recording failed"), missing: qsTr("Recording unavailable"),
        attention: qsTr("Recordings need attention")
    })
    // Let the related state, readiness and receipt time bindings settle.
    onSnapshotChanged: {
        if (!snapshot) {
            previous = null;
            dismiss();
        } else {
            Qt.callLater(sync);
        }
    }
    Component.onCompleted: sync()

    function dismiss() {
        timeout.stop();
        event = null;
    }
    function sync() {
        const state = snapshot;
        if (!state)
            return;
        const now = Date.now();
        const received = dvr.snapshotTime;
        const managed = dvr.managed;
        if (managed && (!received || received > now || now - received > 10000)) {
            previous = null;
            dismiss();
            return;
        }
        const old = previous;
        const baseline = !old || old.managed !== managed || state.revision < old.revision
            || (managed && (received < old.received || received - old.received > 10000));
        const attention = !!state.error || ["index", "history", "attention", "cap", "folder", "space"].includes(state.schedulerReadiness);
        const next = {revision:state.revision, managed, received, attention, rows:new Map()};
        const rows = state.recordings ?? [];
        // A pending encoder can have an index entry before it has a job.
        const started = state.activeCount === rows.filter(r => r.status === "recording").length;
        const desktop = state.notifications === "ready" ? state.options : null;
        let candidate = null;
        for (const row of rows) {
            const type = row.status;
            const prior = old?.rows.get(row.id);
            if (type === "recording" && !started && prior !== type)
                continue;
            next.rows.set(row.id, type);
            if (baseline || prior === type || !titles[type] || !/^[0-9a-f]{32}$/.test(row.id))
                continue;
            if (type === "recording" ? desktop?.notifyStarts : type !== "missing" && desktop?.notifyOutcomes)
                continue;
            // Relinking missing audio or restoring historical metadata is
            // not a new capture. A real missing transition can be actionable.
            if (prior === "missing" || (type === "missing" && !prior))
                continue;
            if (!prior) {
                const at = Date.parse(type === "recording" ? row.startedAt : row.endedAt);
                if (!Number.isFinite(at) || at > now + 1000 || now - at > 30000)
                    continue;
            }
            // Show one banner per snapshot, prioritizing problems over starts.
            const priority = type === "recording" ? 1 : type === "complete" ? 2 : 3;
            if (!candidate || priority > candidate.priority)
                candidate = {id:row.id, type, priority};
        }
        previous = next;
        if (baseline || (event && (event.id ? next.rows.get(event.id) !== event.type : !attention)))
            dismiss();
        if (!baseline && attention && !old.attention && !desktop?.notifyOutcomes && !candidate)
            candidate = {id:"", type:"attention"};
        if (candidate) {
            event = candidate;
            timeout.restart();
        }
    }
    Timer { id: timeout; interval: 6500; onTriggered: banner.dismiss() }
    visible: !!event && listening && !app.notice && !app.overlay && !app.session.radio.protectionUnsaved
    width: Math.min(parent.width - 24, open.implicitWidth + close.width + 16)
    height: app.compact ? 44 : 54
    radius: 16
    color: "#fc11283d"
    border.color: "#6688b0cb"
    ActionKey {
        id: open
        objectName: "openRecordingNotice"
        anchors { left: parent.left; leftMargin: 8; right: close.left; top: parent.top; bottom: parent.bottom }
        text: !banner.event ? "" : (banner.dvr.masked ? qsTr("Recording update") : banner.titles[banner.event.type])
            + (app.compact ? "  ›" : banner.event.id ? qsTr("  ·  Library ›") : qsTr("  ·  Reliability ›"))
        hint: !app.compact || !banner.event ? text : text + (banner.event.id ? qsTr(" Library") : qsTr(" Reliability"))
        px: app.compact ? 15 : 20
        onClicked: {
            const id = banner.event?.id;
            banner.dismiss();
            if (id && banner.dvr.recordings.some(row => row.id === id))
                banner.dvr.showLibrary("Recordings", id);
            else
                banner.dvr.showReliability();
        }
    }
    ActionKey {
        id: close
        objectName: "dismissRecordingNotice"
        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
        width: height
        height: app.compact ? 36 : 42
        glyph: "close"
        iconSize: app.compact ? 15 : 19
        hint: qsTr("Dismiss recording notice")
        onClicked: banner.dismiss()
    }
}

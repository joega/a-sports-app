import QtQuick

// Only store opaque references and event types. Resolve presentation when
// viewing the journal so changing protection also masks older entries.
QtObject {
    id: journal
    required property var owner
    readonly property var profile: owner?.liveMode ? owner.profile : null
    readonly property var recordings: owner?.liveMode ? owner.dvr?.recordings ?? [] : []
    property var rows: []
    property double cleared: 0
    property bool saveFailed: false
    property bool ready: false
    Component.onCompleted: {
        if (!profile?.noticeHistory)
            return;
        const saved = profile.noticeHistory();
        rows = Array.from(saved.rows ?? []);
        cleared = saved.cleared || 0;
        ready = true;
        syncRecordings();
    }
    onRecordingsChanged: if (ready) Qt.callLater(syncRecordings)

    function persist(next, cutoff = cleared) {
        saveFailed = !profile.saveNoticeHistory({rows: next, cleared: cutoff});
        rows = next;
        cleared = cutoff;
    }
    function clear() {
        persist([], Date.now());
    }
    function addGame(id, type, day) {
        if (!ready)
            return;
        const game = owner.session.radio.liveRows[id];
        if (!game || game.masked || owner.session.radio.spoilerMode)
            return;
        const entry = {id, type, day, at: Date.now(), away: game.a, home: game.b};
        persist([entry].concat(rows).slice(0, 100));
    }
    // The login recorder can finish jobs while the app is closed. Reconcile
    // its snapshot by ID, ignoring old jobs after an explicit clear.
    function syncRecordings() {
        const known = new Set(rows.filter(row => !row.day).map(row => row.id));
        const oldest = rows.length === 100 ? rows[99].at : 0;
        const additions = [];
        for (const r of recordings) {
            if (known.has(r.id) || !/^[0-9a-f]{32}$/.test(r.id) || r.status === "recording")
                continue;
            const at = Date.parse(r.endedAt || r.startedAt || r.plannedStart);
            if (at > Math.max(cleared, oldest))
                additions.push({id: r.id, type: r.status, at});
        }
        if (additions.length)
            persist(additions.concat(rows).sort((a, b) => b.at - a.at).slice(0, 100));
    }
}

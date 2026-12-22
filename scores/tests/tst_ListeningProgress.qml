import QtQuick
import QtTest
import "../../ui/ListeningProgress.js" as Progress

TestCase {
    name: "ListeningProgress"

    function file(id, fields = {}) {
        return Object.assign({id, playable: true, label: "Same show", durationSeconds: 60}, fields)
    }

    function test_history() {
        const rows = [file("new"), file("legacy", {resumePosition: 9}),
            file("done", {playbackCompleted: true, resumePosition: 0}),
            file("rewound", {lastPlayedAt: "2026-02-01T01:00:00Z", resumePosition: 0}),
            file("recent", {lastPlayedAt: "2026-02-01T01:00:00.001Z", resumePosition: 7.5}),
            file("missing", {playable: false, status: "missing", resumePosition: 12}),
            file("missed", {playable: false, status: "missed"})]
        const result = Progress.recordings(rows)
        compare(result.all.length, rows.length)
        compare(result.unplayed.map(e => e.key), ["new"])
        compare(result.played.map(e => e.key), ["done"])
        compare(result.resume.map(e => e.key), ["recent", "rewound", "legacy"])
        compare(result.resume.map(e => e.position), [7.5, 0, 9])
        compare(result.unavailable.map(e => e.key), ["missing", "missed"])
        for (const row of rows)
            compare(result.byKey.get(row.id).state, Progress.partState(row))
    }

    function test_showTarget() {
        const meta = {showId: "show", showResumeId: "later", showResumeState: "resume"}
        const earlier = file("earlier", Object.assign({}, meta, {showPart: 1, playbackCompleted: true,
            lastPlayedAt: "2026-02-01T01:00:01Z"}))
        const later = file("later", Object.assign({}, meta, {showPart: 3, resumePosition: 12}))
        const missing = file("gap", Object.assign({}, meta, {showPart: 2, playable: false}))
        const rows = [earlier, later, missing, file("other", {lastPlayedAt: "2026-02-01T01:00:00Z"})]
        const result = Progress.recordings(rows)
        compare(result.all.length, 2)
        compare(result.groups.get("show").map(r => r.id), ["earlier", "gap", "later"])
        verify(result.byId.get("gap") === missing)
        verify(result.resume[0].row === later)
        compare(result.resume[0].position, 0)
        compare(later.resumePosition, 12)
        compare(rows[1].id, "later")
        earlier.showResumePosition = 2.75
        compare(Progress.recordings(rows).resume[0].position, 2.75)
        earlier.showResumeState = "replay"
        earlier.showResumeId = "earlier"
        earlier.showResumePosition = 0
        verify(Progress.recordings(rows).played[0].row === earlier)
    }

    function test_activeAndLoaded() {
        const live = file("live", {status: "recording", playable: false, showId: "show"})
        const rows = [live, file("old", {showId: "show"}), file("loaded"),
            file("recent", {lastPlayedAt: "2026-01-01T01:00:00Z"})]
        const result = Progress.recordings(rows, "loaded")
        verify(result.active[0].row === live)
        compare(result.unplayed.length, 0)
        compare(result.resume[0].key, "loaded")
        compare(Progress.recordings(rows, "loaded", true).played[0].key, "loaded")
    }

    function test_olderSnapshot() {
        const rows = [file("end", {showId: "s"}), file("start", {showId: "s"})]
        verify(Progress.recordings(rows).unplayed[0].row === rows[1])
        rows[1].playbackCompleted = true
        verify(Progress.recordings(rows).resume[0].row === rows[0])
        rows[0].playbackCompleted = true
        verify(Progress.recordings(rows).played[0].row === rows[1])
    }

    function test_upcoming() {
        const now = Date.parse("2026-01-01T12:00:00Z")
        const rows = [
            {id: "paused", enabled: false, nextStart: "2026-01-01T12:01:00Z"},
            {id: "legacy", enabled: true, nextStart: "2026-01-01T12:10:00Z"},
            {id: "invalid", enabled: true, nextCaptureStart: "invalid"},
            {id: "active", enabled: true, nextCaptureStart: "2026-01-01T12:00:00Z",
                nextStart: "2026-01-01T12:02:00Z"},
            {id: "padded", enabled: true, nextCaptureStart: "2026-01-01T07:05:00-05:00",
                nextStart: "2026-01-01T12:15:00Z"}]
        const result = Progress.schedules(rows, now)
        verify(result.next === rows[4])
        compare(result.upcoming.map(r => r.id), ["padded", "legacy"])
        compare(result.all.map(r => r.id), ["padded", "legacy", "invalid", "active", "paused"])
        compare(rows[0].id, "paused")
        compare(Progress.schedules(rows, now + 600000).next, null)
    }
}

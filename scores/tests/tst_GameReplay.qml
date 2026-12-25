import QtQuick
import QtTest
import "../../ui/GameReplay.js" as Replay

TestCase {
    name: "GameReplay"
    readonly property double start: Date.UTC(2026, 11, 24, 19)
    function part(id, offset) {
        return {id, status:"complete", playable:true, startedAt:new Date(start + offset).toISOString(),
                endedAt:new Date(start + offset + 60000).toISOString(), durationSeconds:60,
                bookmarks:[{id:"one", position:9.5, name:"Listen again"}]}
    }
    function test_show() {
        const parts = [part("a", 0), part("b", 80000)]
        const data = {chapters:[{atMs:start + 5000, chapter:"Q1"}],
                      scoring:[{atMs:start + 100000, text:"Score"}, {atMs:start + 72000, text:"Gap"},
                               {text:"Unknown"}]}
        const rows = Replay.moments(parts, data, 0, false)
        compare(rows.map(r => r.kind), ["chapter","mark","mark","score"])
        compare(rows.map(r => r.point.id), ["a","a","b","b"])
        compare(rows.map(r => r.point.positionMs), [0,9500,9500,8000])
        compare(Replay.target(parts, rows[3].event, 5, false).positionMs, 13000)
        compare(Replay.target(parts, rows[2].event, 5, false).positionMs, 9500)
        parts[1].playable = false
        compare(Replay.target(parts, rows[2].event, 0, false), null)
        compare(Replay.target(parts, rows[3].event, 0, false), null)
    }
    function test_noTimestamps() {
        const row = part("x", 0)
        row.endedAt = ""
        const marks = Replay.moments([row], null, 0, false)
        compare(marks.length, 1)
        row.bookmarks = []
        compare(Replay.target([row], marks[0].event, 0, false), null)
    }
    function test_protection() {
        const parts = [part("a", 0)]
        const event = {atMs:start + 40000, text:"2–1"}
        const data = {scoring:[event], chapters:[event]}
        compare(Replay.moments(parts, data, 0, true), [])
        compare(Replay.target(parts, event, 0, true), null)
        compare(Replay.target(parts, {markId:"one",partId:"a"}, 0, true), null)
    }
}

import QtQuick
import QtTest
import "../../ui/RecordingTimeline.js" as Timeline

TestCase {
    name: "RecordingTimeline"
    readonly property double base: Date.UTC(2026, 11, 24, 23, 59, 40)

    function part(changes = {}) {
        return Object.assign({id: "one", status: "complete", playable: true,
            plannedStart: new Date(base + 5000).toISOString(),
            captureStart: new Date(base - 30000).toISOString(),
            startedAt: "2026-12-24T23:59:40.123456789Z",
            endedAt: "2026-12-25T00:00:10.123Z", durationSeconds: 30}, changes)
    }

    function test_clockAndLead() {
        const parts = [part()]
        compare(Timeline.target(parts, base + 20123), {id: "one", eventMs: 20000, positionMs: 8000})
        compare(Timeline.target(parts, base + 123), {id: "one", eventMs: 0, positionMs: 0})
        compare(Timeline.target(parts, base + 122), null)
        compare(Timeline.target(parts, base + 30123), null)
        compare(Timeline.target(parts, base + 30122, 0).positionMs, 29999)
        compare(Timeline.target(parts, base, 500, 1000).positionMs, 377)
        compare(Timeline.target(parts, base + 30123, 1000, -500).positionMs, 28500)
        compare(Timeline.target(parts, base + 30122, 12000, 1), null)
    }

    function test_retryAndGaps() {
        const first = part({status: "partial"})
        const retry = part({id: "two", startedAt: "2026-12-25T00:00:20Z",
            endedAt: "2026-12-25T00:00:50Z"})
        const parts = [retry, first]
        compare(Timeline.target(parts, base + 5000).id, "one")
        compare(Timeline.target(parts, base + 35000), null)
        compare(Timeline.target(parts, base + 41000), {id: "two", eventMs: 1000, positionMs: 0})
        first.playable = false
        compare(Timeline.target(parts, base + 5000), null)
        compare(Timeline.target(parts, base + 40000).id, "two")
        compare(Timeline.target([first], base + 41000), null)
    }

    function test_overlapAndDrift() {
        compare(Timeline.target([part(), part({id: "second"})], base + 20000), null)
        compare(Timeline.target([part({durationSeconds: 29.5})], base + 29623), null)
        compare(Timeline.target([part({durationSeconds: 29.5})], base + 29622).eventMs, 29499)
        compare(Timeline.target([part({durationSeconds: 31})], base + 30123), null)
        for (const durationSeconds of [25, 35, 0, -1, NaN, Infinity, "30", undefined])
            compare(Timeline.target([part({durationSeconds})], base + 1000), null)
    }

    function test_unreliableRows() {
        for (const change of [{id: ""}, {playable: false}, {playable: "true"}, {status: "missing"},
                {status: "error"}, {status: "recording"}, {startedAt: ""}, {endedAt: undefined},
                {endedAt: "2026-12-24T23:59:38Z"}, {startedAt: "2026-12-24T23:59:40"},
                {startedAt: "2026-12-24T23:59:40.1xZ"}])
            compare(Timeline.target([part(change)], base + 1000), null)
        verify(isNaN(Timeline.recorderMs("2026-02-30T00:00:00Z")))
    }

    function test_invalidInputs() {
        const time = base + 1000
        for (const parts of [null, [], {}, [null]])
            compare(Timeline.target(parts, time), null)
        for (const value of [null, NaN, Infinity, String(time), new Date(time), time + 0.5]) {
            compare(Timeline.target([part()], value), null)
            compare(Timeline.target([part()], time, value), null)
            compare(Timeline.target([part()], time, 0, value), null)
        }
        compare(Timeline.target([part()], time, -1), null)
    }
}

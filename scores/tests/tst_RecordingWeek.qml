import QtQuick
import QtTest
import "../../ui/RecordingWeek.js" as Week

TestCase {
    name: "RecordingWeek"
    function stamp(minutes) { return new Date(Date.UTC(2027, 0, 3, 12, minutes)).toISOString(); }
    function rule(id) { return {id, stationName: id, enabled: true, nextStart: stamp(15)}; }
    function slot(id, day, start, end, skipped = false) {
        const offset = day * 1440;
        return {scheduleId: id, key: id + ":" + day, start: stamp(offset + start + 5),
            end: stamp(offset + end - 5), captureStart: stamp(offset + start), captureEnd: stamp(offset + end),
            skipped, estimatedBytes: (end - start) * 60 * 3200};
    }
    function test_sameRuleDifferentDays() {
        const rules = [rule("show"), rule("game")];
        const f = {occurrences: [slot("show",0,10,50),slot("show",1,10,50),slot("game",1,49,90),
                                  slot("show",2,10,50,true),slot("game",2,15,49)]};
        const plan = Week.plan(rules, [], f, 1);
        compare(plan.scheduled.length,4);
        compare(plan.rows.length,5);
        compare(plan.conflicts.length,1);
        compare(plan.conflicts[0].start, Date.parse(stamp(1489)));
        compare(plan.rows.map(r => r.conflict), [false,true,true,false,false]);
        compare(plan.scheduled[1].overlap, ["game"]);
        compare(plan.scheduled[2].overlap, ["show"]);
        compare(plan.scheduled[1].nextStart,stamp(1455));
        compare(rules[0].nextStart,stamp(15));
        verify(!rules[0].conflict);
        compare(Week.plan(rules, [], f, 2).conflicts.length, 0);
    }
    function test_activeAndTouchingWindows() {
        const active = [{stationName:"Live",status:"recording",captureEnd:stamp(35)},
                        {stationName:"Saved",status:"complete",captureEnd:stamp(90)}];
        const rules = [rule("a"),rule("b"),rule("c")];
        const f = {occurrences: [slot("a",0,5,50),slot("b",0,25,57),slot("c",0,50,65)]};
        const plan = Week.plan(rules, active, f, 2);
        compare(plan.conflicts.length,1);
        compare(plan.rows[1].overlap, ["Live","a"]);
        compare(plan.rows[2].conflict,false);
        verify(!active[0].conflict);
    }
    function test_capacity() {
        const f = {activeBytes:1000, diskChecked:true, diskBytes:100,
            occurrences:[slot("a",0,0,15),slot("a",1,0,15,true)]};
        const state = {forecast:f, settings:{storageCapBytes:5000000}, usedBytes:2500000};
        const plan = Week.plan([rule("a")], [], f, 1);
        const total = f.occurrences[0].estimatedBytes + 1000;
        let space = Week.capacity(plan, state);
        compare(space.projected, total);
        compare(space.shortfall, total - 100);
        verify(space.overLibrary && space.overDisk);
        f.diskChecked = false;
        space = Week.capacity(plan, state);
        compare(space.disk, null);
        compare(space.shortfall, total - 2500000);
        verify(!space.overDisk && space.overLibrary);
        state.usedBytes = 0;
        f.diskChecked = true;
        f.diskBytes = total;
        compare(Week.capacity(plan, state).shortfall, 0);
        f.diskBytes--;
        space = Week.capacity(plan, state);
        compare(space.shortfall, 1);
        verify(space.overDisk && !space.overLibrary);
        verify(!Week.capacity({complete:false}, {}).available);
    }
    function test_emptyAndOlderRecorder() {
        const rules = [rule("a")];
        const old = Week.plan(rules, [], undefined, 1);
        compare(old.scheduled, rules);
        verify(!old.complete);
        verify(Week.plan(rules, [], {occurrences:[]}, 1).complete);
        compare(Week.plan(rules, [], {occurrences:[slot("gone",0,10,50)]}, 1).rows.length, 0);
    }
}

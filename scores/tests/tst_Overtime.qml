import QtQuick
import QtTest
import "../../ui/Overtime.js" as Policy

TestCase {
    name: "Overtime"
    readonly property double now: Date.parse("2026-12-20T02:00:00Z")
    function row() {
        return {id:"job", gameId:"nhl:1", autoExtend:true, status:"recording",
            startedAt:new Date(now-3600000).toISOString(), captureEnd:new Date(now+300000).toISOString()}
    }
    function slate(status = "live", detail = "") {
        return {liveStatusByLeague:{nhl:{state:"fresh", date:"20261219", updatedAt:now-1000}},
            cache:{"nhl:20261219":{hasData:true, games:[{id:"nhl:1", status, statusDetail:detail}]}}}
    }
    function test_timing() {
        let r = row()
        compare(Policy.observation(r,slate(),now).gameState,"live")
        compare(Policy.observation(r,slate("intermission"),now).gameState,"live")
        compare(Policy.observation(r,slate("postponed","Rain Delay"),now).gameState,"delayed")
        compare(Policy.observation(r,slate("postponed","Postponed"),now),null)
        r.captureEnd = new Date(now+301000).toISOString()
        compare(Policy.observation(r,slate(),now),null)
        compare(Policy.observation(r,slate("final"),now).gameState,"final")
        r.gameFinal = true
        compare(Policy.observation(r,slate("final"),now),null)
    }
    function test_uncertain() {
        for (const patch of [{state:"stale"}, {updatedAt:now-120001}, {updatedAt:now+1}, {errorCode:"offline"}]) {
            const s = slate("final")
            Object.assign(s.liveStatusByLeague.nhl, patch)
            compare(Policy.observation(row(),s,now), null)
        }
        const s = slate()
        const entry = s.cache["nhl:20261219"]
        entry.incomplete = true
        compare(Policy.observation(row(),s,now), null)
        entry.incomplete = false
        entry.games.push(entry.games[0])
        compare(Policy.observation(row(),s,now), null)
        for (const patch of [{gameId:"nhl:99"}, {autoExtend:false}, {status:"partial"}])
            compare(Policy.observation(Object.assign(row(),patch),slate(),now),null)
    }
}

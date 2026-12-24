import QtQuick
import QtTest
import "../../ui/CatchUp.js" as CatchUp

TestCase {
    name: "CatchUp"
    function saved(id, extra = {}) {
        return Object.assign({id, gameId:"mlb:1", stationId:"weei-fm", status:"complete",
            playable:true, durationSeconds:600}, extra)
    }
    function test_exactRecording() {
        const choices = CatchUp.options(["mlb:1"], [saved("other", {gameId:"mlb:2"}), saved("unknown", {gameId:""}),
            saved("missing", {playable:false}), saved("done", {playbackCompleted:true}),
            saved("resume", {resumePosition:8.25})], "", false)
        compare(choices.map(v => v.key), ["resume","done"])
        compare(CatchUp.target(choices[0], false).args.positionMs, 8250)
        compare(CatchUp.target(choices[0], true).args.positionMs, 0)
        compare(CatchUp.target(choices[1], false).args.positionMs, 0)
        compare(CatchUp.options([""], [saved("none",{gameId:""})], "", false), [])
    }
    function test_recovery() {
        const parts = [saved("last",{showPart:3}), saved("missing",{showPart:2, playable:false}),
            saved("first",{showPart:1})].map(row => Object.assign(row,{showId:"root",
                showResumeId:"last",showResumePosition:11,showResumeState:"resume"}))
        const entries = CatchUp.options(["mlb:1"],parts,"",false)
        compare(entries.length,1)
        compare(CatchUp.target(entries[0],false).args, {kind:"recording",id:"last",positionMs:11000})
        compare(CatchUp.target(entries[0],true).args.id,"first")
    }
    function test_active() {
        const growing = saved("capture",{status:"recording",playable:false})
        const entries = CatchUp.options(["mlb:1"],[growing],"",false)
        compare(CatchUp.target(entries[0],false),null)
        growing.growingFrames = 48000
        compare(CatchUp.target(entries[0],false), {action:"playGrowing",args:{id:"capture",kind:"recording"}})
        compare(CatchUp.target(entries[0],true).args.positionMs,0)
    }
    function test_ambiguousAlias() {
        const games = {"mlb:1":{id:"mlb:1",providerId:"mlb:2"}}
        compare(CatchUp.aliases("mlb:1",games),["mlb:1","mlb:2"])
        games["mlb:3"] = {id:"mlb:3",providerId:"mlb:2"}
        compare(CatchUp.aliases("mlb:1",games),["mlb:1"])
    }
    function test_minimalIndex() {
        const games = new Map([["mlb:1",{a:"mlb:5",b:"mlb:6",label:"private",score:"2-1"}]])
        const pairs = CatchUp.remember({}, games, ["mlb:1","mlb:2"])
        compare(pairs, {"mlb:1":{a:"mlb:5",b:"mlb:6",league:"mlb"}})
        compare(CatchUp.remember(pairs, new Map(),["mlb:1"]),pairs)
        compare(CatchUp.teams({a:"mlb:1",b:"nba:1"},"mlb:4"),null)
    }
}

import QtQuick
import QtTest
import "../../ui/BroadcastDiscovery.js" as Discovery
import "../../ui/ScoreActions.js" as Actions
import "../../ui/BroadcastStations.js" as Radio

TestCase {
    name: "BroadcastGaps"
    function test_listActions() {
        let calls = 0
        const game = {live:true}
        const feeds = [{station:"one", failed:true}, {station:"two", review:true}]
        const radio = {rows:{g:game}, linkedId:"", report() {
            ++calls
            return {feeds, summary:"Local radio"}
        }}
        // A list must work without loading the library or sampling the playhead.
        const app = {liveMode:true, session:{radio, catalog:{dateKey:""}}}
        const row = (date = "") => Actions.options(app, "g", date, true)
        verify(!row("2027-01-01").listen)
        game.stale = true
        verify(!row().listen)
        game.stale = false
        game.state = "Partial"
        verify(!row().listen)
        game.state = ""
        game.live = false
        game.status = "final"
        verify(!row().listen)
        compare(calls, 0)
        game.status = "scheduled"
        verify(!row().listen)
        feeds.push({station:"three"})
        verify(row().listen)
        game.status = "final"
        game.masked = true
        verify(row().listen)
        radio.linkedId = "g"
        feeds.length = 0
        verify(row().linked && row().listen)
        compare(calls, 3)
        delete radio.rows.g
        verify(!row().listen)
    }
    function test_overlap() {
        const game = {id:"nhl:1", a:"nhl:6", b:"unknown", start:1000}
        const other = {id:"nba:2", a:"nba:2", b:"unknown", start:1000}
        const result = Radio.resolve(game, [game, other], [], ["wbz-fm"], [], {}, "")
        compare(result.feeds, [])
        verify(Discovery.explainGap(game, result).includes("overlaps"))
        verify(!Discovery.explainGap({masked:true}, result).includes("overlaps"))
        const clear = Radio.resolve(game, [game], [], ["wbz-fm"], [], {}, "")
        compare(Discovery.explainGap(game, clear), "")
    }
    function test_noListing() {
        const none = {feeds:[], missing:[]}
        verify(Discovery.explainGap({}, none).includes("No radio listing"))
        verify(Discovery.explainGap({stale:true}, none).includes("refresh"))
        verify(Discovery.explainGap({state:"Partial"}, none).includes("refresh"))
    }
    function test_partialCoverage() {
        const result = {feeds:[{station:"weei-fm"}], missing:[{side:"away", label:"Local 123"}]}
        compare(Discovery.explainGap({}, result), "Away broadcast unavailable in this player (Local 123).")
        compare(Discovery.explainGap({masked:true}, result), "Away broadcast unavailable in this player.")
        result.feeds = []
        for (const label of ["<b>unknown</b>", "https://private/", "x".repeat(43)]) {
            result.missing[0].label = label
            compare(Discovery.explainGap({}, result), "Away broadcast unavailable in this player.")
        }
    }
}

import QtQuick
import QtTest
import "../../ui/BroadcastDiscovery.js" as Discovery
import "../../ui/BroadcastStations.js" as Radio

TestCase {
    name: "BroadcastGaps"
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

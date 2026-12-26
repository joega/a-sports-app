import QtQuick
import QtTest
import "../../ui" as UI

TestCase {
    name: "BroadcastAlternatives"

    Component {
        id: harness
        QtObject {
            id: app
            property bool liveMode: true
            property bool visible: false
            property int page: 3
            property bool compact: false
            property string overlay: ""
            property string gameId: "mlb:1"
            property string stationId: "wbz-fm"
            property var outputs: ({delayMs: 0})
            property var saved: null
            function save(data) { saved = data; return true }
            function openRelatedPanel(panel, id) { radio.pairingId = id; overlay = panel }
            property var player: QtObject {
                property bool ready: true
                property string state: "error"
                property string stationId: "wbz-fm"
                property var service: ({})
                property string tuned: ""
                function tune(id) { tuned = id }
            }
            property var stationHealth: QtObject {
                property var failures: ["wbz-fm"]
                function failed(id) { return failures.includes(id) }
                function label(id) { return failed(id) ? "Stream unavailable" : "" }
            }
            property var catalog: QtObject {
                property string dateKey: ""
                property var scorePins: []
                property string pinned: ""
                property var liveGames: ({
                    "mlb:1": {id:"mlb:1", league:"MLB", gameDay:"20261213", live:true,
                              a:"mlb:2", b:"mlb:10", start: Date.UTC(2026, 11, 13, 23),
                              radio:{home:["WFAN"], away:["WEEI"]}}
                })
                readonly property var games: dateKey ? {} : liveGames
                property var favoriteTeams: []
                property var stationIds: ["wbz-fm", "weei-fm", "wfan", "klac"]
                property var stations: ({})
                property var teams: ({})
                property var source: ({radioCache:{}, clubs:{pages:{}, matches(slate) { return [] }}})
            }
            property var radio: UI.GameRadio { owner: app }
        }
    }

    function make() {
        failOnWarning(/.*/)
        const host = createTemporaryObject(harness, this)
        verify(!!host)
        return host
    }

    function test_onAirTodayAndSafety() {
        const host = make()
        const radio = host.radio
        host.catalog.dateKey = "20261212"
        compare(radio.onAir.length, 1)
        compare(radio.onAir[0].feeds.length, 2)
        compare(radio.confidence(radio.onAir[0].feeds[0]), "Listed")
        host.catalog.stations = {"wfan":{name:"New York"}, "weei-fm":{name:"Boston"}}
        const listing = radio.onAir[0].feeds[0]
        verify(listing.name.length > 0)
        verify(listing.caption === undefined)
        const detailed = radio.reportToday("mlb:1").feeds[0]
        compare(listing.name, detailed.name)
        verify(detailed.caption.includes(listing.name))
        compare(host.player.tuned, "")
        host.stationHealth.failures = ["wfan"]
        compare(radio.onAir[0].feeds.length, 1)
        radio.listenOnAir("mlb:1")
        compare(host.player.tuned, "") // Multiple matches always require review.
        host.overlay = ""
        host.catalog.dateKey = "20261212"
        host.catalog.stationIds = ["weei-fm"]
        radio.spoilerMode = true
        compare(radio.onAir, [])
        radio.listenOnAir("mlb:1")
        compare(host.player.tuned, "")
        radio.spoilerMode = false
        const game = host.catalog.liveGames["mlb:1"]
        for (const patch of [{stale:true},{state:"Partial"},{live:false}]) {
            host.catalog.liveGames = {"mlb:1":Object.assign({},game,patch)}
            compare(radio.onAir, [])
        }
        host.catalog.liveGames = {"mlb:1":game}
        radio.listenOnAir("mlb:1")
        compare(host.player.tuned, "weei-fm")
        compare(host.catalog.dateKey, "20261212")
        compare(host.saved.gameId, "mlb:1")
    }

    function test_refreshCompetition() {
        const host = make()
        const radio = host.radio
        const initial = host.catalog.liveGames
        const rival = Object.assign({}, initial["mlb:1"], {
            id:"mlb:2", a:"mlb:3", b:"mlb:4", radio:{home:["WFAN"]}})
        const shared = () => radio.resolve("mlb:1").shared
        compare(shared(), [])
        host.catalog.liveGames = Object.assign({}, initial, {"mlb:2":rival})
        compare(shared(), ["wfan"])
        host.catalog.liveGames = initial
        compare(shared(), [])
        compare(host.player.tuned, "")
    }
    function test_listenFilter() {
        const host = make()
        const radio = host.radio
        const ids = () => Object.keys(radio.listenable(["mlb:1"], radio.rows, radio.games))
        compare(ids(), ["mlb:1"])
        host.stationHealth.failures = ["wfan", "weei-fm"]
        compare(ids(), [])
        host.stationHealth.failures = []
        radio.spoilerMode = true
        host.catalog.liveGames = {"mlb:1":Object.assign({}, host.catalog.liveGames["mlb:1"],
            {live:false, finished:true, status:"final"})}
        compare(ids(), ["mlb:1"])
        radio.spoilerMode = false
        compare(ids(), [])
        compare(host.player.tuned, "")
    }

    function test_sourceConfidence() {
        const radio = make().radio
        compare(radio.confidence({reason:"Saved for team"}), "Saved choice")
        compare(radio.confidence({reason:"Team radio"}), "Usual station")
        compare(radio.confidence({reason:"UK radio slot"}), "Unconfirmed")
        compare(radio.confidence({reason:"Club schedule", review:true}), "Check listing")
        compare(radio.confidence({reason:"Club schedule", issue:"region"}), "Flagged")
        compare(radio.confidence({reason:"Club schedule", failed:true}), "Unavailable")
    }

    function test_localReportAlternatives() {
        const host = make()
        const radio = host.radio
        host.stationHealth.failures = []
        host.stationId = host.player.stationId = "wfan"
        host.player.state = "playing"
        const flag = {game:"mlb:1", station:"wfan", reason:"region", expires:Date.now()+60000}
        radio.flags = [flag]
        compare(radio.alternativeGame("wfan"), "")
        radio.linkedKey = "mlb:1"
        compare(radio.alternativeGame("wfan"), "mlb:1")
        compare(radio.alternativeGame("weei-fm"), "")
        host.stationHealth.failures = ["weei-fm"]
        compare(radio.reportedAlternative, "")
        host.stationHealth.failures = []
        radio.flags = [flag, Object.assign({}, flag, {station:"weei-fm"})]
        compare(radio.reportedAlternative, "")
        radio.flags = [Object.assign({}, flag, {game:"mlb:2"})]
        compare(radio.reportedAlternative, "")
        radio.flags = [Object.assign({}, flag, {reason:"program"})]
        host.catalog.dateKey = "20261212"
        verify(radio.openAlternatives("wfan"))
        compare(host.overlay, "Broadcasts")
        compare(host.player.tuned, "")
        compare(host.saved, null)
        radio.flags = []
        compare(radio.reportedAlternative, "")
    }

    function test_failedOverride() {
        const host = make()
        const radio = host.radio
        radio.overrides = {"mlb:1":"wbz-fm"}
        const report = radio.report(host.gameId)
        compare(report.feeds.map(f => f.station), ["wbz-fm", "wfan", "weei-fm"])
        verify(report.feeds[0].failed)
        verify(report.summary.includes("Stream unavailable"))
        verify(report.summary.includes("differs from the listing"))
        radio.openBroadcasts(host.gameId)
        compare(host.overlay, "Broadcasts")
        compare(host.saved, null)
        compare(host.player.tuned, "")
        radio.playBroadcast(host.gameId, "klac")
        compare(host.player.tuned, "")
        radio.playBroadcast(host.gameId, "weei-fm")
        compare(host.player.tuned, "weei-fm")
        compare(host.saved.gameStations, {"mlb:1":"wbz-fm"})
        host.stationHealth.failures = []
        // A recovered stream still differs from the published listing.
        compare(radio.report(host.gameId).feeds.map(f => f.station), ["wbz-fm", "wfan", "weei-fm"])
        verify(radio.report(host.gameId).feeds[0].review)
        compare(radio.alternativeGame("wbz-fm"), "")
    }

    function test_protectedSimulcast() {
        const host = make()
        const radio = host.radio
        host.catalog.stationIds = ["wtam-am", "wmms-fm"]
        host.catalog.liveGames = {
            "nba:1": {id:"nba:1", league:"NBA", gameDay:"20261213", finished:true,
                      a:"nba:5", b:"nba:11", start:Date.UTC(2026,11,13,23),
                      radio:{away:["WTAM 1100 / 100.7 WMMS"], home:["Final 103-100"]}}
        }
        host.gameId = "nba:1"
        host.stationHealth.failures = ["wtam-am"]
        radio.spoilerMode = true
        const report = radio.report(host.gameId)
        compare(report.feeds.map(row => row.station), ["wtam-am", "wmms-fm"])
        verify(!report.summary.includes("Final"))
        verify(!report.summary.includes("103-100"))
        compare(radio.recommendedStation(host.gameId), "wmms-fm")
        verify(radio.openAlternatives("wtam-am"))
        compare(radio.pairingId, host.gameId)
        compare(host.player.tuned, "")
        compare(host.saved, null)
    }

    function test_retrySingleFailure() {
        const host = make()
        host.catalog.stationIds = ["wfan"]
        host.stationHealth.failures = ["wfan"]
        compare(host.radio.alternativeGame("wfan"), "")
        host.radio.openBroadcasts(host.gameId)
        compare(host.overlay, "Broadcasts")
        compare(host.player.tuned, "")
        host.radio.playBroadcast(host.gameId, "wfan")
        compare(host.player.tuned, "wfan")
        compare(host.overlay, "")
    }

    function test_offDateAndFailedPairing() {
        const host = make()
        host.catalog.dateKey = "20261212"
        host.radio.linkedKey = "mlb:1"
        host.radio.overrides = {"mlb:1":"wbz-fm"}
        compare(host.radio.linkedId, "")
        compare(host.radio.alternativeGame("wbz-fm"), "mlb:1")
        compare(host.catalog.dateKey, "20261212")
        verify(host.radio.openAlternatives("wbz-fm"))
        compare(host.catalog.dateKey, "")
        compare(host.radio.pairingId, "mlb:1")
        compare(host.overlay, "Broadcasts")
        compare(host.saved, null)
        compare(host.player.tuned, "")
    }

    function test_noConflictingOrFailedAlternates() {
        const host = make()
        host.stationHealth.failures = ["weei-fm", "wfan"]
        verify(!host.radio.openAlternatives("wfan"))
        host.stationHealth.failures = ["wfan"]
        compare(host.radio.alternativeGame("wfan"), "mlb:1")
        host.catalog.liveGames = Object.assign({}, host.catalog.liveGames, {
            "nba:2": {id:"nba:2", league:"NBA", a:"nba:11", b:"nba:13", live:true,
                      radio:{national:["WEEI"]}}
        })
        verify(!host.radio.openAlternatives("wfan"))
        compare(host.overlay, "")
        compare(host.player.tuned, "")
    }
}

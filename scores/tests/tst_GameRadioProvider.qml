import QtQuick
import QtTest
import "../providers/GameRadioProvider.js" as Provider
import "../model/TransportOutcome.js" as Outcome
import "../../ui/BroadcastStations.js" as Broadcasts
import "fixtures/GameRadio.js" as Fixture

TestCase {
    name: "GameRadioProvider"

    function test_clubUrls() {
        compare(Provider.sources("nfl", "nfl:19", "nfl:6"), [
            {teamId:"nfl:19", url:"https://www.giants.com/schedule/"},
            {teamId:"nfl:6", url:"https://www.dallascowboys.com/schedule/"}
        ])
        compare(Provider.sources("NBA", "nfl:19", "nfl:6"), [])
        compare(Provider.sources("nfl", "nfl:8", "nfl:1"), [])
        compare(Provider.buildUrl("constructor"), null)
    }

    function test_sidesAndTime() {
        const away = Fixture.card(" WFAN &bull; Other Radio • AM 888 | XYZ ")
        const home = Fixture.card("105.3 The Fan").replace("giants.com", "dallascowboys.com")
        const game = {a:"nfl:19", b:"nfl:6", start:Date.UTC(2027, 0, 4, 1, 20),
                      radio:{away:["WFAN", "Other Radio", "AM 888", "XYZ"], home:[], national:[]}}
        compare(Provider.parse("nfl:19", away), [game])
        game.radio = {away:[], home:["105.3 The Fan"], national:[]}
        compare(Provider.parse("nfl:6", home), [game])
        compare(Provider.parse("nfl:6", away), null)
    }

    function test_reviewedClubSchedules_data() {
        return [
            {tag:"Rams", team:"nfl:14", name:"Los Angeles Rams", club:"therams",
                label:"ESPN LA 710 AM | La Primera 1330 AM | 93.1 JACK FM | SiriusXM", station:"kspn-am"},
            {tag:"Ravens", team:"nfl:33", name:"Baltimore Ravens", club:"baltimoreravens",
                label:"98 Rock (97.9 FM) &bull; WBAL (1090 AM)", station:"wbal-am"},
            {tag:"Jets", team:"nfl:20", name:"New York Jets", club:"newyorkjets",
                label:"Q104.3", station:"waxq-fm"},
            {tag:"Steelers", team:"nfl:23", name:"Pittsburgh Steelers", club:"steelers",
                label:"SNR • WDVE 102.5 FM • WBGG 970 AM", station:"wdve-fm"},
            {tag:"49ers", team:"nfl:25", name:"San Francisco 49ers", club:"49ers",
                label:"KSAN 107.7 FM / KNBR 104.5 FM / 680 AM", station:"knbr-am"},
            {tag:"Buccaneers", team:"nfl:27", name:"Tampa Bay Buccaneers", club:"buccaneers",
                label:"98ROCK", station:"wxtb-fm"}
        ]
    }

    function test_reviewedClubSchedules(data) {
        const host = "www." + data.club + ".com"
        compare(Provider.buildUrl(data.team), "https://" + host + "/schedule/")
        compare(Outcome.origin(Provider.buildUrl(data.team)), host)
        const card = Fixture.card(data.label).replace("www.giants.com", host).replace("New York Giants", data.name)
        const rows = Provider.parse(data.team, card)
        compare(rows.length, 1)
        const game = {league:"NFL", id:"nfl:fixture", a:data.team, b:"nfl:6", start:Date.UTC(2027,0,4,1,20)}
        rows[0].id = game.id
        const stations = [data.station, "wbgg-fm"]
        function choices() {
            return Broadcasts.choices(game, [game], rows, stations, [], {}, "")
        }
        compare(choices(), [{station:data.station, side:"away", reason:"Club schedule"}])
        rows[0].start += 60000
        compare(choices(), [{station:data.station, side:"away", reason:"Team radio"}])
        compare(Provider.parse(data.team, card.replace(host, host + ".invalid")), null)
    }

    function test_ravensSimulcast() {
        const card = Fixture.card("98 Rock (97.9 FM) &bull; WBAL (1090 AM)")
            .replace("giants.com", "baltimoreravens.com").replace("New York Giants", "Baltimore Ravens")
        const row = Provider.parse("nfl:33", card)[0]
        row.id = "nfl:fixture"
        const game = {league:"NFL", id:row.id, a:row.a, b:row.b, start:row.start}
        const stations = ["wxtb-fm", "wiyy-fm", "wbal-am"]
        const other = {league:"MLB", id:"mlb:other", a:"mlb:1", b:"mlb:2", start:game.start,
                       radio:{away:["98 Rock 97.9 FM"]}}
        const result = Broadcasts.resolve(game, [game, other], [row], stations, [], {}, "")
        compare(result.shared, ["wiyy-fm"])
        compare(result.feeds, [{station:"wbal-am", side:"away", reason:"Club schedule"},
                               {station:"wiyy-fm", side:"away", reason:"Club schedule"}])
        compare(Broadcasts.listedStations(["98 Rock (97.9 FM)", "98 Rock 97.9 FM"], stations), [])
    }

    function test_rejectAmbiguousOrMalformed() {
        const card = Fixture.card()
        for (const bad of [null, "", card.repeat(33), card + " ".repeat(1048576),
                           card.replace("New York Giants", "New York Jets"),
                           card.replace("Dallas Cowboys", "Dallas"), card.replace("Dallas Cowboys", "New York Giants"),
                           card.replace("-05:00", "-04:00"), card.replace("01/03/2027", "12/34/2026"),
                           card.replace("01:20:00", "01:25:00"), card.replace("EventScheduled", "EventPostponed"),
                           card.replace("pre-game", "post-game"),
                           card.replace('{"@type"', '{x"@type"'), card.replace("</script>", "")])
            compare(Provider.parse("nfl:19", bad), null)
        for (const bad of [card + card, card.replace("media-radio", "media-tv"),
                           Fixture.card("TBD"), Fixture.card("<b>WFAN</b>"), Fixture.card("WFAN|".repeat(9))])
            compare(Provider.parse("nfl:19", bad), [])
    }

    function test_bilingualListing() {
        const card = Fixture.card("ESPN Chicago (English) • WVIV (Español)")
            .replace("giants.com", "chicagobears.com").replace("New York Giants", "Chicago Bears")
        compare(Provider.parse("nfl:3", card)[0].radio.away, ["ESPN Chicago (English)", "WVIV (Español)"])
    }

    function test_separateCards() {
        const tvOnly = Fixture.card().replace("media-radio", "media-tv")
        const next = Fixture.card("WFAN").replace("01/03/", "01/10/").replace("01-04T", "01-11T")
        const result = Provider.parse("nfl:19", tvOnly + next)
        compare(result.length, 1)
        compare(result[0].start, Date.UTC(2027, 0, 11, 1, 20))
        compare(result[0].radio.away, ["WFAN"])
    }
}

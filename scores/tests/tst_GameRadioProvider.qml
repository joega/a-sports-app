import QtQuick
import QtTest
import "../providers/GameRadioProvider.js" as Provider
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

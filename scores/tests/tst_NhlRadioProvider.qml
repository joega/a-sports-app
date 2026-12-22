import QtQuick
import QtTest
import "../providers/NhlRadioProvider.js" as Provider
import "fixtures/NhlRadio.js" as Pages

TestCase {
    name: "NhlRadioProvider"
    readonly property var shared: ({id:"nhl:2026020528", a:"nhl:29", b:"nhl:3", start:Date.UTC(2026,11,13,23)})
    readonly property var flyers: ({id:"nhl:2026020547", a:"nhl:3", b:"nhl:4", start:Date.UTC(2026,11,17,0,30)})
    readonly property var montreal: ({id:"nhl:2026020594", a:"nhl:8", b:"nhl:29", start:Date.UTC(2026,11,23)})
    readonly property var january: ({id:"nhl:2026020670", a:"nhl:29", b:"nhl:3", start:Date.UTC(2027,0,3,23)})

    function test_scope() {
        compare(Provider.buildUrl("CBJ"), "https://www.nhl.com/bluejackets/multimedia/broadcast-schedule")
        compare(Provider.buildUrl("NYR"), "https://www.nhl.com/rangers/team/broadcast")
        compare(Provider.buildUrl("constructor"), null)
        verify(Provider.supports("CBJ", "2026-12-01"))
        verify(Provider.supports("NYR", "2027-04-10"))
        verify(!Provider.supports("NYR", "2027-02-29"))
        verify(!Provider.supports("NYR", "2027-04-11"))
        verify(!Provider.supports("CBJ", "2025-12-01"))
        verify(!Provider.supports("NYI", "2026-12-13"))
    }

    function test_sidesAndStations() {
        const games = [shared, flyers, montreal, january]
        compare(Provider.matchGames("CBJ", Provider.parsePage("CBJ", Pages.cbj), games), [
            Object.assign({}, shared, {radio:{away:["WBNS-FM"], home:[]}}),
            Object.assign({}, montreal, {radio:{away:[], home:["93.3 The Bus"]}})])
        compare(Provider.matchGames("NYR", Provider.parsePage("NYR", Pages.nyr), games), [
            Object.assign({}, shared, {radio:{away:[], home:["ESPN 880 AM"]}}),
            Object.assign({}, flyers, {radio:{away:["ESPN 1050 AM"], home:[]}})])
        const updated = Pages.nyr.replace("<td><div></div></td></tr>", "<td><div>1050 AM</div></td></tr>")
        compare(Provider.matchGames("NYR", Provider.parsePage("NYR", updated), [january]),
                [Object.assign({}, january, {radio:{away:[], home:["ESPN 1050 AM"]}})])
    }

    function test_rejectAmbiguousOrChangedGames() {
        const listings = Provider.parsePage("CBJ", Pages.cbj)
        for (const change of [{a:shared.b, b:shared.a}, {b:"nhl:2"}, {start:shared.start + 60000},
                              {id:"nhl:2025020528"}, {id:"nhl:2026030528"}, {id:"nhl:garbage"}])
            compare(Provider.matchGames("CBJ", listings, [Object.assign({}, shared, change)]), [])
        compare(Provider.matchGames("NYR", listings, [shared]), [])
        compare(Provider.matchGames("CBJ", listings, [shared, Object.assign({}, shared, {id:"nhl:2026020529"})]), [])
        compare(Provider.matchGames("CBJ", listings, [shared, Object.assign({}, montreal, {id:shared.id})]), [])
        const conflict = Pages.cbj + Pages.cbj.replace("97.1 FM", "93.3 The Bus")
        compare(Provider.parsePage("CBJ", conflict), [])
    }

    function test_badSources() {
        for (const html of [null, "", Pages.nyr, Pages.cbj.replace("2026-27", "2025-26"),
                            Pages.cbj.replace("RADIO", "TV"), Pages.cbj.replace("</table>", ""),
                            Pages.cbj.repeat(14), Pages.cbj + " ".repeat(262144)])
            compare(Provider.parsePage("CBJ", html), null)
        for (const html of [Pages.cbj.replace("97.1 FM", "880 AM"), Pages.cbj.replace("97.1 FM", "constructor"),
                            Pages.cbj.replace("97.1 FM", "").replace("CBJHN", "97.1 FM"),
                            Pages.cbj.replace("@ New York Rangers", "@ New York"),
                            Pages.cbj.replace("Sunday", "Tuesday"), Pages.cbj.replace("6:00PM", "6:60PM")])
            compare(Provider.matchGames("CBJ", Provider.parsePage("CBJ", html), [shared]), [])
    }

    function test_daylightSaving() {
        const html = Pages.cbj.replace("Sunday, Dec. 13", "Tuesday, Mar. 16")
                       .replace("@ New York Rangers", "vs. Pittsburgh").replace("6:00PM", "7:00PM&nbsp;")
                       .replace(">DATE", ">&nbsp;DATE")
        const game = {id:"nhl:2026021150", a:"nhl:5", b:"nhl:29", start:Date.UTC(2027,2,16,23)}
        compare(Provider.matchGames("CBJ", Provider.parsePage("CBJ", html), [game]),
                [Object.assign({}, game, {radio:{away:[], home:["WBNS-FM"]}})])
    }
}

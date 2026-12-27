import QtQuick
import QtTest
import "../../ui" as UI

TestCase {
    id: test
    name: "OnAirNow"
    visible: true
    when: windowShown
    width: 1400
    height: 100

    Component {
        id: harness
        Item {
            id: app
            width: 882
            height: 80
            property bool liveMode: true
            property bool highContrast: false
            property font defaultFont
            readonly property string typeface: defaultFont.family
            property color mint: "aquamarine"
            property string played: ""
            property string opened: ""
            function accentFill(alpha, original) { return original }
            function listenOnAir(id) { played = id }
            function openOnAirGame(id) { opened = id }
            property var session: QtObject {
                property var radio: QtObject {
                    property var onAir: []
                    property string onAirId: ""
                    function confidence(feed) { return feed.source }
                }
                property var catalog: QtObject {
                    property var teams: ({a: {code: "BOS"}, b: {code: "NYY"}})
                    function leagueName(id) { return id }
                }
            }
            Item {
                id: stage
                property real unit: 1
                anchors.fill: parent
                UI.OnAirNow { width: parent.width }
            }
        }
    }

    function test_browse_data() {
        return [{tag: "minimum", width: 882}, {tag: "wide", width: 1340}];
    }

    function test_browse(data) {
        // QuickTest has no native badge provider. Use TeamMark's text fallback.
        ignoreWarning(/.*Invalid image provider: image:\/\/badges\/a/)
        ignoreWarning(/.*Invalid image provider: image:\/\/badges\/b/)
        failOnWarning(/.*/)
        const host = createTemporaryObject(harness, test, {width: data.width})
        verify(host)
        const radio = host.session.radio
        const strip = findChild(host, "onAirNow")
        verify(!findChild(host, "onAirNext"))
        const listen = findChild(host, "onAirListen")
        const day = findChild(host, "onAirGameDay")
        const game = {a: "a", b: "b", league: "MLB"}
        const first = {id: "one", game, feeds: [{name: "Boston", source: "Listed"}]}
        const second = {id: "two", game, feeds: [{name: "New York", source: "Usual station"}, ...first.feeds]}
        compare(strip.height, 0)
        verify(!strip.visible)
        radio.onAir = [first, second]
        verify(strip.visible)
        compare(strip.height, 66)
        // Narrow and wide layouts share the same square raster. The test
        // provider is unavailable, so the team text must remain visible.
        const away = findChild(host, "onAirAwayMark")
        const home = findChild(host, "onAirHomeMark")
        for (const w of [882, 1340, data.width]) {
            host.width = w
            compare(away.width, w < 1060 ? 38 : 46)
            compare(away.pixels, 46)
            compare(home.pixels, 46)
            compare(findChild(away, "teamFallback").text, "BOS")
            compare(findChild(home, "teamFallback").text, "NYY")
        }
        strip.dense = data.width < 1000
        compare(strip.height, strip.dense ? 60 : 66)
        verify(!strip.outlined && !day.framed)
        host.highContrast = true
        verify(strip.outlined && day.framed)
        host.highContrast = false
        compare(findChild(host, "onAirMatchup").text, "BOS vs NYY")
        compare(findChild(host, "onAirStation").text, "Boston")
        verify(waitForRendering(strip))
        const next = findChild(host, "onAirNext")
        verify(next && next.visible)
        mouseClick(next)
        compare(radio.onAirId, "two")
        compare(findChild(host, "onAirConfidence").text, "Usual station")
        verify(listen.hint.includes("New York, Boston"))
        for (const name of ["onAirMatchup", "onAirStation", "onAirConfidence"]) {
            const label = findChild(host, name)
            verify(label.width >= label.implicitWidth, name)
        }
        radio.onAir = [second, first]
        compare(strip.entry.id, "two")
        compare(host.played, "")
        compare(host.opened, "")
        day.forceActiveFocus()
        keyClick(Qt.Key_Return)
        compare(host.opened, "two")
        compare(host.played, "")
        mouseClick(findChild(host, "onAirPrevious"))
        listen.forceActiveFocus()
        keyClick(Qt.Key_Space)
        compare(host.played, "one")
        radio.onAir = [second]
        tryVerify(() => !Qt.isQtObject(next) && !findChild(host, "onAirPrevious"))
        compare(strip.entry.id, "two")
        radio.onAir = []
        verify(!strip.visible)
        compare(strip.height, 0)
        compare(listen.hint, "")
        compare(findChild(host, "onAirStation").text, "")
    }
}

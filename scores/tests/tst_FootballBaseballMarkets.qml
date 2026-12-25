import QtQuick
import QtTest
import "../../ui/BroadcastStations.js" as Radio

TestCase {
    name: "FootballBaseballMarkets"

    readonly property var catalog: ["writ-fm", "wjxl-am", "kfi-am", "wwl-am",
                                    "wbig-fm", "kste-am", "wcnn-am", "klaa-am"]

    function test_usualAndListed_data() {
        return [
            {tag: "Packers", team: "nfl:9", label: "95.7 BIG FM", station: "writ-fm"},
            {tag: "Jaguars", team: "nfl:30", label: "1010XL / 92.5 FM", station: "wjxl-am"},
            {tag: "Chargers", team: "nfl:24", label: "KFI AM-640", station: "kfi-am"},
            {tag: "Saints", team: "nfl:18", label: "WWL-AM/FM", station: "wwl-am"},
            {tag: "Commanders", team: "nfl:28", label: "BIG 100 (WBIG-FM)", station: "wbig-fm"},
            {tag: "Athletics", team: "mlb:11", label: "Talk 650 KSTE", station: "kste-am"},
            {tag: "Braves", team: "mlb:15", label: "680 AM/93.7 FM The Fan", station: "wcnn-am"},
            {tag: "Angels", team: "mlb:3", label: "KLAA 830", station: "klaa-am"}
        ]
    }

    function test_usualAndListed(row) {
        compare(Radio.usualStation(row.team), row.station)
        compare(Radio.listed([row.label], catalog), row.station)
    }

    function test_simulcastsAndUnrelatedLabels() {
        compare(Radio.listedStations(["WWL-AM", "WWL-FM", "WJXL-AM", "WJXL-FM"], catalog),
                ["wwl-am", "wjxl-am"])
        compare(Radio.listedStations(["WWL-TV", "WBIG", "WBIG-AM", "WRIT-AM", "680 AM",
                                      "The Fan", "A's Cast", "Los Bravos"], catalog), [])
    }
}

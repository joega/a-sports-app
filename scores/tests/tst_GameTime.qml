import QtQuick
import QtTest
import "../model/GameTime.js" as GameTime

TestCase {
    name: "GameTime"

    function test_shortLocalClock() {
        const local = new Date(2026, 11, 23, 17, 7, 39)
        for (const name of ["en_US", "en_GB", "fi_FI"]) {
            const locale = Qt.locale(name)
            const expected = local.toLocaleTimeString(locale, Locale.ShortFormat)
            compare(GameTime.format(local.toISOString(), locale), expected)
            compare(GameTime.format(local.getTime(), locale), expected)
        }
        verify(GameTime.format(local.getTime(), Qt.locale("en_US")).includes("5:07"))
        compare(GameTime.format(local.getTime(), Qt.locale("en_GB")), "17:07")
        compare(GameTime.format(local.getTime()), local.toLocaleTimeString(Qt.locale(), Locale.ShortFormat))
    }

    function test_missingTime() {
        for (const value of [undefined, null, "", 0, "not a date"])
            compare(GameTime.format(value), "")
    }
}

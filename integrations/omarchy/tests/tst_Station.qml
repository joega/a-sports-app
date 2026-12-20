import QtQuick
import QtTest
import "../Station.js" as Station

TestCase {
  name: "StationTooltip"

  function test_stationLabel() {
    compare(Station.label(undefined), "")
    compare(Station.label("  Café FM & AM  "), "Café FM & AM")
    compare(Station.label("Radio\n<img src='file:///foo'>\u202e"), "Radio img src='file:///foo'")
    compare(Station.label("X".repeat(1000)), "X".repeat(64))
  }
}

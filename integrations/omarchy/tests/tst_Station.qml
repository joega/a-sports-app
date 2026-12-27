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

  function test_wireInput() {
    for (const text of ["", "{", "null", "[]", '"x"', '{"bar":null}', '{"other":{}}',
                        '{"directory":{"rows":[null]}}', '{"library":{}}', "x".repeat(262145)])
      compare(Station.packet(text), null)
    const entry = {id:"one", name:"<img src='https://example.invalid'>"}
    const row = Station.packet(JSON.stringify({directory:{rows:[entry]}})).value.rows[0]
    verify(!Station.label(row.name).includes("<"))
    compare(Station.status("<img>", {isPlaying:false}), "idle")
    compare(Station.status("interrupted", null), "interrupted")
    for (const value of ["file:///tmp/private", "https://example.invalid", "iVBORw0KGgo<img>", "iVBORw0KGgo" + "x".repeat(131072)])
      compare(Station.artwork(value), "")
    verify(Station.artwork("iVBORw0KGgoAAAANSUhEUgAAAAEAAAAB").startsWith("data:image/png;base64,"))
    compare(Station.artwork("iVBORw0KGgoAAAANSUhEUgAAAQAAAAAB"), "")
    compare(Station.packet('{"bar":{"active":"<img>"}}'), null)
    compare(Station.packet('{"detail":{"sleep":1e40,"speed":1}}'), null)
    compare(Station.packet('{"time":{"cursor":1,"end":2,"delay":"x"}}'), null)
    compare(Station.packet(JSON.stringify({directory:{rows:Array(513).fill(entry)}})), null)
  }

  function test_search() {
    const list = [{name:"Radio", city:"London", preset:-1}, {name:"ABC", city:"Toronto", preset:1},
                  {name:"City Radio", city:"Boston", call:"WXYZ", preset:0}]
    compare(Station.stations(list, "").map(s => s.name), ["City Radio","ABC","Radio"])
    compare(Station.stations(list, "bos xyz"), [list[2]])
    compare(Station.stations(list, "unknown"), [])
    compare(list[0].name, "Radio")
  }
}

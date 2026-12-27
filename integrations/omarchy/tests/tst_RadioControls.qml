import QtQuick
import QtTest
import ".."
import "../Station.js" as Station

Item {
  width: 40
  height: 40

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    onClicked: mouse => controls.press(mouse.button)
    RadioControls {
      id: controls
      anchors.fill: parent
      player: null
      onToggleRequested: test.actions.push("popup")
      onStationsRequested: test.actions.push("stations")
    }
  }

  TestCase {
    id: test
    name: "RadioControls"
    when: windowShown
    property var actions
    property var fake

    function init() {
      actions = []
      fake = {
        dbusName: "org.mpris.MediaPlayer2.ASportsApp",
        volume: 0.52, volumeSupported: true, isPlaying: false,
        canRaise: true, canControl: true, canPlay: true, canPause: true,
        canGoNext: true, canGoPrevious: true,
        raise: () => actions.push("raise"),
        play: () => actions.push("play"),
        pause: () => actions.push("pause"),
        next: () => actions.push("next"),
        previous: () => actions.push("previous")
      }
      controls.extended = controls.blocked = false
      controls.player = fake
    }

    function scroll(delta, modifiers = Qt.NoModifier) {
      mouseWheel(controls, 15, 15, 0, delta, Qt.NoButton, modifiers)
    }

    function test_disconnected() {
      const other = {dbusName: fake.dbusName + ".other"}
      compare(Station.playerFor([other, fake]), fake)
      compare(Station.playerFor([]), null)
      controls.player = Station.playerFor([other])
      compare(controls.player, null)
      for (const button of [Qt.LeftButton, Qt.RightButton, Qt.MiddleButton])
        mouseClick(controls, 15, 15, button)
      scroll(120)
      scroll(-120, Qt.ControlModifier)
      compare(actions, ["popup"])
    }

    function test_native() {
      controls.extended = true
      for (const button of [Qt.LeftButton, Qt.RightButton, Qt.MiddleButton])
        mouseClick(controls, 15, 15, button)
      fake.isPlaying = true
      mouseClick(controls, 15, 15, Qt.MiddleButton)
      controls.blocked = true
      mouseClick(controls, 15, 15, Qt.MiddleButton)
      mouseClick(controls, 15, 15, Qt.RightButton)
      scroll(120)
      scroll(120, Qt.ControlModifier)
      compare(actions, ["popup", "stations", "play", "pause"])
      compare(fake.volume, 0.52)
    }

    function test_buttons() {
      mouseClick(controls, 15, 15, Qt.LeftButton)
      mouseClick(controls, 15, 15, Qt.RightButton)
      fake.isPlaying = true
      mouseClick(controls, 15, 15, Qt.RightButton)
      mouseClick(controls, 15, 15, Qt.MiddleButton)
      compare(actions, ["popup", "play", "pause", "next"])
    }

    function test_volume() {
      scroll(60)
      compare(fake.volume, 0.52)
      scroll(60)
      compare(fake.volume, 0.57)
      scroll(-240)
      compare(fake.volume, 0.47)
      fake.volume = 0.98
      scroll(120)
      compare(fake.volume, 1)
      fake.volume = 0.02
      scroll(-120)
      compare(fake.volume, 0)
      compare(actions, [])
    }

    function test_stations() {
      scroll(90)
      scroll(30, Qt.ControlModifier)
      compare(actions, [])
      scroll(90, Qt.ControlModifier)
      scroll(-240, Qt.ControlModifier)
      scroll(120, Qt.AltModifier)
      compare(actions, ["previous", "next"])
      compare(fake.volume, 0.52)
    }

    function test_unavailable() {
      fake.canRaise = fake.canGoPrevious = fake.canGoNext = false
      fake.canPause = fake.canPlay = fake.volumeSupported = false
      for (const button of [Qt.LeftButton, Qt.RightButton, Qt.MiddleButton])
        mouseClick(controls, 15, 15, button)
      fake.isPlaying = true
      mouseClick(controls, 15, 15, Qt.RightButton)
      scroll(-120, Qt.ControlModifier)
      scroll(120, Qt.ControlModifier)
      scroll(120)
      fake.canControl = false
      fake.canGoPrevious = fake.volumeSupported = true
      scroll(120, Qt.ControlModifier)
      scroll(120)
      compare(actions, ["popup"])
      compare(fake.volume, 0.52)
    }
  }
}

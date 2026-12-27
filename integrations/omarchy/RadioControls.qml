import QtQuick

// WidgetButton forwards only the vertical wheel delta. Handle the wheel here
// to keep Ctrl-scroll distinct while leaving clicks and hover to the bar.
MouseArea {
  id: controls
  required property var player
  property bool extended: false
  property bool blocked: false
  signal toggleRequested()
  signal stationsRequested()
  acceptedButtons: Qt.NoButton
  property int remainder: 0
  property bool stations: false
  onPlayerChanged: remainder = 0
  onStationsChanged: remainder = 0

  function press(button) {
    if (button === Qt.LeftButton) {
      toggleRequested()
      return
    }
    if (!player || blocked) return
    if (extended && button === Qt.RightButton) {
      stationsRequested()
      return
    }
    if (!player.canControl) return
    if (button === Qt.MiddleButton && !extended) {
      if (player.canGoNext) player.next()
    } else if (button === Qt.RightButton || button === Qt.MiddleButton) {
      if (player.isPlaying && player.canPause) player.pause()
      else if (!player.isPlaying && player.canPlay) player.play()
    }
  }

  onWheel: function(event) {
    if (blocked || !player?.canControl || !event.angleDelta.y) return
    if (event.modifiers !== Qt.ControlModifier && event.modifiers !== Qt.NoModifier) return
    stations = event.modifiers === Qt.ControlModifier
    // Accumulate fine touchpad deltas. Avoid racing through the directory
    // when a device delivers several notches in one event.
    remainder += event.angleDelta.y
    const steps = Math.trunc(remainder / 120)
    if (!steps) return
    remainder %= 120
    if (stations) {
      if (steps > 0 && player.canGoPrevious) player.previous()
      if (steps < 0 && player.canGoNext) player.next()
    } else if (player.volumeSupported && Number.isFinite(player.volume)) {
      player.volume = Math.max(0, Math.min(100, Math.round(player.volume * 100) + 5 * steps)) / 100
    }
  }
}

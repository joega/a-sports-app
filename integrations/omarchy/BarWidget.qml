import QtQuick
import Quickshell.Services.Mpris
import qs.Commons as Commons
import qs.Ui as Ui
import "Station.js" as Station

Ui.BarWidget {
  id: root
  moduleName: "io.github.joega.asportsapp"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property var player: Mpris.players.values.find(
    p => p.dbusName === "org.mpris.MediaPlayer2.ASportsApp") || null
  readonly property string station: Station.label(player?.trackTitle)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Ui.WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰋋"
    dimmed: !root.player
    active: !!root.player?.isPlaying
    activeColor: Commons.Color.accent
    pressFeedbackButtons: root.player ? Qt.LeftButton | Qt.RightButton : Qt.NoButton
    tooltipText: !root.player ? strings.t("offline")
      : strings.t(root.player.isPlaying ? "playing" : "idle").arg(root.station || "A Sports App")
    onPressed: function(mouseButton) {
      const player = root.player
      if (!player) return
      if (mouseButton === Qt.LeftButton && player.canRaise)
        player.raise()
      else if (mouseButton === Qt.RightButton) {
        if (player.isPlaying && player.canPause) player.pause()
        else if (!player.isPlaying && player.canPlay) player.play()
      }
    }
  }
}

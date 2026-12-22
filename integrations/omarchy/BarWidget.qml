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

  readonly property var player: Station.playerFor(Mpris.players.values)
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
    pressable: !!root.player
    tooltipText: {
      const p = root.player
      if (!p) return strings.t("offline")
      const lines = [strings.t(p.isPlaying ? "playing" : "idle").arg(root.station || "A Sports App")]
      if (p.canControl && p.volumeSupported && Number.isFinite(p.volume))
        lines.push(strings.t("volume").arg(Commons.I18n.formatNumber(Math.round(p.volume * 100))))
      if (p.canControl && p.canGoNext && p.canGoPrevious)
        lines.push(strings.t("stations"))
      return lines.join("\n")
    }
    onTooltipTextChanged: if (tooltipHovered && bar) bar.showTooltip(button, tooltipText)
    onPressed: mouseButton => controls.press(mouseButton)
    RadioControls {
      id: controls
      anchors.fill: parent
      player: root.player
    }
  }
}

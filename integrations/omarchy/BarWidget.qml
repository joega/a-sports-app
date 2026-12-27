import QtQuick
import Quickshell.Services.Mpris
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Station.js" as Station

Ui.BarWidget {
  id: root
  moduleName: "io.github.joega.asportsapp"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  readonly property var player: Station.playerFor(Mpris.players.values)
  readonly property var summary: radio.summary || ({})
  readonly property string station: summary.saved ? strings.t("saved")
    : Station.label(summary.name || player?.trackTitle) || "A Sports App"
  readonly property string status: Station.status(summary.state, player)
  readonly property string logo: summary.saved ? "" : Station.artwork(summary.logo)
  readonly property bool opened: panel.item?.opened ?? false
  readonly property bool popoutSwitchClosing: panel.item?.popoutSwitchClosing ?? false
  readonly property real openPanelIndicatorWidth: Style.bar.iconSlot
  readonly property real openPanelIndicatorHeight: Style.bar.iconSlot
  function open() { show("listen") }
  function close() { panel.item?.close() }
  function toggle() { if (opened) close(); else open() }
  function closeForPopoutSwitch() { panel.item?.closeForPopoutSwitch() }
  // Like Yakker, keep the popup ready. Build it off the first press, but
  // never subscribe to the library, station directory or timeline early.
  Component.onCompleted: {
    panel.setSource(Qt.resolvedUrl("RadioPopup.qml"), {host:root, anchor:button, link:radio, catalog:strings, bar:Qt.binding(() => root.bar)})
    panel.active = true
  }
  function show(page) {
    if (panel.status === Loader.Loading) panel.asynchronous = false
    if (panel.item) panel.item.showPage(page)
  }
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  RadioLink { id: radio; player: root.player; expanded: root.opened }
  Loader {
    id: panel
    active: false
    asynchronous: true
    visible: false
  }

  Ui.WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    fixedWidth: root.vertical ? -1 : branding.implicitWidth + scaledHorizontalMargin * 2
    fixedHeight: root.vertical ? Style.bar.iconSlot : -1
    dimmed: !root.player
    Accessible.role: Accessible.Button
    Accessible.name: root.station
    Accessible.description: tooltipText
    tooltipText: {
      const p = root.player
      if (!p) return strings.t("offline")
      if (root.summary.blocked) return strings.t("blocked")
      const lines = [root.station, strings.t(root.status === "playing" && root.summary.saved ? "saved" : root.status)]
      if (root.summary.active > 0) lines.push(strings.t("active").arg(Commons.I18n.formatNumber(root.summary.active)))
      if (p.canControl && p.volumeSupported && Number.isFinite(p.volume))
        lines.push(strings.t("volume").arg(Commons.I18n.formatNumber(Math.round(p.volume * 100))))
      lines.push(strings.t(radio.extended ? "gestures" : "basic"))
      return lines.join("\n")
    }
    onTooltipTextChanged: if (tooltipHovered && bar) bar.showTooltip(button, tooltipText)
    onPressed: mouseButton => controls.press(mouseButton)
    RadioControls {
      id: controls
      anchors.fill: parent
      player: root.player
      extended: radio.extended
      blocked: !!root.summary.blocked
      onToggleRequested: root.toggle()
      onStationsRequested: root.show("stations")
    }
    Row {
      id: branding
      anchors.centerIn: parent
      spacing: Style.space(5)
      Item {
        width: Style.bar.iconCanvas
        height: Math.min(width, button.height - Style.space(6))
        anchors.verticalCenter: parent.verticalCenter
        Image {
          id: image
          anchors.fill: parent
          source: root.logo
          fillMode: Image.PreserveAspectFit
          mipmap: true
        }
        FocusIcon {
          anchors.centerIn: parent
          width: Style.bar.iconSize; height: width
          visible: image.status !== Image.Ready
          name: root.summary.saved ? "folder" : "radio"
          foreground: button.foreground
        }
        Rectangle {
          anchors.right: parent.right; anchors.top: parent.top
          visible: root.summary.active > 0
          width: Style.space(7); height: width; radius: width / 2
          color: Commons.Color.urgent
        }
      }
      FocusIcon {
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.vertical && !!root.player
        width: Style.space(12); height: width
        name: root.status === "error" ? "warning" : root.status === "paused" ? "pause"
          : root.status === "idle" ? "stop" : root.status === "playing" ? "play" : "radio"
        foreground: root.status === "error" ? Commons.Color.urgent
          : root.status === "idle" ? button.foreground : Commons.Color.accent
      }
    }
  }
}

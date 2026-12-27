import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Scores.js" as Scores
import "Iconography.js" as Icons

Ui.BarWidget {
  id: root
  moduleName: "io.github.joega.asportsappscores"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight
  readonly property var summary: scores.summary || ({})
  readonly property bool opened: panel.item?.opened ?? false
  readonly property bool popoutSwitchClosing: panel.item?.popoutSwitchClosing ?? false
  readonly property real openPanelIndicatorWidth: Style.bar.iconSlot
  readonly property real openPanelIndicatorHeight: Style.bar.iconSlot
  // Follow Sportray's right-edge placement only for a horizontal right
  // section. Keep the anchor in the real bar window for monitor selection.
  readonly property bool edge: !vertical && !!bar?.layoutConfig?.right?.some(entry => entry.id === root.moduleName)
  TransformWatcher {
    id: watcher
    a: button.QsWindow.window?.contentItem ?? null
    b: button
  }
  Item {
    id: rightEdge
    visible: false
    width: 1
    height: root.height
    x: {
      watcher.transform
      const win = button.QsWindow.window
      return root.edge && win?.contentItem ? win.width - button.mapToItem(win.contentItem, 0, 0).x : root.width
    }
  }
  Component.onCompleted: {
    panel.setSource(Qt.resolvedUrl("ScoresPopup.qml"), {host:root, anchor:Qt.binding(() => root.edge ? rightEdge : button), link:scores, catalog:strings, bar:Qt.binding(() => root.bar)})
    panel.active = true
  }
  function open() {
    if (panel.status === Loader.Loading) panel.asynchronous = false
    panel.item?.open()
  }
  function close() { panel.item?.close() }
  function toggle() { if (opened) close(); else open() }
  function closeForPopoutSwitch() { panel.item?.closeForPopoutSwitch() }
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  ScoresLink { id: scores; player: Scores.playerFor(Mpris.players.values); expanded: root.opened }
  Loader { id: panel; active: false; asynchronous: true; visible: false }

  // Sportray's single icon stays the same width on every score change.
  Ui.BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    readonly property var info: root.summary
    readonly property bool live: !info.hidden && ["live-favorite","live-favorite-count"].includes(info.kind)
    text: Icons.displayText(info.game && !info.hidden ? Icons.sportKind(info.game.a.id.split(":")[0]) : "soccerField", fontFamily)
    dimmed: !scores.summary
    tooltipText: {
      if (!scores.summary) return strings.t("offline")
      if (info.hidden) return strings.t("protected")
      if (info.count > 1) return strings.t("multiple").arg(Commons.I18n.formatNumber(info.count))
      const g = info.game
      if (!g) return strings.t("scores")
      const line = [g.a.code, g.score || "@", g.b.code, "·", g.detail].join(" ")
      const minutes = Math.ceil((info.start - info.now) / 60000)
      const hint = g.stale ? strings.t("stale") : live ? strings.t("live")
        : info.kind === "favorite-starting-soon" && minutes > 0 ? strings.t("soon").arg(Commons.I18n.formatNumber(minutes)) : ""
      return Scores.label([hint,line].filter(Boolean).join(" · "))
    }
    onTooltipTextChanged: if (tooltipHovered && bar) bar.showTooltip(button, tooltipText)
    Accessible.name: tooltipText
    Accessible.role: Accessible.Button
    onPressed: mouseButton => { if (mouseButton === Qt.LeftButton) root.toggle() }
    Rectangle {
      anchors { top: parent.top; right: parent.right; margins: Style.space(3) }
      width: Style.space(5); height: width; radius: width/2
      visible: button.live || (!button.info.hidden && ["favorite-upcoming","favorite-starting-soon"].includes(button.info.kind))
      color: button.live ? Commons.Color.urgent : Commons.Color.accent
      Accessible.ignored: true
    }
  }
}

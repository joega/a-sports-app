import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Scores.js" as Scores

Ui.Panel {
  id: root
  moduleName: host.moduleName
  manageIpc: false
  required property var host
  required property Item anchor
  required property var link
  required property var catalog
  readonly property var dataSet: link.board
  readonly property bool ready: !!dataSet.today
  readonly property string day: dataSet.date || dataSet.today || ""
  readonly property string scope: dataSet.scope || "following"
  readonly property var leagues: dataSet.leagues || []
  readonly property var tables: leagues.filter(l => l.table)
  readonly property var filters: ["all","live","favorites"]
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)
  readonly property string team: dataSet.teamFilter || ""
  readonly property string filter: dataSet.filter || "all"
  property string page: "scores"
  property string priorScope: "following"
  property string section: ""
  readonly property bool settings: section !== ""
  onSectionChanged: if (opened) {
    send("directory",{active:section === "picks"})
    if (section !== "agenda") send("agenda",{active:false})
  }
  function schedule(id, page = 0, recent = false) {
    section = "agenda"
    send("agenda",{active:true,id,page,recent})
  }
  function showDay(g) {
    section = ""
    page = "scores"
    applyFilter("all","")
    view(g.a.id.split(":")[0],g.date)
  }
  function applyFilter(value, id = team) { send("filter", {filter:value, id}) }

  readonly property bool detail: !!dataSet.selected && !settings
  readonly property bool main: ready && !detail && !settings
  readonly property bool compact: frame.height < Style.space(520)
  readonly property color accent: Commons.Color.accent
  function t(key) { return catalog.t(key) }
  function n(value) { return Commons.I18n.formatNumber(value) }
  function format(key, pattern) { return Scores.day(key).toLocaleDateString(locale, pattern) }
  function send(action, fields) { link.send(action, fields) }
  function launch(action, id = "") { send(action, {id}); close() }
  function view(next, date = day, table = false) {
    send("view", {scope: next, date, table})
  }
  function tab(next) {
    section = ""
    if (next === "standings") {
      if (!tables.length) return
      if (page !== next) priorScope = scope
      view(tables.find(l => l.id === scope)?.id || tables[0].id, day, true)
    } else if (page === "standings") view(leagues.some(l => l.id === priorScope) || priorScope === "all" ? priorScope : "following")
    page = next
    frame.forceActiveFocus()
  }
  function move(offset) {
    if (page === "standings") {
      page = "scores"
      view(priorScope, offset ? Scores.key(Scores.day(day,offset)) : "")
    } else view(scope, offset ? Scores.key(Scores.day(day,offset)) : "")
  }
  function back() {
    if (settings) section = ["settings","agenda"].includes(section) ? "" : "settings"
    else if (detail) send("detail",{id:""})
    else if (page !== "scores") tab("scores")
    else { close(); return }
    frame.forceActiveFocus()
  }
  function focusPage() { if (opened) frame.forceActiveFocus() }
  onDetailChanged: Qt.callLater(focusPage)
  onReadyChanged: Qt.callLater(focusPage)
  onSettingsChanged: Qt.callLater(focusPage)
  onOpenedChanged: if (!opened) {
    page = "scores"; section = ""; priorScope = "following"
  }
  onDataSetChanged: {
    if (!ready) { page = "scores"; section = "" }
    if (page === "standings" && (!tables.length || !dataSet.showingTable)) page = "scores"
  }
  Ui.KeyboardPanel {
    id: panel
    anchorItem: root.anchor
    owner: root.host
    bar: root.bar
    open: root.opened
    focusTarget: frame
    contentWidth: panel.fittedContentWidth(Style.space(426))
    // Use the final size from the first connected frame, even before the
    // private board arrives. Never retain a revealed game between opens.
    contentHeight: panel.fittedContentHeight(Style.space(root.link.summary || root.ready ? 664 : 150))
    Item {
      id: frame
      anchors.fill: parent
      Keys.onEscapePressed: root.back()
      Keys.onPressed: event => {
        if (!root.ready) return
        const k = event.key
        if (k === Qt.Key_Z && event.modifiers === Qt.ControlModifier && root.dataSet.undo) root.send("undo")
        else if (event.modifiers !== Qt.NoModifier || root.settings) return
        else if (k === Qt.Key_A && !root.detail) root.schedule(root.team)
        else if (k === Qt.Key_R) root.send("refresh")
        else if (root.detail) return
        else if (k === Qt.Key_S) root.tab("standings")
        else if (k === Qt.Key_G) root.tab("calendar")
        else if (k === Qt.Key_T) root.move(0)
        else if (k === Qt.Key_BracketLeft) root.move(-1)
        else if (k === Qt.Key_BracketRight) root.move(1)
        else if (root.page === "standings") return
        else if (k === Qt.Key_F) root.applyFilter(root.filters[(root.filters.indexOf(root.filter)+1)%3])
        else if (!slate.item?.navigate(k)) return
        event.accepted = true
      }
      ColumnLayout {
        anchors.fill: parent
        spacing: Style.space(7)
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(4)
          ScoreKey {
            visible: root.settings || root.detail
            symbol: "chevronLeft"; tooltipText: root.t("back")
            onClicked: root.back()
          }
          Caption {
            Layout.fillWidth: true
            font.pixelSize: Style.fontPx(1.65); font.bold: true
            text: root.t(!root.ready ? "scores" : root.settings ? root.section : root.detail ? "details"
              : root.page === "standings" ? "standings" : "today")
            visible: !root.main || !root.dataSet.date || root.page === "standings"
          }
          Caption {
            Layout.fillWidth: true
            font.pixelSize: Style.fontPx(1.55); font.bold: true
            visible: root.main && !!root.dataSet.date && root.page !== "standings"
            text: root.format(root.day, "ddd, MMM d")
          }
          ScoreKey {
            visible: root.main && !!root.dataSet.date && root.page !== "standings"
            text: root.t("today"); onClicked: root.move(0)
          }
          ScoreKey {
            visible: root.ready && !root.settings
            symbol: "refresh"; tooltipText: root.t("refresh")
            onClicked: root.send("refresh")
          }
          ScoreKey {
            visible: root.main
            symbol: "settings"; tooltipText: root.t("settings")
            onClicked: root.section = "settings"
          }
        }
        Caption {
          Layout.fillWidth: true; Layout.fillHeight: true
          visible: !root.ready
          text: root.t(!root.link.player ? "offline" : root.link.summary ? "loading" : "older")
          wrapMode: Text.WordWrap
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
        }
        ScoreKey {
          visible: !root.link.player
          Layout.alignment: Qt.AlignHCenter
          text: root.t("start")
          onClicked: {
            Quickshell.execDetached(["a-sports-app", "--mode", "live", "--widget-first"])
          }
        }
        RowLayout {
          visible: root.main
          spacing: Style.space(4)
          Repeater {
            model: ["scores","calendar","standings"]
            ScoreKey {
              required property string modelData
              Layout.fillWidth: true; Layout.preferredWidth: 1
              text: root.t(modelData)
              selected: root.page === modelData
              enabled: modelData !== "standings" || root.tables.length > 0
              tooltipText: enabled ? "" : root.t("noTables")
              onClicked: root.tab(modelData)
            }
          }
        }
        Ui.PanelSeparator { Layout.fillWidth: true; visible: root.ready }
        Loader {
          id: slate
          Layout.fillHeight: true; Layout.fillWidth: true
          visible: active && root.main
          active: root.ready && root.page !== "standings"
          // Retain scroll position while reading a game.
          enabled: root.main
          sourceComponent: ScoreList { popup: root }
        }
        Loader {
          Layout.fillHeight: true; Layout.fillWidth: true
          visible: active
          active: root.ready && (root.settings || root.detail || root.page === "standings")
          sourceComponent: root.section === "agenda" ? agenda : root.settings ? prefs : extras
          Component { id: agenda; ScoreAgenda { popup: root } }
          Component { id: prefs; ScorePreferences { popup: root } }
          Component { id: extras; ScoreExtras { popup: root } }
        }
        RowLayout {
          Layout.fillWidth: true
          visible: !!root.dataSet.undo
          Caption { Layout.fillWidth: true; text: root.dataSet.undo || "" }
          ScoreKey {
            text: root.t("undo"); symbol: "undo"
            onClicked: root.send("undo")
          }
        }
      }
    }
  }
}

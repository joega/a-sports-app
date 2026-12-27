import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Station.js" as Station

ColumnLayout {
  id: root
  required property var popup
  readonly property var link: popup.link
  readonly property bool stations: popup.page === "stations"
  readonly property bool schedules: popup.page === "schedules"
  property bool clips: false
  readonly property string section: schedules ? "Schedules" : clips ? "Clips" : "Recordings"
  readonly property var rows: stations ? Station.stations(link.rows, search.text)
    : link.library[section.toLowerCase()] || []
  readonly property bool ready: stations || !!link.detail.available
  spacing: Style.space(6)
  function focusPage() {
    if (stations) search.forceActiveFocus()
    else list.forceActiveFocus()
  }
  function select(index) {
    const entry = rows[index]
    if (!entry || !ready || (!stations && link.detail.busy)) return
    if (stations) link.send("station", {id:entry.id})
    else if (schedules) {
      popup.launch("schedule", {id:entry.id})
      return
    } else if (!entry.playable) {
      popup.launch("manage", {tab:section})
      return
    } else if (entry.id !== link.detail.savedId)
      link.send("saved", {kind:clips ? "clip" : "recording", id:entry.id})
    popup.showPage("listen")
  }
  function description(entry) {
    if (stations) return [Station.label(entry.call), Station.label(entry.city)].filter(Boolean).join(" · ")
    if (schedules && !entry.enabled) return popup.t("disabled")
    const date = new Date(Station.label(entry.date))
    const time = Number.isFinite(date.getTime())
      ? date.toLocaleString(Qt.locale(Commons.I18n.formatLocale), "ddd MMM d · h:mm AP") : ""
    if (schedules) return time || popup.t("pending")
    return [entry.active ? popup.t("recording") : time, entry.seconds > 0 ? popup.stamp(entry.seconds) : ""].filter(Boolean).join(" · ")
  }
  component Key: FocusButton {
    foreground: root.popup.ink
    horizontalPadding: Style.space(6)
    verticalPadding: Style.space(5)
    fontSize: Style.fontPx(1.08)
  }
  component Label: Text {
    textFormat: Text.PlainText
    font.family: "Adwaita Sans"
    font.pixelSize: Style.fontPx(1.08)
    color: root.popup.ink
    elide: Text.ElideRight
  }
  RowLayout {
    Layout.fillWidth: true
    visible: root.stations
    Key {
      iconName: Commons.I18n.rightToLeft ? "right" : "left"
      tooltipText: root.popup.t("back")
      onClicked: root.popup.back()
    }
    Ui.TextField {
      id: search
      Layout.fillWidth: true
      placeholderText: root.popup.t("search")
      maximumLength: 100
      onTextChanged: list.currentIndex = list.count ? 0 : -1
      onAccepted: root.select(list.currentIndex)
      Keys.onDownPressed: list.forceActiveFocus()
    }
  }
  RowLayout {
    visible: !root.stations
    Layout.fillWidth: true
    Key {
      visible: !root.schedules
      text: root.popup.t("recordings")
      selected: !root.clips
      onClicked: root.clips = false
    }
    Key {
      visible: !root.schedules
      text: root.popup.t("clips")
      selected: root.clips
      onClicked: root.clips = true
    }
    Key {
      visible: root.schedules
      enabled: root.ready && !root.link.detail.busy
      iconName: "plus"
      text: root.popup.t("addSchedule")
      onClicked: root.popup.launch("newSchedule", {id:root.popup.host.summary.id})
    }
    Item { Layout.fillWidth: true }
    Key {
      text: root.popup.t("manage")
      onClicked: root.popup.launch("manage", {tab:root.section})
    }
  }
  ListView {
    id: list
    Layout.fillHeight: true; Layout.fillWidth: true
    clip: true
    reuseItems: true
    activeFocusOnTab: true
    boundsBehavior: Flickable.StopAtBounds
    model: root.ready ? root.rows : []
    spacing: Style.space(2)
    Controls.ScrollBar.vertical: Controls.ScrollBar {}
    Keys.onReturnPressed: root.select(currentIndex)
    Keys.onEnterPressed: root.select(currentIndex)
    Keys.onUpPressed: event => {
      if (root.stations && currentIndex <= 0) search.forceActiveFocus()
      else event.accepted = false
    }
    Label {
      anchors.centerIn: parent
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      visible: !list.count
      text: root.popup.t(root.stations ? "empty" : !root.ready ? "unavailable" : root.schedules ? "noSchedules" : root.clips ? "noClips" : "noRecordings")
    }
    delegate: Key {
      id: entry
      required property var modelData
      required property int index
      width: list.width - Style.space(10)
      height: Style.space(49)
      enabled: root.stations || !root.link.detail.busy
      focusable: false
      hasCursor: list.activeFocus && ListView.isCurrentItem
      readonly property bool current: !root.schedules && modelData.id === (root.stations ? root.popup.host.summary.id : root.link.detail.savedId)
      Accessible.name: title.text + " · " + caption.text
      onClicked: root.select(index)
      RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Style.space(9); anchors.rightMargin: Style.space(9)
        spacing: Style.space(9)
        FocusIcon {
          Layout.preferredWidth: Style.space(18); Layout.preferredHeight: Style.space(18)
          foreground: entry.current ? root.popup.accent : root.popup.ink
          name: root.stations ? entry.modelData.preset >= 0 ? "heart-filled" : "radio"
            : root.schedules ? "calendar" : entry.modelData.active ? "record" : "play"
        }
        ColumnLayout {
          Layout.fillWidth: true
          spacing: 0
          Label {
            id: title
            Layout.fillWidth: true
            font.bold: true
            text: Station.label(root.stations ? entry.modelData.name : entry.modelData.title)
            color: entry.current ? root.popup.accent : root.popup.ink
          }
          Label {
            id: caption
            Layout.fillWidth: true
            text: root.description(entry.modelData)
            font.pixelSize: Style.font.body
            opacity: 0.75
          }
        }
        FocusIcon {
          Layout.preferredWidth: Style.space(15); Layout.preferredHeight: Style.space(15)
          name: entry.current ? "dot" : Commons.I18n.rightToLeft ? "left" : "right"
          foreground: entry.current ? root.popup.accent : root.popup.ink
        }
      }
    }
  }
  Ui.PanelSeparator { Layout.fillWidth: true }
  RowLayout {
    Layout.fillWidth: true
    Key {
      text: root.popup.host.station
      Layout.fillWidth: true
      leftAlign: true
      onClicked: root.popup.showPage("listen")
    }
    Key {
      iconName: root.popup.playing ? "pause" : "play"
      tooltipText: root.popup.t(root.popup.playing ? "pause" : "play")
      enabled: root.popup.retry || !!root.link.detail.toggle
      onClicked: root.popup.toggleAudio()
    }
    Key {
      iconName: "stop"
      tooltipText: root.popup.t("stop")
      enabled: !!root.link.detail.stop
      onClicked: root.popup.player.stop()
    }
  }
}

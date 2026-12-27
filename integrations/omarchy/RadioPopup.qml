import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Station.js" as Station

Ui.Panel {
  id: root
  moduleName: host.moduleName
  manageIpc: false
  required property var host
  required property Item anchor
  required property var link
  required property var catalog
  readonly property var player: host.player
  readonly property var info: link.detail
  readonly property var clock: link.timeline
  readonly property bool saved: !!host.summary.saved
  readonly property bool usable: !!player?.canControl && !host.summary.blocked
  readonly property bool extended: link.extended
  readonly property bool playing: !!player?.isPlaying
  readonly property bool retry: !!info.retry && !saved
  readonly property bool delayed: clock.delay > 3 && !saved
  readonly property bool seek: usable && player.canSeek && (!extended || !!clock.seek)
  readonly property bool tight: frame.width < Style.space(338)
  readonly property color ink: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  property string page: "listen"
  property string prompt: ""
  property string targetId: ""
  property string targetName: ""
  function t(key) { return catalog.t(key) }
  function n(number) { return Commons.I18n.formatNumber(number) }
  function stamp(seconds) {
    const value = Math.max(0, Math.floor(seconds || 0))
    return n(Math.floor(value / 60)) + ":" + (value % 60 < 10 ? n(0) : "") + n(value % 60)
  }
  function showPage(next) {
    prompt = ""
    page = next
    open()
    Qt.callLater(focusPage)
  }
  function focusPage() {
    if (!opened) return
    if (prompt) cancel.forceActiveFocus()
    else if (page === "listen") frame.forceActiveFocus()
    else browser.item?.focusPage()
  }
  function launch(name, args) {
    link.send(name, args)
    close()
  }
  function ask(kind) {
    targetId = kind === "stopRecord" ? info.recording : host.summary.id
    targetName = host.station
    prompt = kind
    Qt.callLater(focusPage)
  }
  function back() {
    if (prompt || page !== "listen") showPage("listen")
    else close()
  }
  function toggleAudio() {
    if (!usable) return
    if (extended && !retry && !info.toggle) return
    if (retry) link.send("retry")
    else if (playing && player.canPause) player.pause()
    else if (!playing && player.canPlay) player.play()
  }
  onExtendedChanged: if (!extended) { page = "listen"; prompt = "" }
  onOpenedChanged: if (!opened) prompt = ""
  readonly property bool valid: prompt === "sleep" || (!saved && !!info.available && !info.busy &&
    (prompt === "stopRecord" ? targetId === info.recording : targetId === host.summary.id && !info.recording && !info.multiple))

  component Label: Text {
    textFormat: Text.PlainText
    font.family: "Adwaita Sans"
    font.pixelSize: Style.fontPx(1.08)
    color: root.ink
    elide: Text.ElideRight
  }
  component Key: FocusButton {
    foreground: root.ink
    fontSize: Style.fontPx(root.tight ? 1 : 1.1)
    horizontalPadding: Style.space(root.tight ? 3 : 6)
    verticalPadding: Style.space(5)
  }
  component Tab: Key {
    required property string view
    text: root.t(view)
    selected: root.page === view || (view === "listen" && root.page === "stations")
    onClicked: root.showPage(view)
  }
  component Skip: Column {
    required property bool ahead
    spacing: Style.space(2)
    Key {
      anchors.horizontalCenter: parent.horizontalCenter
      width: Style.space(42); height: width
      iconName: parent.ahead ? "forward" : "back"
      tooltipText: root.t(parent.ahead ? "forward" : "rewind")
      iconSize: Style.space(24)
      enabled: root.seek && (!root.extended || (parent.ahead ? (root.saved ? root.clock.cursor < root.clock.end : root.delayed) : root.clock.cursor > 0))
      onClicked: root.player.seek(parent.ahead ? 30 : -30)
    }
    Label {
      anchors.horizontalCenter: parent.horizontalCenter
      text: root.t("seconds").arg(root.n(30))
      font.pixelSize: Style.font.body
      opacity: 0.85
    }
  }

  Ui.KeyboardPanel {
    id: panel
    anchorItem: root.anchor
    owner: root.host
    bar: root.bar
    open: root.opened
    focusTarget: frame
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(Style.space(!root.player ? 162 : root.host.summary.blocked ? 145 : 390))
    Item {
      id: frame
      anchors.fill: parent
      Keys.onEscapePressed: root.back()
      Keys.onSpacePressed: if (!root.prompt && root.page === "listen") root.toggleAudio()
      Keys.onPressed: event => {
        if (event.modifiers === Qt.ControlModifier && event.key === Qt.Key_F && root.extended && root.usable) {
          root.showPage("stations")
          event.accepted = true
        }
      }
      ColumnLayout {
        anchors.fill: parent
        spacing: Style.space(6)
        RowLayout {
          Layout.fillWidth: true
          spacing: Style.space(3)
          Tab { view: "listen" }
          Tab { visible: root.extended && root.usable; view: "library" }
          Tab { visible: root.extended && root.usable; view: "schedules" }
          Item { Layout.fillWidth: true }
          Key {
            visible: root.extended && root.usable
            iconName: "settings"
            tooltipText: root.t("settings")
            onClicked: root.launch("settings")
          }
          Key {
            visible: !!root.player?.canRaise
            iconName: "desktop"
            tooltipText: root.t("show")
            onClicked: { root.player.raise(); root.close() }
          }
        }
        Ui.PanelSeparator { Layout.fillWidth: true }
        Label {
          visible: !root.usable
          Layout.fillWidth: true; Layout.fillHeight: true
          text: root.t(root.player ? "blocked" : "offline")
          wrapMode: Text.WordWrap
          verticalAlignment: Text.AlignVCenter
          horizontalAlignment: Text.AlignHCenter
        }
        Key {
          visible: !root.player
          Layout.alignment: Qt.AlignHCenter
          text: root.t("start")
          iconName: "desktop"
          onClicked: {
            Quickshell.execDetached(["a-sports-app", "--mode", "live", "--view", "radio"])
            root.close()
          }
        }
        Loader {
          id: browser
          Layout.fillWidth: true; Layout.fillHeight: true
          visible: active
          active: root.usable && root.page !== "listen" && root.opened
          sourceComponent: RadioBrowser { popup: root }
          onLoaded: Qt.callLater(root.focusPage)
        }
        Flickable {
          id: body
          visible: root.usable && root.page === "listen"
          Layout.fillWidth: true; Layout.fillHeight: true
          contentWidth: width
          contentHeight: Math.max(height, listen.implicitHeight)
          onContentHeightChanged: if (root.prompt) contentY = Math.max(0, contentHeight - height)
          boundsBehavior: Flickable.StopAtBounds
          clip: true
          ColumnLayout {
            id: listen
            width: body.width
            height: body.contentHeight
            spacing: Style.space(5)
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(12)
              Rectangle {
                Layout.preferredWidth: Style.space(root.tight ? 66 : 86)
                Layout.preferredHeight: Layout.preferredWidth
                radius: Style.space(14)
                color: Qt.alpha(root.ink, 0.06)
                Image {
                  id: logo
                  anchors.fill: parent
                  anchors.margins: Style.space(5)
                  source: root.host.logo
                  fillMode: Image.PreserveAspectFit
                  mipmap: true
                }
                FocusIcon {
                  anchors.centerIn: parent
                  width: parent.width * 0.56; height: width
                  visible: logo.status !== Image.Ready
                  name: root.saved ? "folder" : "radio"
                  foreground: root.accent
                }
              }
              ColumnLayout {
                Layout.fillWidth: true
                spacing: Style.space(2)
                Label {
                  Layout.fillWidth: true
                  opacity: 0.8
                  text: root.saved ? root.t("saved") : Station.label(root.host.summary.subtitle) || "A Sports App"
                }
                Label {
                  Layout.fillWidth: true
                  font.pixelSize: Style.fontPx(root.tight ? 1.4 : 1.8)
                  font.bold: true
                  text: root.saved ? Station.label(root.info.savedTitle) : root.host.station
                }
                Key {
                  visible: root.extended
                  text: root.t("change")
                  iconName: "down"
                  foreground: root.accent
                  onClicked: root.showPage("stations")
                }
              }
              Key {
                visible: root.extended && !root.saved
                iconName: root.info.favorite ? "heart-filled" : "heart"
                foreground: root.info.favorite ? root.accent : root.ink
                tooltipText: root.t(root.info.favorite ? "removeFavorite" : "addFavorite")
                onClicked: root.link.send("favorite", {id: root.host.summary.id})
              }
            }
            RowLayout {
              Layout.fillWidth: true
              FocusIcon {
                Layout.preferredWidth: Style.space(12); Layout.preferredHeight: Style.space(12)
                name: root.host.status === "idle" ? "stop" : root.host.status === "paused" ? "pause" : root.retry ? "warning" : "dot"
                foreground: root.retry ? Commons.Color.urgent : root.accent
              }
              Label {
                Layout.fillWidth: true
                text: root.retry ? root.t("retry") : root.host.status === "playing" && root.saved ? root.t("saved")
                  : root.playing && root.delayed ? root.t("behind").arg(root.stamp(root.clock.delay)) : root.t(root.host.status)
              }
              Key {
                visible: root.saved || (root.extended && (root.delayed || root.host.status === "paused") && root.seek)
                text: root.t("live")
                foreground: root.accent
                onClicked: root.link.send("live")
              }
              Key {
                visible: root.extended
                iconName: "popout"
                tooltipText: root.t("compact")
                onClicked: root.launch("compact")
              }
            }
            Row {
              Layout.alignment: Qt.AlignHCenter
              spacing: Style.space(root.tight ? 10 : 21)
              Skip { ahead: false }
              Key {
                id: play
                width: Style.space(64); height: width; radius: width / 2
                color: root.accent
                foreground: Commons.Color.background
                iconName: root.retry ? "back" : root.playing ? "pause" : "play"
                iconSize: Style.space(26)
                tooltipText: root.t(root.retry ? "retry" : root.playing ? "pause" : "play")
                enabled: root.usable && (root.retry || (root.extended ? !!root.info.toggle : root.playing ? root.player.canPause : root.player.canPlay))
                onClicked: root.toggleAudio()
              }
              Skip { ahead: true }
            }
            Row {
              Layout.alignment: Qt.AlignHCenter
              spacing: Style.space(root.tight || root.saved ? 2 : 10)
              visible: !root.prompt
              Key {
                visible: root.extended && !root.saved
                enabled: !!root.info.available && !root.info.busy
                text: root.t(root.info.recording || root.info.multiple ? "recording" : "record")
                iconName: "record"
                foreground: root.info.recording || root.info.multiple ? Commons.Color.urgent : root.ink
                onClicked: root.info.multiple ? root.launch("manage", {tab:"Recordings"}) : root.ask(root.info.recording ? "stopRecord" : "record")
              }
              Key {
                visible: root.saved
                enabled: !root.info.busy
                property var rates: [0.75, 1, 1.25, 1.5, 1.75, 2]
                text: root.t("speed").arg(Commons.I18n.formatNumber(root.info.speed || 1, 2))
                onClicked: root.link.send("speed", {id: root.info.savedId, speed: rates[(rates.indexOf(root.info.speed) + 1) % rates.length]})
              }
              Key {
                visible: !!root.info.bookmark
                text: root.t(root.info.marked ? "marked" : "bookmark")
                onClicked: root.link.send("bookmark", {id: root.info.savedId})
              }
              Key {
                visible: !root.extended
                iconName: "left"; tooltipText: root.t("previous")
                enabled: !!root.player?.canGoPrevious
                onClicked: root.player.previous()
              }
              Key {
                iconName: "stop"; text: root.t("stop")
                enabled: root.extended ? !!root.info.stop : !!root.player?.canPause
                onClicked: root.player.stop()
              }
              Key {
                visible: !root.extended
                iconName: "right"; tooltipText: root.t("next")
                enabled: !!root.player?.canGoNext
                onClicked: root.player.next()
              }
              Key {
                visible: root.extended
                iconName: "moon"
                text: root.saved && root.tight ? "" : root.info.sleep ? new Date(root.info.sleep).toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), "h:mm AP") : root.t("sleep")
                tooltipText: root.info.sleep && text ? root.t("sleepAt").arg(text) : root.t("sleep")
                foreground: root.info.sleep ? root.accent : root.ink
                onClicked: root.ask("sleep")
              }
            }
            ColumnLayout {
              Layout.fillWidth: true
              visible: !!root.prompt
              Label {
                Layout.fillWidth: true
                maximumLineCount: 2
                wrapMode: Text.Wrap
                text: !root.valid ? root.t("changed") : root.prompt === "sleep" ? root.t("sleepFor")
                  : root.t(root.prompt === "record" ? "recordFor" : "stopPrompt").arg(root.targetName)
                horizontalAlignment: Text.AlignHCenter
              }
              RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Style.space(2)
                Key { id: cancel; iconName: "close"; tooltipText: root.t("cancel"); onClicked: root.back() }
                Repeater {
                  model: root.prompt === "sleep" ? [0,15,30,45,60] : root.prompt === "record" ? [15,30,60,180] : []
                  Key {
                    required property int modelData
                    enabled: root.valid
                    horizontalPadding: Style.space(3)
                    text: modelData ? root.t("minutes").arg(root.n(modelData)) : root.t("off")
                    onClicked: { root.link.send(root.prompt, {minutes: modelData, id: root.targetId}); root.back() }
                  }
                }
                Key {
                  visible: root.prompt === "stopRecord"; enabled: root.valid
                  text: root.t("stopRecord")
                  onClicked: { root.link.send("stopRecord", {id: root.targetId}); root.back() }
                }
              }
            }
            Ui.PanelSeparator { Layout.fillWidth: true }
            RowLayout {
              Layout.fillWidth: true
              spacing: Style.space(6)
              Key {
                iconName: volume.value ? "volume" : "muted"
                enabled: root.extended && !!root.info.ready
                tooltipText: root.t(volume.value ? "mute" : "unmute")
                onClicked: root.link.send("mute")
              }
              FocusSlider {
                id: volume
                Layout.fillWidth: true
                bar: root.bar
                enabled: !!root.player?.volumeSupported
                value: Math.round((root.player?.volume || 0) * 100)
                minimum: 0; maximum: 100; integer: true; step: 5; pageStep: 10
                fillColor: root.ink
                Accessible.name: root.t("sound")
                onMoved: value => { if (root.usable) root.player.volume = value / 100 }
                onRightClicked: root.link.send("mute")
              }
              Label {
                Layout.preferredWidth: Style.space(44)
                horizontalAlignment: Text.AlignRight
                text: root.t("percent").arg(root.n(Math.round(volume.displayValue)))
              }
            }
            RowLayout {
              Layout.fillWidth: true
              Layout.preferredHeight: Style.space(36)
              Label {
                Layout.fillWidth: true
                opacity: 0.82
                font.pixelSize: Style.font.body
                text: root.info.problem ? root.t("recorderError") : root.info.liveOnly ? root.t("liveOnly")
                  : root.extended && root.seek ? root.saved || root.delayed ? root.t("progress").arg(root.stamp(root.clock.cursor)).arg(root.stamp(root.clock.end))
                  : root.t("buffer").arg(root.stamp(root.clock.end)) : root.host.station
              }
              FocusSlider {
                Layout.preferredWidth: body.width * 0.46
                visible: root.extended && root.seek && !root.info.problem
                bar: root.bar
                minimum: 0; maximum: Math.max(1, root.clock.end || 0)
                value: root.clock.cursor || 0
                step: 5; pageStep: 30
                Accessible.name: root.t("seek")
                onReleased: value => root.link.send("scrub", {fraction:value / maximum, id:root.info.savedId || root.host.summary.id})
              }
            }
          }
        }
      }
    }
  }
}

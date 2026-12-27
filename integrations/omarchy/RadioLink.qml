import QtQuick
import Quickshell
import Quickshell.Io
import "Station.js" as Station

Socket {
  id: link
  required property var player
  required property bool expanded
  readonly property string runtimePath: Quickshell.env("XDG_RUNTIME_DIR") || ""
  path: runtimePath + "/a-sports-radio-v1"
  property var summary: null
  property var detail: ({})
  property var timeline: ({})
  property var rows: []
  property var library: ({})
  readonly property bool extended: !!summary && connected

  function send(action, args) {
    if (!connected) return
    write(JSON.stringify(Object.assign({}, args || {}, {action})) + "\n")
    flush()
  }
  function clearDetails() {
    detail = {}
    timeline = {}
    rows = []
    library = {}
  }
  function reconnect() {
    if (!connected && player && runtimePath.startsWith("/")) connected = true
  }
  onPlayerChanged: {
    connected = false
    summary = null
    clearDetails()
    Qt.callLater(reconnect)
  }
  Component.onCompleted: Qt.callLater(reconnect)
  onConnectionStateChanged: {
    if (!connected) {
      summary = null
      clearDetails()
    } else if (expanded) send("open")
  }
  onExpandedChanged: {
    if (expanded && !connected) reconnect()
    else send(expanded ? "open" : "close")
    if (!expanded) clearDetails()
  }
  parser: SplitParser {
    onRead: line => {
      const packet = Station.packet(line)
      if (!packet) return
      if (packet.key === "bar") link.summary = packet.value
      else if (link.expanded) {
        if (packet.key === "detail") link.detail = packet.value
        if (packet.key === "time") link.timeline = packet.value
        if (packet.key === "directory") link.rows = packet.value.rows
        if (packet.key === "library") link.library = packet.value
      }
    }
  }
}

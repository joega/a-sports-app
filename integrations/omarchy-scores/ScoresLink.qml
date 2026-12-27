import QtQuick
import Quickshell
import Quickshell.Io
import "Scores.js" as Scores

Socket {
  id: link
  required property var player
  required property bool expanded
  readonly property string runtimePath: Quickshell.env("XDG_RUNTIME_DIR") || ""
  path: runtimePath + "/a-sports-scores-v1"
  property var summary: null
  property var agenda: ({})
  property var preferences: ({})
  property var directory: ({})
  property var board: ({})
  property var report: ({})
  property var standings: ({})
  property var marks: ({})
  property var queued: []
  property var pending: new Set()

  function request(id) {
    if (!id || !expanded || id in marks || pending.has(id)) return
    pending.add(id)
    queued.push(id)
    Qt.callLater(flushRequests)
  }
  function flushRequests() {
    if (!expanded || !queued.length) return
    send("badges", {ids: queued.splice(0,8)})
    if (queued.length) Qt.callLater(flushRequests)
  }
  function send(action, args) {
    if (!connected) return
    write(JSON.stringify(Object.assign({}, args || {}, {action})) + "\n")
    flush()
  }
  function clearDetails() {
    agenda = {}
    preferences = {}
    directory = {}
    board = {}
    report = {}
    standings = {}
    marks = {}
    queued = []
    pending.clear()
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
      const packet = Scores.packet(line)
      if (!packet) return
      if (packet.key === "bar") link.summary = packet.value
      else if (link.expanded) {
        if (packet.key === "marks") {
          const extra = {}
          for (const [id, data] of Object.entries(packet.value))
            if (/^[a-z0-9.-]+:\d{1,8}$/.test(id)) extra[id] = Scores.artwork(data)
          link.marks = Object.assign({}, link.marks, extra)
        } else link[packet.key] = packet.value
      }
    }
  }
}

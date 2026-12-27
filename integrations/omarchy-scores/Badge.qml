import QtQuick
import qs.Commons
import qs.Commons as Commons

Rectangle {
  id: root
  required property var team
  required property var link
  implicitWidth: Style.space(36)
  implicitHeight: implicitWidth
  radius: height / 2
  color: Qt.alpha(Commons.Color.popups.text, 0.09)
  function request() { if (team && link && visible) link.request(team.id) }
  onTeamChanged: Qt.callLater(request)
  onVisibleChanged: if (visible) Qt.callLater(request)
  Component.onCompleted: request()
  Image {
    id: mark
    anchors { fill: parent; margins: Style.space(3) }
    source: root.link.marks[root.team.id] || ""
    fillMode: Image.PreserveAspectFit
    mipmap: true
  }
  Caption {
    anchors.centerIn: parent
    visible: mark.status !== Image.Ready
    width: parent.width
    horizontalAlignment: Text.AlignHCenter
    font.pixelSize: Style.fontPx(.85)
    text: root.team.code
  }
}

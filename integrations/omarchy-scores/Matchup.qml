import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "Scores.js" as Scores

Rectangle {
  id: root
  required property var popup
  required property var game
  readonly property var side: Scores.perspective(game,popup.team)
  readonly property bool live: !game.masked && !game.stale && !!game.live
  readonly property string statusText: game.masked ? popup.t("protected") : game.stale ? popup.t("stale") : game.detail
  implicitHeight: body.implicitHeight + Style.space(26)
  color: Qt.alpha(live ? popup.accent : Commons.Color.popups.text, live ? .10 : .055)
  radius: Style.space(12)

  component Side: ColumnLayout {
    required property var team
    Layout.preferredWidth: Style.space(92); Layout.minimumWidth: Style.space(58)
    spacing: Style.space(5)
    Badge {
      Layout.alignment: Qt.AlignHCenter
      implicitWidth: Style.space(55)
      team: parent.team; link: root.popup.link
    }
    Caption {
      Layout.fillWidth: true
      horizontalAlignment: Text.AlignHCenter
      text: parent.team.code
      font.bold: true; font.pixelSize: Style.fontPx(1.2)
    }
  }
  ColumnLayout {
    id: body
    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Style.space(10) }
    spacing: Style.space(9)
    RowLayout {
      Layout.fillWidth: true
      Side { team: root.side.first }
      ColumnLayout {
        Layout.fillWidth: true; Layout.preferredWidth: Style.space(148)
        spacing: Style.space(3)
        Caption {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignHCenter
          text: root.game.league
          font.bold: true; opacity: .78
        }
        Caption {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignHCenter
          text: root.game.masked ? "• – •" : root.side.score || root.statusText
          font.pixelSize: Style.fontPx(2.2); font.bold: true
          fontSizeMode: Text.HorizontalFit; minimumPixelSize: Style.fontPx(1.1)
        }
        Caption {
          Layout.fillWidth: true
          visible: root.game.masked || !!root.game.score
          horizontalAlignment: Text.AlignHCenter
          color: root.live ? root.popup.accent : Commons.Color.popups.text
          text: root.statusText; font.bold: root.live
        }
      }
      Side { team: root.side.second }
    }
    Caption {
      Layout.fillWidth: true
      horizontalAlignment: Text.AlignHCenter
      text: [root.game.venue, root.game.tv].filter(Boolean).join("   ·   ")
      visible: !!text
      opacity: .82; wrapMode: Text.WordWrap; maximumLineCount: 3
    }
  }
}

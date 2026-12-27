import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import "Scores.js" as Scores

ScoreKey {
  id: root
  required property var popup
  required property var game
  readonly property var side: Scores.perspective(game, popup.team)
  readonly property string statusText: game.masked ? popup.t("protected") : game.stale ? popup.t("stale") : game.detail
  readonly property string info: [game.venue, game.tv].filter(Boolean).join("   ·   ")
  readonly property bool live: !!game.live && !game.stale
  height: Style.space(info && !popup.compact ? 87 : 66)
  radius: Style.space(12)
  background: Qt.alpha(live ? popup.accent : foreground, live ? .105 : .055)
  Accessible.name: [side.first.name,side.second.name,side.score,statusText,info].join(" ")
  onClicked: popup.send("detail",{id:game.id})
  ColumnLayout {
    anchors { fill: parent; leftMargin: Style.space(11); rightMargin: Style.space(8); topMargin: Style.space(7); bottomMargin: Style.space(7) }
    spacing: Style.space(3)
    RowLayout {
      Layout.fillWidth: true; Layout.fillHeight: true
      spacing: Style.space(9)
      Badge { team: root.side.first; link: root.popup.link }
      ColumnLayout {
        Layout.fillWidth: true; spacing: Style.space(2)
        Caption {
          Layout.fillWidth: true
          font.bold: true; font.pixelSize: Style.fontPx(1.18)
          text: root.side.first.name
        }
        Caption {
          Layout.fillWidth: true
          opacity: .78
          text: root.popup.t(root.side.home ? "home" : "away").arg(root.side.second.name)
        }
      }
      ColumnLayout {
        spacing: Style.space(1)
        Caption {
          Layout.alignment: Qt.AlignRight
          Layout.maximumWidth: root.width * .29
          font.bold: true
          font.pixelSize: Style.fontPx(root.side.score ? 1.32 : 1.14)
          text: root.side.score || root.statusText
          color: root.live ? root.popup.accent : root.foreground
        }
        Caption {
          Layout.alignment: Qt.AlignRight
          Layout.maximumWidth: root.width * .29
          visible: !!root.side.score
          font.pixelSize: Style.fontPx(1.02)
          text: [root.side.result,root.statusText].filter(Boolean).join(" · ")
          opacity: .84
        }
      }
      ScoreKey {
        visible: !!root.game.canWatch
        symbol: root.game.watched ? "star" : "starOutline"
        selected: !!root.game.watched
        horizontalPadding: Style.space(5)
        tooltipText: root.popup.t(root.game.watched ? "unwatch" : "watch")
        onClicked: root.popup.send("watch",{id:root.game.id})
      }
    }
    RowLayout {
      visible: root.info && !root.popup.compact
      Layout.fillWidth: true; spacing: Style.space(10)
      Caption {
        Layout.preferredWidth: Style.space(36)
        font.bold: true; font.pixelSize: Style.fontPx(.92)
        horizontalAlignment: Text.AlignHCenter; opacity: .75
        text: root.game.league
      }
      Caption {
        Layout.fillWidth: true; opacity: .67
        font.pixelSize: Style.fontPx(1)
        text: root.info
      }
    }
  }
}

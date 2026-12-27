import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Scores.js" as Scores

Loader {
  id: root
  required property var popup
  readonly property var board: popup.dataSet
  readonly property var table: popup.link.standings
  readonly property var report: popup.link.report
  readonly property var game: report.game?.id === board.selected ? report.game : null
  sourceComponent: popup.settings ? settings : popup.detail ? (game ? details : missing) : standings

  component Page: Flickable {
    default property alias fields: body.data
    contentHeight: body.implicitHeight; contentWidth: width
    boundsBehavior: Flickable.StopAtBounds; clip: true
    ColumnLayout {
      id: body
      width: parent.width
      spacing: Style.space(9)
    }
  }
  component TeamRow: RowLayout {
    id: row
    required property var team
    property var metrics: []
    Layout.fillWidth: true
    spacing: Style.space(4)
    ScoreKey {
      Layout.fillWidth: true
      Layout.preferredHeight: Style.space(40)
      tooltipText: root.popup.t("team").arg(Scores.label(row.team.name))
      onClicked: root.popup.launch("team",row.team.id)
      RowLayout {
        anchors { fill: parent; margins: Style.space(3) }
        spacing: Style.space(7)
        Badge { team: row.team; link: root.popup.link; implicitWidth: Style.space(31) }
        Caption {
          Layout.fillWidth: true
          text: row.team.name; font.bold: row.team.favorite
          color: row.team.favorite ? root.popup.accent : Commons.Color.popups.text
        }
      }
    }
    Repeater {
      model: row.metrics
      Metric { required property string modelData; text: modelData }
    }
    ScoreKey {
      Layout.preferredWidth: Style.space(32)
      horizontalPadding: 0
      symbol: row.team.favorite ? "star" : "starOutline"
      selected: row.team.favorite
      tooltipText: root.popup.t(row.team.favorite ? "remove" : "add").arg(Scores.label(row.team.name))
      onClicked: root.popup.send("favorite",{id:row.team.id})
    }
  }
  component Metric: Caption {
    Layout.preferredWidth: Style.space(31)
    font.pixelSize: Style.fontPx(1)
    horizontalAlignment: Text.AlignHCenter
  }
  Component {
    id: settings
    Page {
      Repeater {
        model: ["manage","alerts","agenda"]
        ScoreKey {
          required property int index
          required property string modelData
          Layout.fillWidth: true; leftAlign: true
          text: root.popup.t(modelData)
          symbol: ["star","settings","calendar"][index]
          onClicked: root.popup.launch(["settings","alerts","calendar"][index])
        }
      }
      Ui.PanelSeparator { Layout.fillWidth: true }
      RowLayout {
        ScoreKey {
          selected: !!root.board.ticker
          text: root.popup.t(root.board.ticker ? "hide" : "ticker")
          onClicked: root.popup.send("ticker")
        }
        ScoreKey {
          visible: !!root.board.ticker
          text: root.popup.t(root.board.paused ? "resume" : "pause")
          onClicked: root.popup.send("pauseTicker")
        }
      }
      Ui.PanelSeparator { Layout.fillWidth: true }
      Caption { text: root.popup.t("shortcuts"); font.bold: true }
      Caption {
        Layout.fillWidth: true; opacity: .82
        text: root.popup.t("keys"); wrapMode: Text.WordWrap; lineHeight: 1.5
      }
    }
  }
  Component {
    id: standings
    ColumnLayout {
      spacing: Style.space(7)
      Ui.Dropdown {
        Layout.fillWidth: true
        showLabel: false; label: root.popup.t("standings")
        value: root.popup.scope
        fontFamily: "Adwaita Sans"
        options: root.popup.tables.map(l => ({value:l.id,label:l.name}))
        onChanged: value => root.popup.view(value,root.popup.day,true)
      }
      Caption {
        Layout.fillWidth: true
        visible: !!text; opacity: .8
        text: root.table.hidden ? root.popup.t("protected") : root.table.message || ""
      }
      ListView {
        id: teams
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true; boundsBehavior: Flickable.StopAtBounds
        model: [].concat(...(root.table.groups || []).map(group =>
          [{title:group.label}].concat(group.rows)))
        delegate: Loader {
          required property var modelData
          width: teams.width
          sourceComponent: modelData.team ? teamLine : headers
          Component {
            id: teamLine
            TeamRow { team: modelData.team; metrics: modelData.metrics }
          }
          Component {
            id: headers
            RowLayout {
              spacing: Style.space(4)
              Caption {
                Layout.fillWidth: true
                text: modelData.title || ""
                font.bold: true; topPadding: Style.space(9); bottomPadding: Style.space(9)
              }
              Repeater {
                model: root.table.columns || []
                Metric { required property string modelData; text: modelData; opacity: .78 }
              }
              Item { Layout.preferredWidth: Style.space(32) }
            }
          }
        }
      }
    }
  }
  Component {
    id: missing
    Caption {
      wrapMode: Text.WordWrap
      text: root.popup.t("empty")
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
    }
  }
  Component {
    id: details
    Page {
      ScoreCard { Layout.fillWidth: true; Layout.preferredHeight: height; popup: root.popup; game: root.game; focusable: false }
      Caption {
        visible: !!text; Layout.fillWidth: true; wrapMode: Text.WordWrap
        text: root.report.liveDetail || ""
      }
      RowLayout {
        ScoreKey {
          visible: !!root.report.revealable || !!root.report.revealed
          text: root.popup.t(root.report.revealed ? "conceal" : "reveal")
          onClicked: root.popup.send("reveal",{id:root.game.id})
        }
        ScoreKey {
          visible: !!root.report.listen
          selected: true; text: root.popup.t("listen")
          onClicked: root.popup.launch("listen",root.game.id)
        }
        ScoreKey {
          text: root.popup.t("open"); bordered: true
          onClicked: root.popup.launch("game",root.game.id)
        }
      }
      Ui.PanelSeparator { Layout.fillWidth: true }
      TeamRow { team: root.game.a }
      TeamRow { team: root.game.b }
      Repeater {
        model: ["periods","stats"]
        ColumnLayout {
          id: group
          required property string modelData
          readonly property var entries: root.report[modelData] || []
          Layout.fillWidth: true
          visible: entries.length > 0
          Ui.PanelSeparator { Layout.fillWidth: true }
          RowLayout {
            Caption {
              Layout.fillWidth: true; font.bold: true
              text: root.popup.t(group.modelData === "periods" ? "period" : "stats")
            }
            Metric { Layout.preferredWidth: Style.space(72); text: root.game.a.code; font.bold: true }
            Metric { Layout.preferredWidth: Style.space(72); text: root.game.b.code; font.bold: true }
          }
          Repeater {
            model: group.entries
            RowLayout {
              id: line
              required property var modelData
              Caption { Layout.fillWidth: true; text: line.modelData[0] }
              Metric { Layout.preferredWidth: Style.space(72); text: line.modelData[1] }
              Metric { Layout.preferredWidth: Style.space(72); text: line.modelData[2] }
            }
          }
        }
      }
      Repeater {
        model: (root.report.notes || []).concat(root.report.odds || "")
        Caption {
          required property string modelData
          visible: !!text; Layout.fillWidth: true; wrapMode: Text.WordWrap
          text: modelData
        }
      }
    }
  }
}

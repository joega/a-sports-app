import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Scores.js" as Scores

Loader {
  id: root
  required property var popup
  readonly property var prefs: popup.link.preferences
  readonly property var board: popup.dataSet
  readonly property var leagues: prefs.leagues || []
  readonly property var followed: leagues.filter(l => l.followed).sort((a,b) => a.rank-b.rank)
  sourceComponent: popup.section === "picks" ? picks : popup.section === "sports" ? sports
    : popup.section === "notifications" ? notifications : menu

  component Sheet: Flickable {
    default property alias fields: body.data
    contentHeight: body.implicitHeight; contentWidth: width
    boundsBehavior: Flickable.StopAtBounds; clip: true
    ColumnLayout {
      id: body
      width: parent.width
      spacing: Style.space(9)
    }
  }
  component Note: Caption {
    Layout.fillWidth: true
    wrapMode: Text.WordWrap
    opacity: .74
  }
  component SwitchKey: ScoreKey {
    Layout.preferredWidth: Style.space(72)
    text: root.popup.t(selected ? "on" : "off")
    bordered: !selected
    symbol: selected ? "check" : ""
  }
  component Move: RowLayout {
    id: move
    required property string targetId
    required property int rank
    required property int total
    spacing: Style.space(2)
    Repeater {
      model: [-1,1]
      ScoreKey {
        required property int modelData
        horizontalPadding: Style.space(6)
        text: modelData < 0 ? "↑" : "↓"
        enabled: move.rank + modelData >= 0 && move.rank + modelData < move.total
        tooltipText: root.popup.t(modelData < 0 ? "moveUp" : "moveDown")
        onClicked: root.popup.send("move",{id:move.targetId,step:modelData})
      }
    }
  }
  Component {
    id: menu
    Sheet {
      Repeater {
        model: ["picks","sports","notifications","agenda"]
        ScoreKey {
          required property int index
          required property string modelData
          Layout.fillWidth: true; leftAlign: true
          text: root.popup.t(modelData)
          symbol: ["star","soccerField","settings","calendar"][index]
          onClicked: if (modelData === "agenda") root.popup.launch("calendar")
            else root.popup.section = modelData
        }
      }
      Ui.PanelSeparator { Layout.fillWidth: true }
      RowLayout {
        Caption { Layout.fillWidth: true; text: root.popup.t("spoilers") }
        SwitchKey {
          selected: !!root.prefs.spoiler
          tooltipText: root.popup.t("spoilers")
          onClicked: root.popup.send("spoilers",{value: !selected})
        }
      }
      RowLayout {
        Caption { Layout.fillWidth: true; text: root.popup.t("ticker") }
        ScoreKey {
          visible: !!root.board.ticker
          text: root.popup.t(root.board.paused ? "resume" : "pause")
          onClicked: root.popup.send("pauseTicker")
        }
        SwitchKey {
          selected: !!root.board.ticker
          tooltipText: root.popup.t(root.board.ticker ? "hide" : "ticker")
          onClicked: root.popup.send("ticker")
        }
      }
      Ui.PanelSeparator { Layout.fillWidth: true }
      Caption { text: root.popup.t("shortcuts"); font.bold: true }
      Note { text: root.popup.t("keys"); lineHeight: 1.5 }
    }
  }
  Component {
    id: notifications
    Sheet {
      Note { text: root.popup.t("alertsHelp") }
      Repeater {
        model: ["alerts","startAlerts","scoreAlerts","closeAlerts","finalAlerts","reminders"]
        RowLayout {
          id: option
          required property string modelData
          readonly property string label: root.popup.t(modelData === "alerts" ? "alertsMaster" : modelData)
          Caption { Layout.fillWidth: true; text: option.label; font.bold: option.modelData === "alerts" }
          SwitchKey {
            selected: !!root.prefs.options?.[option.modelData]
            tooltipText: option.label
            onClicked: root.popup.send("option",{id:option.modelData,value:!selected})
          }
        }
      }
      Ui.PanelSeparator { Layout.fillWidth: true }
      ScoreKey { text: root.popup.t("options"); onClicked: root.popup.launch("alerts") }
    }
  }
  Component {
    id: sports
    Sheet {
      Note { text: root.popup.t("leagueHelp") }
      RowLayout {
        Caption { Layout.fillWidth: true; text: root.popup.t("sports"); font.bold: true }
        Repeater {
          model: ["enabled","follow"]
          Caption {
            required property string modelData
            Layout.preferredWidth: Style.space(72)
            horizontalAlignment: Text.AlignHCenter; opacity: .78
            text: root.popup.t(modelData)
          }
        }
      }
      Repeater {
        model: root.followed.concat(root.leagues.filter(l => !l.followed))
        RowLayout {
          id: league
          required property var modelData
          Caption { Layout.fillWidth: true; text: league.modelData.name }
          Move {
            visible: league.modelData.followed && root.followed.length > 1
            rank: league.modelData.rank; total: root.followed.length; targetId: league.modelData.id
          }
          SwitchKey {
            selected: league.modelData.enabled
            tooltipText: league.modelData.name + " · " + root.popup.t("enabled")
            onClicked: root.popup.send("enable",{id:league.modelData.id})
          }
          SwitchKey {
            selected: league.modelData.followed
            enabled: league.modelData.enabled
            tooltipText: league.modelData.name + " · " + root.popup.t("follow")
            onClicked: root.popup.send("follow",{id:league.modelData.id})
          }
        }
      }
    }
  }
  Component {
    id: picks
    ColumnLayout {
      id: picker
      spacing: Style.space(7)
      property string league: ""
      RowLayout {
        Ui.TextField {
          id: query
          Layout.fillWidth: true
          maximumLength: 72
          placeholderText: root.popup.t("search")
          onTextChanged: list.positionViewAtBeginning()
          Keys.onDownPressed: list.forceActiveFocus()
        }
        Ui.Dropdown {
          Layout.preferredWidth: Style.space(157)
          showLabel: false; label: root.popup.t("leagues")
          fontFamily: "Adwaita Sans"
          value: picker.league
          options: [{value:"",label:root.popup.t("leagues")}].concat(root.leagues.map(l => ({value:l.id,label:l.name})))
          onChanged: value => { picker.league = value; list.positionViewAtBeginning() }
        }
      }
      Note { text: root.popup.t("teamHelp") }
      ListView {
        id: list
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true; spacing: Style.space(4)
        boundsBehavior: Flickable.StopAtBounds
        model: Scores.search(root.popup.link.directory.teams || [],picker.league,query.text)
        Keys.onPressed: event => {
          const t = model[currentIndex]
          if (!t) return
          if (event.key === Qt.Key_Return) root.popup.send("favorite",{id:t.id})
          else if (event.modifiers === Qt.ControlModifier && t.favorite && [Qt.Key_Up,Qt.Key_Down].includes(event.key))
            root.popup.send("move",{id:t.id,step:event.key === Qt.Key_Up ? -1 : 1})
          else return
          event.accepted = true
        }
        Caption {
          anchors.centerIn: parent
          visible: !list.count
          text: root.popup.t("noTeams")
        }
        delegate: RowLayout {
          id: row
          required property var modelData
          required property int index
          readonly property var league: root.leagues.find(l => row.modelData.id.startsWith(l.id+":"))
          width: list.width
          spacing: Style.space(6)
          ScoreKey {
            Layout.fillWidth: true
            Layout.preferredHeight: Style.space(48)
            hasCursor: list.activeFocus && list.currentIndex === row.index
            tooltipText: root.popup.t(row.modelData.favorite ? "remove" : "add").arg(Scores.label(row.modelData.name))
            onClicked: root.popup.send("favorite",{id:row.modelData.id})
            RowLayout {
              anchors { fill: parent; margins: Style.space(5) }
              spacing: Style.space(8)
              Badge { team: row.modelData; link: root.popup.link }
              ColumnLayout {
                Layout.fillWidth: true; spacing: Style.space(1)
                Caption {
                  Layout.fillWidth: true
                  font.bold: true; text: row.modelData.name
                  color: row.modelData.favorite ? root.popup.accent : Commons.Color.popups.text
                }
                Caption {
                  Layout.fillWidth: true; opacity: .7
                  font.pixelSize: Style.fontPx(.98)
                  text: [row.league?.name, row.league?.enabled ? row.modelData.code : root.popup.t("disabled")].join(" · ")
                }
              }
            }
          }
          Move {
            visible: row.modelData.favorite
            targetId: row.modelData.id
            total: root.board.favorites?.length || 0
            rank: root.board.favorites?.findIndex(t => t.id === targetId) ?? -1
          }
          ScoreKey {
            selected: row.modelData.favorite
            symbol: selected ? "star" : "starOutline"
            tooltipText: root.popup.t(selected ? "remove" : "add").arg(Scores.label(row.modelData.name))
            onClicked: root.popup.send("favorite",{id:row.modelData.id})
          }
        }
      }
    }
  }
}

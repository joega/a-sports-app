import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Scores.js" as Scores

ColumnLayout {
  id: root
  required property var popup
  readonly property var board: popup.dataSet
  readonly property var rows: Scores.groups(board.games || [])
  readonly property var relevant: popup.leagues.filter(l => l.id === popup.scope || popup.scope === "all"
    || (popup.scope === "following" && (l.followed || board.favorites.some(t => t.id.startsWith(l.id+":")))))
  readonly property bool problem: relevant.some(l => !["loading","fresh"].includes(l.state))
  readonly property string viewKey: [popup.scope,popup.day,popup.team,popup.filter,board.offset].join("/")
  readonly property string favoriteKey: JSON.stringify(board.favorites || [])
  property string cursor: ""
  spacing: Style.space(7)
  onViewKeyChanged: { cursor = ""; list.positionViewAtBeginning() }
  function navigate(k) {
    if (!rows.length) return false
    const i = rows.findIndex(r => r.game.id === cursor)
    if (i >= 0 && [Qt.Key_Return,Qt.Key_Enter].includes(k)) popup.send("detail",{id:cursor})
    else if (k === Qt.Key_Down || k === Qt.Key_Up) {
      const next = Math.max(0,Math.min(rows.length-1,i+(k === Qt.Key_Down ? 1 : -1)))
      cursor = rows[next].game.id
      list.positionViewAtIndex(next,ListView.Contain)
    } else return false
    return true
  }
  RowLayout {
    visible: root.popup.page === "scores"
    spacing: Style.space(4)
    ScoreKey {
      symbol: "chevronLeft"; tooltipText: root.popup.t("previous")
      onClicked: root.popup.move(-1)
    }
    Repeater {
      model: root.popup.compact ? 3 : 5
      ScoreKey {
        required property int index
        readonly property int offset: index - (root.popup.compact ? 1 : 2)
        readonly property string dateKey: Scores.key(Scores.day(root.popup.day,offset))
        Layout.fillWidth: true; Layout.preferredWidth: 1
        Layout.preferredHeight: Style.space(root.popup.compact ? 30 : 48)
        selected: !offset
        Accessible.name: root.popup.format(dateKey,"dddd MMMM d")
        onClicked: if (offset) root.popup.move(offset)
        Caption {
          anchors.centerIn: parent
          horizontalAlignment: Text.AlignHCenter
          text: root.popup.format(parent.dateKey,root.popup.compact ? "ddd d" : "ddd\nd")
          color: parent.selected ? root.popup.accent : parent.foreground
          opacity: parent.selected ? 1 : .8
          font.bold: parent.selected
        }
      }
    }
    ScoreKey {
      symbol: "chevronRight"; tooltipText: root.popup.t("next")
      onClicked: root.popup.move(1)
    }
  }
  Loader {
    visible: active; active: root.popup.page === "calendar"
    Layout.fillWidth: true
    sourceComponent: ScoreMonth { popup: root.popup }
  }
  RowLayout {
    Layout.fillWidth: true
    spacing: Style.space(4)
    Ui.Dropdown {
      Layout.fillWidth: true
      showLabel: false; label: root.popup.t("leagues")
      fontFamily: "Adwaita Sans"
      value: root.popup.scope
      options: [{value:"following",label:root.popup.t("following")},{value:"all",label:root.popup.t("leagues")}]
        .concat(root.popup.leagues.map(l => ({value:l.id,label:l.name})))
      onChanged: value => { root.popup.view(value) }
    }
    Repeater {
      model: root.popup.filters
      ScoreKey {
        required property string modelData
        text: root.popup.t(modelData)
        selected: root.popup.filter === modelData
        horizontalPadding: Style.space(6)
        onClicked: root.popup.applyFilter(modelData)
      }
    }
  }
  RowLayout {
    visible: root.popup.scope === "following" && !!root.board.favorites?.length && root.popup.page === "scores"
    spacing: Style.space(5)
    ScoreKey {
      text: root.popup.t("teams")
      selected: !root.popup.team
      onClicked: root.popup.applyFilter(root.popup.filter,"")
    }
    ListView {
      id: rail
      Layout.fillWidth: true; Layout.preferredHeight: Style.space(38)
      orientation: ListView.Horizontal
      clip: true; spacing: Style.space(5)
      model: JSON.parse(root.favoriteKey)
      delegate: ScoreKey {
        required property var modelData
        width: rail.height; height: width
        selected: root.popup.team === modelData.id
        tooltipText: Scores.label(modelData.name)
        onClicked: root.popup.applyFilter(root.popup.filter,selected ? "" : modelData.id)
        Badge {
          anchors.centerIn: parent
          implicitWidth: Style.space(31)
          link: root.popup.link; team: parent.modelData
        }
      }
    }
    ScoreKey {
      symbol: "calendar"
      tooltipText: root.popup.t("agenda")
      onClicked: root.popup.schedule(root.popup.team)
    }
    ScoreKey {
      visible: rail.contentWidth > rail.width
      symbol: rail.atXEnd ? "chevronLeft" : "chevronRight"
      tooltipText: root.popup.t(rail.atXEnd ? "previous" : "next")
      onClicked: if (rail.atXEnd) rail.positionViewAtBeginning()
        else rail.contentX = Math.min(rail.originX+rail.contentWidth-rail.width,rail.contentX+rail.width*.85)
    }
  }
  Caption {
    visible: root.problem
    Layout.fillWidth: true; opacity: .75
    text: root.popup.t("issue") + " · " + root.relevant.filter(l => !["loading","fresh"].includes(l.state)).map(l => l.name).join(", ")
  }
  ListView {
    id: list
    visible: count > 0
    Layout.fillWidth: true; Layout.fillHeight: true
    clip: true; spacing: Style.space(6)
    boundsBehavior: Flickable.StopAtBounds
    // A clock or score change must not rebuild the entire list and snap
    // the reader back to the top. Keep slots and rebind their current game.
    model: root.rows.length
    delegate: Loader {
      id: entry
      required property int index
      readonly property var row: root.rows[index]
      width: list.width
      active: !!row
      sourceComponent: Column {
        spacing: Style.space(5)
        Caption {
          visible: entry.index === 0 || root.rows[entry.index-1]?.section !== entry.row?.section
          text: root.popup.t(entry.row?.section)
          color: entry.row?.section === "live" ? root.popup.accent : Commons.Color.popups.text
          font.bold: true
          topPadding: Style.space(3)
        }
        ScoreCard {
          width: parent.width; popup: root.popup; game: entry.row.game
          hasCursor: root.cursor === game.id
        }
      }
    }
  }
  ColumnLayout {
    visible: !list.count
    Layout.fillWidth: true; Layout.fillHeight: true
    Item { Layout.fillHeight: true }
    Caption {
      Layout.fillWidth: true
      wrapMode: Text.WordWrap
      horizontalAlignment: Text.AlignHCenter
      text: root.popup.t(!root.relevant.length && root.popup.scope === "following" ? "none"
        : root.relevant.some(l => l.state === "loading") ? "loading" : "empty")
    }
    ScoreKey {
      Layout.alignment: Qt.AlignHCenter
      text: root.popup.t("manage"); symbol: "star"
      onClicked: root.popup.section = "picks"
    }
    Item { Layout.fillHeight: true }
  }
  RowLayout {
    visible: root.board.total > 96
    ScoreKey {
      symbol: "chevronLeft"; enabled: root.board.offset > 0; tooltipText: root.popup.t("previous")
      onClicked: root.popup.send("page",{step:-1})
    }
    Caption {
      Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter
      text: root.popup.n(1+root.board.offset) + " – " + root.popup.n(root.board.offset + (root.board.games?.length || 0)) + " / " + root.popup.n(root.board.total)
    }
    ScoreKey {
      symbol: "chevronRight"; enabled: root.board.offset + 96 < root.board.total; tooltipText: root.popup.t("next")
      onClicked: root.popup.send("page",{step:1})
    }
  }
}

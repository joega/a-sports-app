import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui as Ui
import "Scores.js" as Scores

ColumnLayout {
  id: root
  required property var popup
  readonly property var snapshot: popup.link.agenda
  readonly property string team: snapshot.id || ""
  readonly property bool recent: !!snapshot.recent
  readonly property int page: snapshot.page || 0
  readonly property var favorites: popup.dataSet.favorites || []
  readonly property var options: [{value:"",label:popup.t("favorites")}]
    .concat(favorites.map(t => ({value:t.id,label:t.name})))
  spacing: Style.space(8)
  RowLayout {
    Ui.Dropdown {
      Layout.fillWidth: true
      showLabel: false; label: root.popup.t("teams")
      fontFamily: "Adwaita Sans"
      value: root.team
      options: !root.team || root.options.some(t => t.value === root.team) ? root.options
        : root.options.concat({value:root.team,label:root.snapshot.name || root.team})
      onChanged: value => root.popup.schedule(value,root.page,root.recent)
    }
    ScoreKey {
      text: root.popup.t("fullSchedule")
      onClicked: root.popup.launch(root.team ? "team" : "calendar",root.team)
    }
  }
  RowLayout {
    Repeater {
      model: ["upcoming","recent"]
      ScoreKey {
        required property string modelData
        Layout.fillWidth: true; Layout.preferredWidth: 1
        selected: (modelData === "recent") === root.recent
        text: root.popup.t(modelData)
        onClicked: root.popup.schedule(root.team,0,modelData === "recent")
      }
    }
  }
  RowLayout {
    visible: !!root.snapshot.start
    ScoreKey {
      enabled: root.page > -9
      symbol: "chevronLeft"; tooltipText: root.popup.t("previous")
      onClicked: root.popup.schedule(root.team,root.page-1,root.page <= 0)
    }
    Caption {
      Layout.fillWidth: true
      horizontalAlignment: Text.AlignHCenter
      text: root.popup.format(root.snapshot.start,"MMM d, yyyy") + "  –  " + root.popup.format(root.snapshot.end,"MMM d, yyyy")
    }
    ScoreKey {
      enabled: root.page < 9
      symbol: "chevronRight"; tooltipText: root.popup.t("next")
      onClicked: root.popup.schedule(root.team,root.page+1,root.page < -1)
    }
  }
  Caption {
    Layout.fillWidth: true; visible: !!text; wrapMode: Text.WordWrap
    opacity: .78
    text: root.snapshot.hidden ? root.popup.t("protected") : root.snapshot.busy ? root.popup.t("busy")
      : !root.snapshot.count ? root.popup.t("noSchedule") : !root.snapshot.ready && !root.snapshot.message
      ? root.popup.t("noData") : root.snapshot.message || ""
  }
  Caption {
    Layout.fillWidth: true; visible: root.snapshot.total > root.snapshot.count && !root.snapshot.hidden
    text: root.popup.t("coverage").arg(root.popup.n(root.snapshot.count || 0)).arg(root.popup.n(root.snapshot.total || 0))
  }
  ListView {
    id: list
    Layout.fillWidth: true; Layout.fillHeight: true
    clip: true; spacing: Style.space(5)
    model: root.snapshot.games || []
    boundsBehavior: Flickable.StopAtBounds
    Caption {
      visible: !list.count && !!root.snapshot.ready && !root.snapshot.hidden
      anchors.centerIn: parent
      text: root.popup.t("noResults")
    }
    delegate: ScoreKey {
      id: row
      required property var modelData
      readonly property var side: Scores.perspective(modelData,root.team)
      width: list.width; height: Style.space(66)
      background: Qt.alpha(foreground,.055)
      tooltipText: root.popup.t("viewDay")
      Accessible.name: [root.popup.format(modelData.date,"ddd MMM d"),side.first.name,side.second.name,side.score,modelData.detail].join(" ")
      onClicked: root.popup.showDay(modelData)
      RowLayout {
        anchors { fill: parent; margins: Style.space(8) }
        spacing: Style.space(9)
        Badge { team: row.side.first; link: root.popup.link }
        ColumnLayout {
          Layout.fillWidth: true; spacing: Style.space(2)
          Caption { Layout.fillWidth: true; text: row.side.first.name; font.bold: true }
          Caption { Layout.fillWidth: true; text: root.popup.t(row.side.home ? "home" : "away").arg(row.side.second.name); opacity: .77 }
        }
        ColumnLayout {
          spacing: Style.space(2)
          Caption {
            Layout.alignment: Qt.AlignRight
            text: root.popup.format(row.modelData.date,"ddd, MMM d")
            color: root.popup.accent
          }
          Caption {
            Layout.alignment: Qt.AlignRight
            text: row.side.score || row.modelData.detail
            font.bold: true
          }
        }
      }
    }
  }
  ScoreKey {
    visible: !!root.snapshot.more; text: root.popup.t("more")
    onClicked: root.popup.launch(root.team ? "team" : "calendar",root.team)
  }
  ScoreKey {
    visible: !!root.snapshot.count && !root.snapshot.hidden
    Layout.alignment: Qt.AlignHCenter
    bordered: true; enabled: !!root.snapshot.canLoad
    text: root.popup.t(root.snapshot.ready ? "refresh" : "load")
    onClicked: root.popup.send("loadAgenda")
  }
}

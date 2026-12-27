import QtQuick
import QtQuick.Layouts
import qs.Commons
import "Scores.js" as Scores

ColumnLayout {
  id: root
  required property var popup
  property date month: Scores.day(popup.day)
  readonly property date first: new Date(month.getFullYear(),month.getMonth(),1,12)
  readonly property int pad: (first.getDay()-popup.locale.firstDayOfWeek+7)%7
  readonly property int days: new Date(month.getFullYear(),month.getMonth()+1,0).getDate()
  readonly property int cellHeight: Style.space(popup.compact ? 21 : 27)
  spacing: Style.space(2)
  Connections {
    target: root.popup
    function onDayChanged() { root.month = Scores.day(root.popup.day) }
  }
  function shift(by) { month = new Date(first.getFullYear(),first.getMonth()+by,1,12) }
  RowLayout {
    ScoreKey {
      symbol: "chevronLeft"; tooltipText: root.popup.t("previous")
      onClicked: root.shift(-1)
    }
    Caption {
      Layout.fillWidth: true
      horizontalAlignment: Text.AlignHCenter
      text: root.first.toLocaleDateString(root.popup.locale,"MMMM yyyy")
      font.bold: true
    }
    ScoreKey {
      symbol: "chevronRight"; tooltipText: root.popup.t("next")
      onClicked: root.shift(1)
    }
  }
  GridLayout {
    columns: 7; rowSpacing: 0; columnSpacing: 0
    Repeater {
      model: 7
      Caption {
        required property int index
        Layout.fillWidth: true; Layout.preferredWidth: 1
        opacity: .65; horizontalAlignment: Text.AlignHCenter
        text: root.popup.locale.dayName((root.popup.locale.firstDayOfWeek + index)%7, Locale.ShortFormat)
      }
    }
    Repeater {
      model: root.days + root.pad
      ScoreKey {
        required property int index
        readonly property int number: index + 1 - root.pad
        readonly property date dateValue: Scores.day(Scores.key(root.first),number-1)
        readonly property string dateKey: Scores.key(dateValue)
        Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.preferredHeight: root.cellHeight
        enabled: number > 0 && Math.abs(dateValue-Scores.day(root.popup.dataSet.today)) <= 366*86400000
        opacity: number <= 0 ? 0 : enabled ? 1 : .3
        horizontalPadding: 0; verticalPadding: 0
        text: root.popup.n(number)
        selected: dateKey === root.popup.day
        bordered: dateKey === root.popup.dataSet.today
        Accessible.name: root.popup.format(dateKey,"dddd MMMM d")
        onClicked: root.popup.view(root.popup.scope,dateKey)
      }
    }
  }
}

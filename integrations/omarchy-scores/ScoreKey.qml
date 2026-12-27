import QtQuick
import qs.Ui as Ui
import qs.Commons
import qs.Commons as Commons
import "Iconography.js" as Icons

Ui.Button {
  property string symbol: ""
  focusable: true
  foreground: Commons.Color.popups.text
  opacity: enabled ? 1 : 0.42
  fontFamily: "Adwaita Sans"
  fontSize: Style.fontPx(1.1)
  horizontalPadding: Style.space(8)
  verticalPadding: Style.space(5)
  radius: Style.space(8)
  iconSize: Style.space(16)
  iconText: symbol ? Icons.displayText(symbol, Style.font.family) : ""
  Accessible.role: Accessible.Button
  Accessible.name: tooltipText || text
}

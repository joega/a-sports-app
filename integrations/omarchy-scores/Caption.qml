import QtQuick
import qs.Commons
import qs.Commons as Commons

Text {
  textFormat: Text.PlainText
  font.family: "Adwaita Sans"
  font.pixelSize: Style.fontPx(1.1)
  color: Commons.Color.popups.text
  elide: Text.ElideRight
}

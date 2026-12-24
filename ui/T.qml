import QtQuick
import qs.Commons
import qs.Commons as Commons

// Text as the panel writes it. Plain, always: process names come from outside.
Text {
  textFormat: Text.PlainText
  color: Commons.Color.popups.text
  font.family: Style.font.family
  font.pixelSize: Style.font.bodySmall
}

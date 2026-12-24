import QtQuick
import qs.Commons
import qs.Commons as Commons

// A small button: words, an icon, or both.
Rectangle {
  id: root
  property string text: ""
  property string icon: ""
  property color tint: Commons.Color.popups.text
  property bool solid: false
  property bool bare: false             // no outline until hovered
  readonly property bool hovered: mouse.containsMouse
  signal clicked()

  height: Style.space(22)
  width: Math.max(height, row.implicitWidth + (text === "" ? Style.space(6) : Style.space(16)))
  radius: Style.cornerRadius
  color: solid ? (hovered ? Qt.lighter(tint, 1.12) : tint) : Util.alpha(tint, hovered ? .2 : bare ? 0 : .07)
  border.width: solid || bare ? 0 : 1
  border.color: Util.alpha(tint, .4)
  scale: mouse.pressed ? .97 : 1
  Behavior on color { ColorAnimation { duration: Style.duration(120) } }
  Behavior on scale { NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic } }

  Row {
    id: row
    anchors.centerIn: parent
    spacing: Style.space(5)
    T {
      visible: root.icon !== ""; text: root.icon
      color: root.solid ? Commons.Color.popups.background : root.tint
      font.pixelSize: Style.font.body; anchors.verticalCenter: parent.verticalCenter
    }
    T {
      visible: root.text !== ""; text: root.text
      color: root.solid ? Commons.Color.popups.background : root.tint
      font.pixelSize: Style.font.caption; font.bold: root.solid; anchors.verticalCenter: parent.verticalCenter
    }
  }
  MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}

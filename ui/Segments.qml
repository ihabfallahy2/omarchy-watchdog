import QtQuick
import qs.Commons
import qs.Commons as Commons

// One choice out of a few. The highlight slides to the chosen one.
Rectangle {
  id: root
  property var options: []              // [{ id, text }]
  property string value: ""
  signal picked(string id)

  readonly property int index: { for (var i = 0; i < options.length; i++) if (options[i].id === value) return i; return -1 }
  readonly property real slot: options.length ? (width - 4) / options.length : 0
  height: Style.space(26)
  radius: Style.cornerRadius
  color: Style.normalFillFor(Commons.Color.popups.text, Commons.Color.accent, Commons.Color.urgent)

  Rectangle {
    visible: root.index >= 0
    x: 2 + root.slot * (row.mirrored ? root.options.length - 1 - root.index : root.index); y: 2
    width: root.slot; height: parent.height - 4
    radius: Math.max(0, root.radius - 2)
    color: Util.alpha(Commons.Color.accent, .28)
    Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
  }
  Row {
    id: row
    readonly property bool mirrored: LayoutMirroring.enabled
    anchors.fill: parent; anchors.margins: 2
    Repeater {
      model: root.options
      Item {
        id: option
        required property var modelData
        width: root.slot; height: row.height
        T {
          anchors.centerIn: parent
          width: Math.min(implicitWidth, parent.width - 6); elide: Text.ElideRight
          text: option.modelData.text
          font.pixelSize: Style.font.caption
          font.bold: option.modelData.id === root.value
          opacity: option.modelData.id === root.value || mouse.containsMouse ? 1 : .65
        }
        MouseArea {
          id: mouse
          anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
          onClicked: root.picked(option.modelData.id)
        }
      }
    }
  }
}

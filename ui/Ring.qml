import QtQuick
import qs.Commons

// A gauge open at the bottom, with its value and name inside and under it.
Item {
  id: root
  property real fill: 0
  property color tint: "white"
  property string value: ""
  property string label: ""
  property string detail: ""
  property bool dimmed: false
  property real shown: fill

  implicitHeight: dial.height + name.height + Style.space(2)
  opacity: dimmed ? .45 : 1
  Behavior on shown { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
  Behavior on tint { ColorAnimation { duration: Style.duration(180) } }
  onShownChanged: arc.requestPaint()
  onTintChanged: arc.requestPaint()

  Item {
    id: dial
    anchors.horizontalCenter: parent.horizontalCenter
    width: Math.min(root.width, Style.space(66)); height: width * .94
    Canvas {
      id: arc
      anchors.fill: parent
      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var w = Math.max(3, width * .085), r = width / 2 - w, from = Math.PI * .75, sweep = Math.PI * 1.5
        ctx.lineWidth = w; ctx.lineCap = "round"
        ctx.strokeStyle = Qt.rgba(root.tint.r, root.tint.g, root.tint.b, .16)
        ctx.beginPath(); ctx.arc(width / 2, width / 2, r, from, from + sweep); ctx.stroke()
        if (root.shown < .005) return
        ctx.strokeStyle = root.tint
        ctx.beginPath(); ctx.arc(width / 2, width / 2, r, from, from + sweep * root.shown); ctx.stroke()
      }
    }
    Column {
      anchors.horizontalCenter: parent.horizontalCenter
      y: parent.width / 2 - height / 2
      T {
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.value; color: root.tint; font.bold: true
      }
      T {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(implicitWidth, dial.width * .68); elide: Text.ElideRight
        visible: text !== ""; text: root.detail; opacity: .6
        font.pixelSize: Math.round(Style.font.caption * .82)
      }
    }
  }
  T {
    id: name
    anchors.bottom: parent.bottom
    width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
    text: root.label; opacity: .75; font.pixelSize: Style.font.caption
  }
}

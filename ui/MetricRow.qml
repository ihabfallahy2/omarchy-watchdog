import QtQuick
import qs.Commons
import "Model.js" as Model

// One metric on one line: name, bar, value, recent history.
Item {
  id: root
  required property string metric
  required property var panel
  readonly property var watch: panel.watch
  readonly property color tint: panel.levelColor(panel.levelOf(metric))
  readonly property bool gauge: !Model.isRate(metric)

  height: Style.space(21)
  opacity: panel.isIgnored(metric) ? .45 : 1

  T {
    id: name
    width: Style.space(78); elide: Text.ElideRight
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: parent.left
    text: (root.panel.isIgnored(root.metric) ? "󰂛 " : "") + root.watch.t("metric." + root.metric)
    opacity: .85
  }
  Rectangle {
    id: track
    visible: root.gauge
    anchors.left: name.right; anchors.verticalCenter: parent.verticalCenter
    width: Style.space(84); height: Style.space(6); radius: height / 2
    color: Util.alpha(root.tint, .16)
    Rectangle {
      anchors.left: parent.left
      height: parent.height; radius: parent.radius; color: root.tint
      width: Math.max(height, parent.width * root.panel.fillOf(root.metric))
      Behavior on width { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
      Behavior on color { ColorAnimation { duration: Style.duration(180) } }
    }
  }
  T {
    id: value
    anchors.left: root.gauge ? track.right : name.right
    anchors.leftMargin: root.gauge ? Style.space(9) : 0
    anchors.verticalCenter: parent.verticalCenter
    text: root.panel.textOf(root.metric); color: root.tint
  }
  T {
    anchors.left: value.right; anchors.leftMargin: Style.space(7)
    anchors.right: spark.left; anchors.rightMargin: Style.space(6)
    anchors.verticalCenter: parent.verticalCenter
    elide: Text.ElideRight; opacity: .5
    font.pixelSize: Style.font.caption
    text: root.panel.detailOf(root.metric)
  }
  Spark {
    id: spark
    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
    width: Style.space(64); height: Style.space(19)
    values: root.watch.history[root.metric]; tick: root.watch.tick; line: root.tint
    low: Model.isTemp(root.metric) ? 20 : 0; high: root.gauge ? 100 : 0
  }
  MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.panel.toggleIgnored(root.metric) }
}

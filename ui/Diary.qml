import QtQuick
import qs.Commons
import qs.Commons as Commons

// What the figure has seen since it started, newest first.
Column {
  id: root
  required property var panel
  readonly property var watch: panel.watch
  readonly property var rows: watch.events.slice(0, 9)

  T {
    visible: root.rows.length === 0
    width: parent.width; topPadding: Style.space(18); bottomPadding: Style.space(18)
    horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; opacity: .6
    text: root.watch.t("log.empty")
  }
  Repeater {
    model: root.rows.length
    Item {
      id: row
      required property int index
      readonly property var event: root.rows[index] || ({ at: 0, id: "", level: 0, text: "" })
      readonly property color tint: event.level === 0 ? Commons.Color.accent : root.panel.levelColor(event.level)
      width: root.width; height: Style.space(28)
      T {
        id: time
        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
        width: Style.space(46); opacity: .55; font.pixelSize: Style.font.caption
        text: new Date(row.event.at).toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), "HH:mm")
      }
      Rectangle {
        anchors.horizontalCenter: mark.horizontalCenter
        y: row.index === 0 ? row.height / 2 : 0
        height: row.index === root.rows.length - 1 ? row.height / 2 : row.height - y
        width: 1; color: Commons.Color.popups.text; opacity: root.rows.length > 1 ? .2 : 0
      }
      Rectangle {
        id: mark
        anchors.left: time.right; anchors.verticalCenter: parent.verticalCenter
        width: Style.space(9); height: width; radius: width / 2; color: row.tint
      }
      T {
        id: what
        anchors.left: mark.right; anchors.leftMargin: Style.space(10); anchors.verticalCenter: parent.verticalCenter
        font.bold: row.event.level > 1; color: row.event.level === 0 ? Commons.Color.popups.text : row.tint
        text: row.event.id === "" ? root.watch.t("log.calm").arg(root.watch.duration(row.event.took || 0))
          : root.watch.t("metric." + row.event.id) + "  " + row.event.text
      }
      T {
        anchors.left: what.right; anchors.leftMargin: Style.space(8); anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        horizontalAlignment: Text.AlignRight; elide: Text.ElideRight; opacity: .55; font.pixelSize: Style.font.caption
        text: row.event.who || ""
      }
    }
  }
}

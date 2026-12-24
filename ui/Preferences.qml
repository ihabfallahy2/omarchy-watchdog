import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Settings: which watch, how it shows things and how soon it warns.
Column {
  id: root
  required property var panel
  readonly property var watch: panel.watch
  spacing: Style.space(9)

  function options(group, ids) { return ids.map(function(id) { return { id: id, text: root.watch.t(group + "." + id) } }) }

  component Choice: Column {
    id: choice
    property string key
    property var ids: []
    width: root.width; spacing: Style.space(4)
    T { text: root.watch.t("setting." + choice.key); opacity: .6; font.pixelSize: Style.font.caption }
    Segments {
      width: parent.width; value: root.watch.prefs[choice.key]; options: root.options(choice.key, choice.ids)
      onPicked: function(id) { root.panel.change(choice.key, id) }
    }
  }
  component Switch: Item {
    id: line
    property string key
    width: root.width; height: Style.space(24)
    T { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: root.watch.t("setting." + line.key) }
    ToggleSwitch {
      anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
      checked: root.watch.prefs[line.key]; interactive: false
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.panel.change(line.key, !root.watch.prefs[line.key]) }
  }

  Row {
    width: parent.width
    Repeater {
      model: root.watch.art.kinds
      Rectangle {
        id: option
        required property string modelData
        readonly property bool chosen: root.watch.figure === modelData
        width: root.width / root.watch.art.kinds.length; height: Style.space(76)
        radius: Style.cornerRadius
        color: chosen ? Util.alpha(Commons.Color.accent, .2) : pick.containsMouse ? Style.hoverFill : "transparent"
        Behavior on color { ColorAnimation { duration: Style.duration(120) } }
        Figure {
          anchors.horizontalCenter: parent.horizontalCenter
          width: Style.space(56); height: width; detailed: true
          art: root.watch.art; figure: option.modelData; playing: (option.chosen || pick.containsMouse) && !root.panel.manual; manual: root.panel.manual; clock: root.panel.manual ? root.panel.clock : 0
          tint: Commons.Color.popups.text; shade: Commons.Color.popups.background; accent: Commons.Color.accent
        }
        T {
          anchors.bottom: parent.bottom; anchors.bottomMargin: Style.space(3)
          width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
          font.pixelSize: Style.font.caption; font.bold: option.chosen; opacity: option.chosen ? 1 : .65
          text: root.watch.t("figure." + option.modelData)
        }
        MouseArea { id: pick; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.panel.change("figure", option.modelData) }
      }
    }
  }
  Choice { key: "view"; ids: Model.VIEWS }
  Choice { key: "label"; ids: Model.LABELS }
  Choice { key: "sensitivity"; ids: Model.SENSITIVITIES }
  Column {
    Switch { key: "sound" }
    Switch { key: "notify" }
  }
}

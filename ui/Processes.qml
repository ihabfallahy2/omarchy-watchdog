import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// The processes, heaviest first, each with a way to pause it or close it.
Column {
  id: root
  required property var panel
  readonly property var watch: panel.watch
  property bool byMemory: false
  property string asking: ""
  property var held: []
  readonly property var rows: { watch.tick; return Model.arrange(watch.sample ? watch.sample.procs : [], byMemory, 9, held) }
  spacing: Style.space(6)

  function hold(on) { held = on ? rows.map(function(r) { return r.name }) : []; if (!on) asking = "" }

  Segments {
    width: parent.width
    value: root.byMemory ? "mem" : "cpu"
    options: [{ id: "cpu", text: root.watch.t("section.topCpu") }, { id: "mem", text: root.watch.t("section.topMem") }]
    onPicked: function(id) { root.byMemory = id === "mem" }
  }

  Column {
    id: list
    width: parent.width
    HoverHandler { onHoveredChanged: root.hold(hovered) }
    Repeater {
      model: root.rows.length
      Item {
        id: row
        required property int index
        readonly property var proc: root.rows[index] || ({ name: "", cpu: 0, mem: 0, pids: [] })
        readonly property string closing: { root.watch.tick; return root.watch.closeState(proc.name) }
        readonly property bool asked: root.asking === proc.name && proc.name !== ""
        readonly property real share: root.byMemory
          ? (root.watch.sample ? proc.mem / root.watch.sample.ramTotal : 0) : proc.cpu / 100
        width: list.width; height: Style.space(29)

        Rectangle {
          anchors.fill: parent; anchors.topMargin: 1; anchors.bottomMargin: 1
          radius: Style.cornerRadius; color: hover.hovered ? Style.hoverFill : "transparent"
          Rectangle {
            anchors.left: parent.left; height: parent.height; radius: parent.radius
            width: Math.max(2, parent.width * Math.min(1, row.share))
            color: Util.alpha(row.share > .5 ? Commons.Color.urgent : Commons.Color.accent, .2)
            Behavior on width { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
          }
        }
        HoverHandler { id: hover }
        T {
          anchors.left: parent.left; anchors.leftMargin: Style.space(8)
          anchors.right: stats.left; anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          elide: Text.ElideRight; font.bold: true; opacity: row.proc.paused ? .5 : 1
          text: (row.proc.paused ? "󰏤 " : "") + row.proc.name + (row.proc.pids.length > 1 ? "  ×" + row.proc.pids.length : "")
        }
        T {
          id: stats
          anchors.right: buttons.left; anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          opacity: .7; font.pixelSize: Style.font.caption
          text: row.asked || row.closing !== "" ? "" : root.byMemory ? root.watch.size(row.proc.mem) + "  " + root.watch.percent(row.proc.cpu) : root.watch.percent(row.proc.cpu) + "  " + root.watch.size(row.proc.mem)
        }
        Row {
          id: buttons
          anchors.right: parent.right; anchors.rightMargin: Style.space(4)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)
          T {
            visible: row.proc.protected === true; width: Style.space(46); horizontalAlignment: Text.AlignRight
            rightPadding: Style.space(5); text: "󰒃"; opacity: .4; font.pixelSize: Style.font.body
          }
          Pill {
            visible: !row.proc.protected && !row.asked && row.closing === ""
            bare: true; icon: row.proc.paused ? "󰐊" : "󰏤"; opacity: hover.hovered || row.proc.paused ? 1 : .45
            onClicked: root.watch.pauseProc(row.proc.name)
          }
          Pill {
            visible: !row.proc.protected && !row.asked && row.closing === ""
            bare: true; icon: "󰅖"; tint: hovered ? Commons.Color.urgent : Commons.Color.popups.text
            opacity: hover.hovered ? 1 : .45
            onClicked: root.asking = row.proc.name
          }
          Pill {
            visible: row.asked; solid: true; tint: Commons.Color.urgent; text: root.watch.t("action.confirm")
            onClicked: { root.asking = ""; root.watch.closeProc(row.proc.name) }
          }
          T {
            visible: !row.asked && row.closing === "wait"; text: root.watch.t("action.closing")
            opacity: .6; font.pixelSize: Style.font.caption; rightPadding: Style.space(6)
          }
          Pill {
            visible: !row.asked && row.closing === "stuck"; tint: Commons.Color.urgent; text: root.watch.t("action.force")
            onClicked: root.watch.closeProc(row.proc.name)
          }
        }
      }
    }
  }
  T {
    width: parent.width; wrapMode: Text.WordWrap; opacity: .5; font.pixelSize: Style.font.caption
    text: root.watch.t("procs.hint")
  }
}

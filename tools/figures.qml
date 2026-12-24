import QtQuick
import Quickshell
import qs.Commons as Commons
import "plugin/ui"

// Every figure in every mood, plus the size used in the bar.
ShellRoot {
  FloatingWindow {
    implicitWidth: 900; implicitHeight: 900
    Rectangle {
      id: sheet; anchors.fill: parent; color: "#12101c"
      Grid {
        columns: 7
        Repeater {
          model: 35
          Item {
            required property int index
            readonly property int col: index % 7
            width: 128; height: 160
            Figure {
              id: d
              width: 120; height: 120; manual: true; detailed: true
              figure: ["orbit", "cube", "gem", "wave", "gyro"][Math.floor(parent.index / 7)]
              level: [0, 0, 1, 2, 3, 0, 0][parent.col]; asleep: parent.col === 1
              joy: parent.col === 5 ? .9 : 0
              clock: 1.05; tint: "#f0c4a8"; shade: "#12101c"; accent: "#e15a48"
            }
            Row {
              y: 124; spacing: 8
              Repeater { model: [22, 30]
                Figure { required property int modelData; width: modelData; height: modelData; manual: true; clock: 1.05
                  figure: d.figure; level: d.level; asleep: d.asleep; joy: d.joy; tint: "#f0c4a8" } }
            }
          }
        }
      }
    }
    Timer { interval: 900; running: true; onTriggered: sheet.grabToImage(function(g) { g.saveToFile(Quickshell.env("OUT") + "/figures.png"); Qt.quit() }) }
  }
}

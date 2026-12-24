import QtQuick
import Quickshell
import qs.Commons as Commons
import "plugin"
import "plugin/ui"
import "plugin/tools/Demo.js" as Demo

// Every page and view of the panel side by side, on invented data.
ShellRoot {
  id: root
  component Card: Rectangle {
    id: card
    property alias page: p.page
    property var prefs: ({})
    property real stress: 0
    width: 392; height: p.implicitHeight + 28; color: Commons.Color.popups.background; border.color: Commons.Color.popups.border; border.width: 2
    Service { id: s; demo: true; settings: card.prefs; profile: "balanced" }
    Panel { id: p; x: 14; y: 14; width: parent.width - 28; watch: s; manual: true; clock: 1.05 }
    Component.onCompleted: { for (var i = 0; i < 180; i++) s.take(Demo.sample(i, i < 120 ? 0 : card.stress, 1766500000000 + i * 2000)) }
  }
  readonly property string scene: Quickshell.env("SCENE") || "all"
  FloatingWindow {
    implicitWidth: 1300; implicitHeight: 1300
    Rectangle {
      id: sheet
      width: row.width + 40; height: row.height + 40; color: Qt.darker(Commons.Color.background, Commons.Color.background.hslLightness > .5 ? 1.08 : 1.35)
      Loader {
        id: row
        x: 20; y: 20
        sourceComponent: root.scene === "views" ? views : root.scene === "pages" ? pages : root.scene === "theme" ? theme : all
      }
    }
    Timer { interval: 1500; running: true; onTriggered: sheet.grabToImage(function(g) { g.saveToFile(Quickshell.env("OUT") + "/" + root.scene + ".png"); Qt.quit() }) }
  }
  Component { id: views; Row { spacing: 20
    Card { prefs: ({ figure: "orbit" }) }
    Card { prefs: ({ view: "rings", figure: "gem" }); stress: .8 }
    Card { prefs: ({ view: "graphs", figure: "wave" }); stress: .97 } } }
  Component { id: pages; Row { spacing: 20
    Card { page: "procs"; stress: 1; prefs: ({ figure: "cube" }) }
    Card { page: "log"; stress: .9; prefs: ({ figure: "gyro" }) }
    Card { page: "settings"; prefs: ({ figure: "wave" }) } } }
  Component { id: theme; Card { prefs: ({ view: "rings", figure: "cube" }); stress: .8 } }
  Component { id: all; Column { spacing: 20; Loader { sourceComponent: views } Loader { sourceComponent: pages } } }
}

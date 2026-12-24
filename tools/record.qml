import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "plugin"
import "plugin/ui"
import "plugin/tools/Demo.js" as Demo

// The README's moving pictures, frame by frame, on invented data. SCENE is story or banner.
ShellRoot {
  id: root
  readonly property string scene: Quickshell.env("SCENE")
  readonly property int fps: 14
  property int frame: 0
  readonly property real t: frame / fps
  readonly property int frames: (scene === "story" ? 19 : 12) * fps

  FloatingWindow {
    implicitWidth: 900; implicitHeight: 700
    Rectangle {
      id: stage
      color: Commons.Color.background
      width: root.scene === "story" ? 432 : 860
      height: root.scene === "story" ? 628 : 250

      // ------------------------------------------------ a day in the life
      Item {
        id: story
        visible: root.scene === "story"
        anchors.fill: parent
        // calm, trouble, a look at the processes, a pause, a click
        readonly property real stress: { var t = root.t; return t < 2.5 ? 0 : t < 4 ? (t - 2.5) / 1.5 : t < 10 ? 1 : Math.max(0, 1 - (t - 10) / 1.2) }
        Service { id: watch; demo: true; settings: ({ figure: "cube" }); profile: "balanced" }
        Rectangle {
          width: parent.width; height: 30; color: Commons.Color.bar.background
          Row {
            anchors.right: parent.right; anchors.rightMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 16
            Figure { width: 26; height: 26; manual: true; clock: root.t; figure: "cube"; level: watch.level; joy: panel.joy; tint: panel.tint }
            Repeater { model: ["󰂯", "󰖩", "󰕾", "󰁹"]; T { required property string modelData; text: modelData; font.pixelSize: 15; anchors.verticalCenter: parent.verticalCenter } }
          }
        }
        Rectangle {
          x: 20; y: 40; width: 392; height: panel.implicitHeight + 28
          color: Commons.Color.popups.background; border.color: Commons.Color.popups.border; border.width: 2; radius: Style.cornerRadius
          Panel {
            id: panel
            x: 14; y: 14; width: parent.width - 28; watch: watch; manual: true; clock: root.t
            page: root.t > 7.2 && root.t < 11.6 ? "procs" : root.t > 14.6 && root.t < 16 ? "log" : "overview"
            joy: root.t > 16.4 ? Math.max(0, 1 - (root.t - 16.4) / 2.4) : 0
          }
        }
        Rectangle {        // the pointer
          readonly property var stops: [[0, 330, 560], [5.8, 330, 560], [6.8, 176, 160], [7.4, 176, 160], [8.8, 355, 254], [10.4, 355, 254], [11.5, 70, 190], [13.4, 300, 560], [14.3, 260, 184], [15.4, 260, 184], [16.3, 90, 120], [19, 90, 120]]
          readonly property var at: {
            var s = stops, i = 1
            while (i < s.length - 1 && root.t > s[i][0]) i++
            var k = Math.max(0, Math.min(1, (root.t - s[i - 1][0]) / (s[i][0] - s[i - 1][0]))); k = k * k * (3 - 2 * k)
            return [s[i - 1][1] + (s[i][1] - s[i - 1][1]) * k, s[i - 1][2] + (s[i][2] - s[i - 1][2]) * k]
          }
          readonly property bool down: [7.2, 9.4, 11.6, 14.6, 16.4].some(function(c) { return Math.abs(root.t - c) < .12 })
          x: at[0] - width / 2; y: at[1] - height / 2; width: down ? 13 : 17; height: width; radius: width / 2
          color: Util.alpha(Commons.Color.accent, down ? .8 : .35); border.color: Commons.Color.accent; border.width: 1.5
        }
        function step(i) {
          var s = Demo.sample(i, stress, 1766500000000 + i * 1700)
          var paused = root.t > 9.4
          s.procs[0].paused = paused
          if (paused) s.procs[0].cpu = 0
          watch.take(s)
        }
        Component.onCompleted: { if (visible) for (var i = -120; i < 0; i++) watch.take(Demo.sample(i, 0, 1766500000000 + i * 1700)) }
      }

      // -------------------------------------------------------- the figures
      Column {
        visible: root.scene === "banner"
        anchors.horizontalCenter: parent.horizontalCenter
        y: 26; spacing: 4
        T { anchors.horizontalCenter: parent.horizontalCenter; text: "Watchdog"; font.pixelSize: 38; font.bold: true }
        T { anchors.horizontalCenter: parent.horizontalCenter; text: "a quiet guard for your Omarchy bar"; font.pixelSize: 15; opacity: .7 }
      }
      Row {
        visible: root.scene === "banner"
        x: 30; y: 112
        Repeater {
          model: ["orbit", "cube", "gem", "wave", "gyro"]
          Figure {
            id: one
            required property string modelData
            required property int index
            readonly property real own: Math.max(0, root.t - index * .16)
            width: 160; height: 124; detailed: true; manual: true; figure: modelData; clock: root.t + index * .37
            level: own < 2 ? 0 : own < 3.6 ? 1 : own < 5.6 ? 2 : own < 7.2 ? 3 : 0
            asleep: own > 7.9 && own < 9.8
            joy: own > 9.9 ? Math.max(0, 1 - (own - 9.9) / 2) : 0
            readonly property color warm: Commons.Color.warning
            readonly property color hot: Commons.Color.urgent
            tint: level === 0 ? Commons.Color.foreground : level === 1 ? warm : level === 2 ? Qt.rgba((warm.r + hot.r) / 2, (warm.g + hot.g) / 2, (warm.b + hot.b) / 2, 1) : hot
            shade: Commons.Color.background; accent: Commons.Color.accent
            Behavior on tint { ColorAnimation { duration: 260 } }
          }
        }
      }
    }
    Timer { interval: 900; running: true; onTriggered: root.shoot() }
  }
  function shoot() {
    if (frame >= frames) { Qt.quit(); return }
    if (scene === "story" && frame % 4 === 0) story.step(frame / 4)
    Qt.callLater(function() {
      stage.grabToImage(function(g) {
        g.saveToFile(Quickshell.env("OUT") + "/f" + String(frame).padStart(4, "0") + ".png")
        frame++
        shoot()
      })
    })
  }
}

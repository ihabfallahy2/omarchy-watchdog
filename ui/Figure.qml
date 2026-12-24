import QtQuick
import qs.Commons

// One animated figure: it keeps the time, the mood and the change from one to the next, and
// leaves the drawing to `art`. In one colour it works at bar size in any theme; `detailed` adds shading.
Item {
  id: root

  property var art: null                // the service's figures; the plugin's own without it
  readonly property var style: art || plain
  Figures { id: plain }

  property int level: 0                 // 0 calm, 1 alert, 2 alarm, 3 critical
  property bool asleep: false
  property string figure: ""
  property color tint: "white"
  property color shade: "black"         // what is behind the figure; markings blend towards it
  property color accent: tint
  property bool detailed: false
  property bool lazy: false             // in the bar: move in short bursts, rest in between
  property bool playing: true
  property real clock: 0                // seconds of animation; the demo recorder drives it by hand
  property bool manual: false

  readonly property string mood: style.mood(level, asleep)
  readonly property bool animated: Style.duration(100) > 0
  property var from: null
  property var to: null
  property real blend: 1
  property real joy: 0                  // 1 just after a click, fading to 0
  property bool burst: true
  property real since: -1               // when the pose began to change, on a manual clock

  implicitWidth: 24
  implicitHeight: 24


  function cheer() { joy = 1; joyFade.restart(); wake() }
  function wake() { burst = true; rest.restart() }

  onMoodChanged: {
    from = pose()
    to = style.pose(mood)
    blend = 0
    if (manual) since = clock
    else if (animated) morph.restart()
    else blend = 1
    wake()
  }
  function settle() { from = to = style.pose(mood); blend = 1; canvas.requestPaint() }
  onStyleChanged: settle()
  Component.onCompleted: settle()

  function pose() { return style.blend(from || style.pose(mood), to || style.pose(mood), blend) }

  NumberAnimation { id: morph; target: root; property: "blend"; from: 0; to: 1; duration: Style.duration(280); easing.type: Easing.OutCubic }
  NumberAnimation { id: joyFade; target: root; property: "joy"; from: 1; to: 0; duration: Style.duration(2600); easing.type: Easing.InQuad }

  // The clock only runs while something moves. In the bar that is a second or two at a
  // time: a monitor should not be one of the things keeping the computer busy.
  Timer {
    running: root.playing && root.animated && root.visible && !root.manual && (!root.lazy || root.burst || root.joy > 0)
    repeat: true
    interval: root.lazy ? 80 : 40
    onTriggered: root.clock += interval / 1000
  }
  Timer {
    id: rest
    running: root.lazy && root.playing && root.animated
    interval: root.burst ? 1900 : (root.level >= 2 ? 3500 : root.level === 1 ? 6000 : 14000)
    repeat: true
    onTriggered: root.burst = root.asleep && root.level === 0 ? false : !root.burst
  }

  onClockChanged: {
    if (manual && blend < 1) blend = Math.min(1, 1 - Math.pow(1 - Math.min(1, (clock - since) / .3), 3))
    canvas.requestPaint()
  }
  onBlendChanged: canvas.requestPaint()
  onJoyChanged: canvas.requestPaint()
  onTintChanged: canvas.requestPaint()
  onShadeChanged: canvas.requestPaint()
  onAccentChanged: canvas.requestPaint()
  onFigureChanged: canvas.requestPaint()
  onVisibleChanged: if (visible) canvas.requestPaint()

  Canvas {
    id: canvas
    anchors.fill: parent
    antialiasing: true

    onPaint: {
      var ctx = getContext("2d")
      ctx.reset()
      var size = Math.min(width, height)
      ctx.translate((width - size) / 2, height - size)
      root.style.paint(ctx, size, {
        kind: root.figure, mood: root.mood, pose: root.pose(), blend: root.blend, clock: root.clock, joy: root.joy,
        still: !root.animated && !root.manual, detailed: root.detailed, tint: root.tint, shade: root.shade, accent: root.accent
      })
    }
  }
}

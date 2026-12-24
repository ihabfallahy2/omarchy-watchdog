import QtQuick
import "figures.js" as Art

// The figures that come with the plugin. Service.qml uses own/Figures.qml instead when there is one.
QtObject {
  readonly property var kinds: Art.KINDS
  function mood(level, asleep) { return Art.mood(level, asleep) }
  function pose(mood) { return Art.POSES[mood] }
  function blend(from, to, k) { return Art.blend(from, to, k) }
  function paint(ctx, size, figure) { Art.paint(ctx, size, figure) }
  function t(key) { return "" }          // words of its own, for a pack that wants them
}

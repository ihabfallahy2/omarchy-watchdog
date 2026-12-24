import QtQuick
import qs.Commons

// A short history as a line over a fading fill. The newest value is at the right edge.
Canvas {
  id: root
  property var values: []
  property int tick: 0
  property int span: 180
  property color line: "white"
  property real low: 0
  property real high: 100               // 0: fit to the values
  property real strength: .28
  property bool dot: true

  onTickChanged: if (visible) requestPaint()
  onVisibleChanged: if (visible) requestPaint()
  onLineChanged: requestPaint()
  onWidthChanged: requestPaint()

  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()
    var h = values || [], n = h.length
    if (n < 2 || width < 4) return
    var top = high
    if (top <= 0) { top = 65536; for (var j = 0; j < n; j++) top = Math.max(top, h[j]) }
    var pad = dot ? 3 : 1, w = width - pad, tall = height - pad * 2
    // Fill the width while young, then scroll.
    var steps = Math.max(24, Math.min(span, n)) - 1, start = w - w * (n - 1) / steps
    function y(v) { return pad + tall * (1 - Math.max(0, Math.min(1, (v - low) / (top - low)))) }
    ctx.beginPath()
    for (var i = 0; i < n; i++) {
      var x = start + w * i / steps
      if (i === 0) ctx.moveTo(x, y(h[0])); else ctx.lineTo(x, y(h[i]))
    }
    ctx.strokeStyle = line; ctx.lineWidth = 1.5; ctx.lineJoin = "round"
    ctx.stroke()
    ctx.lineTo(w, height); ctx.lineTo(start, height); ctx.closePath()
    var g = ctx.createLinearGradient(0, 0, 0, height)
    g.addColorStop(0, Qt.rgba(line.r, line.g, line.b, strength))
    g.addColorStop(1, Qt.rgba(line.r, line.g, line.b, 0))
    ctx.fillStyle = g; ctx.fill()
    if (dot) { ctx.beginPath(); ctx.arc(w, y(h[n - 1]), 2.2, 0, Math.PI * 2); ctx.fillStyle = line; ctx.fill() }
  }
}

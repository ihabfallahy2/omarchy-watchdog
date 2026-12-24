.pragma library

// How the figures are drawn, shared by the panel (QML) and the dashboard (a web page).
// The worse it gets, the bigger, more open and more jagged a figure is, so its outline says
// as much as its colour. A pose is a handful of numbers and a change of mood blends two poses.

var KINDS = ["orbit", "cube", "gem", "wave", "gyro"]
var POSES = {
  rest:     { size: .74, open: 0,   spike: 0,   beat: 0,   shake: 0,   dim: .4 },
  calm:     { size: 1,   open: 0,   spike: 0,   beat: 0,   shake: 0,   dim: 0 },
  alert:    { size: 1.04, open: .45, spike: 0,  beat: .3,  shake: 0,   dim: 0 },
  alarm:    { size: 1.08, open: .75, spike: .5, beat: .65, shake: .25, dim: 0 },
  critical: { size: 1.12, open: 1,  spike: 1,   beat: 1,   shake: 1,   dim: 0 }
}

function mood(level, asleep) { return level >= 3 ? "critical" : level === 2 ? "alarm" : level === 1 ? "alert" : asleep ? "rest" : "calm" }
function blend(from, to, t) {
  var p = {}
  for (var k in to) p[k] = from[k] + (to[k] - from[k]) * t
  return p
}

function ink(c) { return "rgb(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + ")" }
function mix(a, b, t) { return { r: a.r + (b.r - a.r) * t, g: a.g + (b.g - a.g) * t, b: a.b + (b.b - a.b) * t } }
function dot(ctx, x, y, r) { ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill() }
function turn(v, yaw, pitch) {
  var x = v[0] * Math.cos(yaw) + v[2] * Math.sin(yaw), z = v[2] * Math.cos(yaw) - v[0] * Math.sin(yaw)
  return [x, v[1] * Math.cos(pitch) - z * Math.sin(pitch), v[1] * Math.sin(pitch) + z * Math.cos(pitch)]
}

var CUBE = [
  [[-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1]], [[-1, -1, -1], [1, -1, -1], [1, 1, -1], [-1, 1, -1]],
  [[1, -1, -1], [1, -1, 1], [1, 1, 1], [1, 1, -1]], [[-1, -1, -1], [-1, -1, 1], [-1, 1, 1], [-1, 1, -1]],
  [[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1]], [[-1, 1, -1], [1, 1, -1], [1, 1, 1], [-1, 1, 1]]]
var GEM = (function() {            // a crown above, a point below
  var faces = [], n = 6
  for (var i = 0; i < n; i++) {
    var a = i / n * Math.PI * 2, b = (i + 1) / n * Math.PI * 2
    var p = [Math.cos(a), -.35, Math.sin(a)], q = [Math.cos(b), -.35, Math.sin(b)]
    faces.push([p, q, [0, 1.15, 0]])
    faces.push([p, q, [q[0] * .55, -.85, q[2] * .55], [p[0] * .55, -.85, p[2] * .55]])
  }
  return faces
})()

// The faces of a solid that look at us, each lit by its own angle and pushed out by `apart`.
function solid(ctx, faces, scale, yaw, pitch, apart, tone) {
  for (var i = 0; i < faces.length; i++) {
    var f = faces[i], mid = [0, 0, 0], k, j
    for (j = 0; j < f.length; j++) for (k = 0; k < 3; k++) mid[k] += f[j][k] / f.length
    var ux = f[1][0] - f[0][0], uy = f[1][1] - f[0][1], uz = f[1][2] - f[0][2]
    var wx = f[2][0] - f[0][0], wy = f[2][1] - f[0][1], wz = f[2][2] - f[0][2]
    var n = [uy * wz - uz * wy, uz * wx - ux * wz, ux * wy - uy * wx]
    var long = Math.sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]) * (n[0] * mid[0] + n[1] * mid[1] + n[2] * mid[2] < 0 ? -1 : 1)
    n = turn([n[0] / long, n[1] / long, n[2] / long], yaw, pitch)
    if (n[2] <= .01) continue
    tone(Math.max(0, Math.min(1, .5 - n[0] * .35 - n[1] * .5 + n[2] * .15)))
    ctx.beginPath()
    for (j = 0; j < f.length; j++) {
      var v = turn(f[j], yaw, pitch), x = (v[0] + n[0] * apart) * scale, y = (v[1] + n[1] * apart) * scale
      if (j) ctx.lineTo(x, y); else ctx.moveTo(x, y)
    }
    ctx.closePath(); ctx.fill()
  }
}
function ring(ctx, r, yaw, tilt) {
  ctx.beginPath()
  for (var i = 0; i <= 36; i++) {
    var a = i / 36 * Math.PI * 2, x = Math.cos(a) * r * Math.cos(yaw), y = Math.sin(a) * r
    var px = x * Math.cos(tilt) - y * Math.sin(tilt), py = x * Math.sin(tilt) + y * Math.cos(tilt)
    if (i) ctx.lineTo(px, py); else ctx.moveTo(px, py)
  }
  ctx.stroke()
}

// Draws into a square of `size` at the context's origin. `figure` is {kind, mood, pose, blend, clock,
// joy, still, detailed, tint, shade, accent}, with colours as {r, g, b} from 0 to 1.
function paint(ctx, size, figure) {
  var p = figure.pose, joy = figure.joy, small = !figure.detailed, still = figure.still, t = still ? .6 : figure.clock
  var kind = KINDS.indexOf(figure.kind) >= 0 ? figure.kind : KINDS[0]
  var body = mix(figure.tint, figure.shade, p.dim), tint = ink(body)
  var accent = ink(small ? body : mix(figure.accent, figure.shade, p.dim))
  // Speeds never change, only how much of each there is: a new speed would make the angle jump.
  var beat = still ? 0 : Math.sin(t * 1.9) * .025 * (1 - p.beat) + Math.sin(t * 11) * .055 * p.beat
  var hop = joy > 0 ? Math.sin(joy * Math.PI) * .12 : 0
  var spin = t * .7 + joy * joy * Math.PI * 2           // a whole turn, so it starts where it was
  var r = (small ? .42 : .25) * p.size * (1 + beat + hop)

  ctx.scale(size, size)
  ctx.translate(.5, .5)
  if (!still) ctx.translate(Math.sin(t * 47) * .012 * p.shake, Math.cos(t * 39) * .012 * p.shake)
  ctx.lineCap = "round"; ctx.lineJoin = "round"
  ctx.fillStyle = ctx.strokeStyle = tint
  function tone(light) {
    if (small) { ctx.globalAlpha = .4 + .6 * light; return }
    ctx.fillStyle = ink(mix(body, figure.shade, .62 * (1 - light)))
  }

  // rays, for trouble; at bar size there is only room for the body
  if (!small && p.spike > .02) for (var i = 0; i < 10; i++) {
    var a = i / 10 * Math.PI * 2 + t * .25, far = 1 + (still ? 0 : .35 * Math.sin(t * 9 + i * 2.4))
    var near = r * 1.22 + .015, tip = near + .10 * p.spike * far, half = .032 * p.spike / near
    ctx.beginPath()
    ctx.moveTo(Math.cos(a - half) * near, Math.sin(a - half) * near)
    ctx.lineTo(Math.cos(a) * tip, Math.sin(a) * tip)
    ctx.lineTo(Math.cos(a + half) * near, Math.sin(a + half) * near)
    ctx.closePath(); ctx.fill()
  }

  if (kind === "cube") {
    ctx.fillStyle = accent; if (!small && p.open > .05) dot(ctx, 0, 0, r * .5)
    solid(ctx, CUBE, r * (.64 - .1 * p.open), spin, .62, p.open * .5, tone)
  } else if (kind === "gem") {
    ctx.fillStyle = accent; if (!small && p.open > .05) dot(ctx, 0, 0, r * .45)
    solid(ctx, GEM, r * (.98 - .16 * p.open), spin, .32, p.open * .3, tone)
  } else if (kind === "wave") {
    ctx.lineWidth = r * (small ? .30 : .25)
    for (var b = -2; b <= 2; b++) {
      var h = .22 + .12 * Math.sin(t * 2.2 + b * .9) * (1 - p.open) + p.open * (.32 + .3 * Math.sin(t * 6.5 + b * 1.7))
      h = r * Math.max(.05, h + joy * .3) * (Math.abs(b) === 2 ? .75 : 1)
      ctx.strokeStyle = b === 0 ? accent : tint
      ctx.beginPath(); ctx.moveTo(b * r * .44, -h); ctx.lineTo(b * r * .44, h); ctx.stroke()
    }
  } else if (kind === "gyro") {
    ctx.lineWidth = r * (small ? .17 : .1)
    ring(ctx, r * .95, .25 + p.open * Math.sin(spin * 1.3), spin * .5)
    if (!small) ctx.strokeStyle = ink(mix(body, figure.shade, .3))
    ring(ctx, r * .7, spin * 1.1, .9 + spin * .3)
    if (!small) { ctx.strokeStyle = ink(mix(body, figure.shade, .5)); ring(ctx, r * .47, spin * 1.7, 2 - spin * .4) }
    ctx.fillStyle = accent; dot(ctx, 0, 0, r * (.2 + .12 * p.open))
  } else {
    dot(ctx, 0, 0, r * (.46 + .08 * p.open))
    ctx.lineWidth = r * (small ? .1 : .05); ctx.globalAlpha = .4
    ctx.beginPath(); ctx.arc(0, 0, r * .9, 0, Math.PI * 2); ctx.stroke()
    ctx.globalAlpha = 1; ctx.fillStyle = accent
    for (var s = 0; s < 3; s++) {        // three moons, evenly spread when calm and scattered when not
      var o = spin * 1.6 + s * Math.PI * 2 / 3 + p.open * .5 * Math.sin(t * 3 + s * 2), d = r * (.9 + p.open * .14 * Math.sin(t * 4 + s * 2.1))
      dot(ctx, Math.cos(o) * d, Math.sin(o) * d, r * (small ? .2 : .15))
    }
  }
  ctx.globalAlpha = 1

  // sparks, for a click
  if (joy > .03) {
    ctx.fillStyle = accent
    for (var q = 0; q < 7; q++) {
      var w = q / 7 * Math.PI * 2 + .4, go = r * 1.1 + (1 - joy) * .2, e = (small ? .05 : .028) * joy
      var sx = Math.cos(w) * go, sy = Math.sin(w) * go
      ctx.beginPath(); ctx.moveTo(sx, sy - e); ctx.lineTo(sx + e, sy); ctx.lineTo(sx, sy + e); ctx.lineTo(sx - e, sy); ctx.closePath(); ctx.fill()
    }
  }
}

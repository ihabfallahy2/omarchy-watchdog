.pragma library

// Everything the watchdog decides, with no QML in it, so tests/ can run it in node.

var ORDER = ["cpu", "cpuTemp", "ram", "swap", "gpu", "gpuTemp", "nvme", "disk", "battery", "net", "io"]
// Trouble with one of these is somebody's doing, so it takes looking at the processes.
var NEEDS_PROCS = ["cpu", "cpuTemp", "ram", "swap", "gpuTemp"]
var VIEWS = ["bars", "rings", "graphs"]
var LABELS = ["none", "cpu", "ram", "temp"]
var SENSITIVITIES = ["relaxed", "normal", "strict"]
var PROFILES = ["power-saver", "balanced", "performance"]

var DEFAULTS = { figure: "", view: "bars", label: "none", sensitivity: "normal",
                 sound: true, notify: true, ignored: [] }

// [warning, alert, critical]. A graphics card at full load is doing its job, so it only warns.
var LIMITS = {
  cpu: [85, 93, 98], cpuTemp: [82, 89, 95], ram: [82, 90, 95], swap: [60, 78, 90],
  gpu: [97, 999, 999], gpuTemp: [78, 86, 92], nvme: [65, 75, 82]
}
var SHIFT = { relaxed: 3, normal: 0, strict: -8 }
var MARGIN = 4                                      // how far a value must fall to leave a tier
var HOLD_UP = { cpu: 12000, gpu: 20000 }            // a short burst of work is not a problem
var HOLD_UP_DEFAULT = 6000
var HOLD_DOWN = 8000

function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }
function known(v) { return v !== null && v !== undefined && isFinite(v) }

// Settings come from a file people edit by hand: keep only what makes sense.
function settings(raw) {
  var s = raw || {}
  function pick(name, allowed) { return allowed.indexOf(s[name]) >= 0 ? s[name] : DEFAULTS[name] }
  var ignored = []
  var list = s.ignored && typeof s.ignored.length === "number" && typeof s.ignored !== "string" ? s.ignored : []
  for (var i = 0; i < list.length; i++) if (ORDER.indexOf(list[i]) >= 0) ignored.push(list[i])
  return {
    figure: /^[a-z]{1,15}$/.test(s.figure) ? s.figure : DEFAULTS.figure, view: pick("view", VIEWS), label: pick("label", LABELS),
    sensitivity: pick("sensitivity", SENSITIVITIES),
    sound: s.sound !== false, notify: s.notify !== false, ignored: ignored
  }
}

function busiest(sample) {
  var best = null
  var gpus = sample.gpus || []
  for (var i = 0; i < gpus.length; i++) if (!best || gpus[i].busy > best.busy) best = gpus[i]
  return best
}

function hottestGpu(sample) {
  var best = null
  var gpus = sample.gpus || []
  for (var i = 0; i < gpus.length; i++)
    if (known(gpus[i].temp) && (best === null || gpus[i].temp > best)) best = gpus[i].temp
  return best
}

// The number behind a metric, or null when this machine does not have it.
function value(id, sample) {
  if (!sample) return null
  var v = null
  if (id === "gpu") { var g = busiest(sample); v = g ? g.busy : null }
  else if (id === "gpuTemp") v = hottestGpu(sample)
  else if (id === "disk") v = sample.disk ? sample.disk.percent : null
  else if (id === "battery") v = sample.battery ? sample.battery.level : null
  else if (id === "net") v = sample.down + sample.up
  else if (id === "io") v = sample.read + sample.write
  else v = sample[id]
  return known(v) ? v : null
}

function isTemp(id) { return id === "cpuTemp" || id === "gpuTemp" || id === "nvme" }
function isRate(id) { return id === "net" || id === "io" }

// How full to draw a gauge, 0..1. Temperatures start at 20 degrees; rates have no top.
function fill(id, v) {
  if (!known(v) || isRate(id)) return 0
  return isTemp(id) ? clamp((v - 20) / 80, 0, 1) : clamp(v / 100, 0, 1)
}

function tier(id, sample, sensitivity, slack) {
  var v = value(id, sample)
  if (v === null || isRate(id)) return 0
  if (id === "disk") {                              // what matters is the room left, not the share
    var free = sample.disk.free - (slack ? 512 : 0)
    return free < 1024 ? 3 : free < 4096 ? 2 : free < 15360 && v >= 90 ? 1 : 0
  }
  if (id === "battery") {
    if (!sample.battery.discharging) return 0
    return v <= 5 ? 3 : v <= 10 ? 2 : v <= 20 ? 1 : 0
  }
  var limits = LIMITS[id], shift = SHIFT[sensitivity] || 0, out = 0
  for (var i = 0; i < limits.length; i++)
    if (v >= (limits[i] > 100 ? limits[i] : Math.min(100, limits[i] + shift)) - (slack ? MARGIN : 0)) out = i + 1
  return out
}

// Moves one metric between tiers without flicker: up only after it has held, down only once it is
// clearly lower and stays there. `state` is {level, up, down}, with the times each change began.
function settle(state, id, sample, sensitivity, now) {
  var s = state || { level: 0, up: 0, down: 0 }
  var up = tier(id, sample, sensitivity, false), down = tier(id, sample, sensitivity, true)
  if (up > s.level) {
    var since = s.up || now
    if (now - since >= (HOLD_UP[id] || HOLD_UP_DEFAULT)) return { level: up, up: 0, down: 0 }
    return { level: s.level, up: since, down: 0 }
  }
  if (down < s.level) {
    var from = s.down || now
    if (now - from >= HOLD_DOWN) return { level: down, up: 0, down: 0 }
    return { level: s.level, up: 0, down: from }
  }
  return { level: s.level, up: 0, down: 0 }
}

// The metric to talk about: the worst one that is not ignored, first in ORDER when tied.
function worst(levels, ignored) {
  var best = null
  for (var i = 0; i < ORDER.length; i++) {
    var id = ORDER[i], level = levels[id] || 0
    if (level > 0 && (ignored || []).indexOf(id) < 0 && (!best || level > best.level)) best = { id: id, level: level }
  }
  return best
}

function sorted(procs, byMemory) {
  var list = (procs || []).slice()
  list.sort(function(a, b) {
    return byMemory ? b.mem - a.mem || b.cpu - a.cpu : b.cpu - a.cpu || b.mem - a.mem
  })
  return list
}

// Rows for the list. While the pointer is over it, rows keep their places so that a
// button never moves out from under a click.
function arrange(procs, byMemory, count, held) {
  var list = sorted(procs, byMemory)
  if (!held || !held.length) return list.slice(0, count)
  var byName = {}, out = []
  for (var i = 0; i < list.length; i++) byName[list[i].name] = list[i]
  for (var j = 0; j < held.length; j++) if (byName[held[j]]) out.push(byName[held[j]])
  return out
}

// The heaviest process that is safe to suggest closing and big enough to be the reason.
function culprit(procs, byMemory) {
  var list = sorted(procs, byMemory)
  for (var i = 0; i < list.length; i++) {
    var p = list[i]
    if (p.protected || p.paused) continue
    if (byMemory ? p.mem < 200 : p.cpu < 5) return null
    return p
  }
  return null
}

// What to say and what to offer: {key, name, amount, action}, where action is "close" or "saver".
function advice(metric, sample) {
  if (!metric || !sample) return { key: "rec.calm", name: "", action: "" }
  var id = metric.id
  if (id === "ram" || id === "swap") {
    var m = culprit(sample.procs, true)
    return m ? { key: "rec.mem", name: m.name, mem: m.mem, action: "close" } : { key: "rec.memNone", name: "", action: "" }
  }
  if (id === "gpu") return { key: "rec.gpu", name: "", action: "" }
  if (id === "nvme") return { key: "rec.nvme", name: "", action: "" }
  if (id === "disk") return { key: "rec.disk", name: "", action: "" }
  if (id === "battery") return { key: "rec.battery", name: "", action: "saver" }
  var c = culprit(sample.procs, false)
  if (id === "cpu")
    return c ? { key: "rec.cpu", name: c.name, cpu: c.cpu, action: "close" } : { key: "rec.cpuNone", name: "", action: "saver" }
  return { key: c ? "rec.temp" : "rec.tempNone", name: c ? c.name : "", action: "saver" }
}

function push(history, id, v, size) {
  var h = history[id] || (history[id] = [])
  h.push(v)
  if (h.length > size) h.splice(0, h.length - size)
}

function targets(proc) {
  return (proc && proc.pids || []).map(function(p) { return Math.floor(p[0]) + ":" + Math.floor(p[1]) })
}

// Are any of the processes we asked to close still here?
function survivors(asked, proc) {
  var now = targets(proc)
  for (var i = 0; i < asked.length; i++) if (now.indexOf(asked[i]) >= 0) return true
  return false
}

function parse(line) {
  if (line.length > 400000) return null
  try { var d = JSON.parse(line) } catch (e) { return null }
  return d && typeof d === "object" && known(d.cpu) && known(d.ram) && d.procs instanceof Array ? d : null
}

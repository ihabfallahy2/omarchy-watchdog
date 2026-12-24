import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import "ui"
import "ui/Model.js" as Model

// One watchdog for the whole session, however many monitors have a bar: it runs the
// engine (engine/, a small Rust program), decides how worried to be, remembers what happened and sends the warnings.
// The bar widgets only show it.
Item {
  id: root

  property var shell: null
  property var settings: ({})             // handed over by the bar widget
  property bool demo: false               // the renderer feeds samples itself
  readonly property var prefs: Model.settings(settings)

  property var sample: null
  property var levels: ({})
  property var history: ({})
  property var events: []                 // newest first
  property int tick: 0
  property string profile: ""
  property var closing: ({})              // name -> { at, targets, stuck } of what was asked to close
  property int watching: 0                // open panels
  property bool asleep: false
  // What is drawn. A folder own/ in the plugin's folder, which git ignores, can bring other figures and words.
  property var art: plain
  readonly property string figure: art.kinds.indexOf(prefs.figure) >= 0 ? prefs.figure : art.kinds[0]
  Figures { id: plain }
  Component.onCompleted: {
    var pack = Qt.createComponent(Qt.resolvedUrl("own/Figures.qml"))
    if (pack.status === Component.Ready) art = pack.createObject(root) || plain
  }
  property int cheered: 0

  readonly property int historySize: 180
  readonly property var worst: { tick; return Model.worst(levels, prefs.ignored) }
  readonly property int level: worst ? worst.level : 0
  readonly property var advice: { tick; return Model.advice(worst, sample) }
  property string known: ""               // a string, so an unchanged list does not rebuild the rows
  readonly property var metrics: known === "" ? [] : known.split(",")

  // How closely to look. Calm is the usual state, so calm is what has to cost next to nothing.
  property bool brewing: false
  readonly property string pace: watching > 0 ? "fast" : brewing ? "normal" : "slow"
  onPaceChanged: engine.say(pace)

  property var settling: ({})
  property var lastNotice: ({})
  property double calmSince: Date.now()
  property double troubleSince: 0

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  function t(key) { return art.t(key) || strings.t(key) }

  onPrefsChanged: tick++
  onWatchingChanged: {
    if (watching > 0) { profileReader.running = !demo; asleep = false; calmSince = Date.now() }
  }

  // ------------------------------------------------------------- words and numbers

  function num(v, decimals) { return Commons.I18n.formatNumber(v, decimals || 0) }
  function size(mb) { return mb >= 1024 ? num(mb / 1024, mb >= 102400 ? 0 : 1) + " GB" : num(Math.round(mb)) + " MB" }
  function rate(bytes) { return bytes >= 1048576 ? num(bytes / 1048576, 1) + " MB/s" : num(Math.round(bytes / 1024)) + " KB/s" }
  function percent(v) { return num(Math.round(v)) + "%" }

  function metricText(id) {
    var v = Model.value(id, sample)
    if (v === null) return "–"
    if (id === "net") return "↓ " + rate(sample.down) + "  ↑ " + rate(sample.up)
    if (id === "io") return "R " + rate(sample.read) + "  W " + rate(sample.write)
    return Model.isTemp(id) ? num(Math.round(v)) + " °C" : percent(v)
  }
  function metricDetail(id) {
    if (!sample) return ""
    if (id === "cpu") return sample.mhz ? num(sample.mhz / 1000, 1) + " GHz" : ""
    if (id === "cpuTemp") return sample.fan ? num(sample.fan) + " rpm" : ""
    if (id === "ram") return size(sample.ramUsed)
    if (id === "swap") return size(sample.swapUsed)
    if (id === "gpu") { var g = Model.busiest(sample); return g ? g.kind : "" }
    if (id === "disk") return strings.t("detail.free").arg(size(sample.disk.free))
    if (id === "battery") return sample.battery && sample.battery.discharging && sample.battery.watts
      ? num(sample.battery.watts, 1) + " W" : ""
    return ""
  }
  function adviceText() {
    var a = advice, text = t(a.key)
    if (a.key === "rec.mem") return text.arg(a.name).arg(size(a.mem))
    if (a.key === "rec.cpu") return text.arg(a.name).arg(percent(a.cpu))
    return a.name ? text.arg(a.name) : text
  }
  function duration(ms) {
    var m = Math.round(ms / 60000)
    return m < 1 ? strings.t("time.moment") : m < 60 ? strings.t("time.minutes").arg(num(m))
      : strings.t("time.hours").arg(num(Math.floor(m / 60))).arg(num(m % 60))
  }

  // ------------------------------------------------------------------- watching

  function take(d) {
    var now = d.at || Date.now()
    var before = level, worse = [], next = {}, present = []
    sample = d
    for (var i = 0; i < Model.ORDER.length; i++) {
      var id = Model.ORDER[i], v = Model.value(id, d)
      if (v === null) { delete settling[id]; continue }
      present.push(id)
      settling[id] = Model.settle(settling[id], id, d, prefs.sensitivity, now)
      next[id] = settling[id].level
      if (next[id] > (levels[id] || 0) && prefs.ignored.indexOf(id) < 0) worse.push(id)
      Model.push(history, id, v, historySize)
    }
    levels = next
    brewing = Model.NEEDS_PROCS.some(function(id) {
      return settling[id] && prefs.ignored.indexOf(id) < 0 && (settling[id].level > 0 || settling[id].up > 0)
    })
    known = present.join(",")
    checkClosing(now)
    tick++

    if (before === 0 && level > 0) troubleSince = now
    for (var j = 0; j < worse.length; j++) remember(worse[j], now)
    if (before > 0 && level === 0) {
      note({ at: now, id: "", level: 0, text: "", took: now - troubleSince })
      calmSince = now
    }
    if (level > 0) { calmSince = now; asleep = false }
    else if (watching === 0 && now - calmSince > 300000) asleep = true
  }

  function note(event) { events = [event].concat(events).slice(0, 40) }

  function remember(id, now) {
    var lv = levels[id], text = metricText(id)
    var a = Model.advice({ id: id, level: lv }, sample)
    note({ at: now, id: id, level: lv, text: text, who: a.name || "" })
    if (lv < 2 || demo) return
    // Getting worse is news; hovering around the same tier is not.
    var last = lastNotice[id]
    if (last && now - last.at < 300000 && lv <= last.level) return
    lastNotice[id] = { at: now, level: lv }
    if (prefs.sound)
      Quickshell.execDetached(["pw-play", "/usr/share/sounds/freedesktop/stereo/" + (lv >= 3 ? "dialog-error.oga" : "dialog-warning.oga")])
    if (prefs.notify)
      Quickshell.execDetached(["omarchy-notification-send", "--app-name", "Watchdog", "-u", lv >= 3 ? "critical" : "normal",
        strings.t(lv >= 3 ? "notify.critical" : "notify.alert").arg(strings.t("metric." + id)),
        strings.t("notify.body").arg(text).arg(adviceText()),
        "--action", strings.t("notify.show"), "omarchy-shell", "shell", "toggle", "ihabfa.watchdog"])
  }

  // -------------------------------------------------------------------- acting

  function find(name) {
    var list = sample ? sample.procs : []
    for (var i = 0; i < list.length; i++) if (list[i].name === name) return list[i]
    return null
  }
  function act(action, proc) {
    var list = Model.targets(proc)
    if (demo || !proc || proc.protected || !list.length) return
    Quickshell.execDetached(engine.command.concat(["signal", action], list))
  }
  // "" nothing asked, "wait" asked and still closing, "stuck" did not close
  function closeState(name) {
    var c = closing[name]
    return !c ? "" : c.stuck ? "stuck" : "wait"
  }
  function closeProc(name) {
    var proc = find(name)
    if (!proc || proc.protected) return
    act(closeState(name) === "stuck" ? "kill" : "term", proc)
    var next = Object.assign({}, closing)
    next[name] = { at: Date.now(), targets: Model.targets(proc), stuck: false }
    closing = next
  }
  function pauseProc(name) {
    var proc = find(name)
    if (proc) act(proc.paused ? "cont" : "stop", proc)
  }
  function checkClosing(now) {
    var names = Object.keys(closing), next = {}
    if (!names.length) return
    for (var i = 0; i < names.length; i++) {
      var c = closing[names[i]], proc = find(names[i])
      if (proc && Model.survivors(c.targets, proc) && now - c.at < 60000)
        next[names[i]] = { at: c.at, targets: c.targets, stuck: now - c.at > 6000 }
    }
    closing = next
  }

  function setProfile(name) {
    if (Model.PROFILES.indexOf(name) < 0) return
    profile = name
    if (!demo) Quickshell.execDetached(["powerprofilesctl", "set", name])
  }

  // The engine serves the page itself, answers with its address and stops when it is closed.
  function openDashboard() {
    if (!demo) engine.say("serve " + Commons.I18n.language + " " + prefs.sensitivity + " " + figure)
  }
  function hear(line) {
    var d = Model.parse(line)
    if (d) { take(d); return }
    var url = /^\{"dashboard":"(http:\/\/127\.0\.0\.1:\d+\/[0-9a-f]+\/)"\}$/.exec(line)
    if (url) Quickshell.execDetached(["omarchy-launch-or-focus-webapp", "Watchdog", url[1]])
  }

  // ----------------------------------------------------------------- processes

  readonly property string folder: decodeURIComponent(Qt.resolvedUrl(".").toString().replace(/^file:\/\//, "").replace(/\/?(\?.*)?$/, ""))

  Process {
    id: engine
    function say(word) { if (running) write(word + "\n") }
    // sh only picks the program for this processor, and becomes it.
    command: ["sh", "-c", 'exec "$0/bin/watchdog-$(uname -m)" "${@:-$0}"', root.folder]
    running: !root.demo
    stdinEnabled: true
    stdout: SplitParser { onRead: function(line) { root.hear(line) } }
    onStarted: say(root.pace)
    onExited: if (!root.demo) revive.restart()
  }
  Timer { id: revive; interval: 10000; onTriggered: engine.running = true }

  Process {
    id: profileReader
    command: ["powerprofilesctl", "get"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: { var p = String(text).trim(); if (Model.PROFILES.indexOf(p) >= 0) root.profile = p }
    }
  }

  IpcHandler {
    target: "ihabfa.watchdog"
    enabled: !root.demo
    function status(): string {
      var out = { level: root.level, mood: root.t("title." + root.level), metrics: {} }
      for (var i = 0; i < root.metrics.length; i++) out.metrics[root.metrics[i]] = Model.value(root.metrics[i], root.sample)
      return JSON.stringify(out)
    }
    function cheer(): void { root.asleep = false; root.calmSince = Date.now(); root.cheered++ }
    function dashboard(): void { root.openDashboard() }
  }
}

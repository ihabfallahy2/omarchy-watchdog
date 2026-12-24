import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// The card that opens from the bar: the figure and what it has to say, then four pages.
Column {
  id: root
  required property var watch             // the service
  property string page: "overview"
  property bool open: true
  property bool manual: false           // the demo recorder moves time itself
  property real clock: 0
  property real joy: 0
  signal change(string key, var value)
  signal dashboard()

  readonly property color tint: watch.level === 0 ? Commons.Color.popups.text : levelColor(watch.level)
  spacing: Style.space(10)

  // The theme names a warning and an urgent colour; an alert sits halfway.
  function levelColor(l) {
    var w = Commons.Color.warning, u = Commons.Color.urgent
    return l <= 0 ? Commons.Color.popups.text : l === 1 ? w : l === 2 ? Qt.rgba((w.r + u.r) / 2, (w.g + u.g) / 2, (w.b + u.b) / 2, 1) : u
  }
  function levelOf(id) { watch.tick; return isIgnored(id) ? 0 : watch.levels[id] || 0 }
  function fillOf(id) { watch.tick; return Model.fill(id, Model.value(id, watch.sample)) }
  function textOf(id) { watch.tick; return watch.metricText(id) }
  function detailOf(id) { watch.tick; return watch.metricDetail(id) }
  function rateOf(id) { watch.tick; return watch.rate(Model.value(id, watch.sample) || 0) }
  function isIgnored(id) { return watch.prefs.ignored.indexOf(id) >= 0 }
  function toggleIgnored(id) {
    if (Model.isRate(id)) return
    var list = watch.prefs.ignored.filter(function(x) { return x !== id })
    if (list.length === watch.prefs.ignored.length) list.push(id)
    change("ignored", list)
  }
  function uptime(s) {
    var d = Math.floor(s / 86400), h = Math.floor(s / 3600) % 24, m = Math.floor(s / 60) % 60
    return d > 0 ? watch.num(d) + " d " + watch.num(h) + " h" : watch.num(h) + " h " + watch.num(m) + " min"
  }

  Connections { target: root.watch; function onCheeredChanged() { if (!root.manual) hero.cheer() } }

  Rectangle {
    id: stage
    width: parent.width
    height: Math.max(Style.space(104), says.implicitHeight + Style.space(20))
    radius: Style.cornerRadius
    clip: true
    color: Util.alpha(root.tint, .07)
    Behavior on color { ColorAnimation { duration: Style.duration(260) } }
    Behavior on height { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

    Figure {
      id: hero
      anchors.left: parent.left; anchors.bottom: parent.bottom
      width: Style.space(120); height: Style.space(104)      // the air at the sides is for the rays
      detailed: true; playing: root.open && !root.manual
      level: root.watch.level; asleep: root.watch.asleep; art: root.watch.art; figure: root.watch.figure
      tint: root.tint; shade: Commons.Color.popups.background; accent: Commons.Color.accent
      Behavior on tint { ColorAnimation { duration: Style.duration(260) } }
      Binding on clock { when: root.manual; value: root.clock }
      Binding on joy { when: root.manual; value: root.joy }
      manual: root.manual
      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.watch.cheered++ }
    }
    Column {
      id: says
      anchors.left: hero.right; anchors.leftMargin: Style.space(4)
      anchors.right: parent.right; anchors.rightMargin: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(4)
      T {
        width: parent.width; wrapMode: Text.WordWrap
        text: root.watch.sample ? root.watch.t("title." + root.watch.level) : root.watch.t("title.wait")
        color: root.tint; font.pixelSize: Style.font.subtitle; font.bold: true
      }
      T {
        width: parent.width; wrapMode: Text.WordWrap; opacity: .8
        text: { root.watch.tick; return root.watch.sample ? root.watch.adviceText() : "" }
      }
      Pill {
        readonly property var advice: root.watch.advice
        readonly property bool saver: advice.action === "saver" && root.watch.profile !== "" && root.watch.profile !== "power-saver"
        visible: saver || advice.action === "close"
        tint: root.tint
        text: saver ? root.watch.t("action.useSaver") : root.watch.t("action.review")
        onClicked: {
          if (saver) root.watch.setProfile("power-saver")
          else { processes.byMemory = advice.key === "rec.mem"; root.page = "procs" }
        }
      }
    }
  }

  // pages
  Item {
    width: parent.width; height: Style.space(24)
    Row {
      id: tabs
      anchors.fill: parent
      readonly property var pages: ["overview", "procs", "log", "settings"]
      Repeater {
        model: tabs.pages
        Item {
          id: tab
          required property string modelData
          width: tabs.width / 4; height: tabs.height
          T {
            anchors.centerIn: parent
            text: root.watch.t("page." + tab.modelData); font.bold: root.page === tab.modelData
            opacity: root.page === tab.modelData || over.containsMouse ? 1 : .55
          }
          MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.page = tab.modelData }
        }
      }
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Commons.Color.popups.text; opacity: .12 }
    Rectangle {
      readonly property int at: tabs.pages.indexOf(root.page)
      anchors.bottom: parent.bottom; height: 2; width: parent.width / 4; color: Commons.Color.accent
      x: width * (LayoutMirroring.enabled ? 3 - at : at)
      Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
    }
  }

  Item {
    id: book
    width: parent.width
    readonly property Item current: root.page === "procs" ? processes : root.page === "log" ? diary : root.page === "settings" ? preferences : overview
    height: current.implicitHeight
    onCurrentChanged: turn.restart()
    ParallelAnimation {
      id: turn
      NumberAnimation { target: book; property: "opacity"; from: 0; to: 1; duration: Style.duration(180); easing.type: Easing.OutCubic }
    }
    Overview { id: overview; width: parent.width; panel: root; visible: root.page === "overview" }
    Processes { id: processes; width: parent.width; panel: root; visible: root.page === "procs" }
    Diary { id: diary; width: parent.width; panel: root; visible: root.page === "log" }
    Preferences { id: preferences; width: parent.width; panel: root; visible: root.page === "settings" }
  }
}

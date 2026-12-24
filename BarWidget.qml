import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "ui"
import "ui/Model.js" as Model

// The figure in the bar, and the card that opens from it. All it knows comes from Service.qml.
BarWidget {
  id: root
  moduleName: "ihabfa.watchdog"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property var watch: bar && bar.shell ? bar.shell.serviceFor(moduleName) : null
  readonly property var prefs: Model.settings(settings)
  property int debugLevel: -1            // omarchy agent look plugin . --set debugLevel=3
  readonly property int level: debugLevel >= 0 ? debugLevel : watch ? watch.level : 0
  readonly property color tint: {
    var w = Commons.Color.warning, u = bar ? bar.urgent : Commons.Color.urgent
    return level === 0 ? (bar ? bar.barForeground : Commons.Color.foreground) : level === 1 ? w
      : level === 2 ? Qt.rgba((w.r + u.r) / 2, (w.g + u.g) / 2, (w.b + u.b) / 2, 1) : u
  }
  readonly property string label: {
    if (!watch || vertical || prefs.label === "none") return ""
    watch.tick
    var text = watch.metricText(prefs.label === "temp" ? "cpuTemp" : prefs.label)
    return text === "–" ? "" : text.replace(" °C", "°")
  }

  // What `omarchy-shell shell toggle ihabfa.watchdog` looks for.
  property bool opened: false
  function open() { opened = true }
  function close() { opened = false }

  property bool counted: false
  function count(on) {
    if (!watch || on === counted) return
    counted = on
    watch.watching += on ? 1 : -1
  }
  onOpenedChanged: count(opened)
  Component.onDestruction: count(false)

  Binding { target: root.watch; property: "settings"; value: root.settings; when: root.watch !== null }
  Connections { target: root.watch; ignoreUnknownSignals: true; function onCheeredChanged() { icon.cheer() } }

  function change(key, value) {
    var entry = { id: moduleName }
    for (var k in settings) if (k !== "id") entry[k] = settings[k]
    entry[key] = value
    settings = entry
    if (bar && bar.shell && typeof bar.shell.updateEntryInline === "function") bar.shell.updateEntryInline(moduleName, entry)
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    pressFeedbackButtons: Qt.LeftButton
    fixedWidth: root.vertical ? -1 : row.implicitWidth + Style.space(8)
    fixedHeight: root.vertical ? Style.bar.iconSlot + 6 : -1
    tooltipText: root.watch ? root.watch.t(root.level === 0 && root.watch.asleep ? "title.asleep" : "title." + root.level) : ""
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) { root.close(); if (root.watch) root.watch.openDashboard() }
      else if (mouseButton === Qt.MiddleButton) { if (root.watch) root.watch.cheered++ }
      else root.opened = !root.opened
    }

    Row {
      id: row
      anchors.centerIn: parent
      spacing: Style.space(4)
      Figure {
        id: icon
        width: Style.bar.iconCanvas; height: width      // the space the bar gives its own icons
        lazy: true
        level: root.level; asleep: root.watch ? root.watch.asleep : false
        art: root.watch ? root.watch.art : null; figure: root.watch ? root.watch.figure : root.prefs.figure; tint: root.tint
        playing: root.bar ? !root.bar.barHidden && !root.bar.sessionLocked && !root.underFullscreen : true
      }
      T {
        visible: root.label !== ""
        anchors.verticalCenter: parent.verticalCenter
        text: root.label; color: root.tint; font.pixelSize: Style.font.body
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.opened && root.watch !== null
    contentWidth: popup.fittedContentWidth(Style.space(392))
    contentHeight: popup.fittedContentHeight(panel.item ? panel.item.implicitHeight : 0)

    Loader {
      id: panel
      width: parent.width
      active: root.watch !== null && (root.opened || popup.visible)
      sourceComponent: Panel {
        watch: root.watch
        width: panel.width
        open: root.opened
        onChange: function(key, value) { root.change(key, value) }
        onDashboard: { root.close(); root.watch.openDashboard() }
      }
    }
  }
}

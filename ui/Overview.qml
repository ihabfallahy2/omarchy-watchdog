import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

// Every metric, in the view the user picked, then the cores and the power profile.
Column {
  id: root
  required property var panel
  readonly property var watch: panel.watch
  readonly property string view: watch.prefs.view
  readonly property var gauges: watch.metrics.filter(function(m) { return !Model.isRate(m) })
  readonly property var rates: watch.metrics.filter(Model.isRate)
  spacing: Style.space(8)

  Column {
    visible: root.view === "bars"
    width: parent.width
    spacing: Style.space(2)
    Repeater {
      model: root.view === "bars" ? root.watch.metrics : []
      MetricRow { required property string modelData; metric: modelData; panel: root.panel; width: root.width }
    }
  }

  Grid {
    visible: root.view === "rings"
    columns: root.gauges.length > 8 ? 5 : 4; rowSpacing: Style.space(8)
    Repeater {
      model: root.view === "rings" ? root.gauges : []
      Ring {
        id: ring
        required property string modelData
        width: root.width / (root.gauges.length > 8 ? 5 : 4)
        fill: root.panel.fillOf(modelData); tint: root.panel.levelColor(root.panel.levelOf(modelData))
        value: root.panel.textOf(modelData).replace(" °C", "°"); detail: modelData === "disk" ? "" : root.panel.detailOf(modelData)
        label: root.watch.t("metric." + modelData); dimmed: root.panel.isIgnored(modelData)
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.panel.toggleIgnored(ring.modelData) }
      }
    }
  }
  Column {
    visible: root.view === "rings"
    width: parent.width
    Repeater {
      model: root.view === "rings" ? root.rates : []
      MetricRow { required property string modelData; metric: modelData; panel: root.panel; width: root.width }
    }
  }

  Grid {
    visible: root.view === "graphs"
    columns: 3; spacing: Style.space(6)
    Repeater {
      model: root.view === "graphs" ? root.watch.metrics : []
      Rectangle {
        id: tile
        required property string modelData
        readonly property bool rate: Model.isRate(modelData)
        readonly property color tint: root.panel.levelColor(root.panel.levelOf(modelData))
        width: (root.width - Style.space(6) * 2) / 3
        height: Style.space(64)
        radius: Style.cornerRadius
        color: Util.alpha(tint, .06)
        opacity: root.panel.isIgnored(modelData) ? .45 : 1
        clip: true
        Spark {
          anchors.fill: parent; anchors.topMargin: parent.height * .56
          values: root.watch.history[tile.modelData]; tick: root.watch.tick; line: tile.tint; strength: .4
          low: Model.isTemp(tile.modelData) ? 20 : 0; high: tile.rate ? 0 : 100
        }
        T {
          x: Style.space(7); y: Style.space(5); width: parent.width - x * 2; elide: Text.ElideRight
          text: root.watch.t("metric." + tile.modelData); opacity: .65; font.pixelSize: Style.font.caption
        }
        T {
          x: Style.space(7); y: Style.space(18); width: parent.width - x * 2; elide: Text.ElideRight
          text: tile.rate ? root.panel.rateOf(tile.modelData) : root.panel.textOf(tile.modelData); color: tile.tint; font.bold: true
          font.pixelSize: tile.rate ? Style.font.bodySmall : Style.font.subtitle
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.panel.toggleIgnored(tile.modelData) }
      }
    }
  }

  // one bar per core
  Item {
    width: parent.width; height: Style.space(30)
    readonly property int count: root.watch.sample && root.watch.sample.cores ? root.watch.sample.cores.length : 0
    visible: count > 1
    id: cores
    T {
      id: coresLabel
      anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
      width: Style.space(78); opacity: .85; elide: Text.ElideRight
      text: root.watch.t("section.cores")
    }
    Row {
      anchors.left: coresLabel.right; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
      height: Style.space(24)
      id: coreRow
      spacing: cores.count > 32 ? 1 : 3
      Repeater {
        model: cores.count
        Rectangle {
          id: core
          required property int index
          readonly property real load: { root.watch.tick; var c = root.watch.sample.cores[index]; return c === undefined ? 0 : c / 100 }
          width: (coreRow.width - coreRow.spacing * (cores.count - 1)) / cores.count; height: parent.height
          radius: Math.min(2, width / 2); color: Util.alpha(Commons.Color.popups.text, .1)
          Rectangle {
            anchors.bottom: parent.bottom; width: parent.width; radius: parent.radius
            height: Math.max(2, parent.height * core.load)
            color: Qt.tint(Commons.Color.popups.text, Util.alpha(Commons.Color.accent, Math.min(1, core.load * 1.1)))
            Behavior on height { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }
          }
        }
      }
    }
  }

  Segments {
    visible: root.watch.profile !== ""
    width: parent.width
    value: root.watch.profile
    options: [
      { id: "power-saver", text: root.watch.t("action.saver") },
      { id: "balanced", text: root.watch.t("action.balanced") },
      { id: "performance", text: root.watch.t("action.performance") }
    ]
    onPicked: function(id) { root.watch.setProfile(id) }
  }

  Item {
    width: parent.width; height: Style.space(22)
    T {
      anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
      opacity: .5; font.pixelSize: Style.font.caption
      text: { root.watch.tick; var s = root.watch.sample; return s ? root.watch.t("detail.uptime").arg(root.watch.num(s.load, 1)).arg(root.panel.uptime(s.uptime)) : "" }
    }
    Pill {
      anchors.right: parent.right; bare: true
      icon: "󰄪"; text: root.watch.t("action.dashboard")
      onClicked: root.panel.dashboard()
    }
  }
}

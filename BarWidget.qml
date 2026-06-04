import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Widgets

import "."




Rectangle {
  id: root

  // Plugin API (injected by PluginService)
  property var pluginApi: null

  // Required properties for bar widgets
  property ShellScreen screen
  property string widgetId: ""
  property string section: ""
  property int sectionWidgetIndex: -1
  property int sectionWidgetsCount: 0

  implicitWidth: row.implicitWidth + Style.marginM * 2
  implicitHeight: Style.barHeight

  color: Style.capsuleColor
  radius: Style.radiusM

  BackgroundSelectorWindow {
    id: selectorWindow
    visible: false
    screen: root.screen
  }

  IpcHandler {
    target: "plugin:mybgselector"

    function toggle() {
      if (selectorWindow.visible) {
        selectorWindow.closeWindow()
      } else {
        selectorWindow.visible = true
      }
    }

    function open() {
      selectorWindow.visible = true
    }

    function close() {
      if (selectorWindow.visible) {
        selectorWindow.closeWindow()
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    onClicked: {
      if (selectorWindow.visible) {
        selectorWindow.closeWindow()
      } else {
        selectorWindow.visible = true
      }
    }
    cursorShape: Qt.PointingHandCursor
  }


  RowLayout {
    id: row
    anchors.centerIn: parent

    NIcon {
      icon: "wallpaper" // alternatively "image" or "monitor"
      color: Color.mPrimary
    }
  }
}

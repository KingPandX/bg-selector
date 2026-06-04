import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import QtMultimedia
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import qs.Commons
import qs.Widgets
import qs.Services.UI
import QtCore
import QtQuick.Dialogs

PanelWindow {
  id: root
  
  FolderDialog {
    id: folderDialog
    title: "Select Wallpapers Folder"
    currentFolder: "file://" + root.backgroundsFolder
    onAccepted: {
      let path = selectedFolder.toString();
      if (path.startsWith("file://")) {
          path = path.substring(7);
      }
      root.backgroundsFolder = path;
    }
  }

  Settings {
    id: bgSettings
    location: "file:///home/ghost/.config/noctalia/plugins/bg-selector/settings.conf"
    category: "BackgroundSelector"
    property string backgroundsFolder: "/home/ghost/Pictures/Wallpapers"
    property int randomIntervalMinutes: 0
  }

  // The folder where animated backgrounds are stored
  property alias backgroundsFolder: bgSettings.backgroundsFolder
  
  property bool isVertical: false
  
  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }
  color: "transparent"
  
  // Center in screen and show on top
  WlrLayershell.layer: WlrLayer.Overlay
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
  
  Process {
    id: setWallpaperProcess
    command: ["qs", "-c", "noctalia-shell", "ipc", "call", "plugin:videowallpaper", "setWallpaper", "", ""]
    
    function apply(path) {
      command = ["qs", "-c", "noctalia-shell", "ipc", "call", "plugin:videowallpaper", "setWallpaper", path, ""];
      running = true;
    }
  }

  Process {
    id: getCurrentWallpaperProcess
    command: ["qs", "-c", "noctalia-shell", "ipc", "call", "plugin:videowallpaper", "getWallpaper", ""]
    stdout: StdioCollector {
      onStreamFinished: {
        const currentPath = this.text.trim();
        if (currentPath === "") return;
        
        // Find matching index in model
        for (let i = 0; i < folderModel.count; i++) {
          const fileUrl = folderModel.get(i, "fileUrl").toString();
          if (fileUrl.includes(currentPath)) {
            carousel.currentIndex = i;
            break;
          }
        }
      }
    }
  }

  property bool isVideoWallpaperEnabled: true
  property alias randomIntervalMinutes: bgSettings.randomIntervalMinutes
  property int timeRemainingSeconds: 0
  
  onRandomIntervalMinutesChanged: {
    timeRemainingSeconds = randomIntervalMinutes * 60;
  }

  function formatTimeLeft(seconds) {
    if (root.randomIntervalMinutes === 0) return "Off";
    let m = Math.floor(seconds / 60);
    let s = seconds % 60;
    return m + ":" + (s < 10 ? "0" : "") + s;
  }

  Process {
    id: toggleEnabledProcess
    command: ["qs", "-c", "noctalia-shell", "ipc", "call", "plugin:videowallpaper", "toggleEnabled"]
    onRunningChanged: {
      if (!running) getEnabledProcess.running = true;
    }
  }

  Process {
    id: getEnabledProcess
    command: ["qs", "-c", "noctalia-shell", "ipc", "call", "plugin:videowallpaper", "getEnabled"]
    stdout: StdioCollector {
      onStreamFinished: {
        const result = this.text.trim().toLowerCase();
        root.isVideoWallpaperEnabled = (result === "true");
      }
    }
  }

  Process {
    id: randomWallpaperProcess
    command: ["qs", "-c", "noctalia-shell", "ipc", "call", "plugin:videowallpaper", "random"]
    onRunningChanged: {
      if (!running) {
        syncTimer.restart();
      }
    }
  }

  Process {
    id: videoTogglePlayProcess
    command: ["qs", "-c", "noctalia-shell", "ipc", "call", "plugin:videowallpaper", "togglePlaying", ""]
  }

  Process {
    id: videoToggleMuteProcess
    command: ["qs", "-c", "noctalia-shell", "ipc", "call", "plugin:videowallpaper", "toggleMute", ""]
  }

  Process {
    id: videoSetVolumeProcess
    command: ["qs", "-c", "noctalia-shell", "ipc", "call", "plugin:videowallpaper", "setVolume", "0.5", ""]
    function setVolume(vol) {
      command = ["qs", "-c", "noctalia-shell", "ipc", "call", "plugin:videowallpaper", "setVolume", vol.toString(), ""];
      running = true;
    }
  }

  Timer {
    id: syncTimer
    interval: 300
    onTriggered: getCurrentWallpaperProcess.running = true
  }

  Timer {
    id: countdownTimer
    interval: 1000
    running: root.randomIntervalMinutes > 0
    repeat: true
    onTriggered: {
      if (root.timeRemainingSeconds > 0) {
        root.timeRemainingSeconds -= 1;
      }
      if (root.timeRemainingSeconds <= 0) {
        randomWallpaperProcess.running = true;
        root.timeRemainingSeconds = root.randomIntervalMinutes * 60;
      }
    }
  }

  // Refresh current wallpaper on visible
  onVisibleChanged: {
    if (visible) {
      getCurrentWallpaperProcess.running = true;
      getEnabledProcess.running = true;
      carousel.forceActiveFocus();
      carouselContainer.opacity = 0.0;
      openAnim.start();
    }
  }

  // Global time for floating animation
  property real globalTime: 0
  NumberAnimation on globalTime {
    from: 0
    to: Math.PI * 2
    duration: 4000
    loops: Animation.Infinite
  }

  function closeWindow() {
    closeAnim.start();
  }

  SequentialAnimation {
    id: closeAnim
    ParallelAnimation {
      NumberAnimation { target: carouselContainer; property: "opacity"; to: 0.0; duration: 250; easing.type: Easing.InOutQuad }
      NumberAnimation { target: carouselContainer; property: "scale"; to: 0.9; duration: 250; easing.type: Easing.InOutQuad }
    }
    ScriptAction { script: root.visible = false }
  }

  ParallelAnimation {
    id: openAnim
    NumberAnimation { target: carouselContainer; property: "opacity"; from: 0.0; to: 1.0; duration: 350; easing.type: Easing.OutBack }
    NumberAnimation { target: carouselContainer; property: "scale"; from: 0.8; to: 1.0; duration: 350; easing.type: Easing.OutBack }
  }

  Timer {
    id: applyTimer
    interval: 150
    repeat: false
    onTriggered: {
      if (carousel.currentIndex < 0 || carousel.currentIndex >= folderModel.count) return;
      const selectedUrl = folderModel.get(carousel.currentIndex, "fileUrl").toString();
      const selectedPath = selectedUrl.replace("file://", "");
      setWallpaperProcess.apply(selectedPath);
    }
  }

  Item {
    id: mainContent
    anchors.fill: parent

    // Click outside to close
    MouseArea {
    anchors.fill: parent
    z: -1
    onClicked: root.closeWindow()
  }

  // Main background removed for floating effect

  // Carousel Area
  Item {
    id: carouselContainer
    anchors.fill: parent
    clip: false // Allow items to overflow a bit for 3D effect

      FolderListModel {
        id: folderModel
        folder: "file://" + backgroundsFolder
        nameFilters: ["*.mp4", "*.webm", "*.gif", "*.png", "*.jpg"]
        showDirs: false
      }

      PathView {
        id: carousel
        anchors.fill: parent
        model: folderModel
        pathItemCount: 7
        preferredHighlightBegin: 0.5
        preferredHighlightEnd: 0.5
        highlightRangeMode: PathView.ApplyRange
        focus: true
        clip: false
        
        // Navigation shortcuts
        Keys.onPressed: (event) => {
          const key = event.key;
          const text = event.text.toLowerCase();
          
          if (key === Qt.Key_H || text === "h") {
            decrementCurrentIndex();
            event.accepted = true;
          } else if (key === Qt.Key_L || text === "l") {
            incrementCurrentIndex();
            event.accepted = true;
          } else if (key === Qt.Key_J || text === "j") {
            incrementCurrentIndex();
            event.accepted = true;
          } else if (key === Qt.Key_K || text === "k") {
            decrementCurrentIndex();
            event.accepted = true;
          } else if (key === Qt.Key_O || text === "o") {
            root.isVertical = !root.isVertical;
            event.accepted = true;
          } else if (key === Qt.Key_Escape) {
            root.closeWindow();
            event.accepted = true;
          } else if (key === Qt.Key_Space) {
            if (carousel.currentIndex >= 0 && carousel.currentIndex < folderModel.count) {
              const selectedUrl = folderModel.get(carousel.currentIndex, "fileUrl").toString();
              const selectedPath = selectedUrl.replace("file://", "");
              setWallpaperProcess.apply(selectedPath);
            }
            root.closeWindow();
            event.accepted = true;
          } else if (key === Qt.Key_Return || key === Qt.Key_Enter) {
            getCurrentWallpaperProcess.running = true;
            event.accepted = true;
          }
        }
        
        Keys.onEscapePressed: root.closeWindow()

        onCurrentIndexChanged: applyTimer.restart()

        delegate: Item {
          id: delegateItem
          width: 700
          height: 400
          z: PathView.z
          scale: PathView.itemScale
          opacity: PathView.itemOpacity
          
          property real currentSkew: root.isVertical ? 0.0 : -0.2
          Behavior on currentSkew { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }

          property real floatPhase: folderModel.count > 0 ? (index / folderModel.count) * Math.PI * 4 : 0
          property real floatOffset: Math.sin(root.globalTime + floatPhase) * 15.0
          
          property real horizontalFloatWeight: root.isVertical ? 1.0 : 0.0
          property real verticalFloatWeight: root.isVertical ? 0.0 : 1.0
          Behavior on horizontalFloatWeight { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }
          Behavior on verticalFloatWeight { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }

          Item {
            id: floater
            width: parent.width
            height: parent.height
            x: delegateItem.floatOffset * delegateItem.horizontalFloatWeight
            y: delegateItem.floatOffset * delegateItem.verticalFloatWeight

            Rectangle {
              id: previewFrame
              anchors.fill: parent
            radius: Style.radiusL
            clip: true
            color: Color.mSurfaceVariant
            border.color: carousel.currentIndex === index ? Color.mPrimary : Color.mOutline
            border.width: carousel.currentIndex === index ? 4 : 1
            
            // "Vertices desfasados" effect using an animated skew transformation
            transform: Matrix4x4 {
              matrix: Qt.matrix4x4(1.0, delegateItem.currentSkew, 0.0, 0.0,
                                   0.0, 1.0, 0.0, 0.0,
                                   0.0, 0.0, 1.0, 0.0,
                                   0.0, 0.0, 0.0, 1.0)
            }

            Behavior on border.color { ColorAnimation { duration: 200 } }
            Behavior on border.width { NumberAnimation { duration: 200 } }

            // Content Loader
            Item {
              anchors.fill: parent
              anchors.margins: 4
              
              Loader {
                anchors.fill: parent
                active: root.visible
                asynchronous: true
                sourceComponent: {
                  const ext = model.fileName.split('.').pop().toLowerCase();
                  if (ext === "mp4" || ext === "webm") return videoPreview;
                  return imagePreview;
                }
              }
            }

            Component {
              id: videoPreview
              Video {
                source: model.fileUrl
                autoPlay: true
                loops: MediaPlayer.Infinite
                fillMode: VideoOutput.PreserveAspectCrop
                muted: true
                playbackRate: carousel.currentIndex === index ? 1.0 : 0.01 // Use tiny value instead of 0 for pausing
              }
            }

            Component {
              id: imagePreview
              Image {
                source: model.fileUrl
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: 700
                sourceSize.height: 400
              }
            }
            
            // Interaction
            MouseArea {
              anchors.fill: parent
              onClicked: carousel.currentIndex = index
            }
          } // closes previewFrame
          } // closes floater
          
          // Label
          NText {
            anchors.top: parent.bottom
            anchors.topMargin: Style.marginL
            anchors.horizontalCenter: parent.horizontalCenter
            text: model.fileName
            color: Color.mOnSurface
            opacity: carousel.currentIndex === index ? 1.0 : 0.0
            font.weight: Font.Bold
            pointSize: Style.fontSizeM
            
            Behavior on opacity { NumberAnimation { duration: 300 } }
          }
        }

        // Animated path properties for smooth transition
        property real pStartX: root.isVertical ? carousel.width / 2 : -400
        property real pStartY: root.isVertical ? -400 : carousel.height / 2
        property real pControl1X: root.isVertical ? carousel.width / 2 : carousel.width * 0.1
        property real pControl1Y: root.isVertical ? carousel.height * 0.1 : carousel.height / 2
        property real pEndX: root.isVertical ? carousel.width / 2 : carousel.width + 400
        property real pEndY: root.isVertical ? carousel.height + 400 : carousel.height / 2
        property real pControl2X: root.isVertical ? carousel.width / 2 : carousel.width * 0.9
        property real pControl2Y: root.isVertical ? carousel.height * 0.9 : carousel.height / 2

        Behavior on pStartX { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }
        Behavior on pStartY { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }
        Behavior on pControl1X { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }
        Behavior on pControl1Y { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }
        Behavior on pEndX { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }
        Behavior on pEndY { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }
        Behavior on pControl2X { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }
        Behavior on pControl2Y { NumberAnimation { duration: 400; easing.type: Easing.InOutQuad } }

        path: Path {
          startX: carousel.pStartX; startY: carousel.pStartY
          
          PathAttribute { name: "itemScale"; value: 0.3 }
          PathAttribute { name: "itemOpacity"; value: 0.0 }
          PathAttribute { name: "z"; value: 0 }

          PathQuad { 
            x: carousel.width / 2; y: carousel.height / 2
            controlX: carousel.pControl1X; controlY: carousel.pControl1Y
          }

          PathAttribute { name: "itemScale"; value: 1.0 }
          PathAttribute { name: "itemOpacity"; value: 1.0 }
          PathAttribute { name: "z"; value: 100 }

          PathQuad { 
            x: carousel.pEndX; y: carousel.pEndY
            controlX: carousel.pControl2X; controlY: carousel.pControl2Y
          }

          PathAttribute { name: "itemScale"; value: 0.3 }
          PathAttribute { name: "itemOpacity"; value: 0.0 }
          PathAttribute { name: "z"; value: 0 }
        }
      }
  }

  states: [
    State {
      name: "vertical"
      when: root.isVertical
      AnchorChanges {
        target: controlPanel
        anchors.bottom: undefined
        anchors.horizontalCenter: undefined
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
      }
      PropertyChanges {
        target: controlPanel
        anchors.rightMargin: Style.marginL
      }
      AnchorChanges {
        target: videoControlPanel
        anchors.top: undefined
        anchors.horizontalCenter: undefined
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
      }
      PropertyChanges {
        target: videoControlPanel
        anchors.leftMargin: Style.marginL
      }
    }
  ]

  transitions: [
    Transition {
      AnchorAnimation { duration: 350; easing.type: Easing.OutBack }
    }
  ]

  // Video Control Panel
  Rectangle {
    id: videoControlPanel
    anchors {
      top: parent.top
      topMargin: Style.marginL
      horizontalCenter: parent.horizontalCenter
    }
    width: root.isVertical ? videoControlsLayout.implicitWidth + Style.marginM * 2 : videoControlsLayout.implicitWidth + Style.marginL * 2
    height: root.isVertical ? videoControlsLayout.implicitHeight + Style.marginL * 2 : videoControlsLayout.implicitHeight + Style.marginM * 2
    color: Color.mSurfaceVariant
    radius: Style.radiusL
    border.color: Color.mOutline
    border.width: 1
    opacity: root.visible ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { duration: 350; easing.type: Easing.OutBack } }
    Behavior on width { NumberAnimation { duration: 350; easing.type: Easing.OutBack } }
    Behavior on height { NumberAnimation { duration: 350; easing.type: Easing.OutBack } }

    MouseArea {
      anchors.fill: parent
      onClicked: {} // Prevent window close on click
      hoverEnabled: true
    }

    GridLayout {
      id: videoControlsLayout
      anchors.centerIn: parent
      columns: root.isVertical ? 1 : 5
      rows: root.isVertical ? 5 : 1
      columnSpacing: Style.marginM
      rowSpacing: Style.marginM

      // Play/Pause Button
      Rectangle {
        Layout.alignment: Qt.AlignCenter
        width: 40
        height: 40
        radius: Style.radiusM
        color: playMouseArea.containsMouse ? Color.mSurfaceVariant : Color.mSurface
        border.color: Color.mOutline
        border.width: 1
        
        Behavior on color { ColorAnimation { duration: 200 } }

        NIcon {
          anchors.centerIn: parent
          icon: "play_arrow"
          color: Color.mOnSurface
        }
        MouseArea {
          id: playMouseArea
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          hoverEnabled: true
          onClicked: videoTogglePlayProcess.running = true
        }
      }

      // Mute/Unmute Button
      Rectangle {
        Layout.alignment: Qt.AlignCenter
        width: 40
        height: 40
        radius: Style.radiusM
        color: muteMouseArea.containsMouse ? Color.mSurfaceVariant : Color.mSurface
        border.color: Color.mOutline
        border.width: 1
        
        Behavior on color { ColorAnimation { duration: 200 } }

        NIcon {
          anchors.centerIn: parent
          icon: "volume_off"
          color: Color.mOnSurface
        }
        MouseArea {
          id: muteMouseArea
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          hoverEnabled: true
          onClicked: videoToggleMuteProcess.running = true
        }
      }

      // Separator
      Rectangle {
        width: root.isVertical ? 30 : 1
        height: root.isVertical ? 1 : 30
        color: Color.mOutline
        Layout.alignment: Qt.AlignCenter
      }

      // Volume Slider
      GridLayout {
        columns: root.isVertical ? 1 : 2
        rows: root.isVertical ? 2 : 1
        columnSpacing: Style.marginS
        rowSpacing: Style.marginS
        Layout.alignment: Qt.AlignCenter
        
        NIcon {
          icon: "volume_up"
          color: Color.mOnSurface
          Layout.alignment: Qt.AlignCenter
        }
        
        Item {
          id: volSliderArea
          width: root.isVertical ? 16 : 100
          height: root.isVertical ? 100 : 16
          Layout.alignment: Qt.AlignCenter
          
          property real volume: 1.0

          Rectangle {
            anchors.centerIn: parent
            width: root.isVertical ? 6 : parent.width
            height: root.isVertical ? parent.height : 6
            radius: 3
            color: Color.mSurfaceVariant
            border.color: Color.mOutline
            border.width: 1
            
            Rectangle {
              x: root.isVertical ? 0 : 0
              y: root.isVertical ? parent.height * (1.0 - volSliderArea.volume) : 0
              width: root.isVertical ? parent.width : parent.width * volSliderArea.volume
              height: root.isVertical ? parent.height * volSliderArea.volume : parent.height
              radius: 3
              color: Color.mPrimary
            }
          }
          
          Rectangle {
            x: root.isVertical ? (parent.width - width) / 2 : parent.width * volSliderArea.volume - width/2
            y: root.isVertical ? parent.height * (1.0 - volSliderArea.volume) - height/2 : (parent.height - height) / 2
            width: 16
            height: 16
            radius: 8
            color: volSliderMouse.pressed ? Color.mPrimaryContainer : Color.mPrimary
            border.color: Color.mOutline
            border.width: 1
          }
          
          MouseArea {
            id: volSliderMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: (mouse) => {
              if (pressed) {
                let vol = 0;
                if (root.isVertical) {
                  let yPos = Math.max(0, Math.min(mouse.y, height));
                  vol = 1.0 - (yPos / height);
                } else {
                  let xPos = Math.max(0, Math.min(mouse.x, width));
                  vol = xPos / width;
                }
                volSliderArea.volume = vol;
                videoSetVolumeProcess.setVolume(vol);
              }
            }
            onClicked: (mouse) => {
                let vol = 0;
                if (root.isVertical) {
                  let yPos = Math.max(0, Math.min(mouse.y, height));
                  vol = 1.0 - (yPos / height);
                } else {
                  let xPos = Math.max(0, Math.min(mouse.x, width));
                  vol = xPos / width;
                }
                volSliderArea.volume = vol;
                videoSetVolumeProcess.setVolume(vol);
            }
          }
        }
      }
    }
  }

  // Control Panel for Wallpaper Settings
  Rectangle {
    id: controlPanel
    anchors {
      bottom: parent.bottom
      bottomMargin: Style.marginL
      horizontalCenter: parent.horizontalCenter
    }
    width: root.isVertical ? controlsRow.implicitWidth + Style.marginM * 2 : controlsRow.implicitWidth + Style.marginL * 2
    height: root.isVertical ? controlsRow.implicitHeight + Style.marginL * 2 : controlsRow.implicitHeight + Style.marginM * 2
    color: Color.mSurfaceVariant
    radius: Style.radiusL
    border.color: Color.mOutline
    border.width: 1
    opacity: root.visible ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { duration: 350; easing.type: Easing.OutBack } }
    Behavior on width { NumberAnimation { duration: 350; easing.type: Easing.OutBack } }
    Behavior on height { NumberAnimation { duration: 350; easing.type: Easing.OutBack } }

    MouseArea {
      anchors.fill: parent
      onClicked: {} // Prevent window close on click
      hoverEnabled: true
    }

    GridLayout {
      id: controlsRow
      anchors.centerIn: parent
      columns: root.isVertical ? 1 : 10
      rows: root.isVertical ? 10 : 1
      columnSpacing: Style.marginM
      rowSpacing: Style.marginM

      // Toggle Video Wallpaper Button
      Rectangle {
        Layout.alignment: Qt.AlignCenter
        width: toggleRow.implicitWidth + Style.marginL * 2
        height: 40
        radius: Style.radiusM
        color: root.isVideoWallpaperEnabled ? Color.mPrimary : Color.mSurface
        border.color: Color.mOutline
        border.width: 1
        
        Behavior on color { ColorAnimation { duration: 200 } }

        RowLayout {
          id: toggleRow
          anchors.centerIn: parent
          spacing: Style.marginS
          NIcon {
            icon: root.isVideoWallpaperEnabled ? "pause" : "play"
            color: root.isVideoWallpaperEnabled ? Color.mOnPrimary : Color.mOnSurface
            Layout.alignment: Qt.AlignVCenter
            Behavior on color { ColorAnimation { duration: 200 } }
          }
          NText {
            text: root.isVideoWallpaperEnabled ? "Video: ON" : "Video: OFF"
            color: root.isVideoWallpaperEnabled ? Color.mOnPrimary : Color.mOnSurface
            font.weight: Font.Bold
            Layout.alignment: Qt.AlignVCenter
            Behavior on color { ColorAnimation { duration: 200 } }
          }
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: toggleEnabledProcess.running = true
        }
      }

      // Random Wallpaper Button
      Rectangle {
        Layout.alignment: Qt.AlignCenter
        width: randomRow.implicitWidth + Style.marginL * 2
        height: 40
        radius: Style.radiusM
        color: randomMouseArea.containsMouse ? Color.mSurfaceVariant : Color.mSurface
        border.color: Color.mOutline
        border.width: 1
        
        Behavior on color { ColorAnimation { duration: 200 } }

        RowLayout {
          id: randomRow
          anchors.centerIn: parent
          spacing: Style.marginS
          NIcon {
            icon: "shuffle"
            color: Color.mOnSurface
            Layout.alignment: Qt.AlignVCenter
          }
          NText {
            text: "Random"
            color: Color.mOnSurface
            font.weight: Font.Bold
            Layout.alignment: Qt.AlignVCenter
          }
        }
        MouseArea {
          id: randomMouseArea
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          hoverEnabled: true
          onClicked: {
            randomWallpaperProcess.running = true;
            root.timeRemainingSeconds = root.randomIntervalMinutes * 60;
          }
        }
      }

      // Separator
      Rectangle {
        width: root.isVertical ? 30 : 1
        height: root.isVertical ? 1 : 30
        color: Color.mOutline
        Layout.alignment: Qt.AlignCenter
      }

      // Random Interval Panel
      GridLayout {
        columns: root.isVertical ? 1 : 3
        rows: root.isVertical ? 3 : 1
        columnSpacing: Style.marginS
        rowSpacing: Style.marginS
        Layout.alignment: Qt.AlignCenter

        NIcon {
          icon: "timer"
          color: Color.mOnSurface
          Layout.alignment: Qt.AlignCenter
        }
        NText {
          text: root.formatTimeLeft(root.timeRemainingSeconds)
          color: Color.mOnSurface
          font.weight: Font.Bold
          Layout.minimumWidth: root.isVertical ? 0 : 50
          horizontalAlignment: Text.AlignHCenter
          Layout.alignment: Qt.AlignCenter
        }
        
        // Custom Slider for 0-60 minutes
        Item {
          id: sliderArea
          width: root.isVertical ? 30 : 120
          height: root.isVertical ? 120 : 30
          Layout.alignment: Qt.AlignCenter
          
          Rectangle {
            anchors.centerIn: parent
            width: root.isVertical ? 6 : parent.width
            height: root.isVertical ? parent.height : 6
            radius: 3
            color: Color.mSurfaceVariant
            border.color: Color.mOutline
            border.width: 1
            
            Rectangle {
              x: root.isVertical ? 0 : 0
              y: root.isVertical ? parent.height * (1.0 - (root.randomIntervalMinutes / 60.0)) : 0
              width: root.isVertical ? parent.width : parent.width * (root.randomIntervalMinutes / 60.0)
              height: root.isVertical ? parent.height * (root.randomIntervalMinutes / 60.0) : parent.height
              radius: 3
              color: Color.mPrimary
            }
          }
          
          Rectangle {
            x: root.isVertical ? (parent.width - width) / 2 : parent.width * (root.randomIntervalMinutes / 60.0) - width/2
            y: root.isVertical ? parent.height * (1.0 - (root.randomIntervalMinutes / 60.0)) - height/2 : (parent.height - height) / 2
            width: 16
            height: 16
            radius: 8
            color: sliderMouse.pressed ? Color.mPrimaryContainer : Color.mPrimary
            border.color: Color.mOutline
            border.width: 1
          }
          
          MouseArea {
            id: sliderMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPositionChanged: (mouse) => {
              if (pressed) {
                if (root.isVertical) {
                  let yPos = Math.max(0, Math.min(mouse.y, height));
                  root.randomIntervalMinutes = Math.round((1.0 - (yPos / height)) * 60);
                } else {
                  let xPos = Math.max(0, Math.min(mouse.x, width));
                  root.randomIntervalMinutes = Math.round((xPos / width) * 60);
                }
              }
            }
            onClicked: (mouse) => {
                if (root.isVertical) {
                  let yPos = Math.max(0, Math.min(mouse.y, height));
                  root.randomIntervalMinutes = Math.round((1.0 - (yPos / height)) * 60);
                } else {
                  let xPos = Math.max(0, Math.min(mouse.x, width));
                  root.randomIntervalMinutes = Math.round((xPos / width) * 60);
                }
            }
          }
        }
      }

      // Separator
      Rectangle {
        width: 1
        height: 30
        color: Color.mOutline
      }

      // Path Config
      Rectangle {
        Layout.alignment: Qt.AlignCenter
        width: 40
        height: 40
        radius: Style.radiusM
        color: pathMouseArea.containsMouse ? Color.mSurfaceVariant : Color.mSurface
        border.color: Color.mOutline
        border.width: 1
        
        Behavior on color { ColorAnimation { duration: 200 } }

        NIcon {
          anchors.centerIn: parent
          icon: "folder"
          color: Color.mOnSurface
        }
        MouseArea {
          id: pathMouseArea
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          hoverEnabled: true
          onClicked: folderDialog.open()
        }
      }
    }
  }
  }
}

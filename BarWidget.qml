import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import qs.Ui
import qs.Commons
import qs.Commons as Commons

BarWidget {
  id: root
  moduleName: "geronimopc.moto-buds"

  readonly property var devices: Bluetooth.devices ? Bluetooth.devices.values : []
  readonly property var buds: {
    for (var i = 0; i < devices.length; i++) {
      var device = devices[i]
      if (!device) continue
      var name = String(device.deviceName || device.name || "").toLowerCase()
      if (name.indexOf("moto buds") !== -1 || name.indexOf("motorola") !== -1)
        return device
    }
    return null
  }

  readonly property bool connected: !!buds && !!buds.connected
  readonly property bool batteryAvailable: !!buds && !!buds.batteryAvailable
  readonly property int battery: batteryAvailable && buds.battery !== undefined
    ? Math.max(0, Math.min(100, Math.round(buds.battery)))
    : -1
  property var splitBattery: ({ left: null, right: null, case: null,
                              leftCharging: false, rightCharging: false, caseCharging: false })
  property string ancMode: "unknown"
  property int eqPreset: -1

  readonly property int accurateBattery: {
    var values = []
    if (splitBattery.left !== null) values.push(splitBattery.left)
    if (splitBattery.right !== null) values.push(splitBattery.right)
    if (splitBattery.case !== null) values.push(splitBattery.case)
    if (values.length === 0) return battery
    var weakest = values[0]
    for (var i = 1; i < values.length; i++)
      if (values[i] < weakest) weakest = values[i]
    return weakest
  }

  Process {
    id: batteryProcess
    command: ["python3", String(Qt.resolvedUrl("moto-buds-status.py")).replace("file://", "")]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var value = JSON.parse(String(text || "{}"))
          if (value.left !== null || value.right !== null || value.case !== null)
            root.splitBattery = value
        } catch (error) {}
      }
    }
  }

  Process {
    id: actionProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var value = JSON.parse(String(text || "{}"))
          if (value.sent)
            statusTimer.restart()
        } catch (error) {}
      }
    }
  }

  Process {
    id: statusProcess
    command: ["python3", String(Qt.resolvedUrl("moto-buds-status.py")).replace("file://", ""), "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var value = JSON.parse(String(text || "{}"))
          if (value.ancMode) root.ancMode = value.ancMode
          if (value.eqPreset !== undefined && value.eqPreset !== null)
            root.eqPreset = value.eqPreset
        } catch (error) {}
      }
    }
  }

  function runAction(arguments) {
    if (arguments[0] === "anc") root.ancMode = arguments[1]
    if (arguments[0] === "eq") root.eqPreset = Number(arguments[1])
    actionProcess.command = ["python3",
      String(Qt.resolvedUrl("moto-buds-status.py")).replace("file://", "")].concat(arguments)
    actionProcess.running = true
  }

  Timer {
    id: statusTimer
    interval: 600
    repeat: false
    onTriggered: if (!statusProcess.running) statusProcess.running = true
  }

  Timer {
    interval: 15000
    repeat: true
    running: root.popupOpen
    triggeredOnStart: true
    onTriggered: if (!statusProcess.running) statusProcess.running = true
  }

  Timer {
    interval: 60000
    repeat: true
    running: root.connected
    triggeredOnStart: true
    onTriggered: if (!batteryProcess.running) batteryProcess.running = true
  }

  property bool popupOpen: false
  function close() { popupOpen = false }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  visible: !!buds
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F184F}"
    slotSize: Style.bar.statusSlot
    tooltipText: root.buds
      ? (root.connected
          ? (root.batteryAvailable
              ? strings.t("tooltipConnectedBattery").arg(Commons.I18n.formatNumber(root.accurateBattery))
              : strings.t("tooltipConnected"))
          : strings.t("tooltipDisconnected"))
      : strings.t("tooltipMissing")

    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton && root.buds) {
        if (root.connected) {
          if (root.buds.disconnect) root.buds.disconnect()
          Quickshell.execDetached(["omarchy-bluetooth", "disconnect", "--", root.buds.address])
        } else {
          Quickshell.execDetached(["omarchy-bluetooth", "connect", "--", root.buds.address])
        }
      } else {
        root.popupOpen = !root.popupOpen
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(12)

      Row {
        width: parent.width
        spacing: Style.space(12)

        Rectangle {
          width: Style.space(48)
          height: Style.space(48)
          radius: Style.space(12)
          color: root.connected ? Commons.Color.accent : (root.bar ? Style.normalFillFor(root.bar.foreground, Commons.Color.accent) : Commons.Color.accent)
          opacity: root.connected ? 1 : 0.55

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "\u{F184F}"
            color: Commons.Color.popups.text
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.font.display
          }
        }

        Column {
          width: parent.width - Style.space(60)
          spacing: Style.space(4)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: root.buds ? String(root.buds.deviceName || root.buds.name || "Moto Buds 2") : strings.t("name")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
            elide: Text.ElideRight
            maximumLineCount: 1
          }

          Rectangle {
            width: parent.width
            height: Style.space(24)
            radius: height / 2
            color: root.connected ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.18)
                                   : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.08)

            Row {
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left
              anchors.leftMargin: Style.space(8)
              spacing: Style.space(6)

              Rectangle {
                width: Style.space(6)
                height: Style.space(6)
                radius: Style.space(3)
                anchors.verticalCenter: parent.verticalCenter
                color: root.connected ? Commons.Color.accent : Commons.Color.popups.secondaryText
              }

              Text {
                textFormat: Text.PlainText
                text: root.connected ? strings.t("connected") : strings.t("disconnected")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideRight
                width: parent.parent.width - Style.space(24)
              }
            }
          }
        }
      }

      Row {
        width: parent.width
        spacing: Style.space(8)
        visible: splitBattery.left !== null || splitBattery.right !== null || splitBattery.case !== null

        Repeater {
          model: [
            { label: strings.t("leftBattery"), value: splitBattery.left, charging: splitBattery.leftCharging },
            { label: strings.t("rightBattery"), value: splitBattery.right, charging: splitBattery.rightCharging },
            { label: strings.t("caseBattery"), value: splitBattery.case, charging: splitBattery.caseCharging }
          ]

          Rectangle {
            required property var modelData
            width: (column.width - Style.space(16)) / 3
            height: Style.space(58)
            radius: Style.space(10)
            color: root.bar ? Style.normalFillFor(root.bar.foreground, Commons.Color.accent) : Commons.Color.accent
            opacity: modelData.value === null ? 0.35 : 0.95

            Column {
              anchors.centerIn: parent
              width: parent.width - Style.space(12)
              spacing: Style.space(2)

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: modelData.label
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideRight
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
              }

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: modelData.value === null
                  ? "-"
                  : strings.t("batteryValue").arg(Commons.I18n.formatNumber(modelData.value))
                    + (modelData.charging ? " 󰂄" : "")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                font.bold: true
                elide: Text.ElideRight
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
              }
            }
          }
        }
      }

      Rectangle {
        width: parent.width
        height: groupColumn.implicitHeight + Style.space(20)
        radius: Style.space(12)
        color: root.bar ? Style.normalFillFor(root.bar.foreground, Commons.Color.accent) : Commons.Color.accent
        opacity: 0.72

        Column {
          id: groupColumn
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.margins: Style.space(10)
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: "Noise control"
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            elide: Text.ElideRight
          }

          Grid {
            width: parent.width
            columns: 2
            columnSpacing: Style.space(6)
            rowSpacing: Style.space(6)

            Repeater {
              model: [
                { label: "Off", mode: "off" },
                { label: "Transparency", mode: "transparency" },
                { label: "Adaptive", mode: "adaptive" },
                { label: "Noise cancelling", mode: "noise" }
              ]

              Rectangle {
                required property var modelData
                width: (parent.width - Style.space(6)) / 2
                height: Style.space(40)
                radius: Style.space(8)
                color: root.ancMode === modelData.mode
                  ? Commons.Color.accent
                  : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.07)
                border.color: root.ancMode === modelData.mode ? Commons.Color.accent : "transparent"
                border.width: root.ancMode === modelData.mode ? Style.space(3) : 0

                Text {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(8)
                  anchors.rightMargin: Style.space(8)
                  textFormat: Text.PlainText
                  text: modelData.label
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                  maximumLineCount: 1
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.runAction(["anc", modelData.mode])
                }
              }
            }
          }
        }
      }

      Rectangle {
        width: parent.width
        height: eqColumn.implicitHeight + Style.space(20)
        radius: Style.space(12)
        color: root.bar ? Style.normalFillFor(root.bar.foreground, Commons.Color.accent) : Commons.Color.accent
        opacity: 0.72

        Column {
          id: eqColumn
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.margins: Style.space(10)
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: "Equalizer"
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            elide: Text.ElideRight
          }

          Grid {
            width: parent.width
            columns: 2
            columnSpacing: Style.space(6)
            rowSpacing: Style.space(6)

            Repeater {
              model: [
                { label: "Balanced", preset: "4" },
                { label: "Bass", preset: "2" },
                { label: "Treble", preset: "1" },
                { label: "Vocal", preset: "3" }
              ]

              Rectangle {
                required property var modelData
                width: (parent.width - Style.space(6)) / 2
                height: Style.space(40)
                radius: Style.space(8)
                color: root.eqPreset === Number(modelData.preset)
                  ? Commons.Color.accent
                  : Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.07)
                border.color: root.eqPreset === Number(modelData.preset) ? Commons.Color.accent : "transparent"
                border.width: root.eqPreset === Number(modelData.preset) ? Style.space(3) : 0

                Text {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(8)
                  anchors.rightMargin: Style.space(8)
                  textFormat: Text.PlainText
                  text: modelData.label
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                  maximumLineCount: 1
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.runAction(["eq", modelData.preset])
                }
              }
            }
          }
        }
      }

      Rectangle {
        width: parent.width
        height: Style.space(38)
        radius: Style.space(6)
        color: root.bar ? Style.normalFillFor(root.bar.foreground, Commons.Color.accent) : Commons.Color.accent
        opacity: 0.85
        visible: !!root.buds

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: root.connected ? strings.t("disconnect") : strings.t("connect")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (!root.buds) return
            if (root.connected) {
              if (root.buds.disconnect) root.buds.disconnect()
              Quickshell.execDetached(["omarchy-bluetooth", "disconnect", "--", root.buds.address])
            } else {
              Quickshell.execDetached(["omarchy-bluetooth", "connect", "--", root.buds.address])
            }
          }
        }
      }
    }
  }
}

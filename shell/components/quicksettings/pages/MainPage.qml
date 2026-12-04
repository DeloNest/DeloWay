import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import "../../../theme"
import "../../../services"
import "../.."
import ".."

// MainPage — the Quick Settings home, laid out like Windows 11:
//   1. Toggles  a 3-column grid of buttons, each named underneath. A button with more
//               options is split: the icon toggles, the › part opens its page.
//   2. Sliders  volume (with the output device named under it: tap to change it) and
//               brightness.
//   3. Footer   battery on one side; screenshot · settings · lock · power on the other.
// Wi-Fi, Bluetooth, hotspot and airplane mode appear only when the machine has them.
ColumnLayout {
    id: root

    required property var qs        // QuickSettingsCapsule (owns audio/brightness/night-light backends)
    spacing: 18

    LayoutMirroring.enabled: I18n.isRTL
    LayoutMirroring.childrenInherit: true

    function t(ar, en) { return I18n.isRTL ? ar : en; }
    function go(view) { ShellState.quickSettingsCapsuleView = view; }

    readonly property bool wired: !root.qs.wifiAvailable || (NetworkService.ethernetConnected && !root.qs.wifiSsid)

    // ── 1. Toggles ───────────────────────────────────────────────────────
    GridLayout {
        Layout.fillWidth: true
        columns: 3
        rowSpacing: 14
        columnSpacing: 10

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            visible: NetworkService.wifiAvailable || NetworkService.ethernetConnected
            title: "Wi-Fi"
            iconName: root.wired ? "qs-wired" : (root.qs.wifiEnabled ? "qs-wifi" : "qs-wifi-off")
            active: root.wired ? NetworkService.ethernetConnected : root.qs.wifiEnabled
            available: root.qs.wifiAvailable || NetworkService.ethernetConnected
            busy: NetworkService.connectingSsid.length > 0
            hasDetails: NetworkService.wifiAvailable
            label: root.wired ? root.t("سلكي", "Wired")
                              : (root.qs.wifiEnabled && root.qs.wifiSsid ? root.qs.wifiSsid : "Wi-Fi")
            subtitle: SystemMonitor.isOnline && SystemMonitor.internet === "limited" ? root.t("بلا إنترنت", "No internet") : ""
            onToggled: if (root.qs.wifiAvailable) root.qs.toggleWifi()
            onDetailsRequested: root.go("wifi")
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            visible: BluetoothService.available
            title: root.t("بلوتوث", "Bluetooth")
            iconName: root.qs.bluetoothEnabled ? "qs-bluetooth" : "qs-bluetooth-off"
            active: root.qs.bluetoothEnabled
            busy: BluetoothService.connectingAddress.length > 0
            hasDetails: true
            label: root.qs.bluetoothEnabled && root.qs.bluetoothConnectedDevice ? root.qs.bluetoothConnectedDevice : root.t("بلوتوث", "Bluetooth")
            onToggled: root.qs.toggleBluetooth()
            onDetailsRequested: root.go("bluetooth")
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            visible: NetworkService.hotspotSupported
            title: root.t("نقطة اتصال", "Hotspot")
            iconName: "qs-hotspot"
            active: root.qs.hotspotEnabled
            available: root.qs.hotspotAvailable
            busy: NetworkService.hotspotActionRunning
            hasDetails: true
            label: root.qs.hotspotEnabled && root.qs.hotspotClients.length > 0
                   ? root.t(I18n.digits(root.qs.hotspotClients.length) + " متصل", root.qs.hotspotClients.length + " connected")
                   : root.t("نقطة اتصال", "Hotspot")
            onToggled: root.qs.toggleHotspot()
            onDetailsRequested: root.go("hotspot")
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            title: root.t("الإضاءة الليلية", "Night light")
            iconName: "qs-moon"
            active: root.qs.nightLightEnabled
            onToggled: root.qs.toggleNightLight()
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            title: root.t("عدم الإزعاج", "Do not disturb")
            iconName: ConfigManager.notificationsDnd ? "qs-bell-off" : "qs-bell"
            active: ConfigManager.notificationsDnd
            onToggled: ConfigManager.setNotificationsDnd(!ConfigManager.notificationsDnd)
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            title: root.t("إبقاء الشاشة", "Keep awake")
            iconName: "qs-cup"
            active: ControlCenterService.keepAwake
            onToggled: ControlCenterService.keepAwake = !ControlCenterService.keepAwake
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            visible: ControlCenterService.powerProfilesAvailable
            title: root.t("وضع الطاقة", "Power mode")
            iconName: "qs-gauge"
            active: ControlCenterService.powerProfile === "performance"
            hasDetails: true
            label: ({ "power-saver": root.t("توفير الطاقة", "Power saver"),
                      "balanced": root.t("متوازن", "Balanced"),
                      "performance": root.t("أداء عالٍ", "Performance") })[ControlCenterService.powerProfile] || root.t("وضع الطاقة", "Power mode")
            onToggled: ControlCenterService.cyclePowerProfile()
            onDetailsRequested: root.go("power")
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            visible: ControlCenterService.showAirplaneToggle
            title: root.t("وضع الطيران", "Airplane mode")
            iconName: "qs-airplane"
            active: ControlCenterService.airplaneMode
            available: ControlCenterService.airplaneAvailable
            onToggled: ControlCenterService.setAirplaneMode(!ControlCenterService.airplaneMode)
        }
    }

    // ── 2. Sliders ───────────────────────────────────────────────────────
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4

        QSSlider {
            Layout.fillWidth: true
            label: root.t("مستوى الصوت", "Volume")
            iconName: root.qs.isMuted || root.qs.currentVolume <= 0.001 ? "qs-speaker-muted"
                      : (root.qs.currentVolume < 0.5 ? "qs-speaker-low" : "qs-speaker-high")
            value: root.qs.currentVolume
            muted: root.qs.isMuted
            enabledControl: root.qs.audioSink !== null
            onMoved: (v) => root.qs.setVolume(v)
            onIconClicked: root.qs.toggleMute()
        }

        // The output in use, named: tapping it lists the outputs (clearer than a lone ›).
        Rectangle {
            Layout.leftMargin: 40
            implicitHeight: 26
            implicitWidth: outRow.implicitWidth + 16
            radius: 13
            color: outMa.containsMouse ? Theme.qsTileBackgroundHover : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            RowLayout {
                id: outRow
                anchors.centerIn: parent
                spacing: 6
                Text {
                    text: Pipewire.defaultAudioSink ? AudioNames.name(Pipewire.defaultAudioSink) : root.t("لا يوجد جهاز صوت", "No output")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    Layout.maximumWidth: 240
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(11)
                    color: outMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                    renderType: Theme.renderType
                }
                SymbolicIcon {
                    iconSize: 12
                    source: "qs-chevron"
                    autoMirror: true
                    iconColor: outMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                }
            }
            MouseArea {
                id: outMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.go("audio")
            }
        }

        QSSlider {
            Layout.fillWidth: true
            Layout.topMargin: 6
            visible: root.qs.brightnessBackend !== "none"
            label: root.t("السطوع", "Brightness")
            iconName: "qs-sun"
            value: root.qs.screenBrightness
            onMoved: (v) => root.qs.setBrightness(v)
        }
    }

    // ── 3. Footer ────────────────────────────────────────────────────────
    Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.qsTileBorder }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: -6
        spacing: 6

        // Battery (laptops) — otherwise the user, so the corner is never empty
        RowLayout {
            spacing: 6
            SymbolicIcon {
                visible: SystemMonitor.hasBattery
                iconSize: 16
                source: SystemMonitor.batteryStatusText === "Charging" ? "battery-good-charging-symbolic" : "battery-good-symbolic"
                iconColor: Theme.notchTextSecondary
            }
            Text {
                text: SystemMonitor.hasBattery ? I18n.digits(SystemMonitor.batteryPercent) + "%"
                                               : (ControlCenterService.userName || "")
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(11)
                font.weight: Font.Medium
                color: Theme.notchTextSecondary
                renderType: Theme.renderType
            }
        }

        Item { Layout.fillWidth: true }

        QSIconButton {
            iconName: "qs-screenshot"
            tooltip: root.t("لقطة شاشة", "Screenshot")
            onClicked: { ShellState.closeQuickSettingsCapsule(); ShellState.openScreenshot(); }
        }
        QSIconButton {
            iconName: "qs-gear"
            tooltip: root.t("الإعدادات", "Settings")
            onClicked: { ShellState.closeQuickSettingsCapsule(); ShellState.openSettingsApp(); }
        }
        QSIconButton {
            iconName: "qs-lock"
            tooltip: root.t("قفل الشاشة", "Lock")
            onClicked: ShellState.lock()
        }
        QSIconButton {
            iconName: "qs-power"
            tooltip: root.t("الطاقة وإيقاف التشغيل", "Power")
            onClicked: root.go("power")
        }
    }
}

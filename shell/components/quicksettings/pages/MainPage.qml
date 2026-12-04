import QtQuick
import QtQuick.Layouts
import "../../../theme"
import "../../../services"
import "../.."
import ".."

// MainPage — control-center home.
//   Header  : [screenshot] [settings] [lock] [power ›], centred
//   Tiles   : 2-column split tiles (toggle + details); Wi-Fi, Bluetooth and hotspot only
//             when the machine has the hardware (they appear when a dongle is plugged in)
//   Sliders : volume (› outputs) · microphone · brightness
ColumnLayout {
    id: root

    required property var qs        // QuickSettingsCapsule (owns audio/brightness/night-light backends)
    spacing: 12

    LayoutMirroring.enabled: I18n.isRTL
    LayoutMirroring.childrenInherit: true

    readonly property bool rtl: I18n.isRTL
    function t(ar, en) { return root.rtl ? ar : en; }
    function go(view) { ShellState.quickSettingsCapsuleView = view; }

    // ── Header: the four system actions, centred ─────────────────────────
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: 12

        QSIconButton {
            iconName: "applets-screenshooter-symbolic"
            onClicked: { ShellState.closeQuickSettingsCapsule(); ShellState.openScreenshot(); }
        }
        QSIconButton {
            iconName: "emblem-system-symbolic"
            onClicked: { ShellState.closeQuickSettingsCapsule(); ShellState.openSettingsApp(); }
        }
        QSIconButton {
            iconName: "system-lock-screen-symbolic"
            onClicked: ShellState.lock()
        }
        QSIconButton {
            iconName: "system-shutdown-symbolic"
            onClicked: root.go("power")
        }
    }

    // ── Toggles ──────────────────────────────────────────────────────────
    GridLayout {
        Layout.fillWidth: true
        columns: 2
        rowSpacing: 8
        columnSpacing: 8

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            visible: NetworkService.wifiAvailable
            title: "Wi-Fi"
            iconName: root.qs.wifiEnabled ? "network-wireless-symbolic" : "network-wireless-disabled-symbolic"
            active: root.qs.wifiEnabled
            available: root.qs.wifiAvailable || NetworkService.ethernetConnected
            busy: NetworkService.connectingSsid.length > 0
            hasDetails: true
            // A link without internet behind it (NetworkManager: limited / portal) says so.
            readonly property bool noInternet: SystemMonitor.isOnline && SystemMonitor.internet === "limited"
            readonly property string wiredText: noInternet ? root.t("سلكي · بلا إنترنت", "Wired · No internet")
                                                           : root.t("سلكي · متصل", "Wired · Connected")
            subtitle: !root.qs.wifiAvailable
                      ? (NetworkService.ethernetConnected ? wiredText : root.t("غير متوفر", "Unavailable"))
                      : (!root.qs.wifiEnabled ? root.t("متوقف", "Off")
                         : (root.qs.wifiSsid ? (noInternet && SystemMonitor.isWifi
                                                ? root.qs.wifiSsid + root.t(" · بلا إنترنت", " · No internet")
                                                : root.qs.wifiSsid)
                            : (NetworkService.ethernetConnected ? wiredText : root.t("غير متصل", "Not connected"))))
            onToggled: root.qs.toggleWifi()
            onDetailsRequested: root.go("wifi")
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            visible: BluetoothService.available
            title: root.t("بلوتوث", "Bluetooth")
            iconName: root.qs.bluetoothEnabled ? "bluetooth-active-symbolic" : "bluetooth-disabled-symbolic"
            active: root.qs.bluetoothEnabled
            available: BluetoothService.available
            busy: BluetoothService.connectingAddress.length > 0
            hasDetails: true
            subtitle: !root.qs.bluetoothEnabled ? root.t("متوقف", "Off")
                      : (root.qs.bluetoothConnectedDevice || root.t("لا يوجد جهاز", "No device"))
            onToggled: root.qs.toggleBluetooth()
            onDetailsRequested: root.go("bluetooth")
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            title: root.t("نقطة اتصال", "Hotspot")
            visible: NetworkService.hotspotSupported
            iconName: "network-wireless-hotspot-symbolic"
            active: root.qs.hotspotEnabled
            available: root.qs.hotspotAvailable
            busy: NetworkService.hotspotActionRunning
            hasDetails: true
            subtitle: root.qs.hotspotEnabled
                      ? (root.qs.hotspotClients.length > 0
                         ? root.t(root.qs.hotspotClients.length + " متصل", root.qs.hotspotClients.length + " connected")
                         : root.qs.hotspotSsid)
                      : root.t("متوقفة", "Off")
            onToggled: root.qs.toggleHotspot()
            onDetailsRequested: root.go("hotspot")
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            title: root.t("عدم الإزعاج", "Do Not Disturb")
            iconName: ConfigManager.notificationsDnd ? "notifications-disabled-symbolic" : "preferences-system-notifications-symbolic"
            active: ConfigManager.notificationsDnd
            subtitle: ConfigManager.notificationsDnd ? root.t("مفعّل", "On") : root.t("متوقف", "Off")
            onToggled: ConfigManager.setNotificationsDnd(!ConfigManager.notificationsDnd)
        }

        QSTile {
            visible: ControlCenterService.showAirplaneToggle
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            title: root.t("وضع الطيران", "Airplane Mode")
            iconName: "airplane-mode-symbolic"
            active: ControlCenterService.airplaneMode
            available: ControlCenterService.airplaneAvailable
            subtitle: ControlCenterService.airplaneMode ? root.t("مفعّل", "On") : root.t("متوقف", "Off")
            onToggled: ControlCenterService.setAirplaneMode(!ControlCenterService.airplaneMode)
        }

        QSTile {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            title: root.t("إبقاء الشاشة", "Keep Awake")
            iconName: "caffeine-cup-full-symbolic"
            active: ControlCenterService.keepAwake
            subtitle: ControlCenterService.keepAwake ? root.t("لن يدخل السكون", "Sleep blocked") : root.t("متوقف", "Off")
            onToggled: ControlCenterService.keepAwake = !ControlCenterService.keepAwake
        }

        QSTile {
            visible: ControlCenterService.powerProfilesAvailable
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.columnSpan: {
                let count = 0;
                if (NetworkService.wifiAvailable) count++;
                if (BluetoothService.available) count++;
                if (NetworkService.hotspotSupported) count++;
                count++; // Do Not Disturb
                if (ControlCenterService.showAirplaneToggle) count++;
                count++; // Keep Awake
                return (count % 2 === 0) ? 2 : 1;
            }
            title: root.t("وضع الطاقة", "Power Mode")
            iconName: "power-profile-" + (ControlCenterService.powerProfile || "balanced") + "-symbolic"
            active: ControlCenterService.powerProfile === "performance"
            hasDetails: true
            subtitle: ({ "power-saver": root.t("توفير", "Saver"),
                         "balanced": root.t("متوازن", "Balanced"),
                         "performance": root.t("أداء", "Performance") })[ControlCenterService.powerProfile] || ""
            onToggled: ControlCenterService.cyclePowerProfile()
            onDetailsRequested: root.go("power")
        }
    }

    // ── Sliders ──────────────────────────────────────────────────────────
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: sliders.implicitHeight + 20
        radius: Theme.qsCardRadius
        color: Theme.qsTileBackground
        border.color: Theme.qsTileBorder
        border.width: 1

        ColumnLayout {
            id: sliders
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            QSSlider {
                Layout.fillWidth: true
                iconName: root.qs.volumeIconName + "-symbolic"
                value: root.qs.currentVolume
                muted: root.qs.isMuted
                enabledControl: root.qs.audioSink !== null
                hasDetails: true
                onMoved: (v) => root.qs.setVolume(v)
                onIconClicked: root.qs.toggleMute()
                onDetailsRequested: root.go("audio")
            }

            QSSlider {
                Layout.fillWidth: true
                visible: root.qs.brightnessBackend !== "none"
                iconName: "display-brightness-symbolic"
                value: root.qs.screenBrightness
                hasAction: true
                actionIconName: "weather-clear-night-symbolic"   // a moon: the slider's own icon is the sun
                actionActive: root.qs.nightLightEnabled
                actionTooltip: root.t("الإضاءة الليلية", "Night Light")
                onMoved: (v) => root.qs.setBrightness(v)
                onActionClicked: root.qs.toggleNightLight()
            }
        }
    }
}

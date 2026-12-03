import "../services"
import "../theme"
import "./quicksettings"
import "./quicksettings/pages"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland

// Lives inside the unified TopBar window (TopBar.qml) as a plain Item, so its container is
// composed in the same buffer as the Notch: reflow is a pure scene-graph animation with
// no layer-shell margins, no cross-surface repaint timing and no collision.
Item {
    // Zero polling while collapsed (lazy prefetch on hover / instant fetch on expand)
    // was never written on DDC monitors

    id: root

    required property ShellScreen targetScreen
    // Exposed to TopBar for the unified input mask.
    readonly property alias maskItem: capsuleContainer
    readonly property real earRadius: Theme.notchEarRadius
    readonly property real bottomRadius: Theme.notchRadiusWindow
    readonly property real capsuleGap: Theme.capsuleGap
    // Distance from the screen centre to the capsule body's leading edge. Tracks the
    // Notch's live outer width every animation frame, clamped to the screen edge.
    readonly property real notchSlotOffset: {
        const desired = ShellState.smartNotchCurrentWidth / 2 + root.capsuleGap;
        const bodyWidth = root.currentWidth + root.earRadius * 2 * root.expandProgress;
        const maxOffset = root.width / 2 - Theme.capsuleEdgeMargin - bodyWidth;
        return Math.round(Math.max(0, Math.min(desired, maxOffset)));
    }
    // ─────────────────────────────────────────────────────────────────────────
    // Dimensions & State (Unified OutCubic single-driver motion)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool isExpanded: ShellState.quickSettingsCapsuleExpanded
    readonly property string currentView: ShellState.quickSettingsCapsuleView
    // A detail page whose hardware is gone (Wi-Fi dongle or Bluetooth stick unplugged
    // while it is open) returns to the main page instead of staying on dead controls.
    readonly property bool currentViewGone: (currentView === "wifi" && !NetworkService.wifiAvailable) || (currentView === "hotspot" && !NetworkService.hotspotSupported) || (currentView === "bluetooth" && !BluetoothService.available)
    readonly property real compactHeight: Theme.topBarCapsuleHeight
    readonly property real compactWidth: Math.max(root.compactHeight, Math.round(compactRow.implicitWidth + 36))
    readonly property real expandedWidth: Math.round(456 * Math.max(1.0, (Theme.fontScale - 1.0) * 0.5 + 1.0))
    readonly property int contentTopMargin: 16
    readonly property int contentBottomMargin: 14
    // ── Page model ───────────────────────────────────────────────────────
    // "main" sizes to its content; detail pages share one fixed, scrollable height.
    // pageHeight is the single animated number that morphs the capsule between pages,
    // in lock-step with the horizontal slide (no jumps, no Loader churn).
    readonly property int detailPageHeight: Math.round(420 * Math.max(1.0, Theme.fontScale))
    readonly property real targetPageHeight: root.currentView === "main" ? mainPage.implicitHeight : root.detailPageHeight
    property real pageHeight: targetPageHeight
    readonly property real expandedHeight: root.contentTopMargin + root.contentBottomMargin + root.pageHeight
    readonly property real slideSign: I18n.isRTL ? -1 : 1
    // Single unified motion driver (200ms open, 160ms close)
    property real expandProgress: root.isExpanded ? 1 : 0
    readonly property real currentWidth: Math.round(root.compactWidth + (root.expandedWidth - root.compactWidth) * root.expandProgress)
    readonly property real currentHeight: Math.round(root.compactHeight + (root.expandedHeight - root.compactHeight) * root.expandProgress)
    readonly property real currentY: Math.round(Theme.topBarMarginTop * (1 - root.expandProgress))
    property real _lastPrefetch: 0
    // ─────────────────────────────────────────────────────────────────────────
    // Keyboard Layout Logic (Event-driven via Hyprland socket2 & initial process)
    // ─────────────────────────────────────────────────────────────────────────
    property string activeKeyboardCode: "EN"
    // ─────────────────────────────────────────────────────────────────────────
    // Network Data Logic (Unified NetworkService Singleton)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property var networkData: NetworkService.networkData
    readonly property bool wifiAvailable: NetworkService.wifiAvailable
    readonly property bool wifiEnabled: NetworkService.wifiEnabled
    readonly property var wifiNetworks: NetworkService.wifiNetworks
    readonly property string connectingSsid: NetworkService.connectingSsid
    readonly property string networkError: NetworkService.networkError
    readonly property string wifiSsid: NetworkService.wifiSsid
    readonly property bool hotspotAvailable: NetworkService.hotspotAvailable
    readonly property bool hotspotEnabled: NetworkService.hotspotEnabled
    readonly property string hotspotSsid: NetworkService.hotspotSsid
    readonly property string hotspotPassword: NetworkService.hotspotPassword
    readonly property string hotspotIp: NetworkService.hotspotIp
    readonly property string hotspotDevice: NetworkService.hotspotDevice
    readonly property string hotspotError: NetworkService.hotspotError
    readonly property string hotspotSaveSuccess: NetworkService.hotspotSaveSuccess
    readonly property var hotspotClients: NetworkService.hotspotClients
    // ─────────────────────────────────────────────────────────────────────────
    // Bluetooth Data Logic (Unified BluetoothService Singleton)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property var bluetoothData: BluetoothService.bluetoothData
    readonly property bool bluetoothEnabled: BluetoothService.powered
    readonly property var bluetoothDevices: BluetoothService.devices
    readonly property string bluetoothConnectedDevice: BluetoothService.connectedDeviceName
    readonly property string connectingBtAddress: BluetoothService.connectingAddress
    readonly property string bluetoothError: BluetoothService.error
    // ─────────────────────────────────────────────────────────────────────────
    // Audio State & Logic (Pipewire)
    // ─────────────────────────────────────────────────────────────────────────
    property var audioSink: Pipewire.defaultAudioSink
    readonly property real currentVolume: {
        if (!audioSink || !audioSink.audio)
            return 0;

        return audioSink.audio.volume;
    }
    readonly property bool isMuted: {
        if (!audioSink || !audioSink.audio)
            return false;

        return audioSink.audio.muted;
    }
    readonly property string volumeIconName: {
        if (root.isMuted || root.currentVolume <= 0.001)
            return "audio-volume-muted";

        if (root.currentVolume < 0.33)
            return "audio-volume-low";

        if (root.currentVolume < 0.66)
            return "audio-volume-medium";

        return "audio-volume-high";
    }
    // ── Microphone (default PipeWire source) ─────────────────────────────
    property var audioSource: Pipewire.defaultAudioSource
    readonly property real micVolume: (audioSource && audioSource.audio) ? audioSource.audio.volume : 0
    readonly property bool micMuted: (audioSource && audioSource.audio) ? audioSource.audio.muted : false
    // ─────────────────────────────────────────────────────────────────────────
    // Screen Brightness (delegated to BrightnessService singleton)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property real screenBrightness: BrightnessService.screenBrightness
    readonly property string brightnessBackend: BrightnessService.brightnessBackend
    readonly property bool hasBacklight: BrightnessService.hasBacklight
    // ─────────────────────────────────────────────────────────────────────────
    // Night Light / Eye Comfort (delegated to DisplayService singleton)
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool nightLightEnabled: DisplayService.nightLightEnabled

    function layoutToCode(name) {
        if (!name)
            return "EN";

        const lower = name.toLowerCase();
        if (lower.indexOf("arab") !== -1 || lower.indexOf("ara") !== -1)
            return "AR";

        if (lower.indexOf("engl") !== -1 || lower.indexOf("us") !== -1)
            return "EN";

        if (lower.indexOf("fren") !== -1 || lower.indexOf("fr") !== -1)
            return "FR";

        if (lower.indexOf("germ") !== -1 || lower.indexOf("de") !== -1)
            return "DE";

        if (lower.indexOf("span") !== -1 || lower.indexOf("es") !== -1)
            return "ES";

        if (lower.indexOf("turk") !== -1 || lower.indexOf("tr") !== -1)
            return "TR";

        if (lower.indexOf("russ") !== -1 || lower.indexOf("ru") !== -1)
            return "RU";

        return name.slice(0, 2).toUpperCase();
    }

    function updateLayoutFromEvent(data) {
        if (!data)
            return ;

        const parts = data.split(",");
        const layoutName = parts.length > 1 ? parts.slice(1).join(",").trim() : parts[0].trim();
        root.activeKeyboardCode = root.layoutToCode(layoutName);
    }

    function toggleWifi() {
        NetworkService.toggleWifi();
    }

    function rescanWifi() {
        NetworkService.scanWifi();
    }

    function connectWifi(ssid, password) {
        NetworkService.connectWifi(ssid, password);
    }

    function toggleHotspot() {
        NetworkService.toggleHotspot();
    }

    function configureHotspot(ssid, password) {
        NetworkService.configureHotspot(ssid, password);
    }

    function toggleBluetooth() {
        BluetoothService.togglePower();
    }

    function refreshBluetooth() {
        BluetoothService.refresh();
    }

    function connectBluetooth(address) {
        BluetoothService.connectDevice(address);
    }

    function disconnectBluetooth(address) {
        BluetoothService.disconnectDevice(address);
    }

    function setVolume(value) {
        if (!root.audioSink || !root.audioSink.audio || !root.audioSink.ready)
            return ;

        const clamped = Math.max(0, Math.min(1, value));
        root.audioSink.audio.volume = clamped;
        if (clamped > 0 && root.audioSink.audio.muted)
            root.audioSink.audio.muted = false;

    }

    function toggleMute() {
        if (!root.audioSink || !root.audioSink.audio || !root.audioSink.ready)
            return ;

        root.audioSink.audio.muted = !root.audioSink.audio.muted;
    }

    function setMicVolume(value) {
        if (!root.audioSource || !root.audioSource.audio || !root.audioSource.ready)
            return ;

        const v = Math.max(0, Math.min(1, value));
        root.audioSource.audio.volume = v;
        if (v > 0 && root.audioSource.audio.muted)
            root.audioSource.audio.muted = false;

    }

    function toggleMicMute() {
        if (!root.audioSource || !root.audioSource.audio || !root.audioSource.ready)
            return ;

        root.audioSource.audio.muted = !root.audioSource.audio.muted;
    }

    function setBrightness(value) {
        BrightnessService.setBrightness(value);
    }

    function toggleNightLight() {
        DisplayService.toggleNightLight();
    }

    anchors.fill: parent
    onCurrentViewGoneChanged: {
        if (currentViewGone)
            ShellState.quickSettingsCapsuleView = "main";

    }
    onCurrentViewChanged: {
        if (root.currentView === "hotspot" || root.currentView === "wifi")
            NetworkService.refresh();
        else if (root.currentView === "bluetooth")
            BluetoothService.refresh();
    }
    // ─────────────────────────────────────────────────────────────────────────
    // Update Strategy (Low Resource Impact)
    // ─────────────────────────────────────────────────────────────────────────
    // 1. Instant fetch upon expanding
    onIsExpandedChanged: {
        if (isExpanded) {
            ShellState.closeSmartNotch();
            ShellState.closeTimeCapsule();
            if (Date.now() - root._lastPrefetch > 2000) {
                // hover prefetch already in flight
                NetworkService.refresh();
                BluetoothService.refresh();
            }
            ControlCenterService.refresh();
            BrightnessService.refresh();
        } else {
            ShellState.quickSettingsCapsuleHotspotSettingsOpen = false;
            ShellState.quickSettingsCapsuleView = "main";
        }
    }
    Component.onCompleted: {
        Quickshell.execDetached(["sh", "-c", "hyprctl hyprsunset temperature >/dev/null 2>&1 || (nohup hyprsunset >/dev/null 2>&1 &)"]);
    }

    // Escape dismissal (active when capsule has focus)
    Shortcut {
        sequence: "Escape"
        enabled: root.isExpanded
        onActivated: {
            if (root.currentView !== "main")
                ShellState.quickSettingsCapsuleView = "main";
            else
                ShellState.closeQuickSettingsCapsule();
        }
    }

    Connections {
        function onRawEvent(event) {
            if (event && event.name === "activelayout")
                root.updateLayoutFromEvent(event.data);

        }

        target: Hyprland
    }

    Process {
        id: keyboardInitProcess

        command: ["python3", ConfigManager.projectDir + "/scripts/deloway-keyboard.py", "status"]
        Component.onCompleted: running = true

        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (data) => {
                try {
                    const parsed = JSON.parse(data.trim());
                    if (parsed.code)
                        root.activeKeyboardCode = parsed.code;
                    else if (parsed.active)
                        root.activeKeyboardCode = root.layoutToCode(parsed.active);
                } catch (e) {
                }
            }
        }

    }

    // 3. Active Wi-Fi list timer: 10s only when viewing wifi list
    Timer {
        id: wifiViewTimer

        interval: 10000
        running: root.isExpanded && root.currentView === "wifi"
        repeat: true
        onTriggered: {
            NetworkService.refresh();
        }
    }

    // 4. Active Bluetooth list timer: 10s only when viewing bluetooth list
    Timer {
        id: btViewTimer

        interval: 10000
        running: root.isExpanded && root.currentView === "bluetooth"
        repeat: true
        onTriggered: {
            BluetoothService.refresh();
        }
    }

    // 5. Active Hotspot list timer: 10s only when viewing hotspot
    Timer {
        id: hotspotViewTimer

        interval: 10000
        running: root.isExpanded && root.currentView === "hotspot"
        repeat: true
        onTriggered: {
            NetworkService.refresh();
        }
    }

    PwObjectTracker {
        objects: root.audioSink ? [root.audioSink] : []
    }

    PwObjectTracker {
        objects: root.audioSource ? [root.audioSource] : []
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Visual Hierarchy
    // ─────────────────────────────────────────────────────────────────────────
    // ─────────────────────────────────────────────────────────────────────────
    // Visual Hierarchy (Capsule Container + Ears + Body + Input Mask)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: capsuleContainer

        // Body edge facing the Notch stays at notchSlotOffset; the ear (earRadius wide) grows
        // toward the Notch as this capsule expands. Fixed side, the same in every language:
        // right of the Notch unless Settings → Top Bar swaps the capsules.
        x: ConfigManager.clockOnRight ? Math.round(root.width / 2 - root.notchSlotOffset - root.currentWidth - root.earRadius * root.expandProgress) : Math.round(root.width / 2 + root.notchSlotOffset - root.earRadius * root.expandProgress)
        y: root.currentY
        width: Math.round(root.currentWidth + root.earRadius * 2 * root.expandProgress)
        height: Math.round(root.currentHeight + 8 * root.expandProgress)

        // Soft ambient drop shadow
        Rectangle {
            anchors.fill: capsuleBody
            anchors.topMargin: 6
            anchors.bottomMargin: -6
            anchors.leftMargin: -2
            anchors.rightMargin: -2
            radius: capsuleBody.bottomLeftRadius + 2
            color: Theme.notchShadow // theme-aware (was a fixed 40% black)
            opacity: root.expandProgress
            visible: opacity > 0.01 && Theme.enableShadows
            z: 0
        }

        // Left Ceiling Ear
        Shape {
            anchors.top: capsuleBody.top
            anchors.right: capsuleBody.left
            width: root.earRadius
            height: root.earRadius
            opacity: Math.max(0, (root.expandProgress - 0.3) / 0.7)
            visible: opacity > 0.01
            z: 1

            ShapePath {
                fillColor: capsuleBody.color
                strokeColor: "transparent"
                startX: 0
                startY: 0

                PathLine {
                    x: root.earRadius
                    y: 0
                }

                PathLine {
                    x: root.earRadius
                    y: root.earRadius
                }

                PathArc {
                    x: 0
                    y: 0
                    radiusX: root.earRadius
                    radiusY: root.earRadius
                    direction: PathArc.Counterclockwise
                }

            }

        }

        // Right Ceiling Ear
        Shape {
            anchors.top: capsuleBody.top
            anchors.left: capsuleBody.right
            width: root.earRadius
            height: root.earRadius
            opacity: Math.max(0, (root.expandProgress - 0.3) / 0.7)
            visible: opacity > 0.01
            z: 1

            ShapePath {
                fillColor: capsuleBody.color
                strokeColor: "transparent"
                startX: 0
                startY: 0

                PathLine {
                    x: root.earRadius
                    y: 0
                }

                PathArc {
                    x: 0
                    y: root.earRadius
                    radiusX: root.earRadius
                    radiusY: root.earRadius
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: 0
                    y: 0
                }

            }

        }

        // ──────────────────────────────────────────────────────────────────────
        // CAPSULE OUTLINE (attached state)
        // One continuous stroke: left ear arc → left side → bottom → right side → right ear
        // arc. Never along the screen edge, and no seam where the ears meet the body — a
        // plain rectangle border drew both, which read as black lines/corners.
        // ──────────────────────────────────────────────────────────────────────
        Shape {
            id: attachedOutline

            readonly property real er: root.earRadius
            readonly property real bx: capsuleBody.x
            readonly property real bw: capsuleBody.width
            readonly property real bh: capsuleBody.height
            readonly property real br: capsuleBody.bottomLeftRadius

            visible: opacity > 0.01
            opacity: Math.max(0, (root.expandProgress - 0.5) * 2)
            z: 3
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: capsuleBody.border.color
                strokeWidth: 1
                fillColor: "transparent"
                joinStyle: ShapePath.RoundJoin
                startX: attachedOutline.bx - attachedOutline.er
                startY: 0.5

                PathArc {
                    x: attachedOutline.bx + 0.5
                    y: attachedOutline.er
                    radiusX: attachedOutline.er
                    radiusY: attachedOutline.er
                    direction: PathArc.Clockwise
                }

                PathLine {
                    x: attachedOutline.bx + 0.5
                    y: attachedOutline.bh - attachedOutline.br
                }

                PathArc {
                    x: attachedOutline.bx + attachedOutline.br
                    y: attachedOutline.bh - 0.5
                    radiusX: attachedOutline.br
                    radiusY: attachedOutline.br
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: attachedOutline.bx + attachedOutline.bw - attachedOutline.br
                    y: attachedOutline.bh - 0.5
                }

                PathArc {
                    x: attachedOutline.bx + attachedOutline.bw - 0.5
                    y: attachedOutline.bh - attachedOutline.br
                    radiusX: attachedOutline.br
                    radiusY: attachedOutline.br
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: attachedOutline.bx + attachedOutline.bw - 0.5
                    y: attachedOutline.er
                }

                PathArc {
                    x: attachedOutline.bx + attachedOutline.bw + attachedOutline.er
                    y: 0.5
                    radiusX: attachedOutline.er
                    radiusY: attachedOutline.er
                    direction: PathArc.Clockwise
                }

            }

        }

        // Main Capsule Body (Retina/OLED deep surface)
        Rectangle {
            id: capsuleBody

            x: Math.round(root.earRadius * root.expandProgress)
            y: 0
            width: root.currentWidth
            height: root.currentHeight
            color: Theme.capsuleFill
            border.color: Theme.capsuleBorder
            border.width: root.expandProgress < 0.5 ? 1 : 0
            clip: true
            z: 2
            readonly property real compactRadius: Math.round(root.compactHeight / 2)
            topLeftRadius: Math.round(compactRadius * (1 - root.expandProgress))
            topRightRadius: Math.round(compactRadius * (1 - root.expandProgress))
            bottomLeftRadius: Math.round(compactRadius + (root.bottomRadius - compactRadius) * root.expandProgress)
            bottomRightRadius: Math.round(compactRadius + (root.bottomRadius - compactRadius) * root.expandProgress)

            // ── Stage 1: Compact View (Fades out quickly on expansion) ──
            Item {
                id: compactView

                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                height: root.compactHeight
                opacity: Math.max(0, 1 - root.expandProgress * 3)
                visible: opacity > 0.01

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    enabled: !root.isExpanded
                    onEntered: {
                        // Prefetch at most every 10 s; the expand path skips a fetch this fresh.
                        const now = Date.now();
                        if (now - root._lastPrefetch < 10000)
                            return ;

                        root._lastPrefetch = now;
                        if (SystemMonitor.isWifi)
                            NetworkService.refresh();

                        if (root.bluetoothError.length === 0)
                            BluetoothService.refresh();

                    }
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.LeftButton)
                            ShellState.openQuickSettingsCapsule("main");

                    }
                    onWheel: (wheel) => {
                        // Settings → Shortcuts → "Open capsules with the wheel"
                        if (!ConfigManager.capsuleWheel) {
                            wheel.accepted = false;
                            return ;
                        }
                        wheel.accepted = true;
                        if (wheel.angleDelta.y < 0)
                            ShellState.openQuickSettingsCapsule("main");
                        else if (wheel.angleDelta.y > 0)
                            ShellState.closeQuickSettingsCapsule();
                    }
                }

                RowLayout {
                    id: compactRow

                    anchors.centerIn: parent
                    spacing: 8
                    // Outer items stay at the capsule's outer end, whichever side it is on
                    LayoutMirroring.enabled: ConfigManager.clockOnRight
                    LayoutMirroring.childrenInherit: true

                    // ── Battery Indicator (hidden on desktop) ──
                    Item {
                        visible: SystemMonitor.hasBattery
                        implicitWidth: batteryCompactRow.implicitWidth
                        implicitHeight: batteryCompactRow.implicitHeight
                        Layout.alignment: Qt.AlignVCenter

                        RowLayout {
                            id: batteryCompactRow

                            spacing: 3

                            SymbolicIcon {
                                iconSize: Theme.iconMd
                                source: {
                                    const p = SystemMonitor.batteryPercent;
                                    if (SystemMonitor.batteryStatusText === "Charging")
                                        return "battery-good-charging-symbolic";

                                    if (p <= 10)
                                        return "battery-empty-symbolic";

                                    if (p <= 25)
                                        return "battery-low-symbolic";

                                    if (p <= 60)
                                        return "battery-good-symbolic";

                                    return "battery-full-symbolic";
                                }
                                iconColor: {
                                    if (SystemMonitor.batteryStatusText === "Charging")
                                        return Theme.colors.success;

                                    if (SystemMonitor.batteryPercent <= 20)
                                        return Theme.colors.danger;

                                    return Theme.notchText;
                                }
                            }

                            Text {
                                text: SystemMonitor.batteryPercent + "%"
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(12)
                                font.weight: Font.Medium
                                color: Theme.notchTextSecondary
                                renderType: Theme.renderType
                            }

                        }

                    }

                    // ── Separator dot ──
                    Rectangle {
                        visible: SystemMonitor.hasBattery
                        width: 3
                        height: 3
                        radius: 1.5
                        color: Theme.notchTextTertiary
                        Layout.alignment: Qt.AlignVCenter
                        opacity: 0.5
                    }

                    // ── Background Apps (System Tray) ──
                    SystemTrayIndicators {
                        Layout.alignment: Qt.AlignVCenter
                    }

                    // ── Volume icon (mutable, clickable to mute) ──
                    Item {
                        implicitWidth: 28
                        implicitHeight: 28
                        Layout.alignment: Qt.AlignVCenter

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.notchRadiusPill
                            color: volumeCompactMa.containsMouse ? Theme.notchSurfaceHover : "transparent"

                            Behavior on color {
                                ColorAnimation {
                                    duration: 80
                                }

                            }

                        }

                        SymbolicIcon {
                            anchors.centerIn: parent
                            iconSize: Theme.iconMd
                            source: root.volumeIconName + "-symbolic"
                            iconColor: root.isMuted ? Theme.colors.danger : Theme.notchText
                        }

                        MouseArea {
                            id: volumeCompactMa

                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true
                            onClicked: root.toggleMute()
                        }

                    }

                    // ── Network icon + SSID ──
                    Item {
                        id: networkCompactSection

                        implicitWidth: (SystemMonitor.isWifi && ssidLabel.visible) ? (netRow.implicitWidth + 14) : 28
                        implicitHeight: 28
                        Layout.alignment: Qt.AlignVCenter

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.notchRadiusPill
                            color: networkCompactMa.containsMouse ? Theme.notchSurfaceHover : "transparent"

                            Behavior on color {
                                ColorAnimation {
                                    duration: 80
                                }

                            }

                        }

                        RowLayout {
                            id: netRow

                            anchors.centerIn: parent
                            spacing: 5

                            // Wi-Fi / Ethernet when there is a link; a crossed globe when
                            // there is none. A link without internet behind it (NetworkManager
                            // says limited or captive portal) keeps its glyph and gets an
                            // amber status dot.
                            Item {
                                implicitWidth: 16
                                implicitHeight: 16

                                SymbolicIcon {
                                    anchors.fill: parent
                                    iconSize: Theme.iconMd
                                    source: !SystemMonitor.isOnline ? "network-offline-symbolic" : (SystemMonitor.isWifi ? "network-wireless-symbolic" : "network-ethernet-symbolic")
                                    iconColor: SystemMonitor.isOnline ? Theme.notchText : Theme.notchTextSecondary
                                }

                                Rectangle {
                                    visible: SystemMonitor.isOnline && SystemMonitor.internet === "limited"
                                    width: 7
                                    height: 7
                                    radius: 3.5
                                    x: parent.width - 5
                                    y: parent.height - 5
                                    color: Theme.colors.warning
                                    border.width: 0
                                }

                            }

                            Text {
                                id: ssidLabel

                                visible: SystemMonitor.isWifi && text.length > 0
                                text: root.wifiSsid
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(12)
                                font.weight: Font.Medium
                                color: Theme.notchText
                                elide: Text.ElideRight
                                Layout.maximumWidth: Math.round(90 * Math.max(1.0, Theme.fontScale))
                                renderType: Theme.renderType
                            }

                        }

                        MouseArea {
                            id: networkCompactMa

                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.LeftButton)
                                    ShellState.toggleQuickSettingsCapsule("wifi");

                            }
                        }

                    }

                    // ── Language badge capsule ──
                    Rectangle {
                        implicitHeight: Math.max(22, langBadgeText.implicitHeight + 4)
                        implicitWidth: Math.max(implicitHeight, langBadgeText.implicitWidth + 12)
                        radius: 6
                        color: langBadgeMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated
                        border.color: Theme.notchBorderSubtle
                        border.width: 1
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            id: langBadgeText

                            anchors.centerIn: parent
                            text: root.activeKeyboardCode
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: Font.DemiBold
                            color: Theme.notchText
                            renderType: Theme.renderType
                        }

                        MouseArea {
                            id: langBadgeMa

                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true
                            onClicked: {
                                Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]);
                            }
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: 80
                            }

                        }

                    }

                }

            }

            // ── Stage 2: Expanded Content ────────────────────────────────────
            Item {
                id: expandedContent

                anchors.fill: parent
                anchors.leftMargin: Theme.qsPadding
                anchors.rightMargin: Theme.qsPadding
                anchors.topMargin: root.contentTopMargin
                anchors.bottomMargin: root.contentBottomMargin
                opacity: Math.max(0, (root.expandProgress - 0.2) / 0.8)
                visible: opacity > 0.01

                MouseArea {
                    anchors.fill: parent
                    enabled: root.isExpanded
                    acceptedButtons: Qt.NoButton
                    onWheel: (wheel) => {
                        // Settings → Shortcuts → "Open capsules with the wheel"
                        if (!ConfigManager.capsuleWheel) {
                            wheel.accepted = false;
                            return ;
                        }
                        wheel.accepted = true;
                        if (wheel.angleDelta.y < 0)
                            ShellState.openQuickSettingsCapsule("main");
                        else if (wheel.angleDelta.y > 0)
                            ShellState.closeQuickSettingsCapsule();
                    }
                }

                // ═════════════════════════════════════════════════════════════
                // PAGE VIEWPORT — main + detail pages slide horizontally (RTL-aware)
                // ═════════════════════════════════════════════════════════════
                Item {
                    id: pageViewport

                    anchors.fill: parent
                    clip: true

                    PageSlot {
                        view: "main"
                        implicitHeight: mainPage.implicitHeight

                        MainPage {
                            id: mainPage

                            width: parent.width
                            qs: root
                        }

                    }

                    PageSlot {
                        view: "wifi"

                        WifiPage {
                            anchors.fill: parent
                            qs: root
                        }

                    }

                    PageSlot {
                        view: "bluetooth"

                        BluetoothPage {
                            anchors.fill: parent
                            qs: root
                        }

                    }

                    PageSlot {
                        view: "audio"

                        AudioPage {
                            anchors.fill: parent
                            qs: root
                        }

                    }

                    PageSlot {
                        view: "power"

                        PowerPage {
                            anchors.fill: parent
                            qs: root
                        }

                    }

                    PageSlot {
                        view: "hotspot"

                        HotspotPage {
                            anchors.fill: parent
                            hotspotAvailable: root.hotspotAvailable
                            hotspotEnabled: root.hotspotEnabled
                            hotspotSsid: root.hotspotSsid
                            hotspotPassword: root.hotspotPassword
                            hotspotIp: root.hotspotIp
                            hotspotDevice: root.hotspotDevice
                            hotspotError: root.hotspotError
                            hotspotSaveSuccess: root.hotspotSaveSuccess
                            hotspotClients: root.hotspotClients
                            actionRunning: NetworkService.hotspotActionRunning
                            configureRunning: NetworkService.hotspotConfigureRunning
                            onBackClicked: ShellState.quickSettingsCapsuleView = "main"
                            onRefreshClicked: NetworkService.refresh()
                            onToggleClicked: root.toggleHotspot()
                            onSaveClicked: (ssid, pwd) => {
                                return root.configureHotspot(ssid, pwd);
                            }
                        }

                    }

                    component PageSlot: Item {
                        property string view: ""
                        readonly property bool current: root.currentView === view
                        readonly property bool isMain: view === "main"

                        width: pageViewport.width
                        height: isMain ? implicitHeight : root.detailPageHeight
                        enabled: current
                        opacity: current ? 1 : 0
                        visible: opacity > 0.01
                        // Main exits toward the reading start; details enter from the reading end.
                        x: current ? 0 : (isMain ? -root.slideSign : root.slideSign) * 36

                        Behavior on x {
                            NumberAnimation {
                                duration: Theme.motionBase
                                easing.type: Theme.easingEnter
                            }

                        }

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.motionBase
                                easing.type: Theme.easingEnter
                            }

                        }

                    }

                }

            }

            Behavior on color {
                ColorAnimation {
                    duration: Theme.motionThemeFade
                    easing.type: Theme.easingTheme
                }

            }

            Behavior on border.color {
                ColorAnimation {
                    duration: Theme.motionThemeFade
                    easing.type: Theme.easingTheme
                }

            }
            // Full border only while (mostly) floating; attached state uses attachedOutline.

        }

    }

    Behavior on pageHeight {
        enabled: root.isExpanded

        NumberAnimation {
            duration: Theme.motionBase
            easing.type: Theme.easingEnter
        }

    }

    Behavior on expandProgress {
        NumberAnimation {
            duration: root.isExpanded ? Theme.motionCapsuleOpen : Theme.motionCapsuleClose
            easing.type: root.isExpanded ? Easing.OutCubic : Easing.OutQuad
        }

    }

}

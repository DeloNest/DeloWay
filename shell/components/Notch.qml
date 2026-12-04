import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../services"

// Smart Notch — centre surface of the unified TopBar window (see TopBar.qml).
// This is a plain Item: it owns no layer surface of its own, so its geometry and the
// side capsules' geometry are always composed in the same frame buffer.
Item {
    id: root

    required property ShellScreen targetScreen
    anchors.fill: parent

    // Exposed to TopBar for the unified input mask / exclusive zone.
    readonly property alias maskItem: notchFrame
    readonly property int reservedZone: Theme.topBarExclusiveZone   // the same expanded: windows never move

    // Dynamic width & height with smooth physics animations
    property bool isExpanded: ShellState.smartNotchExpanded
    property bool isHovered: false

    // State dimensions — authentic macOS NotchNook dropdown card
    readonly property real compactWidth: {
        if (!notchHomeItem) return 200;
        if (notchHomeItem.notificationActive) return Math.round(440 * Math.max(1.0, Theme.fontScale));
        let extra = 0;
        if (ScreenshotManager.isRecording) extra += 115;
        if (LocalSendService.isSending || LocalSendService.isReceiving) extra += 105;
        if (AudioMixerService.hasRecordingStream) extra += 16;
        if (notchHomeItem.hasPlayer) {
            const maxCompact = Math.round((540 + extra) * Math.max(1.0, Theme.fontScale));
            return Math.min(maxCompact, Math.max(320 + extra, (notchHomeItem.workspaceContentWidth || 0) + (notchHomeItem.playerContentWidth || 0) + 48 + extra));
        }
        return Math.max(110 + extra, (notchHomeItem.workspaceContentWidth || 0) + 24 + extra);
    }
    readonly property real compactHeight: Theme.topBarCapsuleHeight
    readonly property real requiredExpandedWidth: Math.max(
        Theme.notchExpandedWidth,
        (notchTabsRow ? notchTabsRow.implicitWidth + 128 : 0),
        (notchHomeExpanded ? notchHomeExpanded.requiredWidth : 0) + 40,
        (notchNotificationsItem ? notchNotificationsItem.requiredWidth : 0) + 40,
        (notchLocalSendItem ? notchLocalSendItem.requiredWidth : 0) + 40,
        (notchAppearanceItem ? notchAppearanceItem.requiredWidth : 0) + 40
    )
    readonly property real expandedWidth: {
        const avail = root.width > 0 ? Math.max(Theme.notchExpandedWidth, root.width - 120) : 1200;
        return Math.round(Math.min(avail, root.requiredExpandedWidth));
    }
    readonly property real activeBodyHeight: {
        if (ShellState.smartNotchTab === 0 && notchHomeExpanded) return notchHomeExpanded.requiredHeight;
        if (ShellState.smartNotchTab === 1 && notchNotificationsItem) return notchNotificationsItem.requiredHeight;
        if (ShellState.smartNotchTab === 2 && notchLocalSendItem) return notchLocalSendItem.requiredHeight;
        if (ShellState.smartNotchTab === 3 && notchAppearanceItem) return notchAppearanceItem.requiredHeight;
        return 124;
    }
    readonly property real baseExpandedHeight: Math.round((notchHeaderBar ? notchHeaderBar.height : 28) + 24 + root.activeBodyHeight)
    property real expandedHeight: baseExpandedHeight
    Behavior on expandedHeight {
        NumberAnimation {
            duration: root.isExpanded ? Theme.motionCapsuleOpen : Theme.motionCapsuleClose
            easing.type: root.isExpanded ? Easing.OutCubic : Easing.OutQuad
        }
    }
    readonly property real earRadius: Theme.notchEarRadius

    Shortcut {
        sequence: "Escape"
        enabled: root.isExpanded
        onActivated: ShellState.closeSmartNotch()
    }

    // Single unified motion driver (200ms open, 160ms close)
    property real expandProgress: root.isExpanded ? 1.0 : 0.0
    Behavior on expandProgress {
        NumberAnimation {
            duration: root.isExpanded ? Theme.motionCapsuleOpen : Theme.motionCapsuleClose
            easing.type: root.isExpanded ? Easing.OutCubic : Easing.OutQuad
        }
    }

    // Compact width changes (idle ↔ music ↔ notification banner) morph smoothly; the side
    // capsules follow automatically through smartNotchCurrentWidth.
    property real animatedCompactWidth: compactWidth
    Behavior on animatedCompactWidth {
        NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter }
    }

    readonly property real currentWidth: {
        const cw = root.animatedCompactWidth || 200;
        const ew = root.expandedWidth || 560;
        const w = cw + (ew - cw) * root.expandProgress;
        return isNaN(w) ? 200 : Math.round(w);
    }
    readonly property real currentHeight: {
        const ch = root.compactHeight || 44;
        const eh = root.expandedHeight || 176;
        const h = ch + (eh - ch) * root.expandProgress;
        return isNaN(h) ? 44 : Math.round(h);
    }
    // Floating panel: it keeps the bar's top margin when open instead of rising to the edge.
    readonly property bool floating: true
    readonly property real currentY: floating ? Theme.topBarMarginTop
                                              : Math.round(Theme.topBarMarginTop * (1.0 - root.expandProgress))

    readonly property real outerWidth: {
        const ow = currentWidth + (root.floating ? 0 : root.earRadius * 2 * root.expandProgress);
        return isNaN(ow) ? 200 : Math.round(ow);
    }

    onOuterWidthChanged: ShellState.smartNotchCurrentWidth = outerWidth
    Component.onCompleted: ShellState.smartNotchCurrentWidth = outerWidth

    onIsExpandedChanged: {
        if (root.isExpanded) {
            ShellState.closeTimeCapsule();
            ShellState.closeQuickSettingsCapsule();
        }
    }

    NotchFrame {
        id: notchFrame
        y: root.currentY
        anchors.horizontalCenter: parent.horizontalCenter
        width: implicitWidth
        height: implicitHeight
        isExpanded: root.isExpanded
        progress: root.expandProgress
        compactHeight: root.compactHeight
        currentWidth: root.currentWidth
        currentHeight: root.currentHeight
        earRadius: root.earRadius
        attached: !root.floating
        bottomRadius: Theme.notchRadiusWindow
        clipContent: true

        // ──────────────────────────────────────────────────────────────────
        // COMPACT MODE — Click to expand
        // ──────────────────────────────────────────────────────────────────
            // Fades on the frame's own progress: gone in the first third of opening,
            // back in the last third of closing — never a blank frame, never clipped content.
            Item {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: root.compactHeight
                opacity: Math.max(0, 1 - root.expandProgress * 3)
                visible: opacity > 0.01

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    z: 0
                    onEntered: root.isHovered = true
                    onExited: root.isHovered = false
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.LeftButton) {
                            ShellState.openSmartNotch();
                        }
                    }
                    onWheel: (wheel) => {
                        // Settings → Shortcuts → "Open capsules with the wheel"
                        if (!ConfigManager.capsuleWheel) { wheel.accepted = false; return; }
                        wheel.accepted = true;
                        if (wheel.angleDelta.y < 0) {
                            ShellState.openSmartNotch();
                        } else if (wheel.angleDelta.y > 0) {
                            ShellState.closeSmartNotch();
                        }
                    }
                }

                NotchHome {
                    id: notchHomeItem
                    anchors.fill: parent
                    expanded: false
                    targetScreen: root.targetScreen
                    z: 1
                }

                // Auto-expand into Tray Tab on file/item drag hover
                DropArea {
                    id: compactDropArea
                    anchors.fill: parent
                    enabled: !root.isExpanded
                    z: 10

                    onEntered: function(drag) {
                        ShellState.setSmartNotchTab(2);
                        ShellState.openSmartNotch();
                    }

                    onDropped: function(drop) {
                        ShellState.setSmartNotchTab(2);
                        ShellState.openSmartNotch();
                        var urls = [];
                        if (drop.hasUrls && drop.urls) {
                            urls = drop.urls;
                        } else if (drop.hasText && drop.text) {
                            urls = [drop.text];
                        }
                        if (urls.length > 0) {
                            LocalSendService.stageFiles(urls);
                            drop.acceptProposedAction();
                        }
                    }
                }
            }

            // ──────────────────────────────────────────────────────────────────
            // EXPANDED MODE — Full 2-tier macOS NotchNook card
            // ──────────────────────────────────────────────────────────────────
            // Laid out once at the open size and revealed by the growing frame (the body
            // clips it): filling the animating frame re-laid it out every frame, so the
            // tabs and the clock overlapped mid-animation and it cost CPU.
            Item {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.expandedWidth
                height: root.expandedHeight
                opacity: Math.max(0, (root.expandProgress - 0.35) / 0.65)
                visible: opacity > 0.01
                enabled: root.isExpanded

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 20
                    anchors.topMargin: 8
                    anchors.bottomMargin: 12
                    spacing: 4
                    // (inherits the reading direction from NotchFrame's bodyContent)

                    // ── TIER 1: Header Bar (Tabs centered, ⚙ on trailing edge) ──
                    Item {
                        id: notchHeaderBar
                        Layout.fillWidth: true
                        readonly property real barH: Math.max(28, notchTabsRow.implicitHeight + 4)
                        Layout.preferredHeight: barH
                        implicitHeight: barH

                        MouseArea {
                            anchors.fill: parent
                            onWheel: (wheel) => {
                                // Settings → Shortcuts → "Open capsules with the wheel"
                                if (!ConfigManager.capsuleWheel) { wheel.accepted = false; return; }
                                wheel.accepted = true;
                                if (wheel.angleDelta.y < 0) {
                                    ShellState.openSmartNotch();
                                } else if (wheel.angleDelta.y > 0) {
                                    ShellState.closeSmartNotch();
                                }
                            }
                        }

                        // Collapse Button on leading edge
                        Rectangle {
                            // Direction via x, not conditional left/right anchors: when the
                            // language flips at runtime both anchors are briefly set, the item
                            // stretches across the header and keeps that width (misplaced icon,
                            // oversized hover area). x + fixed size can't stretch.
                            x: I18n.isRTL ? parent.width - width - 4 : 4
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property real btnSz: Math.max(24, Math.round(24 * Math.max(1.0, Theme.fontScale)))
                            width: btnSz
                            height: btnSz
                            radius: height / 2
                            color: collapseMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                            Text {
                                anchors.centerIn: parent
                                text: "⌃"
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(14)
                                font.weight: Font.Bold
                                color: collapseMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                            }

                            MouseArea {
                                id: collapseMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ShellState.closeSmartNotch()
                            }
                        }

                        // Expanded Tabs Row — centered independently in the Notch header
                        RowLayout {
                            id: notchTabsRow
                            anchors.centerIn: parent
                            spacing: 6

                            // Tab 1: Nook
                            Rectangle {
                                implicitWidth: tab0Row.implicitWidth + 18
                                implicitHeight: Math.max(24, tab0Row.implicitHeight + 6)
                                radius: height / 2
                                color: swipeView.currentIndex === 0
                                       ? Theme.notchSurfaceActive
                                       : (tab0Ma.containsMouse ? Theme.notchSurfaceHover : "transparent")
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                                RowLayout {
                                    id: tab0Row
                                    anchors.centerIn: parent
                                    spacing: 6

                                    SymbolicIcon {
                                        source: "notch-nook"
                                        iconSize: Theme.iconSm
                                        iconColor: (swipeView.currentIndex === 0 || tab0Ma.containsMouse) ? Theme.notchText : Theme.notchTextSecondary
                                    }

                                    Text {
                                        text: I18n.tr("notch_tab_home")
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(12)
                                        font.weight: swipeView.currentIndex === 0 ? Font.DemiBold : Font.Normal
                                        color: (swipeView.currentIndex === 0 || tab0Ma.containsMouse) ? Theme.notchText : Theme.notchTextSecondary
                                    }
                                }

                                MouseArea {
                                    id: tab0Ma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ShellState.setSmartNotchTab(0)
                                }
                            }

                            // Tab 2: Notify
                            Rectangle {
                                implicitWidth: tabNotifyRow.implicitWidth + 18
                                implicitHeight: Math.max(24, tabNotifyRow.implicitHeight + 6)
                                radius: height / 2
                                color: swipeView.currentIndex === 1
                                       ? Theme.notchSurfaceActive
                                       : (tabNotifyMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                                RowLayout {
                                    id: tabNotifyRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    SymbolicIcon {
                                        source: "preferences-system-notifications-symbolic"
                                        iconSize: Theme.iconSm
                                        iconColor: (swipeView.currentIndex === 1 || tabNotifyMa.containsMouse) ? Theme.notchText : Theme.notchTextSecondary
                                    }

                                    Text {
                                        text: I18n.tr("notch_tab_notifications")
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(12)
                                        font.weight: swipeView.currentIndex === 1 ? Font.DemiBold : Font.Normal
                                        color: (swipeView.currentIndex === 1 || tabNotifyMa.containsMouse) ? Theme.notchText : Theme.notchTextSecondary
                                    }

                                    // Unread count badge
                                    Rectangle {
                                        visible: NotificationManager.unreadCount > 0
                                        implicitHeight: Math.max(14, unreadText.implicitHeight + 2)
                                        implicitWidth: Math.max(implicitHeight, unreadText.implicitWidth + 8)
                                        radius: height / 2
                                        color: Theme.inverseSurface
                                        Layout.alignment: Qt.AlignVCenter

                                        Text {
                                            id: unreadText
                                            anchors.centerIn: parent
                                            text: String(NotificationManager.unreadCount)
                                            font.family: Theme.typography.fontFamily
                                            font.pixelSize: Theme.fontSize(9)
                                            font.weight: Font.Bold
                                            color: Theme.inverseText
                                        }
                                    }
                                }

                                MouseArea {
                                    id: tabNotifyMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ShellState.setSmartNotchTab(1)
                                }
                            }

                            // Tab 3: Tray / Share
                            Rectangle {
                                implicitWidth: tab1Row.implicitWidth + 18
                                implicitHeight: Math.max(24, tab1Row.implicitHeight + 6)
                                radius: height / 2
                                color: swipeView.currentIndex === 2
                                       ? Theme.notchSurfaceActive
                                       : (tab1Ma.containsMouse ? Theme.notchSurfaceHover : "transparent")
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                                RowLayout {
                                    id: tab1Row
                                    anchors.centerIn: parent
                                    spacing: 6

                                    SymbolicIcon {
                                        source: "notch-tray"
                                        iconSize: Theme.iconSm
                                        iconColor: (swipeView.currentIndex === 2 || tab1Ma.containsMouse) ? Theme.notchText : Theme.notchTextSecondary
                                    }

                                    Text {
                                        text: I18n.tr("notch_tab_share")
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(12)
                                        font.weight: swipeView.currentIndex === 2 ? Font.DemiBold : Font.Normal
                                        color: (swipeView.currentIndex === 2 || tab1Ma.containsMouse) ? Theme.notchText : Theme.notchTextSecondary
                                    }
                                }

                                MouseArea {
                                    id: tab1Ma
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ShellState.setSmartNotchTab(2)
                                }

                                DropArea {
                                    anchors.fill: parent
                                    onEntered: function(drag) {
                                        ShellState.setSmartNotchTab(2);
                                    }
                                }
                            }

                            // Tab 4: Appearance
                            Rectangle {
                                implicitWidth: tabAppearanceRow.implicitWidth + 18
                                implicitHeight: Math.max(24, tabAppearanceRow.implicitHeight + 6)
                                radius: height / 2
                                color: swipeView.currentIndex === 3
                                       ? Theme.notchSurfaceActive
                                       : (tabAppearanceMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                                RowLayout {
                                    id: tabAppearanceRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    SymbolicIcon {
                                        source: "preferences-desktop-appearance-symbolic"
                                        iconSize: Theme.iconSm
                                        iconColor: (swipeView.currentIndex === 3 || tabAppearanceMa.containsMouse) ? Theme.notchText : Theme.notchTextSecondary
                                    }

                                    Text {
                                        text: I18n.tr("notch_tab_appearance")
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(12)
                                        font.weight: swipeView.currentIndex === 3 ? Font.DemiBold : Font.Normal
                                        color: (swipeView.currentIndex === 3 || tabAppearanceMa.containsMouse) ? Theme.notchText : Theme.notchTextSecondary
                                    }
                                }

                                MouseArea {
                                    id: tabAppearanceMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: ShellState.setSmartNotchTab(3)
                                }
                            }
                        }

                        // Settings Icon (⚙) — Decoupled from tabs, anchored to trailing edge
                        Rectangle {
                            // Trailing edge via x (see collapse button note).
                            x: I18n.isRTL ? 4 : parent.width - width - 4
                            anchors.verticalCenter: parent.verticalCenter
                            readonly property real btnSz: Math.max(24, Math.round(24 * Math.max(1.0, Theme.fontScale)))
                            implicitWidth: btnSz
                            implicitHeight: btnSz
                            radius: height / 2
                            color: gearMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                            SymbolicIcon {
                                anchors.centerIn: parent
                                source: "settings-symbolic"
                                iconSize: Theme.iconSm
                                iconColor: gearMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                            }

                            MouseArea {
                                id: gearMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    ShellState.closeSmartNotch();
                                    ShellState.openSettingsApp();
                                }
                            }
                        }
                    }

                    // ── TIER 2: Body Content (SwipeView) ──────────────────────
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        StackLayout {
                            id: swipeView
                            anchors.fill: parent
                            currentIndex: ShellState.smartNotchTab

                            // Page 0: Nook Tab (Music player + Calendar 50/50 split)
                            NotchHome {
                                id: notchHomeExpanded
                                expanded: true
                                targetScreen: root.targetScreen
                            }

                            // Page 1: Notify Tab (Notification history)
                            NotchNotifications {
                                id: notchNotificationsItem
                            }

                            // Page 2: Tray Tab (Dashed drop container + LocalSend direct inline)
                            NotchLocalSend {
                                id: notchLocalSendItem
                                expanded: true
                            }

                            // Page 3: Appearance Tab (Wallpapers + Themes)
                            NotchAppearance {
                                id: notchAppearanceItem
                            }
                        }
                    }
                }
            }
        }
}

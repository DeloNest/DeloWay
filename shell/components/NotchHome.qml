import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQml.Models
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Hyprland
import "../theme"
import "../services"
import "./notifications"

Item {
    id: root

    property bool expanded: false
    property ShellScreen targetScreen: null
    readonly property HyprlandMonitor hyprMonitor: targetScreen ? Hyprland.monitorFor(targetScreen) : (Hyprland.focusedMonitor || null)

    // Follows the reading direction. LTR islands are pinned where they are needed:
    // the workspace strip (WorkspaceIndicator) and the media transport rows.
    LayoutMirroring.enabled: I18n.isRTL
    LayoutMirroring.childrenInherit: true

    readonly property real workspaceContentWidth: (wsIndicator && wsIndicator.visible) ? wsIndicator.implicitWidth : 0
    readonly property real playerContentWidth: (miniMusicPlayer && hasPlayer) ? miniMusicPlayer.implicitWidth : 0
    readonly property real requiredWidth: root.expanded ? homeDashboard.requiredWidth : 0
    readonly property real requiredHeight: {
        if (!root.expanded) return 0;
        if (root.viewMode === "notification") return Math.max(124, Math.ceil(detailCard.implicitHeight) + 20);
        return homeDashboard.requiredHeight;
    }

    // The music lives here unless Settings put it in the Time capsule (trial: one capsule
    // shows it at a time, never both).
    readonly property bool musicHere: !ConfigManager.musicInTimeCapsule
    readonly property bool hasPlayer: root.musicHere && MusicService.hasPlayer

    // Notification State
    property var activeNotification: null
    property bool notificationActive: false
    property real notifRemainingRatio: 1.0

    // Hovering the banner / detail card pauses the countdown (resumes where it left off).
    readonly property bool notifPaused: bannerCard.hovered || detailCard.hovered

    Connections {
        target: NotificationManager
        function onToastRequested(notif) {
            // DND silences banners; with "Smart Notch Notifications" off the fallback
            // NotificationToast shows them instead (previously both appeared).
            if (ConfigManager.notificationsDnd || !ConfigManager.notchNotifications) return;
            root.activeNotification = notif;
            // Every new notification gets its full display time (was: inherited the
            // remaining time of the previous one because `elapsed` never reset).
            notifTimer.elapsed = 0;
            root.notifRemainingRatio = 1.0;
            root.notificationActive = true;
            notifTimer.restart();
        }
    }

    function dismissActiveNotification() {
        root.notificationActive = false;
    }

    Timer {
        id: notifTimer
        interval: 50
        repeat: true
        running: root.notificationActive && !root.notifPaused
        property int elapsed: 0
        readonly property int duration: ConfigManager.notificationsTimeout || 5000

        onTriggered: {
            elapsed += interval;
            root.notifRemainingRatio = Math.max(0.0, 1.0 - (elapsed / duration));
            if (elapsed >= duration) {
                root.notificationActive = false;
                stop();
            }
        }
    }

    // Active View Mode: notification overrides music, music overrides idle
    readonly property string viewMode: notificationActive ? "notification" : (hasPlayer ? "music" : "idle")

    // =========================================================================
    // VIEW 1: COMPACT MODE (!expanded)
    // =========================================================================
    Item {
        anchors.fill: parent
        visible: !root.expanded

        // 1.1 Compact Notification — shared single-line banner, cross-faded
        NotificationCard {
            id: bannerCard
            anchors.fill: parent
            variant: "banner"
            notif: root.activeNotification
            opacity: root.viewMode === "notification" ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
            onCloseRequested: root.dismissActiveNotification()
        }

        // 1.2 Merged Compact Row: Workspaces + Music Player
        // Physical order kept (workspaces | player) like the rest of the top bar; the
        // player's own text still renders Arabic correctly.
        RowLayout {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, Math.max(80, parent.width - 24))
            spacing: 8
            LayoutMirroring.enabled: false
            LayoutMirroring.childrenInherit: true
            opacity: root.viewMode !== "notification" ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
            z: 1

            // ── SECTION A: Workspaces (Dynamic WorkspaceIndicator) ────────────
            WorkspaceIndicator {
                id: wsIndicator
                visible:        ConfigManager.topBarShowWorkspaces
                hyprMonitor:    root.hyprMonitor
                staticCount:    ConfigManager.workspacesCount
                indicatorStyle: ConfigManager.workspaceIndicatorStyle || "icons"
                reduceMotion:   false
                Layout.alignment: Qt.AlignVCenter
            }

            // ── SECTION B: Subtle Divider (Visible when player or live activity is present) ─
            Rectangle {
                visible: (root.hasPlayer || ScreenshotManager.isRecording || LocalSendService.isSending || LocalSendService.isReceiving) && wsIndicator.visible
                Layout.preferredWidth: 1
                Layout.preferredHeight: 20
                Layout.alignment: Qt.AlignVCenter
                color: Theme.notchBorder
            }


            // ── SECTION C: Mini Music Player ──────────────────────────────
            MiniMusicPlayer {
                id: miniMusicPlayer
                visible: root.hasPlayer
                animate: !root.expanded
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
            }

            // ── SECTION D: Screen Recording Live Activity Pill ────────────
            Rectangle {
                id: recordingPill
                visible: ScreenshotManager.isRecording
                Layout.alignment: Qt.AlignVCenter
                implicitHeight: 24
                implicitWidth: recRow.implicitWidth + 14
                radius: 12
                color: Theme.notchSurfaceElevated
                border.width: 1
                border.color: Theme.notchBorder

                RowLayout {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: 6

                    // Pulsating Red Dot (<= 7px, strictly semantic compliant)
                    Rectangle {
                        implicitWidth: 7
                        implicitHeight: 7
                        radius: 3.5
                        color: Theme.colors.urgent
                        Layout.alignment: Qt.AlignVCenter

                        SequentialAnimation on opacity {
                            running: ScreenshotManager.isRecording && !root.expanded
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.3; duration: 600; easing.type: Easing.InOutQuad }
                            NumberAnimation { to: 1.0; duration: 600; easing.type: Easing.InOutQuad }
                        }
                    }

                    // Timer Counter
                    Text {
                        text: {
                            const sec = ScreenshotManager.recordElapsed;
                            const m = Math.floor(sec / 60);
                            const s = sec % 60;
                            return (m < 10 ? "0" + m : m) + ":" + (s < 10 ? "0" + s : s);
                        }
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        font.weight: Font.DemiBold
                        renderType: Theme.renderType
                        color: Theme.notchText
                        Layout.alignment: Qt.AlignVCenter
                    }

                    // Stop Button (■)
                    Rectangle {
                        implicitWidth: 16
                        implicitHeight: 16
                        radius: 3
                        color: recStopHover.containsMouse ? Theme.notchSurfaceHover : "transparent"
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            anchors.centerIn: parent
                            text: "■"
                            font.pixelSize: 12
                            color: Theme.notchText
                            renderType: Theme.renderType
                        }

                        MouseArea {
                            id: recStopHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ScreenshotManager.stopRecording()
                        }
                    }
                }
            }

            // ── SECTION E: LocalSend Transfer Pill ────────────────────────
            Rectangle {
                id: transferPill
                visible: LocalSendService.isSending || LocalSendService.isReceiving
                Layout.alignment: Qt.AlignVCenter
                implicitHeight: 24
                implicitWidth: transRow.implicitWidth + 14
                radius: 12
                color: Theme.notchSurfaceElevated
                border.width: 1
                border.color: Theme.notchBorder

                RowLayout {
                    id: transRow
                    anchors.centerIn: parent
                    spacing: 6

                    SymbolicIcon {
                        iconSize: Theme.iconSm
                        source: LocalSendService.isSending ? "document-send-symbolic" : "document-receive-symbolic"
                        iconColor: Theme.notchText
                        Layout.alignment: Qt.AlignVCenter
                    }

                    // Mini Progress Bar
                    Rectangle {
                        implicitWidth: 32
                        implicitHeight: 4
                        radius: 2
                        color: Theme.notchBorder
                        Layout.alignment: Qt.AlignVCenter
                        clip: true

                        Rectangle {
                            height: parent.height
                            width: Math.max(2, Math.round(parent.width * Math.max(0.0, Math.min(1.0, LocalSendService.transferProgress || 0.0))))
                            radius: 2
                            color: Theme.notchText
                        }
                    }

                    // Percentage Text
                    Text {
                        text: Math.round((LocalSendService.transferProgress || 0.0) * 100) + "%"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        font.weight: Font.DemiBold
                        renderType: Theme.renderType
                        color: Theme.notchText
                        Layout.alignment: Qt.AlignVCenter
                    }
                }
            }

            // ── SECTION F: Privacy Indicator Dot (Active Microphone) ──────
            Rectangle {
                visible: AudioMixerService.hasRecordingStream
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 6
                implicitHeight: 6
                radius: 3
                color: Theme.notchText
                opacity: 0.9
            }
        }
    }

    // =========================================================================
    // VIEW 2: EXPANDED MODE (expanded)
    // =========================================================================
    Item {
        anchors.fill: parent
        visible: root.expanded

        // 2.1 Expanded Notification — full card, cross-faded with the home view
        NotificationCard {
            id: detailCard
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 24
            anchors.rightMargin: 24
            variant: "card"
            iconSize: 40
            maxBodyLines: 4
            alwaysShowClose: true
            notif: root.activeNotification
            opacity: root.viewMode === "notification" ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
            onCloseRequested: root.dismissActiveNotification()
        }

        // 2.2 Expanded Main View (Split: Music/Clock on Start + Calendar Strip on End)
        HomeDashboard {
            id: homeDashboard
            anchors.fill: parent
            showMusic: root.musicHere
            active: root.expanded && ShellState.smartNotchExpanded && ShellState.smartNotchTab === 0
            opacity: root.viewMode !== "notification" ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
        }
    }
}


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
    readonly property real leftPaneWidth: Math.round(260 * Math.max(1.0, Theme.fontScale))
    readonly property real calMinWidth: calMonthText.implicitWidth + 10 + calDaysRow.implicitWidth
    readonly property real requiredWidth: {
        if (!root.expanded) return 0;
        const rightW = Math.max(240, calMinWidth, calEventsRow.implicitWidth);
        return Math.ceil(20 + root.leftPaneWidth + 24 + rightW);
    }
    readonly property real requiredHeight: {
        if (!root.expanded) return 0;
        if (root.viewMode === "notification") return Math.max(124, Math.ceil(detailCard.implicitHeight) + 20);
        const leftH = root.viewMode === "idle" ? idleCol.implicitHeight : musicRow.implicitHeight;
        const rightH = calCol.implicitHeight;
        return Math.max(124, Math.ceil(Math.max(leftH, rightH)) + 20);
    }

    // Time & Date state
    property date currentTime: new Date()
    // Only the expanded Home tab shows the seconds clock / day strip; ticking while hidden
    // dirtied the whole TopBar surface every second.
    Timer {
        interval: 1000
        running: root.expanded && ShellState.smartNotchExpanded && ShellState.smartNotchTab === 0
        repeat: true
        triggeredOnStart: true
        onTriggered: root.currentTime = new Date()
    }

    // MPRIS Active Player tracking
    property var activePlayer: null
    readonly property bool hasPlayer: activePlayer !== null && (activePlayer.isPlaying || (activePlayer.trackTitle && activePlayer.trackTitle.trim().length > 0))
    readonly property bool isMusicPlaying: hasPlayer && activePlayer.isPlaying
    // Transport controls follow what the player actually supports (calling previous()/next()
    // on a player that can't do it only logged a warning).
    readonly property bool canPrev: hasPlayer && Boolean(activePlayer.canGoPrevious)
    readonly property bool canNext: hasPlayer && Boolean(activePlayer.canGoNext)
    readonly property bool canPlay: hasPlayer && (Boolean(activePlayer.canPlay) || Boolean(activePlayer.canTogglePlaying))
    readonly property bool canPause: hasPlayer && (Boolean(activePlayer.canPause) || Boolean(activePlayer.canTogglePlaying))
    readonly property bool canToggle: isMusicPlaying ? canPause : canPlay

    property real trackPosition: (activePlayer && activePlayer.position !== undefined) ? activePlayer.position : 0
    property real trackLength: (activePlayer && activePlayer.length !== undefined) ? activePlayer.length : 0
    property bool isScrubbing: false
    property real scrubValue: 0

    function formatTime(sec) {
        if (!sec || isNaN(sec) || sec <= 0) return "0:00";
        const m = Math.floor(sec / 60);
        const s = Math.floor(sec % 60);
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    Timer {
        id: positionTimer
        interval: 500
        repeat: true
        running: root.expanded && root.isMusicPlaying && !root.isScrubbing
        onTriggered: {
            if (root.activePlayer && root.activePlayer.position !== undefined) {
                root.trackPosition = root.activePlayer.position;
            }
        }
    }

    function isRecognizedMusicPlayer(p) {
        if (!p) return false;
        const d = (p.desktopEntry || "").toLowerCase().replace(/\.desktop$/, "");
        const id = (p.identity || "").toLowerCase();
        const dbus = (p.dbusName || "").toLowerCase();

        // 1. Browser blocklist: web media sessions (TikTok, YouTube tabs, video ads)
        const browserBlocklist = [
            "brave", "chrome", "chromium", "firefox", "opera", "vivaldi",
            "edge", "epiphany", "zen", "floorp", "librewolf", "tor"
        ];
        for (let i = 0; i < browserBlocklist.length; i++) {
            const b = browserBlocklist[i];
            if (d.includes(b) || id.includes(b) || dbus.includes(b)) {
                return false;
            }
        }

        // 2. Recognized dedicated music players allowlist
        const musicAllowlist = [
            "spotify", "amberol", "rhythmbox", "strawberry", "clementine",
            "elisa", "audacious", "lollypop", "feishin", "cmus", "mpd",
            "deadbeef", "tauon", "tidal", "deezer", "apple", "quodlibet",
            "sayonara", "cantata", "pragha", "gmusicbrowser", "vlc", "mpv"
        ];

        // 3. User preferred player override
        const pref = (ConfigManager.musicPreferredPlayer || "auto").toLowerCase().replace(/\.desktop$/, "");
        if (pref !== "auto" && (d.includes(pref) || id.includes(pref) || dbus.includes(pref))) {
            return true;
        }

        for (let i = 0; i < musicAllowlist.length; i++) {
            const m = musicAllowlist[i];
            if (d.includes(m) || id.includes(m) || dbus.includes(m)) {
                return true;
            }
        }

        return false;
    }

    function playerHasMedia(p) {
        if (!p || !root.isRecognizedMusicPlayer(p)) return false;
        if (p.isPlaying) return true;
        if (p.trackTitle && p.trackTitle.trim().length > 0) return true;
        return false;
    }

    function updateActivePlayer() {
        if (!Mpris.players || !Mpris.players.values) {
            activePlayer = null;
            return;
        }
        const values = Mpris.players.values;
        if (!values || values.length === 0) {
            activePlayer = null;
            return;
        }

        const pref = ConfigManager.musicPreferredPlayer || "auto";

        // 1. Priority 0: Preferred player if specified and currently active with media
        if (pref !== "auto") {
            const prefClean = pref.toLowerCase().replace(/\.desktop$/, "");
            for (let i = 0; i < values.length; i++) {
                const p = values[i];
                if (!p) continue;
                const dEntry = (p.desktopEntry || "").toLowerCase().replace(/\.desktop$/, "");
                const ident = (p.identity || "").toLowerCase();
                if (dEntry === prefClean || ident === prefClean || (dEntry && prefClean.includes(dEntry))) {
                    if (root.playerHasMedia(p)) {
                        if (activePlayer !== p) activePlayer = p;
                        return;
                    }
                }
            }
        }

        // 2. Priority 1 (Auto): Check if any recognized music player is actively playing
        for (let i = 0; i < values.length; i++) {
            const p = values[i];
            if (p && root.isRecognizedMusicPlayer(p) && p.isPlaying) {
                if (activePlayer !== p) {
                    activePlayer = p;
                }
                return;
            }
        }

        // 3. Priority 2: If current activePlayer is still in values and has media, keep it (prevent jumping upon pause)
        if (activePlayer && root.playerHasMedia(activePlayer)) {
            for (let i = 0; i < values.length; i++) {
                if (values[i] === activePlayer) {
                    return;
                }
            }
        }

        // 4. Priority 3: Fallback to any player that has media loaded (e.g. paused music app)
        for (let i = 0; i < values.length; i++) {
            if (root.playerHasMedia(values[i])) {
                activePlayer = values[i];
                return;
            }
        }

        // 5. Default state: No player has active media or playback
        activePlayer = null;
    }

    Connections {
        target: ConfigManager
        function onMusicPreferredPlayerChanged() {
            root.updateActivePlayer();
        }
    }

    Instantiator {
        model: Mpris.players
        delegate: Connections {
            target: modelData
            function onIsPlayingChanged() {
                root.updateActivePlayer();
            }
            function onPlaybackStateChanged() {
                root.updateActivePlayer();
            }
            function onTrackTitleChanged() {
                root.updateActivePlayer();
            }
            function onTrackArtistChanged() {
                root.updateActivePlayer();
            }
            function onTrackAlbumChanged() {
                root.updateActivePlayer();
            }
            function onTrackArtUrlChanged() {
                root.updateActivePlayer();
            }
            function onCanGoPreviousChanged() {}
            function onCanGoNextChanged() {}
            function onCanPlayChanged() {}
            function onCanPauseChanged() {}
            function onCanTogglePlayingChanged() {}
        }
        onObjectAdded: root.updateActivePlayer()
        onObjectRemoved: root.updateActivePlayer()
    }

    Connections {
        target: Mpris.players
        function onValuesChanged() {
            root.updateActivePlayer();
        }
    }

    Component.onCompleted: {
        root.updateActivePlayer();
    }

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

    // Calendar helper functions (100% NotchNook matching)
    function getMonthName() {
        const monthsEn = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
        const monthsAr = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"];
        return I18n.isRTL ? monthsAr[root.currentTime.getMonth()] : monthsEn[root.currentTime.getMonth()];
    }

    function getDaysStrip() {
        const days = [];
        const dayNamesEn = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];
        const dayNamesAr = ["أحد", "إثنين", "ثلاثاء", "أربعاء", "خميس", "جمعة", "سبت"];
        const dayAbbrAr = ["أح", "إث", "ثل", "أر", "خم", "جم", "سب"];
        for (let offset = -3; offset <= 3; offset++) {
            const d = new Date(root.currentTime.getFullYear(), root.currentTime.getMonth(), root.currentTime.getDate() + offset);
            const dayIdx = d.getDay();
            days.push({
                dayOffset: offset,
                dayNumber: d.getDate(),
                dayName: I18n.isRTL ? dayNamesAr[dayIdx] : dayNamesEn[dayIdx],
                dayAbbr: I18n.isRTL ? dayAbbrAr[dayIdx] : dayNamesEn[dayIdx].substring(0, 1),
                isToday: offset === 0
            });
        }
        return days;
    }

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
            RowLayout {
                id: miniMusicPlayer
                visible: root.hasPlayer
                spacing: 6
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter

                // Mini Album Art
                Rectangle {
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: 8
                    clip: true
                    color: Theme.notchSurfaceElevated

                    Image {
                        id: compactCoverArt
                        anchors.fill: parent
                        source: (root.activePlayer && root.activePlayer.trackArtUrl) ? root.activePlayer.trackArtUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(64, 64)
                        asynchronous: true
                        visible: status === Image.Ready && source.toString().length > 0 && root.hasPlayer
                    }

                    SymbolicIcon {
                        anchors.centerIn: parent
                        iconSize: Theme.iconLg
                        source: "applications-multimedia"
                        iconColor: Theme.notchTextSecondary
                        visible: !compactCoverArt.visible
                    }
                }

                // Track Title
                Text {
                    horizontalAlignment: Text.AlignLeft   // reading start (mirrored in Arabic)
                    text: root.activePlayer && root.activePlayer.trackTitle ? root.activePlayer.trackTitle : I18n.tr("notch_now_playing")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(14)
                    font.weight: Font.DemiBold
                    renderType: Theme.renderType
                    color: Theme.notchText
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    Layout.maximumWidth: Math.round(170 * Math.max(1.0, Theme.fontScale))
                }

                // Mini Waveform Visualizer (Apple Dynamic Island style)
                Row {
                    id: miniWaveform
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2
                    height: 14

                    Repeater {
                        model: [
                            { dur1: 420, dur2: 360, minH: 3, maxH: 14 },
                            { dur1: 300, dur2: 480, minH: 4, maxH: 10 },
                            { dur1: 520, dur2: 280, minH: 3, maxH: 14 },
                            { dur1: 360, dur2: 440, minH: 4, maxH: 8 }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: 2
                            radius: 1
                            color: Theme.notchText
                            anchors.bottom: parent.bottom
                            height: root.isMusicPlaying ? barAnim.val : modelData.minH

                            QtObject {
                                id: barAnim
                                property real val: modelData.minH
                                SequentialAnimation on val {
                                    running: root.isMusicPlaying && !root.expanded
                                    loops: Animation.Infinite
                                    NumberAnimation { to: modelData.maxH; duration: modelData.dur1; easing.type: Easing.InOutQuad }
                                    NumberAnimation { to: modelData.minH; duration: modelData.dur2; easing.type: Easing.InOutQuad }
                                }
                            }
                        }
                    }
                }

                // Mini Controls: Previous, Play/Pause, Next
                RowLayout {
                    spacing: 4
                    LayoutMirroring.enabled: false
                    LayoutMirroring.childrenInherit: false

                    // Previous
                    Rectangle {
                        implicitWidth: 24
                        implicitHeight: 24
                        radius: 12
                        color: prevHover.containsMouse ? Theme.notchSurfaceHover : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                        SymbolicIcon {
                            anchors.centerIn: parent
                            iconSize: Theme.iconSm
                            source: "media-skip-backward-symbolic"
                            iconColor: !prevHover.enabled ? Theme.notchTextTertiary : (prevHover.containsMouse ? Theme.notchText : Theme.notchTextSecondary)
                        }

                        MouseArea {
                            id: prevHover
                            enabled: root.canPrev
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.LeftButton && root.activePlayer) {
                                    root.activePlayer.previous();
                                }
                            }
                        }
                    }

                    // Play / Pause
                    Rectangle {
                        implicitWidth: 26
                        implicitHeight: 26
                        radius: 13
                        color: playPauseHover.containsMouse ? Theme.notchSurfaceHover : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                        SymbolicIcon {
                            anchors.centerIn: parent
                            iconSize: Theme.iconSm
                            source: root.activePlayer && root.activePlayer.isPlaying ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                            iconColor: Theme.notchText
                        }

                        MouseArea {
                            id: playPauseHover
                            enabled: root.canToggle
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.LeftButton && root.activePlayer) {
                                    if (root.activePlayer.isPlaying) {
                                        if (root.activePlayer.canPause) root.activePlayer.pause();
                                        else root.activePlayer.togglePlaying();
                                    } else {
                                        if (root.activePlayer.canPlay) root.activePlayer.play();
                                        else root.activePlayer.togglePlaying();
                                    }
                                }
                            }
                        }
                    }

                    // Next
                    Rectangle {
                        implicitWidth: 24
                        implicitHeight: 24
                        radius: 12
                        color: nextHover.containsMouse ? Theme.notchSurfaceHover : "transparent"
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                        SymbolicIcon {
                            anchors.centerIn: parent
                            iconSize: Theme.iconSm
                            source: "media-skip-forward-symbolic"
                            iconColor: !nextHover.enabled ? Theme.notchTextTertiary : (nextHover.containsMouse ? Theme.notchText : Theme.notchTextSecondary)
                        }

                        MouseArea {
                            id: nextHover
                            enabled: root.canNext
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.LeftButton && root.activePlayer) {
                                    root.activePlayer.next();
                                }
                            }
                        }
                    }
                }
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
        RowLayout {
            id: expandedRow
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            anchors.topMargin: 6
            anchors.bottomMargin: 12
            spacing: 24
            opacity: root.viewMode !== "notification" ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }

            // ── LEFT: Music Player (or Clock when idle) ──
            Item {
                Layout.preferredWidth: root.leftPaneWidth
                Layout.fillHeight: true

                // Sub-view: Music Playing
                RowLayout {
                    id: musicRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 14
                    visible: root.viewMode === "music"

                    // Album Artwork
                    Rectangle {
                        implicitWidth: 72
                        implicitHeight: 72
                        radius: 16
                        clip: true
                        color: Theme.notchSurfaceElevated
                        border.color: Theme.notchBorderSubtle
                        border.width: 1
                        Layout.alignment: Qt.AlignVCenter

                        Image {
                            id: expCoverArt
                            anchors.fill: parent
                            source: (root.activePlayer && root.activePlayer.trackArtUrl) ? root.activePlayer.trackArtUrl : ""
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(144, 144)
                            asynchronous: true
                            visible: status === Image.Ready && source.toString().length > 0 && root.hasPlayer
                        }

                        // Monochrome integration overlay (softens saturation into neutral OLED aesthetic)
                        Rectangle {
                            anchors.fill: parent
                            color: Theme.notchBackground
                            opacity: 0.16
                            visible: expCoverArt.visible
                        }

                        SymbolicIcon {
                            anchors.centerIn: parent
                            iconSize: 32
                            source: "applications-multimedia"
                            iconColor: Theme.notchTextTertiary
                            visible: !expCoverArt.visible
                        }
                    }

                    // Track Info & Borderless Controls
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 3

                        // Track Title
                        Text {
                            horizontalAlignment: Text.AlignLeft   // reading start (mirrored in Arabic)
                            text: root.activePlayer && root.activePlayer.trackTitle ? root.activePlayer.trackTitle : I18n.tr("notch_now_playing")
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(15)
                            font.weight: Font.Bold
                            renderType: Theme.renderType
                            color: Theme.notchText
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        // Album Title (Line 2)
                        Text {
                            horizontalAlignment: Text.AlignLeft   // reading start (mirrored in Arabic)
                            text: (root.activePlayer && root.activePlayer.trackAlbum)
                                  ? root.activePlayer.trackAlbum
                                  : ((root.activePlayer && root.activePlayer.trackArtist) ? root.activePlayer.trackArtist : I18n.tr("notch_music_fallback"))
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            renderType: Theme.renderType
                            color: Theme.notchTextSecondary
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        // Artist Name (Line 3)
                        Text {
                            horizontalAlignment: Text.AlignLeft   // reading start (mirrored in Arabic)
                            text: root.activePlayer && root.activePlayer.trackArtist ? root.activePlayer.trackArtist : "—"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(11)
                            renderType: Theme.renderType
                            color: Theme.notchTextTertiary
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        // ── Interactive Timeline / Scrubber ──
                        Item {
                            id: timelineItem
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            implicitHeight: scrubTrackWrap.height + 2 + scrubTimesRow.implicitHeight
                            visible: root.hasPlayer
                            opacity: (!root.activePlayer || !timelineItem.isSeekable) ? 0.45 : 1.0
                            Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

                            LayoutMirroring.enabled: false
                            LayoutMirroring.childrenInherit: true

                            readonly property bool isSeekable: Boolean(root.activePlayer && root.activePlayer.canSeek && root.trackLength > 0)

                            focus: timelineItem.isSeekable
                            activeFocusOnTab: timelineItem.isSeekable

                            function commitSeek() {
                                if (timelineItem.isSeekable) {
                                    const targetSec = root.scrubValue * root.trackLength;
                                    root.activePlayer.position = targetSec;
                                    root.trackPosition = targetSec;
                                }
                            }

                            Keys.onLeftPressed: (event) => {
                                if (!timelineItem.isSeekable) return;
                                const step = Math.max(1, root.trackLength * 0.05);
                                root.scrubValue = Math.max(0, (root.trackPosition - step) / root.trackLength);
                                commitSeek();
                                event.accepted = true;
                            }
                            Keys.onRightPressed: (event) => {
                                if (!timelineItem.isSeekable) return;
                                const step = Math.max(1, root.trackLength * 0.05);
                                root.scrubValue = Math.min(1, (root.trackPosition + step) / root.trackLength);
                                commitSeek();
                                event.accepted = true;
                            }
                            Keys.onPressed: (event) => {
                                if (event.key === Qt.Key_Home) {
                                    if (!timelineItem.isSeekable) return;
                                    root.scrubValue = 0;
                                    commitSeek();
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_End) {
                                    if (!timelineItem.isSeekable) return;
                                    root.scrubValue = Math.max(0, (root.trackLength - 1) / root.trackLength);
                                    commitSeek();
                                    event.accepted = true;
                                }
                            }

                            // 24px hit area container for easy clicking/dragging while keeping 2px/4px visual track
                            Item {
                                id: scrubTrackWrap
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                height: 24

                                Rectangle {
                                    id: scrubBar
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    height: (scrubMa.containsMouse || root.isScrubbing) ? 4 : 2
                                    radius: 2
                                    color: (scrubMa.containsMouse || root.isScrubbing) ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated
                                    border.color: (scrubMa.pressed || timelineItem.activeFocus) ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                                    border.width: 1
                                    Behavior on height { NumberAnimation { duration: Theme.motionFast } }
                                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.top: parent.top
                                        anchors.bottom: parent.bottom
                                        width: Math.max(0, Math.min(parent.width, parent.width * (root.isScrubbing ? root.scrubValue : (root.trackLength > 0 ? (root.trackPosition / root.trackLength) : 0))))
                                        radius: 2
                                        color: Theme.notchText
                                    }
                                }

                                // Scrubber thumb
                                Rectangle {
                                    readonly property real fillW: Math.max(0, Math.min(scrubBar.width, scrubBar.width * (root.isScrubbing ? root.scrubValue : (root.trackLength > 0 ? (root.trackPosition / root.trackLength) : 0))))
                                    x: Math.max(0, Math.min(scrubBar.width - width, fillW - width / 2))
                                    anchors.verticalCenter: scrubBar.verticalCenter
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: Theme.notchText
                                    border.color: Theme.notchBackground
                                    border.width: 1
                                    opacity: (scrubMa.containsMouse || root.isScrubbing || timelineItem.activeFocus) && timelineItem.isSeekable ? 1.0 : 0.0
                                    Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
                                }

                                MouseArea {
                                    id: scrubMa
                                    anchors.fill: parent
                                    hoverEnabled: timelineItem.isSeekable
                                    enabled: timelineItem.isSeekable
                                    cursorShape: timelineItem.isSeekable ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    preventStealing: true

                                    function updatePreview(mouseX) {
                                        const ratio = Math.max(0, Math.min(1, mouseX / scrubTrackWrap.width));
                                        root.scrubValue = ratio;
                                    }

                                    onPressed: (mouse) => {
                                        timelineItem.forceActiveFocus();
                                        root.isScrubbing = true;
                                        updatePreview(mouse.x);
                                    }
                                    onPositionChanged: (mouse) => {
                                        if (root.isScrubbing) {
                                            updatePreview(mouse.x);
                                        }
                                    }
                                    onReleased: {
                                        if (root.isScrubbing) {
                                            timelineItem.commitSeek();
                                            root.isScrubbing = false;
                                        }
                                    }
                                    onCanceled: {
                                        root.isScrubbing = false;
                                    }
                                }
                            }

                            // Time Labels: Elapsed on left, Total on right
                            RowLayout {
                                id: scrubTimesRow
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: scrubTrackWrap.bottom
                                anchors.topMargin: -2
                                visible: root.trackLength > 0

                                Text {
                                    text: root.formatTime(root.isScrubbing ? (root.scrubValue * root.trackLength) : root.trackPosition)
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(9)
                                    color: Theme.notchTextTertiary
                                    renderType: Theme.renderType
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: root.formatTime(root.trackLength)
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(9)
                                    color: Theme.notchTextTertiary
                                    renderType: Theme.renderType
                                }
                            }
                        }

                        // Playback Controls Row: Previous, Play/Pause, Next
                        RowLayout {
                            spacing: 8
                            Layout.topMargin: 4
                            LayoutMirroring.enabled: false
                            LayoutMirroring.childrenInherit: false

                            // Previous
                            Rectangle {
                                implicitWidth: 32
                                implicitHeight: 32
                                radius: 16
                                color: prevExpHover.containsMouse ? Theme.notchSurfaceHover : "transparent"
                                border.color: prevExpHover.containsMouse ? Theme.notchBorderHighlight : "transparent"
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                                SymbolicIcon {
                                    anchors.centerIn: parent
                                    source: "media-skip-backward-symbolic"
                                    iconSize: Theme.iconMd
                                    iconColor: !prevExpHover.enabled ? Theme.notchTextTertiary : (prevExpHover.containsMouse ? Theme.notchText : Theme.notchTextSecondary)
                                }

                                MouseArea {
                                    id: prevExpHover
                                    enabled: root.canPrev
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton
                                    onClicked: if (root.activePlayer) root.activePlayer.previous()
                                }
                            }

                            // Play / Pause (Prominent central control)
                            Rectangle {
                                implicitWidth: 36
                                implicitHeight: 36
                                radius: 18
                                color: playExpHover.containsMouse ? Theme.notchSurfaceElevated : Theme.notchSurface
                                border.color: playExpHover.containsMouse ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                                SymbolicIcon {
                                    anchors.centerIn: parent
                                    source: (root.activePlayer && root.activePlayer.isPlaying) ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                                    iconSize: Theme.iconMd
                                    iconColor: Theme.notchText
                                }

                                MouseArea {
                                    id: playExpHover
                                    enabled: root.canToggle
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton
                                    onClicked: {
                                        if (root.activePlayer && root.canToggle) {
                                            if (root.activePlayer.isPlaying) {
                                                if (root.activePlayer.canPause) root.activePlayer.pause();
                                                else root.activePlayer.togglePlaying();
                                            } else {
                                                if (root.activePlayer.canPlay) root.activePlayer.play();
                                                else root.activePlayer.togglePlaying();
                                            }
                                        }
                                    }
                                }
                            }

                            // Next
                            Rectangle {
                                implicitWidth: 32
                                implicitHeight: 32
                                radius: 16
                                color: nextExpHover.containsMouse ? Theme.notchSurfaceHover : "transparent"
                                border.color: nextExpHover.containsMouse ? Theme.notchBorderHighlight : "transparent"
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                                SymbolicIcon {
                                    anchors.centerIn: parent
                                    source: "media-skip-forward-symbolic"
                                    iconSize: Theme.iconMd
                                    iconColor: !nextExpHover.enabled ? Theme.notchTextTertiary : (nextExpHover.containsMouse ? Theme.notchText : Theme.notchTextSecondary)
                                }

                                MouseArea {
                                    id: nextExpHover
                                    enabled: root.canNext
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton
                                    onClicked: if (root.activePlayer) root.activePlayer.next()
                                }
                            }
                        }
                    }
                }

                // Sub-view: Digital Clock & Date (When idle)
                ColumnLayout {
                    id: idleCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    visible: root.viewMode === "idle"

                    RowLayout {
                        spacing: 8
                        Text {
                            text: I18n.clockDigits(root.currentTime)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(32)
                            font.weight: Font.Bold
                            renderType: Theme.renderType
                            color: Theme.notchText
                        }

                        ColumnLayout {
                            spacing: 0
                            Text {
                                text: I18n.meridiem(root.currentTime)
                                visible: text.length > 0
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(11)
                                font.weight: Font.Bold
                                color: Theme.notchText
                            }
                            Text {
                                text: I18n.digits(":" + String(root.currentTime.getSeconds()).padStart(2, "0"))
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(11)
                                color: Theme.notchTextTertiary
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        elide: Text.ElideRight
                        text: I18n.fullDateText(root.currentTime)
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(12)
                        renderType: Theme.renderType
                        color: Theme.notchTextSecondary
                    }

                    // Quick Music Launcher button
                    Rectangle {
                        implicitHeight: Math.max(28, playMusicRow.implicitHeight + 10)
                        implicitWidth: playMusicRow.implicitWidth + Theme.space24
                        radius: height / 2
                        color: playMusicMa.pressed ? Theme.notchSurfaceActive : (playMusicMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated)
                        border.color: playMusicMa.containsMouse ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                        border.width: 1
                        Layout.topMargin: 4
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                        RowLayout {
                            id: playMusicRow
                            anchors.centerIn: parent
                            spacing: 6

                            SymbolicIcon {
                                iconSize: Theme.iconSm
                                source: "media-playback-start-symbolic"
                                iconColor: Theme.notchText
                            }

                            Text {
                                text: I18n.isRTL ? "تشغيل الموسيقى" : "Play Music"
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(11)
                                font.weight: Font.DemiBold
                                color: Theme.notchText
                            }
                        }

                        MouseArea {
                            id: playMusicMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.LeftButton) {
                                    ConfigManager.launchMusic();
                                }
                            }
                        }
                    }
                }
            }

            // ── RIGHT: Calendar Strip ──
            ColumnLayout {
                id: calCol
                Layout.fillWidth: true
                Layout.minimumWidth: root.calMinWidth
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                // Top: Month name + Horizontal Days Strip
                RowLayout {
                    id: calTopRow
                    Layout.fillWidth: true
                    spacing: 10

                    // Large Month Label (e.g. Jul / سبتمبر)
                    Text {
                        id: calMonthText
                        text: root.getMonthName()
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(24)
                        font.weight: Font.Bold
                        renderType: Theme.renderType
                        color: Theme.notchText
                        Layout.alignment: Qt.AlignVCenter
                    }

                    // 7-Day Horizontal Strip
                    RowLayout {
                        id: calDaysRow
                        Layout.fillWidth: true
                        spacing: 7

                        Repeater {
                            model: root.getDaysStrip()

                            // Equal columns: today is marked by a filled circle behind its
                            // number, not by a longer name and a bigger font that shifted the row.
                            delegate: ColumnLayout {
                                id: dayCol
                                required property var modelData
                                readonly property bool today: dayCol.modelData.isToday
                                spacing: 2
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 30

                                Text {
                                    text: dayCol.modelData.dayAbbr.toUpperCase()
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(12)
                                    font.weight: dayCol.today ? Font.DemiBold : Font.Normal
                                    color: dayCol.today ? Theme.notchText : Theme.notchTextTertiary
                                    renderType: Theme.renderType
                                    Layout.alignment: Qt.AlignHCenter
                                }

                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    radius: 14
                                    color: dayCol.today ? Theme.notchSurfaceActive : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: I18n.digits(dayCol.modelData.dayNumber)
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(15)
                                        font.weight: dayCol.today ? Font.DemiBold : Font.Normal
                                        font.features: { "tnum": 1 }
                                        color: dayCol.today
                                               ? Theme.notchText
                                               : (dayCol.modelData.dayOffset === -2 ? Theme.calendarPast : (dayCol.modelData.dayOffset === 2 ? Theme.calendarFuture : Theme.notchTextTertiary))
                                        renderType: Theme.renderType
                                    }
                                }
                            }
                        }
                    }
                }

                // Bottom: Calendar Icon + "Nothing for today" status
                RowLayout {
                    id: calEventsRow
                    spacing: 6
                    Layout.alignment: Qt.AlignHCenter

                    SymbolicIcon {
                        iconSize: Theme.iconSm
                        source: "x-office-calendar-symbolic"
                        iconColor: Theme.notchTextTertiary
                    }

                    Text {
                        text: I18n.tr("notch_today_events")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(12)
                        renderType: Theme.renderType
                        color: Theme.notchTextTertiary
                    }
                }
            }
        }
    }
}


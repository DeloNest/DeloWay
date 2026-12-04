import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"

// HomeDashboard — the open "home" of a capsule: the music player (or the clock and a
// "Play music" button when nothing plays) next to the month and its seven-day strip.
// Moved out of NotchHome unchanged, so the Notch and the Time capsule look the same.
Item {
    id: root

    // false = this capsule does not show the music (the clock view instead).
    property bool showMusic: true
    // true while on screen: drives the seconds clock and the position timer.
    property bool active: false

    // The player (MusicService picks it for the whole shell).
    readonly property var activePlayer: MusicService.player
    readonly property bool hasPlayer: MusicService.hasPlayer
    readonly property bool isMusicPlaying: MusicService.isPlaying
    readonly property bool canPrev: MusicService.canPrev
    readonly property bool canNext: MusicService.canNext
    readonly property bool canToggle: MusicService.canToggle

    readonly property string viewMode: (root.showMusic && root.hasPlayer) ? "music" : "idle"

    readonly property real leftPaneWidth: Math.round(260 * Math.max(1.0, Theme.fontScale))
    readonly property real calMinWidth: calMonthText.implicitWidth + 10 + calDaysRow.implicitWidth
    readonly property real requiredWidth: Math.ceil(20 + root.leftPaneWidth + 24 + Math.max(240, root.calMinWidth, calEventsRow.implicitWidth))
    readonly property real requiredHeight: {
        const leftH = root.viewMode === "idle" ? idleCol.implicitHeight : musicRow.implicitHeight;
        return Math.max(124, Math.ceil(Math.max(leftH, calCol.implicitHeight)) + 20);
    }

    // Time & Date
    property date currentTime: new Date()
    Timer {
        interval: 1000
        running: root.active
        repeat: true
        triggeredOnStart: true
        onTriggered: root.currentTime = new Date()
    }

    property real trackPosition: (activePlayer && activePlayer.position !== undefined) ? activePlayer.position : 0
    readonly property real trackLength: MusicService.length
    property bool isScrubbing: false
    property real scrubValue: 0
    function formatTime(sec) { return MusicService.formatTime(sec); }
    Timer {
        interval: 500
        repeat: true
        running: root.active && root.isMusicPlaying && !root.isScrubbing
        onTriggered: root.trackPosition = MusicService.position()
    }
    Connections {
        target: MusicService
        function onPlayerChanged() { root.trackPosition = MusicService.position(); }
        function onTitleChanged() { root.trackPosition = MusicService.position(); }
    }

    function getMonthName() {
        return (I18n.isRTL ? I18n.arMonths : ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"])[root.currentTime.getMonth()];
    }
    function getDaysStrip() {
        const days = [];
        const dayNamesEn = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];
        const dayAbbrAr = ["أح", "إث", "ثل", "أر", "خم", "جم", "سب"];
        for (let offset = -3; offset <= 3; offset++) {
            const d = new Date(root.currentTime.getFullYear(), root.currentTime.getMonth(), root.currentTime.getDate() + offset);
            days.push({
                dayOffset: offset,
                dayNumber: d.getDate(),
                dayAbbr: I18n.isRTL ? dayAbbrAr[d.getDay()] : dayNamesEn[d.getDay()].substring(0, 1),
                isToday: offset === 0
            });
        }
        return days;
    }

    RowLayout {
        id: expandedRow
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 6
        anchors.bottomMargin: 12
        spacing: 24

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

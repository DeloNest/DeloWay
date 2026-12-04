import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"

// MiniMusicPlayer — the compact "now playing" row (cover · title · waveform · ⏮ ⏯ ⏭).
// One component for every capsule that shows the music folded (moved out of NotchHome
// unchanged, so it looks the same wherever it is).
RowLayout {
    id: root

    // The player (MusicService picks it for the whole shell).
    readonly property var activePlayer: MusicService.player
    readonly property bool hasPlayer: MusicService.hasPlayer
    readonly property bool isMusicPlaying: MusicService.isPlaying
    readonly property bool canPrev: MusicService.canPrev
    readonly property bool canNext: MusicService.canNext
    readonly property bool canToggle: MusicService.canToggle
    // Waveform bars move only while this is on screen and playing.
    property bool animate: true

    spacing: 6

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
                        running: root.isMusicPlaying && root.animate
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

import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../services"
import ".."

// QSSlider — [mute/icon button] [ track ········ 62% ] [›]
// • Fill grows from the icon's side: the reading-start edge (right in Arabic), and the
//   percentage sits at the far end.
// • Drag, click-to-seek, or wheel (±5%). Value text uses tabular digits (no jitter).
// • Local `dragValue` keeps the thumb glued to the pointer while the backend catches up.
Item {
    id: root

    property real value: 0            // 0..1
    property string iconName: ""
    property bool muted: false
    property bool enabledControl: true
    property bool hasDetails: false
    property bool hasAction: false
    property string actionIconName: ""
    property bool actionActive: false
    property string actionTooltip: ""
    property string label: ""         // accessible name, shown when hovering the icon

    signal moved(real value)
    signal iconClicked()
    signal detailsRequested()
    signal actionClicked()

    implicitHeight: 36
    opacity: enabledControl ? 1 : 0.45

    LayoutMirroring.enabled: I18n.isRTL
    LayoutMirroring.childrenInherit: true

    property bool dragging: false
    property real dragValue: 0
    readonly property real shown: dragging ? dragValue : Math.max(0, Math.min(1, value))
    property real animated: shown
    Behavior on animated { enabled: !root.dragging; NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }

    RowLayout {
        anchors.fill: parent
        spacing: 8

        // Icon button (mute toggle)
        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 32
            implicitHeight: 32
            radius: 16
            // Flat: the icon is part of the slider, a mute switch only on hover.
            color: iconMa.containsMouse ? Theme.qsTileBackgroundHover : "transparent"
            border.width: 0
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

            SymbolicIcon {
                anchors.centerIn: parent
                iconSize: 18
                // Same outline family as the tiles, whatever name the page passes.
                source: {
                    const n = root.iconName.toLowerCase();
                    if (n.startsWith("audio-volume")) return n.includes("muted") ? "qs-speaker-muted"
                                                            : (n.includes("low") || n.includes("medium") ? "qs-speaker-low" : "qs-speaker-high");
                    if (n.includes("microphone")) return "qs-mic";
                    if (n.includes("brightness")) return "qs-sun";
                    return root.iconName;
                }
                iconColor: root.muted ? Theme.notchTextSecondary : Theme.notchText
            }
            MouseArea {
                id: iconMa
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.enabledControl
                cursorShape: Qt.PointingHandCursor
                onClicked: root.iconClicked()
            }
        }

        // Track
        Rectangle {
            id: track
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            implicitHeight: 30
            radius: 15
            color: trackMa.containsMouse || root.dragging ? Theme.qsSliderTrackHover : Theme.qsSliderTrack
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            clip: true

            // Geometry inside the track is placed explicitly (rtl below), not by mirroring,
            // so the fill, the number and the pointer maths always agree.
            LayoutMirroring.enabled: false
            LayoutMirroring.childrenInherit: true
            readonly property bool rtl: I18n.isRTL

            Timer {
                id: throttleTimer
                interval: 50
                repeat: false
                onTriggered: root.moved(root.dragValue)
            }

            // Fill from the reading-start edge. Its rounded end is the handle: the faint dot
            // that used to sit on it ran into the percentage near 100 %.
            Rectangle {
                id: fill
                x: track.rtl ? track.width - width : 0
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(height, Math.round(track.width * root.animated))
                radius: track.radius
                color: Theme.qsSliderFill
                opacity: root.muted ? 0.35 : 1
                Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
            }

            Text {
                id: valueText
                x: track.rtl ? 12 : track.width - width - 12
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.digits(Math.round(root.shown * 100)) + "%"
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(10)
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                // Dark on the fill once the fill reaches the middle of the number, light on
                // the empty track before that (measured, not guessed).
                readonly property real mid: x + width / 2
                readonly property bool onFill: track.rtl ? fill.x <= mid : fill.x + fill.width >= mid
                color: (onFill && !root.muted) ? Theme.qsSliderIconActive : Theme.notchTextSecondary
                renderType: Theme.renderType
            }

            MouseArea {
                id: trackMa
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.enabledControl
                cursorShape: Qt.PointingHandCursor
                preventStealing: true

                function valueAt(mx) {
                    const v = mx / track.width;
                    return Math.max(0, Math.min(1, track.rtl ? 1 - v : v));
                }
                onPressed: (m) => {
                    root.dragging = true;
                    root.dragValue = valueAt(m.x);
                    if (!throttleTimer.running) throttleTimer.start();
                }
                onPositionChanged: (m) => {
                    if (!pressed) return;
                    root.dragValue = valueAt(m.x);
                    if (!throttleTimer.running) throttleTimer.start();
                }
                onReleased: {
                    if (throttleTimer.running) throttleTimer.stop();
                    root.moved(root.dragValue);
                    root.dragging = false;
                }
                onCanceled: {
                    if (throttleTimer.running) throttleTimer.stop();
                    root.moved(root.dragValue);
                    root.dragging = false;
                }
                onWheel: (w) => {
                    const step = w.angleDelta.y > 0 ? 0.05 : -0.05;
                    root.moved(Math.max(0, Math.min(1, root.value + step)));
                }
            }
        }

        // Action button (e.g. Night Light) or Details chevron (output devices…)
        Rectangle {
            visible: root.hasDetails || root.hasAction
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: root.hasAction ? 36 : 30
            implicitHeight: root.hasAction ? 36 : 30
            radius: width / 2
            color: root.hasAction
                   ? (root.actionActive ? Theme.qsTileActive
                      : (actionMa.containsMouse ? Theme.qsTileBackgroundHover : Theme.qsTileBackground))
                   : (actionMa.containsMouse ? Theme.qsTileBackgroundHover : "transparent")
            border.color: root.hasAction
                          ? (root.actionActive ? "transparent" : Theme.qsTileBorder)
                          : "transparent"
            border.width: root.hasAction ? 1 : 0
            scale: actionMa.pressed ? 0.94 : 1.0
            Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

            SymbolicIcon {
                anchors.centerIn: parent
                iconSize: root.hasAction ? 16 : 13
                source: root.hasAction ? root.actionIconName : (I18n.isRTL ? "go-previous-symbolic" : "go-next-symbolic")
                iconColor: root.hasAction
                           ? (root.actionActive ? Theme.qsTileIconActive : Theme.notchText)
                           : Theme.notchTextSecondary
            }
            MouseArea {
                id: actionMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.hasAction)
                        root.actionClicked();
                    else
                        root.detailsRequested();
                }
            }
        }
    }
}

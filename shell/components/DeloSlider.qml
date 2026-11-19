import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"

// DeloSlider — Universal LTR Throttled Slider Component
// • Strict LTR direction: bars run left-to-right in both Arabic and English.
// • Coalesced updates: throttled to <=20Hz (50ms interval) during active drag to
//   prevent audio stutter and IPC flooding, with guaranteed immediate commit on release.
// • 24px interactive hit area, accessible keyboard navigation, and Western digits.
Item {
    id: root

    property real value: 0.0          // from .. to
    property real from: 0.0
    property real to: 1.0
    property real stepSize: 0.01
    property bool enabledControl: true
    property real trackHeight: 4
    property real thumbDiameter: 14
    property real hitAreaHeight: 24
    property bool showValueLabel: false
    property string valueSuffix: "%"
    property int valuePrecision: 0

    signal moved(real value)
    signal committed(real value)

    // Force strict LTR geometry regardless of app or system locale
    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true

    implicitWidth: 160
    implicitHeight: Math.max(root.hitAreaHeight, root.thumbDiameter)
    opacity: root.enabledControl ? 1.0 : 0.4
    activeFocusOnTab: root.enabledControl

    readonly property real span: Math.max(0.0001, root.to - root.from)
    readonly property real normalizedValue: Math.max(0.0, Math.min(1.0, (root.value - root.from) / root.span))

    property bool dragging: false
    property real dragNormalized: 0.0
    readonly property real activeNormalized: root.dragging ? root.dragNormalized : root.normalizedValue
    readonly property real activeValue: root.from + root.activeNormalized * root.span

    // Throttled update timer: guarantees <= 20 IPC updates per second during active scrubbing
    Timer {
        id: throttleTimer
        interval: 50
        repeat: false
        onTriggered: {
            root.moved(root.activeValue);
        }
    }

    function _clampAndStep(rawVal) {
        let v = Math.max(root.from, Math.min(root.to, rawVal));
        if (root.stepSize > 0) {
            v = Math.round((v - root.from) / root.stepSize) * root.stepSize + root.from;
            v = Math.max(root.from, Math.min(root.to, v));
        }
        return v;
    }

    function _setFromFraction(fraction, isRelease) {
        const clampedF = Math.max(0.0, Math.min(1.0, fraction));
        const rawVal = root.from + clampedF * root.span;
        const finalVal = _clampAndStep(rawVal);
        root.dragNormalized = Math.max(0.0, Math.min(1.0, (finalVal - root.from) / root.span));

        if (isRelease) {
            if (throttleTimer.running) throttleTimer.stop();
            root.moved(finalVal);
            root.committed(finalVal);
        } else {
            if (!throttleTimer.running) {
                throttleTimer.start();
            }
        }
    }

    // Keyboard support
    Keys.onLeftPressed: (event) => {
        if (!root.enabledControl) return;
        event.accepted = true;
        const delta = root.stepSize > 0 ? root.stepSize : root.span * 0.05;
        const next = _clampAndStep(root.value - delta);
        root.moved(next);
        root.committed(next);
    }
    Keys.onRightPressed: (event) => {
        if (!root.enabledControl) return;
        event.accepted = true;
        const delta = root.stepSize > 0 ? root.stepSize : root.span * 0.05;
        const next = _clampAndStep(root.value + delta);
        root.moved(next);
        root.committed(next);
    }
    Keys.onPressed: (event) => {
        if (!root.enabledControl) return;
        if (event.key === Qt.Key_Home) {
            event.accepted = true;
            root.moved(root.from);
            root.committed(root.from);
        } else if (event.key === Qt.Key_End) {
            event.accepted = true;
            root.moved(root.to);
            root.committed(root.to);
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: Theme.space8
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true

        // Interactive Track Area
        Item {
            id: trackContainer
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Background Groove
            Rectangle {
                id: trackBg
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: root.trackHeight
                radius: root.trackHeight / 2
                color: Theme.notchSurfaceActive
                border.color: (sliderMouse.containsMouse || root.dragging || root.activeFocus) ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                border.width: 1

                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                // Filled LTR Progress Bar
                Rectangle {
                    id: trackFill
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.max(0, parent.width * root.activeNormalized)
                    radius: root.trackHeight / 2
                    color: Theme.inverseSurface

                    Behavior on width {
                        enabled: !root.dragging
                        NumberAnimation { duration: Theme.motionFast; easing.type: Theme.easingEnter }
                    }
                }
            }

            // Draggable Thumb Knob
            Rectangle {
                id: thumb
                width: root.thumbDiameter
                height: root.thumbDiameter
                radius: root.thumbDiameter / 2
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(trackContainer.width - width, (trackContainer.width - width) * root.activeNormalized))
                color: Theme.inverseSurface
                border.color: Theme.notchBorderHighlight
                border.width: 1

                scale: root.dragging ? 1.25 : (sliderMouse.containsMouse ? 1.15 : 1.0)
                Behavior on scale { NumberAnimation { duration: Theme.motionFast } }
                Behavior on x {
                    enabled: !root.dragging
                    NumberAnimation { duration: Theme.motionFast; easing.type: Theme.easingEnter }
                }
            }

            // Expanded 24px Hit Area
            MouseArea {
                id: sliderMouse
                anchors.fill: parent
                hoverEnabled: root.enabledControl
                enabled: root.enabledControl
                cursorShape: root.enabledControl ? Qt.PointingHandCursor : Qt.ArrowCursor
                preventStealing: true

                onPressed: (mouse) => {
                    root.forceActiveFocus();
                    root.dragging = true;
                    const f = (mouse.x - root.thumbDiameter / 2) / Math.max(1, trackContainer.width - root.thumbDiameter);
                    root._setFromFraction(f, false);
                }

                onPositionChanged: (mouse) => {
                    if (root.dragging) {
                        const f = (mouse.x - root.thumbDiameter / 2) / Math.max(1, trackContainer.width - root.thumbDiameter);
                        root._setFromFraction(f, false);
                    }
                }

                onReleased: (mouse) => {
                    if (root.dragging) {
                        const f = (mouse.x - root.thumbDiameter / 2) / Math.max(1, trackContainer.width - root.thumbDiameter);
                        root._setFromFraction(f, true);
                        root.dragging = false;
                    }
                }

                onCanceled: {
                    if (root.dragging) {
                        if (throttleTimer.running) throttleTimer.stop();
                        root.moved(root.activeValue);
                        root.committed(root.activeValue);
                        root.dragging = false;
                    }
                }

                onWheel: (wheel) => {
                    if (!root.enabledControl) return;
                    const delta = wheel.angleDelta.y > 0 ? (root.stepSize > 0 ? root.stepSize : root.span * 0.05)
                                                         : -(root.stepSize > 0 ? root.stepSize : root.span * 0.05);
                    const next = root._clampAndStep(root.value + delta);
                    root.moved(next);
                    root.committed(next);
                }
            }
        }

        // Value Label (optional)
        Text {
            id: labelText
            visible: root.showValueLabel
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 38
            horizontalAlignment: Text.AlignRight
            text: {
                let disp = root.activeValue;
                if (root.valueSuffix === "%" && root.to === 1.0) {
                    disp = disp * 100;
                }
                const formatted = root.valuePrecision > 0 ? disp.toFixed(root.valuePrecision) : Math.round(disp).toString();
                return I18n.digits(formatted) + root.valueSuffix;
            }
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(12)
            font.weight: Font.DemiBold
            color: Theme.notchText
            renderType: Theme.renderType
        }
    }
}

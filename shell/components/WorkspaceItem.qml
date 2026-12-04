import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../theme"
import "../services"

// WorkspaceItem — one workspace in the collapsed Notch.
//
// Two styles:
//   "icons":          App icons only (circle or pill). The empty active workspace grows into
//                     the same active circle as "numbers_icons" (same motion when switching),
//                     with a small dot inside instead of the number. No numbers anywhere.
//   "numbers_icons":  Workspace number AND app icons on each visible workspace.
//                     Empty active workspace shows the number alone in the active pill.
//
// Layout contract: implicitWidth depends ONLY on (style, isActive, hasTops, shownIcons) —
// never on hover. Every hover effect is a transform, colour or opacity change.
Item {
    id: root

    // Required from WorkspaceIndicator
    property int    wsId:          1
    property bool   isActive:      false
    property bool   hasTops:       false
    property var    tops:          []
    property string primaryIcon:   ""
    property string secondaryIcon: ""
    property string style:         "icons"          // "icons" | "numbers_icons"
    property bool   reduceMotion:  false

    signal switchRequested(int id)
    signal closeAllRequested(int id)

    // ── Derived state ─────────────────────────────────────────────────────
    readonly property bool isEmpty: !isActive && !hasTops
    // Active with no window, in the icons style: the active circle with a dot inside.
    readonly property bool isEmptyActive: isActive && !hasTops && style === "icons"
    // Hover is meaningful only for active / occupied workspaces.
    readonly property bool hovered: wsMA.containsMouse && !isEmpty

    readonly property int shownIcons: {
        if (!hasTops) return 0;
        if (primaryIcon.length > 0 && secondaryIcon.length > 0 && tops.length >= 2) return 2;
        if (primaryIcon.length > 0) return 1;
        return 0;
    }

    readonly property int ic1Sz: Theme.wsIconSizeSingle
    readonly property int ic2Sz: Theme.wsIconSizeDouble
    readonly property int icOff: Theme.wsIconOverlapOffset
    readonly property int clusterW: shownIcons >= 2 ? (ic2Sz + icOff) : (shownIcons === 1 ? ic1Sz : 0)
    readonly property int clusterH: shownIcons >= 2 ? ic2Sz : ic1Sz

    readonly property int pillW: {
        if (style === "numbers_icons") {
            if (shownIcons === 0)
                return Math.max(Theme.wsPillBase, Math.ceil(numberMetrics.advanceWidth + 16));
            return 10 + Math.ceil(numberMetrics.advanceWidth) + Theme.wsPillIconGap + clusterW + 10;
        }
        // style === "icons" — an empty active workspace is the active circle, exactly as
        // in "numbers_icons", so switching moves the same way in both styles.
        if (shownIcons === 0)
            return Theme.wsPillBase;
        if (shownIcons === 1)
            return Theme.wsCircleSize;
        return clusterW + 14;
    }

    // Slot size — the ONLY thing the row layout sees.
    readonly property int slotW: {
        if (isActive) return pillW;
        if (!hasTops) return Theme.wsEmptySlot;
        if (style === "numbers_icons") return pillW;
        return shownIcons >= 2 ? (clusterW + 14) : Theme.wsCircleSize;
    }
    readonly property int shapeW: {
        if (isActive) return pillW;
        if (!hasTops) return Theme.wsDotSize;
        if (style === "numbers_icons") return pillW;
        return shownIcons >= 2 ? (clusterW + 14) : Theme.wsCircleSize;
    }
    readonly property int shapeH: {
        if (isActive) return Theme.wsPillHeight;
        if (!hasTops) return Theme.wsDotSize;
        return Theme.wsCircleSize;
    }

    implicitWidth: slotW
    implicitHeight: Theme.wsPillHeight          // constant row height
    Behavior on implicitWidth {
        enabled: !root.reduceMotion
        NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter }
    }

    TextMetrics {
        id: numberMetrics
        font.family: Theme.typography.fontFamily
        font.pixelSize: Theme.fontSize(14)
        font.weight: Font.Bold
        text: (I18n.arabicDigits, I18n.digits(root.wsId))
    }

    // ── Shape ─────────────────────────────────────────────────────────────
    Rectangle {
        id: shape
        anchors.centerIn: parent
        width: root.shapeW
        height: root.shapeH
        radius: height / 2
        antialiasing: true

        Behavior on width  { enabled: !root.reduceMotion; NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
        Behavior on height { enabled: !root.reduceMotion; NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }

        color: root.isActive ? Theme.wsActiveBg
             : root.hasTops  ? (root.hovered ? Theme.notchSurfaceActive : Theme.wsOccupiedBg)
             : Theme.wsEmptyBg
        Behavior on color { ColorAnimation { duration: Theme.motionFast; easing.type: Theme.easingEnter } }

        // Hover is a colour change only: a scale transform resampled the app icons inside
        // and made them soft.

        // Active pill hover: tonal veil (works in both themes: veil uses the pill's text colour)
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: root.isActive
            color: Theme.wsActiveText
            opacity: root.hovered ? 0.08 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
        }

        // ── Style: "icons" ───────────────────────────────────────────────
        // App icons ONLY, centered in the circle or pill. No numbers anywhere!
        IconCluster {
            // Whole-pixel position: centring an even cluster in an odd shape put icons on
            // half pixels, which blurs them.
            x: Math.round((shape.width - width) / 2)
            y: Math.round((shape.height - height) / 2)
            visible: root.style === "icons" && root.shownIcons > 0
            ringColor: root.isActive ? Theme.wsActiveBg : shape.color
        }

        // Empty active workspace (icons style): a dot where "numbers_icons" shows the number.
        Rectangle {
            anchors.centerIn: parent
            visible: root.isEmptyActive
            width: Theme.wsDotSize
            height: Theme.wsDotSize
            radius: width / 2
            color: Theme.wsActiveText
            opacity: root.shapeW >= Theme.wsPillBase - 2 ? 0.55 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
        }

        // ── Style: "numbers_icons" ───────────────────────────────────────
        // Case A: number alone (empty active workspace)
        Text {
            anchors.centerIn: parent
            visible: root.style === "numbers_icons" && root.shownIcons === 0
            text: (I18n.arabicDigits, I18n.digits(root.wsId))
            font: numberMetrics.font
            color: root.isActive ? Theme.wsActiveText : Theme.notchText
            renderType: Theme.renderType
        }

        // Case B: number + icons (occupied active or inactive workspace)
        Row {
            anchors.centerIn: parent
            spacing: Theme.wsPillIconGap
            visible: root.style === "numbers_icons" && root.shownIcons > 0
            LayoutMirroring.enabled: I18n.isRTL
            LayoutMirroring.childrenInherit: true

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: (I18n.arabicDigits, I18n.digits(root.wsId))
                font: numberMetrics.font
                color: root.isActive ? Theme.wsActiveText : Theme.notchText
                renderType: Theme.renderType
            }
            IconCluster {
                anchors.verticalCenter: parent.verticalCenter
                ringColor: root.isActive ? Theme.wsActiveBg : shape.color
            }
        }
    }

    // ── Icon cluster (1 icon, or 2 overlapping with a separator ring) ─────
    component IconCluster: Item {
        id: cluster
        property color ringColor: "transparent"
        width: root.clusterW
        height: root.clusterH

        AppIcon {
            x: 0
            y: Math.round((cluster.height - iconSize) / 2)
            iconSize: root.shownIcons >= 2 ? root.ic2Sz : root.ic1Sz
            source: root.primaryIcon
            visible: root.primaryIcon.length > 0
        }
        Item {
            x: root.icOff
            width: root.ic2Sz
            height: root.ic2Sz
            visible: root.shownIcons >= 2 && root.secondaryIcon.length > 0

            Rectangle {
                anchors.fill: parent
                anchors.margins: -2
                radius: width / 2
                color: cluster.ringColor
            }
            AppIcon {
                anchors.fill: parent
                iconSize: root.ic2Sz
                source: root.secondaryIcon
            }
        }
    }

    // ── Input ─────────────────────────────────────────────────────────────
    // Constant geometry (no hover-dependent margins → no enter/leave flicker loop).
    // Extends half the row spacing on each side so small dots are easy to click
    // without ever overlapping a neighbour's target.
    MouseArea {
        id: wsMA
        anchors.fill: parent
        anchors.leftMargin: -Math.floor(Theme.wsIndicatorSpacing / 2)
        anchors.rightMargin: -Math.floor(Theme.wsIndicatorSpacing / 2)
        hoverEnabled: !root.isEmpty
        cursorShape: root.isEmpty ? Qt.ArrowCursor : Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) root.switchRequested(root.wsId);
            else if (root.hasTops) root.closeAllRequested(root.wsId);
        }
    }

    // ── Appear animation (new extra workspaces) ──────────────────────────
    opacity: 1
    Component.onCompleted: if (!root.reduceMotion) appearAnim.running = true
    ParallelAnimation {
        id: appearAnim
        NumberAnimation { target: root; property: "opacity"; from: 0; to: 1; duration: Theme.motionBase; easing.type: Theme.easingEnter }
        NumberAnimation { target: root; property: "scale"; from: 0.6; to: 1; duration: Theme.motionBase; easing.type: Theme.easingEnter }
    }
}

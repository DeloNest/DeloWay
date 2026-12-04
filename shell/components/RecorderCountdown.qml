import QtQuick
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../services"

// RecorderCountdown — the 3 · 2 · 1 before a recording starts (centre of the screen,
// clicks pass through). record.sh hides it before the first frame is captured.
PanelWindow {
    id: root

    required property ShellScreen targetScreen
    screen: targetScreen

    implicitWidth: 180
    implicitHeight: 180
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}

    WlrLayershell.namespace: "deloway:recorder-countdown"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property int n: ScreenshotManager.recordCountdown
    visible: n > 0 || disc.opacity > 0.01

    Rectangle {
        id: disc
        anchors.centerIn: parent
        width: 150
        height: 150
        radius: 75
        color: Theme.capsuleFill
        border.color: Theme.capsuleBorder
        border.width: 1
        opacity: root.n > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

        Text {
            id: num
            anchors.centerIn: parent
            text: I18n.digits(Math.max(1, root.n))
            font.family: Theme.typography.fontFamily
            font.pixelSize: 72
            font.weight: Font.Bold
            color: Theme.notchText
            renderType: Theme.renderType
        }
        // Each new number pops in.
        SequentialAnimation {
            id: pop
            NumberAnimation { target: num; property: "scale"; from: 1.35; to: 1; duration: 260; easing.type: Easing.OutCubic }
        }
    }
    onNChanged: if (n > 0) pop.restart()
}

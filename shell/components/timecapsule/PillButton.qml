import QtQuick
import "../../theme"
import ".."

// PillButton — compact rounded action. `primary` = solid high-contrast (white/black in
// dark, slate/white in light); otherwise a translucent neutral surface.
Rectangle {
    id: root

    property string text: ""
    property string iconName: ""
    property bool primary: false
    property bool selected: false
    property int fontSize: 10
    property real minHeight: 24
    signal clicked()

    implicitWidth: Math.max(implicitHeight, row.implicitWidth + (text.length > 0 ? 18 : 8))
    implicitHeight: Math.max(root.minHeight, row.implicitHeight + 6)
    radius: height / 2

    readonly property bool strong: primary || selected
    // A selected choice is a "selection" (the functional accent on colour themes); a primary
    // action stays neutral (white on dark, slate on light) in every theme.
    readonly property color strongFill: selected ? Theme.qsTileActive : Theme.inverseSurface
    readonly property color strongInk: selected ? Theme.qsTileIconActive : Theme.inverseText
    color: strong ? (ma.pressed ? Theme.primaryHover : root.strongFill)
                  : (ma.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated)
    border.color: strong ? "transparent" : Theme.notchBorderSubtle
    border.width: 1
    opacity: enabled ? 1 : 0.4
    scale: ma.pressed ? 0.96 : 1
    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
        SymbolicIcon {
            visible: root.iconName.length > 0
            anchors.verticalCenter: parent.verticalCenter
            iconSize: Theme.iconSm
            source: root.iconName
            iconColor: root.strong ? root.strongInk : Theme.notchText
        }
        Text {
            visible: root.text.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(root.fontSize)
            font.weight: Font.DemiBold
            color: root.strong ? root.strongInk : Theme.notchText
            renderType: Theme.renderType
        }
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}

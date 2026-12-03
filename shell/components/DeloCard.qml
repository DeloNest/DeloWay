import QtQuick
import "../theme"

// Selectable card of the Setup Wizard. Soft translucent surface; the chosen card gets a
// brighter surface, a fine border and a small check mark (no thick frame).
Rectangle {
    id: root

    property bool hoverable: false
    property bool selected: false
    property int cardRadius: 18

    signal clicked()

    readonly property bool hovered: root.hoverable && mouseArea.containsMouse

    radius: root.cardRadius
    color: root.selected ? Qt.alpha(Theme.colors.text, !Theme.isDark ? 0.10 : 0.12)
         : root.hovered ? Qt.alpha(Theme.colors.text, !Theme.isDark ? 0.07 : 0.08)
         : Qt.alpha(Theme.colors.text, !Theme.isDark ? 0.04 : 0.045)
    border.width: 1
    border.color: root.selected ? Qt.alpha(Theme.colors.text, 0.55)
                : Qt.alpha(Theme.colors.text, root.hovered ? 0.14 : 0.07)
    scale: mouseArea.pressed ? 0.985 : (root.hovered && !root.selected ? 1.012 : 1)

    Behavior on color { ColorAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Behavior on border.color { ColorAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    // Check mark in the top corner of the chosen card (mirrors with the layout).
    Rectangle {
        z: 10
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 12
        width: 22; height: 22; radius: 11
        color: Theme.inverseSurface
        opacity: root.selected ? 1 : 0
        scale: root.selected ? 1 : 0.5
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutBack } }
        Text {
            anchors.centerIn: parent
            text: "✓"
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: Theme.inverseText
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: root.hoverable
        hoverEnabled: root.hoverable
        cursorShape: root.hoverable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}

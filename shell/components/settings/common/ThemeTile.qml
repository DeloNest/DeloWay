import QtQuick
import QtQuick.Layouts
import "../../../theme"
import "../../../services"

// One "More themes" palette in Settings → Appearance: three swatches of the theme's own
// colours (background, card, accent) and its name. Click, Enter or Space applies it; the
// applied one is outlined (the selection outline is a functional use of the accent).
Rectangle {
    id: root

    required property string themeId
    readonly property var pv: ThemeRegistry.preview(themeId)
    readonly property bool applied: Theme.themeName === themeId

    implicitWidth: 156
    implicitHeight: content.implicitHeight + Theme.space16
    radius: Theme.notchRadiusCard
    color: tileMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface
    border.width: (root.applied || root.activeFocus) ? 2 : 1
    border.color: root.applied ? Theme.selectionOutline
                  : (root.activeFocus ? Theme.focusRing : Theme.notchBorderSubtle)
    activeFocusOnTab: true

    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

    Keys.onReturnPressed: ConfigManager.setTheme(root.themeId)
    Keys.onEnterPressed: ConfigManager.setTheme(root.themeId)
    Keys.onSpacePressed: ConfigManager.setTheme(root.themeId)

    ColumnLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Theme.space8
        spacing: Theme.space6

        // Swatches: the theme's background with a card on it and the accent dot.
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 34
            radius: Theme.radiusSmall
            color: root.pv.base
            border.width: 1
            border.color: root.pv.border

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: I18n.isRTL ? parent.width - width - Theme.space8 : Theme.space8
                width: parent.width * 0.55
                height: 18
                radius: Theme.radiusSmall
                color: root.pv.surface

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    x: I18n.isRTL ? parent.width - width - 6 : 6
                    width: parent.width * 0.5
                    height: 4
                    radius: 2
                    color: root.pv.text
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: I18n.isRTL ? Theme.space8 : parent.width - width - Theme.space8
                width: 12
                height: 12
                radius: 6
                color: root.pv.dot
            }
        }

        Text {
            Layout.fillWidth: true
            text: ThemeRegistry.name(root.themeId)
            textFormat: Text.PlainText
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(12)
            font.weight: root.applied ? Font.DemiBold : Font.Normal
            color: root.applied ? Theme.notchText : Theme.notchTextSecondary
            renderType: Theme.renderType
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
        }
    }

    MouseArea {
        id: tileMa
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ConfigManager.setTheme(root.themeId)
    }
}

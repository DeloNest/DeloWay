import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../services"
import ".."

// QSTile — a Windows 11 style quick setting:
//
//     ╭──────────────┬────╮
//     │      ◉       │ ›  │     the button: the icon toggles, the › part (only when
//     ╰──────────────┴────╯     `hasDetails`) opens the setting's page
//          Label                 its name (or what it is set to: the network, the mode)
//
// The two parts are separated by a hairline and light up on their own on hover, so it is
// clear the arrow is a separate thing that leads somewhere. Active = solid high-contrast
// fill (the functional accent on colour themes) with inverted glyphs.
Item {
    id: root

    property string title: ""
    property string label: ""          // shown under the button; falls back to title
    property string subtitle: ""       // kept for callers; read by screen readers only
    property string iconName: ""
    property bool active: false
    property bool hasDetails: false
    property bool busy: false
    property bool available: true

    signal toggled()
    signal detailsRequested()

    implicitWidth: 112
    implicitHeight: col.implicitHeight
    opacity: root.available ? 1 : 0.45

    readonly property color fg: root.active ? Theme.qsTileIconActive : Theme.notchText

    LayoutMirroring.enabled: I18n.isRTL
    LayoutMirroring.childrenInherit: true

    Accessible.role: Accessible.Button
    Accessible.name: root.title + (root.subtitle ? ", " + root.subtitle : "")

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 7

        Rectangle {
            id: button
            Layout.fillWidth: true
            implicitHeight: 50
            radius: 12
            color: root.active ? Theme.qsTileActive : Theme.qsTileBackground
            border.color: root.active ? "transparent" : Theme.qsTileBorder
            border.width: 1
            scale: mainMa.pressed || chevMa.pressed ? 0.97 : 1
            Behavior on color { ColorAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
            Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }

            RowLayout {
                anchors.fill: parent
                spacing: 0

                // ── Toggle part ──
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Rectangle {           // hover veil (inset, so it reads as this part only)
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: 9
                        color: root.fg
                        opacity: mainMa.containsMouse ? 0.08 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
                    }
                    SymbolicIcon {
                        anchors.centerIn: parent
                        iconSize: 20
                        source: root.iconName
                        iconColor: root.fg
                        opacity: root.busy ? 0.35 : 1
                    }
                    // Busy: a soft pulse while scanning / connecting
                    Rectangle {
                        anchors.centerIn: parent
                        width: 30; height: 30; radius: 15
                        color: "transparent"
                        border.width: 2
                        border.color: root.fg
                        visible: root.busy
                        opacity: 0.5
                        SequentialAnimation on opacity {
                            running: root.busy
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.1; duration: 600; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 0.5; duration: 600; easing.type: Easing.InOutSine }
                        }
                    }
                    MouseArea {
                        id: mainMa
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: root.available
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggled()
                    }
                }

                // ── Details part ──
                Rectangle {
                    visible: root.hasDetails
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: 1
                    implicitHeight: 24
                    color: root.active ? Qt.alpha(Theme.qsTileIconActive, 0.22) : Theme.qsTileBorder
                }
                Item {
                    visible: root.hasDetails
                    Layout.fillHeight: true
                    implicitWidth: 34

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: 9
                        color: root.fg
                        opacity: chevMa.containsMouse ? 0.10 : 0
                        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
                    }
                    SymbolicIcon {
                        anchors.centerIn: parent
                        iconSize: 14
                        source: "qs-chevron"
                        autoMirror: true
                        iconColor: root.fg
                        opacity: chevMa.containsMouse ? 1 : 0.7
                    }
                    MouseArea {
                        id: chevMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.detailsRequested()
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: NotificationManager.bidi(root.label || root.title)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(11)
            font.weight: Font.Medium
            color: Theme.notchText
            renderType: Theme.renderType
        }
    }
}

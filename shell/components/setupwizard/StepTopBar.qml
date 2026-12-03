// Setup Wizard page 4 of 7. Shown by SetupWizard.qml, which owns the step state.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../../theme"
import ".."

ColumnLayout {
    id: step3View

    required property var wizard      // SetupWizard (a PanelWindow, not an Item)

    anchors.fill: parent
    spacing: Theme.space12
    visible: opacity > 0.001
    readonly property bool shown: wizard.pageIndex === 3
    opacity: shown ? 1 : 0
    enabled: shown
    // Slide in from the reading direction, out the other way (mirrored in Arabic).
    transform: Translate {
        x: (shown ? 0 : (wizard.pageIndex > 3 ? -48 : 48)) * (I18n.isRTL ? -1 : 1)
        Behavior on x { NumberAnimation { duration: 460; easing.type: Easing.OutCubic } }
    }


    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.space16

        // Dock Auto-Hide Option
        DeloCard {
            Layout.fillWidth: true
            height: 80

            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                SymbolicIcon {
                    iconSize: 24
                    source: "preferences-system-windows-symbolic"
                    iconColor: Theme.colors.text
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.tr("wiz_dock_autohide")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(14)
                        font.weight: Font.DemiBold
                        renderType: Theme.renderType
                        color: Theme.colors.text
                    }

                    Text {
                        text: ConfigManager.dockAutoHide ? I18n.tr("wiz_dock_autohide_on") : I18n.tr("wiz_dock_autohide_off")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.typography.scaleCaption.size
                        renderType: Theme.renderType
                        color: Theme.colors.textSecondary
                    }

                }

                // Switch Pill
                Rectangle {
                    width: 44
                    height: 24
                    radius: 12
                    color: ConfigManager.dockAutoHide ? Theme.inverseSurface : Theme.colors.surfaceHover

                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: ConfigManager.dockAutoHide ? 22 : 2
                        y: 2
                        width: 20
                        height: 20
                        radius: 10
                        color: ConfigManager.dockAutoHide ? Theme.inverseText : Theme.colors.text

                        Behavior on anchors.leftMargin {
                            NumberAnimation {
                                duration: Theme.motionFast
                                easing.type: Theme.easingEnter
                            }

                        }

                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ConfigManager.setDockAutoHide(!ConfigManager.dockAutoHide)
                    }

                }

            }

        }

        // Clock Format Option
        DeloCard {
            Layout.fillWidth: true
            height: 80

            RowLayout {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 12

                SymbolicIcon {
                    iconSize: 24
                    source: "preferences-system-time-symbolic"
                    iconColor: Theme.colors.text
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.tr("wiz_clock_format")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(14)
                        font.weight: Font.DemiBold
                        renderType: Theme.renderType
                        color: Theme.colors.text
                    }

                    Text {
                        text: ConfigManager.clockFormat === "24h" ? I18n.tr("wiz_clock_24") : I18n.tr("wiz_clock_12")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.typography.scaleCaption.size
                        renderType: Theme.renderType
                        color: Theme.colors.textSecondary
                    }

                }

                DeloButton {
                    implicitWidth: 70
                    implicitHeight: 28
                    variant: "secondary"
                    text: ConfigManager.clockFormat.toUpperCase()
                    onClicked: ConfigManager.setClockFormat(ConfigManager.clockFormat === "12h" ? "24h" : "12h")
                }

            }

        }

    }

    // Dynamic Notch Spotlight Banner
    DeloCard {
        Layout.fillWidth: true
        Layout.fillHeight: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Theme.space16
            spacing: 10

            // Dynamic Notch Capsule Simulation
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Math.min(360, parent.width - 24)
                height: 38
                radius: 19
                color: Theme.notchBackground
                border.color: Theme.notchBorderSubtle
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 8

                    // Music Icon Pill
                    Rectangle {
                        width: 22
                        height: 22
                        radius: 11
                        color: Theme.notchSurfaceElevated

                        SymbolicIcon {
                            anchors.centerIn: parent
                            iconSize: 12
                            source: "audio-x-generic-symbolic"
                            iconColor: Theme.notchText
                        }

                    }

                    // Mini Equalizer Bars
                    Row {
                        spacing: 2
                        Layout.alignment: Qt.AlignVCenter

                        Rectangle {
                            width: 2
                            height: 8
                            radius: 1
                            color: Theme.notchText
                        }

                        Rectangle {
                            width: 2
                            height: 14
                            radius: 1
                            color: Theme.notchText
                        }

                        Rectangle {
                            width: 2
                            height: 10
                            radius: 1
                            color: Theme.notchText
                        }

                        Rectangle {
                            width: 2
                            height: 16
                            radius: 1
                            color: Theme.notchText
                        }

                        Rectangle {
                            width: 2
                            height: 6
                            radius: 1
                            color: Theme.notchText
                        }

                    }

                    Text {
                        Layout.fillWidth: true
                        text: I18n.isRTL ? "موسيقى النظام • DeloWay" : "DeloWay Ambient Stream"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(13)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                        elide: Text.ElideRight
                    }

                    // Status Glyphs
                    Row {
                        spacing: 6
                        Layout.alignment: Qt.AlignVCenter

                        SymbolicIcon {
                            iconSize: 12
                            source: "audio-volume-high-symbolic"
                            iconColor: Theme.notchTextSecondary
                        }

                        SymbolicIcon {
                            iconSize: 12
                            source: "battery-level-80-symbolic"
                            iconColor: Theme.notchTextSecondary
                        }

                        Text {
                            text: ConfigManager.clockFormat === "24h" ? "14:30" : "2:30 PM"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: Font.DemiBold
                            color: Theme.notchText
                        }

                    }

                }

            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                SymbolicIcon {
                    iconSize: 22
                    source: "preferences-desktop-display-symbolic"
                    iconColor: Theme.colors.text
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: I18n.isRTL ? "النوتش التفاعلي (Dynamic Notch)" : "Dynamic Island Notch"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(14)
                        font.weight: Font.DemiBold
                        color: Theme.colors.text
                    }

                    Text {
                        Layout.fillWidth: true
                        text: I18n.isRTL ? "تتحكم بالنظام، ومستوى الصوت، والوسائط، والإشعارات من خلال النوتش التفاعلي أعلى الشاشة. اضغط مفتاح Super في أي وقت للكشف عن Notch Home." : "Media playback, audio visualizer, volume, and notifications live inside the interactive top capsule. Tap or press Super anytime to reveal Notch Home."
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(12)
                        color: Theme.colors.textSecondary
                        wrapMode: Text.WordWrap
                        lineHeight: Theme.multilineHeight
                    }

                }

            }

        }

    }

    Behavior on opacity {
        NumberAnimation { duration: 380; easing.type: Easing.OutCubic }

    }

}

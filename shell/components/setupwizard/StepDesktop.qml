// Setup Wizard page 3 of 7. Shown by SetupWizard.qml, which owns the step state.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../../theme"
import ".."

ColumnLayout {
    id: step2View

    required property var wizard      // SetupWizard (a PanelWindow, not an Item)

    anchors.fill: parent
    spacing: Theme.space12
    visible: opacity > 0.001
    readonly property bool shown: wizard.pageIndex === 2
    opacity: shown ? 1 : 0
    enabled: shown
    // Slide in from the reading direction, out the other way (mirrored in Arabic).
    transform: Translate {
        x: (shown ? 0 : (wizard.pageIndex > 2 ? -48 : 48)) * (I18n.isRTL ? -1 : 1)
        Behavior on x { NumberAnimation { duration: 460; easing.type: Easing.OutCubic } }
    }


    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 12

        Repeater {
            model: [{
                "id": "clean",
                "title": I18n.tr("wiz_desk_clean"),
                "desc": I18n.tr("wiz_desk_clean_desc"),
                "icon": "applications-graphics-symbolic"
            }, {
                "id": "widgets",
                "title": I18n.tr("wiz_desk_widgets"),
                "desc": I18n.tr("wiz_desk_widgets_desc"),
                "icon": "preferences-system-symbolic"
            }, {
                "id": "traditional",
                "title": I18n.tr("wiz_desk_traditional"),
                "desc": I18n.tr("wiz_desk_traditional_desc"),
                "icon": "user-home-symbolic"
            }]

            delegate: DeloCard {
                id: dCard

                required property var modelData
                readonly property bool isSelected: dCard.modelData.id === "clean" ? !ConfigManager.showDesktopContent : (ConfigManager.showDesktopContent && ConfigManager.desktopMode === dCard.modelData.id)

                Layout.fillWidth: true
                Layout.fillHeight: true
                hoverable: true
                selected: isSelected
                onClicked: ConfigManager.setDesktopMode(dCard.modelData.id)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.space12
                    spacing: 8

                    // Mini Desktop Wireframe Preview
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 90
                        radius: Theme.radiusSmall
                        color: Theme.colors.surfaceElevated
                        border.color: dCard.isSelected ? Theme.colors.borderHighlight : Theme.colors.borderSubtle
                        border.width: 1
                        clip: true

                        // Notch Capsule at top
                        Rectangle {
                            anchors.top: parent.top
                            anchors.topMargin: 4
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 36
                            height: 5
                            radius: 2.5
                            color: Theme.colors.text
                        }

                        // Clean Canvas Wireframe
                        Item {
                            anchors.fill: parent
                            visible: dCard.modelData.id === "clean"

                            Rectangle {
                                anchors.centerIn: parent
                                width: 32
                                height: 32
                                radius: 16
                                color: Theme.colors.surface
                                border.color: Theme.colors.borderSubtle
                                border.width: 1

                                SymbolicIcon {
                                    anchors.centerIn: parent
                                    iconSize: 14
                                    source: "applications-graphics-symbolic"
                                    iconColor: Theme.colors.textSecondary
                                }

                            }

                        }

                        // Widgets Canvas Wireframe
                        Item {
                            anchors.fill: parent
                            visible: dCard.modelData.id === "widgets"

                            // Mini Clock/Weather Widget
                            Rectangle {
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 54
                                height: 34
                                radius: 4
                                color: Theme.colors.surface
                                border.color: Theme.colors.borderHighlight
                                border.width: 1

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Rectangle {
                                        width: 30
                                        height: 4
                                        radius: 2
                                        color: Theme.colors.text
                                    }

                                    Rectangle {
                                        width: 18
                                        height: 3
                                        radius: 1.5
                                        color: Theme.colors.textSecondary
                                    }

                                }

                            }

                            // Mini Stats Widget
                            Rectangle {
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: 54
                                height: 34
                                radius: 4
                                color: Theme.colors.surface
                                border.color: Theme.colors.borderHighlight
                                border.width: 1

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Rectangle {
                                        width: 4
                                        height: 12
                                        radius: 1
                                        color: Theme.colors.textSecondary
                                    }

                                    Rectangle {
                                        width: 4
                                        height: 18
                                        radius: 1
                                        color: Theme.colors.text
                                    }

                                    Rectangle {
                                        width: 4
                                        height: 8
                                        radius: 1
                                        color: Theme.colors.textSecondary
                                    }

                                    Rectangle {
                                        width: 4
                                        height: 14
                                        radius: 1
                                        color: Theme.colors.text
                                    }

                                }

                            }

                        }

                        // Traditional Icons Wireframe
                        Item {
                            anchors.fill: parent
                            visible: dCard.modelData.id === "traditional"

                            Grid {
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                columns: 2
                                rows: 2
                                spacing: 6

                                Repeater {
                                    model: 4

                                    Column {
                                        spacing: 2

                                        Rectangle {
                                            width: 16
                                            height: 14
                                            radius: 2
                                            color: Theme.colors.surface
                                            border.color: Theme.colors.borderHighlight
                                            border.width: 1

                                            SymbolicIcon {
                                                anchors.centerIn: parent
                                                iconSize: 9
                                                source: index === 0 ? "user-home-symbolic" : (index === 1 ? "folder-symbolic" : "text-x-generic-symbolic")
                                                iconColor: Theme.colors.text
                                            }

                                        }

                                        Rectangle {
                                            width: 16
                                            height: 2
                                            radius: 1
                                            color: Theme.colors.textSecondary
                                        }

                                    }

                                }

                            }

                        }

                        // Dock Pill at bottom
                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 44
                            height: 5
                            radius: 2.5
                            color: Theme.colors.surface
                            border.color: Theme.colors.borderHighlight
                            border.width: 1
                        }

                    }

                    Text {
                        text: dCard.modelData.title
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(15)
                        font.weight: Font.DemiBold
                        renderType: Theme.renderType
                        color: dCard.isSelected ? Theme.colors.text : Theme.colors.textSecondary
                    }

                    Text {
                        horizontalAlignment: Text.AlignLeft
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        text: dCard.modelData.desc
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(12)
                        renderType: Theme.renderType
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

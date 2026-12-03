// Setup Wizard page 2 of 7. Shown by SetupWizard.qml, which owns the step state.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../../theme"
import ".."
import "../settings/common"

ColumnLayout {
    id: step1View

    required property var wizard      // SetupWizard (a PanelWindow, not an Item)

    anchors.fill: parent
    spacing: Theme.space12
    visible: opacity > 0.001
    readonly property bool shown: wizard.pageIndex === 1
    opacity: shown ? 1 : 0
    enabled: shown
    // Slide in from the reading direction, out the other way (mirrored in Arabic).
    transform: Translate {
        x: (shown ? 0 : (wizard.pageIndex > 1 ? -48 : 48)) * (I18n.isRTL ? -1 : 1)
        Behavior on x { NumberAnimation { duration: 460; easing.type: Easing.OutCubic } }
    }


    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 12

        // ── Theme 1: Dark (OLED) ──
        DeloCard {
            Layout.fillWidth: true
            Layout.fillHeight: true
            hoverable: true
            selected: Theme.themeName === "dark"
            onClicked: ConfigManager.setTheme("dark")

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Theme.space12
                spacing: 8

                // Mini Desktop Preview (Dark OLED)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 110
                    radius: Theme.radiusSmall
                    color: Theme.darkPalette.background
                    border.color: Theme.darkPalette.borderSubtle
                    border.width: 1

                    // Mini Notch (Solid White Contrast)
                    Rectangle {
                        anchors.top: parent.top
                        anchors.topMargin: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 44
                        height: 8
                        radius: 4
                        color: Theme.darkPalette.activeTabBackground
                    }

                    // Mini Window Card
                    Rectangle {
                        anchors.centerIn: parent
                        width: 116
                        height: 48
                        radius: 5
                        color: Theme.darkPalette.inactiveTabBackground
                        border.color: Theme.darkPalette.borderSubtle
                        border.width: 1

                        Column {
                            anchors.centerIn: parent
                            spacing: 4

                            Rectangle {
                                width: 50
                                height: 3
                                radius: 1.5
                                color: Theme.darkPalette.text
                            }

                            Rectangle {
                                width: 80
                                height: 3
                                radius: 1.5
                                color: Theme.darkPalette.inactiveTabForeground
                            }

                        }

                    }

                    // Mini Dock
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 60
                        height: 8
                        radius: 4
                        color: Theme.darkPalette.inactiveTabBackground
                        border.color: Theme.darkPalette.borderSubtle
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: 3

                            Repeater {
                                model: 4

                                Rectangle {
                                    width: 4
                                    height: 4
                                    radius: 1
                                    color: Theme.darkPalette.text
                                }

                            }

                        }

                    }

                }

                Text {
                    text: I18n.isRTL ? "داكن OLED" : "Dark (OLED)"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(15)
                    font.weight: Font.DemiBold
                    renderType: Theme.renderType
                    color: Theme.colors.text
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.isRTL ? "أسود نقي (#000000)، تباين بصري فائق وموفر للطاقة." : "Pure OLED blacks (#000000), battery efficient, zero glare."
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    renderType: Theme.renderType
                    color: Theme.colors.textSecondary
                    wrapMode: Text.WordWrap
                    lineHeight: Theme.multilineHeight
                }

            }

        }

        // ── Theme 2: Glass (Acrylic) ──
        DeloCard {
            Layout.fillWidth: true
            Layout.fillHeight: true
            hoverable: true
            selected: Theme.themeName === "glass"
            onClicked: ConfigManager.setTheme("glass")

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Theme.space12
                spacing: 8

                // Mini Desktop Preview (Glass Acrylic)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 110
                    radius: Theme.radiusSmall
                    color: Theme.glassPalette.background
                    border.color: Theme.glassPalette.borderSubtle
                    border.width: 1

                    // Subtle Frosted Sheen Overlay
                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radiusSmall
                        color: Qt.rgba(1, 1, 1, 0.05)
                    }

                    // Mini Notch (Frosted Glass)
                    Rectangle {
                        anchors.top: parent.top
                        anchors.topMargin: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 44
                        height: 8
                        radius: 4
                        color: Qt.rgba(1, 1, 1, 0.22)
                        border.color: Qt.rgba(1, 1, 1, 0.35)
                        border.width: 1
                    }

                    // Mini Floating Window Card
                    Rectangle {
                        anchors.centerIn: parent
                        width: 116
                        height: 48
                        radius: 5
                        color: Qt.rgba(1, 1, 1, 0.12)
                        border.color: Qt.rgba(1, 1, 1, 0.25)
                        border.width: 1

                        Column {
                            anchors.centerIn: parent
                            spacing: 4

                            Rectangle {
                                width: 50
                                height: 3
                                radius: 1.5
                                color: Theme.glassPalette.text
                            }

                            Rectangle {
                                width: 80
                                height: 3
                                radius: 1.5
                                color: Theme.glassPalette.inactiveTabForeground
                            }

                        }

                    }

                    // Mini Frosted Dock
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 60
                        height: 8
                        radius: 4
                        color: Qt.rgba(1, 1, 1, 0.15)
                        border.color: Qt.rgba(1, 1, 1, 0.3)
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: 3

                            Repeater {
                                model: 4

                                Rectangle {
                                    width: 4
                                    height: 4
                                    radius: 1
                                    color: Theme.glassPalette.text
                                }

                            }

                        }

                    }

                }

                Text {
                    text: I18n.isRTL ? "زجاجي أكريليك" : "Glass (Acrylic)"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(15)
                    font.weight: Font.DemiBold
                    renderType: Theme.renderType
                    color: Theme.colors.text
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.isRTL ? "ضبابية حية، أسطح شفافة عائمة وعمق معاصر." : "Live compositor blur, floating frosted panels, depth."
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    renderType: Theme.renderType
                    color: Theme.colors.textSecondary
                    wrapMode: Text.WordWrap
                    lineHeight: Theme.multilineHeight
                }

                // Glass costs more: say so where it is chosen.
                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("glass_note")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    renderType: Theme.renderType
                    color: Theme.colors.textTertiary
                    wrapMode: Text.WordWrap
                    lineHeight: Theme.multilineHeight
                }

            }

        }

        // ── Theme 3: Light (Crisp Paper) ──
        DeloCard {
            Layout.fillWidth: true
            Layout.fillHeight: true
            hoverable: true
            selected: Theme.themeName === "light"
            onClicked: ConfigManager.setTheme("light")

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Theme.space12
                spacing: 8

                // Mini Desktop Preview (Clean Light)
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 110
                    radius: Theme.radiusSmall
                    color: Theme.lightPalette.background
                    border.color: Theme.lightPalette.borderSubtle
                    border.width: 1

                    // Mini Notch (Deep Slate Contrast)
                    Rectangle {
                        anchors.top: parent.top
                        anchors.topMargin: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 44
                        height: 8
                        radius: 4
                        color: Theme.lightPalette.activeTabBackground
                    }

                    // Mini Window Card
                    Rectangle {
                        anchors.centerIn: parent
                        width: 116
                        height: 48
                        radius: 5
                        color: Theme.lightPalette.inactiveTabBackground
                        border.color: Theme.lightPalette.borderSubtle
                        border.width: 1

                        Column {
                            anchors.centerIn: parent
                            spacing: 4

                            Rectangle {
                                width: 50
                                height: 3
                                radius: 1.5
                                color: Theme.lightPalette.text
                            }

                            Rectangle {
                                width: 80
                                height: 3
                                radius: 1.5
                                color: Theme.lightPalette.inactiveTabForeground
                            }

                        }

                    }

                    // Mini Dock
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 60
                        height: 8
                        radius: 4
                        color: Theme.lightPalette.tabBarBackground
                        border.color: Theme.lightPalette.borderSubtle
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: 3

                            Repeater {
                                model: 4

                                Rectangle {
                                    width: 4
                                    height: 4
                                    radius: 1
                                    color: Theme.lightPalette.text
                                }

                            }

                        }

                    }

                }

                Text {
                    text: I18n.isRTL ? "فاتح ناصع" : "Clean Light"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(15)
                    font.weight: Font.DemiBold
                    renderType: Theme.renderType
                    color: Theme.colors.text
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.isRTL ? "وضوح نهاري عالي مع درجات رصاصية عميقة ومريحة." : "High daylight clarity and crisp slate neutrals."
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

    // Optional "More themes" pack (Catppuccin, Nord…), off by default.
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Theme.space4
        Layout.rightMargin: Theme.space4
        spacing: Theme.space12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                text: I18n.tr("more_themes")
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(14)
                font.weight: Font.DemiBold
                renderType: Theme.renderType
                color: Theme.colors.text
            }

            Text {
                Layout.fillWidth: true
                text: I18n.tr("more_themes_desc")
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(12)
                renderType: Theme.renderType
                color: Theme.colors.textSecondary
                wrapMode: Text.WordWrap
                lineHeight: Theme.multilineHeight
            }
        }

        SettingsToggle {
            Layout.alignment: Qt.AlignVCenter
            checked: ConfigManager.moreThemes
            onToggled: (on) => ConfigManager.setMoreThemes(on)
        }
    }

    Behavior on opacity {
        NumberAnimation { duration: 380; easing.type: Easing.OutCubic }

    }

}

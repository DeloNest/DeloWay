// Setup Wizard page 7 of 7. Shown by SetupWizard.qml, which owns the step state.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../../theme"
import ".."

ColumnLayout {
    id: step6View

    required property var wizard      // SetupWizard (a PanelWindow, not an Item)

    anchors.fill: parent
    spacing: 12
    visible: opacity > 0.001
    readonly property bool shown: wizard.pageIndex === 6
    opacity: shown ? 1 : 0
    enabled: shown
    // Slide in from the reading direction, out the other way (mirrored in Arabic).
    transform: Translate {
        x: (shown ? 0 : (wizard.pageIndex > 6 ? -48 : 48)) * (I18n.isRTL ? -1 : 1)
        Behavior on x { NumberAnimation { duration: 460; easing.type: Easing.OutCubic } }
    }


    GridLayout {
        Layout.fillWidth: true
        columns: 2
        rowSpacing: 8
        columnSpacing: 16

        Repeater {
            model: [{
                "key": "Super",
                "desc": I18n.tr("wiz_sc_start")
            }, {
                "key": "Super + Space",
                "desc": I18n.tr("wiz_sc_search")
            }, {
                "key": "Super + Return",
                "desc": I18n.tr("wiz_sc_terminal")
            }, {
                "key": "Super + E",
                "desc": I18n.tr("wiz_sc_files")
            }, {
                "key": "Super + I",
                "desc": I18n.tr("wiz_sc_settings")
            }, {
                "key": "Super + Shift + S",
                "desc": I18n.tr("wiz_sc_screenshot")
            }, {
                "key": "Super + Q",
                "desc": I18n.tr("wiz_sc_close")
            }, {
                "key": "Super + /",
                "desc": I18n.tr("wiz_sc_all")
            }]

            delegate: DeloCard {
                Layout.fillWidth: true
                height: 38

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.space8
                    spacing: 10

                    Rectangle {
                        implicitWidth: keyText.implicitWidth + 12
                        implicitHeight: 22
                        radius: 4
                        color: Theme.notchSurfaceElevated
                        border.color: Theme.notchBorderSubtle
                        border.width: 1

                        Text {
                            id: keyText

                            anchors.centerIn: parent
                            text: modelData.key
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.typography.scaleCaption.size
                            font.weight: Font.DemiBold
                            color: Theme.colors.text
                        }

                    }

                    Text {
                        horizontalAlignment: Text.AlignLeft
                        Layout.fillWidth: true
                        text: modelData.desc
                        font.family: Theme.typography.fontFamily
                        font.hintingPreference: Theme.hintingPreference
                        font.pixelSize: Theme.fontSize(13)
                        renderType: Theme.renderType
                        color: Theme.colors.text
                        elide: Text.ElideRight
                    }

                }

            }

        }

    }

    // Summary Status Pill Bar
    DeloCard {
        Layout.fillWidth: true
        height: 40

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.space12
            anchors.rightMargin: Theme.space12
            spacing: 8

            Text {
                text: I18n.isRTL ? "الإعدادات المختارة:" : "Active Setup:"
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(13)
                font.weight: Font.DemiBold
                color: Theme.colors.textSecondary
            }

            Rectangle {
                implicitWidth: summaryTheme.implicitWidth + 12
                height: 22
                radius: 11
                color: Theme.colors.surfaceHover

                Text {
                    id: summaryTheme

                    anchors.centerIn: parent
                    text: ThemeRegistry.name(Theme.themeName)
                    textFormat: Text.PlainText
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    font.weight: Font.Bold
                    color: Theme.colors.text
                }

            }

            Rectangle {
                implicitWidth: summaryLang.implicitWidth + 12
                height: 22
                radius: 11
                color: Theme.colors.surfaceHover

                Text {
                    id: summaryLang

                    anchors.centerIn: parent
                    text: ConfigManager.uiLanguage.toUpperCase()
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    font.weight: Font.Bold
                    color: Theme.colors.text
                }

            }

            Rectangle {
                implicitWidth: summaryDesk.implicitWidth + 12
                height: 22
                radius: 11
                color: Theme.colors.surfaceHover

                Text {
                    id: summaryDesk

                    anchors.centerIn: parent
                    text: ConfigManager.desktopMode.toUpperCase()
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    font.weight: Font.Bold
                    color: Theme.colors.text
                }

            }

        }

    }

    Behavior on opacity {
        NumberAnimation { duration: 380; easing.type: Easing.OutCubic }

    }

}

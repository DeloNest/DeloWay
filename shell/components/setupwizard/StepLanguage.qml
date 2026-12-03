// Setup Wizard page 1 of 7. Shown by SetupWizard.qml, which owns the step state.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../../theme"
import ".."

ColumnLayout {
    id: step0View

    required property var wizard      // SetupWizard (a PanelWindow, not an Item)

    anchors.fill: parent
    spacing: Theme.space16
    visible: opacity > 0.001
    readonly property bool shown: wizard.pageIndex === 0
    opacity: shown ? 1 : 0
    enabled: shown
    // Slide in from the reading direction, out the other way (mirrored in Arabic).
    transform: Translate {
        x: (shown ? 0 : (wizard.pageIndex > 0 ? -48 : 48)) * (I18n.isRTL ? -1 : 1)
        Behavior on x { NumberAnimation { duration: 460; easing.type: Easing.OutCubic } }
    }


    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: Theme.space16

        // English (LTR)
        DeloCard {
            Layout.fillWidth: true
            Layout.fillHeight: true
            hoverable: true
            selected: ConfigManager.uiLanguage === "en"
            onClicked: ConfigManager.setUiLanguage("en")

            ColumnLayout {
                anchors.centerIn: parent
                spacing: Theme.space12

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 46
                    height: 32
                    radius: Theme.radiusSmall
                    color: ConfigManager.uiLanguage === "en" ? Theme.inverseSurface : Theme.colors.surfaceElevated

                    Text {
                        anchors.centerIn: parent
                        text: "EN"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(15)
                        font.weight: Font.Bold
                        color: ConfigManager.uiLanguage === "en" ? Theme.inverseText : Theme.colors.text
                    }

                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "English (United States)"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(16)
                    font.weight: Font.DemiBold
                    renderType: Theme.renderType
                    color: Theme.colors.text
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Left-to-Right (LTR) desktop layout\nSF Pro & Inter typography"
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(13)
                    renderType: Theme.renderType
                    color: Theme.colors.textSecondary
                }

                // Selection Status Pill
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: enStatusText.implicitWidth + 16
                    height: 22
                    radius: 11
                    color: ConfigManager.uiLanguage === "en" ? Theme.inverseSurface : Theme.colors.surfaceHover

                    Text {
                        id: enStatusText

                        anchors.centerIn: parent
                        text: ConfigManager.uiLanguage === "en" ? "Selected" : "Select"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(12)
                        font.weight: Font.DemiBold
                        color: ConfigManager.uiLanguage === "en" ? Theme.inverseText : Theme.colors.textSecondary
                    }

                }

            }

        }

        // Arabic (RTL)
        DeloCard {
            Layout.fillWidth: true
            Layout.fillHeight: true
            hoverable: true
            selected: ConfigManager.uiLanguage === "ar"
            onClicked: ConfigManager.setUiLanguage("ar")

            ColumnLayout {
                anchors.centerIn: parent
                spacing: Theme.space12

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 46
                    height: 32
                    radius: Theme.radiusSmall
                    color: ConfigManager.uiLanguage === "ar" ? Theme.inverseSurface : Theme.colors.surfaceElevated

                    Text {
                        anchors.centerIn: parent
                        text: "ع"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(17)
                        font.weight: Font.Bold
                        color: ConfigManager.uiLanguage === "ar" ? Theme.inverseText : Theme.colors.text
                    }

                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "العربية (المملكة العربية السعودية)"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(16)
                    font.weight: Font.DemiBold
                    renderType: Theme.renderType
                    color: Theme.colors.text
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "واجهة متكاملة من اليمين إلى اليسار (RTL)\nخط Cairo العربي المتقن"
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(13)
                    renderType: Theme.renderType
                    color: Theme.colors.textSecondary
                }

                // Selection Status Pill
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: arStatusText.implicitWidth + 16
                    height: 22
                    radius: 11
                    color: ConfigManager.uiLanguage === "ar" ? Theme.inverseSurface : Theme.colors.surfaceHover

                    Text {
                        id: arStatusText

                        anchors.centerIn: parent
                        text: ConfigManager.uiLanguage === "ar" ? "محدد" : "اختيار"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(12)
                        font.weight: Font.DemiBold
                        color: ConfigManager.uiLanguage === "ar" ? Theme.inverseText : Theme.colors.textSecondary
                    }

                }

            }

        }

    }

    // Regional Info Banner
    DeloCard {
        Layout.fillWidth: true
        height: 48

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Theme.space16
            anchors.rightMargin: Theme.space16
            spacing: 10

            SymbolicIcon {
                iconSize: 16
                source: "preferences-desktop-locale-symbolic"
                iconColor: Theme.colors.textSecondary
            }

            Text {
                Layout.fillWidth: true
                text: I18n.isRTL ? "يمكنك تخصيص نوع الخط، والأرقام، وتنسيق التواريخ في أي وقت من الإعدادات ← اللغة والمنطقة." : "You can adjust fonts, numbering systems, and date formats anytime in Settings → Region & Language."
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(13)
                color: Theme.colors.textSecondary
                elide: Text.ElideRight
            }

        }

    }

    Behavior on opacity {
        NumberAnimation { duration: 380; easing.type: Easing.OutCubic }

    }

}

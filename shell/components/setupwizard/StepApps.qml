// Setup Wizard page 5 of 7. Shown by SetupWizard.qml, which owns the step state.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../../theme"
import ".."

ColumnLayout {
    id: step4View

    required property var wizard      // SetupWizard (a PanelWindow, not an Item)

    anchors.fill: parent
    spacing: 12
    visible: opacity > 0.001
    readonly property bool shown: wizard.pageIndex === 4
    opacity: shown ? 1 : 0
    enabled: shown
    // Slide in from the reading direction, out the other way (mirrored in Arabic).
    transform: Translate {
        x: (shown ? 0 : (wizard.pageIndex > 4 ? -48 : 48)) * (I18n.isRTL ? -1 : 1)
        Behavior on x { NumberAnimation { duration: 460; easing.type: Easing.OutCubic } }
    }


    Flickable {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        contentHeight: rolesCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: rolesCol

            width: parent.width
            spacing: 14

            Repeater {
                model: [{
                    "role": "browser",
                    "label": I18n.tr("web_browser")
                }, {
                    "role": "terminal",
                    "label": I18n.tr("terminal_emulator")
                }, {
                    "role": "fileManager",
                    "label": I18n.tr("file_manager")
                }, {
                    "role": "editor",
                    "label": I18n.tr("text_editor")
                }, {
                    "role": "monitor",
                    "label": I18n.tr("system_monitor")
                }]

                delegate: ColumnLayout {
                    required property var modelData

                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        text: modelData.label
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(14)
                        font.weight: Font.DemiBold
                        renderType: Theme.renderType
                        color: Theme.colors.text
                    }

                    DefaultAppChooser {
                        Layout.fillWidth: true
                        role: modelData.role
                    }

                }

            }

        }

    }

    Behavior on opacity {
        NumberAnimation { duration: 380; easing.type: Easing.OutCubic }

    }

}

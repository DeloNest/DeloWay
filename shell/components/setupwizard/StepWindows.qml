// Setup Wizard page 6 of 7. Shown by SetupWizard.qml, which owns the step state.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../services"
import "../../theme"
import ".."

ColumnLayout {
    id: step5View

    required property var wizard      // SetupWizard (a PanelWindow, not an Item)

    anchors.fill: parent
    spacing: Theme.space12
    visible: opacity > 0.001
    readonly property bool shown: wizard.pageIndex === 5
    opacity: shown ? 1 : 0
    enabled: shown
    // Slide in from the reading direction, out the other way (mirrored in Arabic).
    transform: Translate {
        x: (shown ? 0 : (wizard.pageIndex > 5 ? -48 : 48)) * (I18n.isRTL ? -1 : 1)
        Behavior on x { NumberAnimation { duration: 460; easing.type: Easing.OutCubic } }
    }


    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 14

        Repeater {
            model: [{
                "id": "compact",
                "title": I18n.tr("wiz_win_compact"),
                "gapsIn": 1,
                "gapsOut": 2,
                "rounding": 6,
                "desc": I18n.tr("wiz_win_compact_desc")
            }, {
                "id": "standard",
                "title": I18n.tr("wiz_win_standard"),
                "gapsIn": 2,
                "gapsOut": 4,
                "rounding": 10,
                "desc": I18n.tr("wiz_win_standard_desc")
            }, {
                "id": "spacious",
                "title": I18n.tr("wiz_win_spacious"),
                "gapsIn": 4,
                "gapsOut": 8,
                "rounding": 14,
                "desc": I18n.tr("wiz_win_spacious_desc")
            }]

            delegate: DeloCard {
                id: styleCard

                required property var modelData
                readonly property bool isSelected: ConfigManager.windowGapsIn === styleCard.modelData.gapsIn && ConfigManager.windowRounding === styleCard.modelData.rounding

                Layout.fillWidth: true
                Layout.fillHeight: true
                hoverable: true
                selected: isSelected
                onClicked: {
                    ConfigManager.setWindowGaps(styleCard.modelData.gapsIn, styleCard.modelData.gapsOut);
                    ConfigManager.setWindowRounding(styleCard.modelData.rounding);
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Theme.space16
                    spacing: 8

                    // Mini Geometric Tiling Diagram
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 70
                        radius: styleCard.modelData.rounding
                        color: Theme.colors.surfaceElevated
                        border.color: Theme.colors.borderSubtle
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: styleCard.modelData.gapsIn

                            Rectangle {
                                width: 50
                                height: 48
                                radius: Math.max(2, styleCard.modelData.rounding - 2)
                                color: Theme.colors.surface
                                border.color: Theme.colors.borderHighlight
                                border.width: 1
                            }

                            Column {
                                spacing: styleCard.modelData.gapsIn

                                Rectangle {
                                    width: 50
                                    height: 22
                                    radius: Math.max(2, styleCard.modelData.rounding - 2)
                                    color: Theme.colors.surface
                                    border.color: Theme.colors.borderHighlight
                                    border.width: 1
                                }

                                Rectangle {
                                    width: 50
                                    height: 22
                                    radius: Math.max(2, styleCard.modelData.rounding - 2)
                                    color: Theme.colors.surface
                                    border.color: Theme.colors.borderHighlight
                                    border.width: 1
                                }

                            }

                        }

                    }

                    Text {
                        text: styleCard.modelData.title
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(15)
                        font.weight: Font.DemiBold
                        renderType: Theme.renderType
                        color: styleCard.isSelected ? Theme.colors.text : Theme.colors.textSecondary
                    }

                    Text {
                        text: I18n.uiLine(I18n.tr("wiz_win_metrics").replace("%1", I18n.ltr(styleCard.modelData.gapsIn + "/" + styleCard.modelData.gapsOut + "px")).replace("%2", I18n.ltr(styleCard.modelData.rounding + "px")))
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(12)
                        color: Theme.colors.textSecondary
                    }

                    Text {
                        horizontalAlignment: Text.AlignLeft
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        text: styleCard.modelData.desc
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(13)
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

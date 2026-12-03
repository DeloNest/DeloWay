import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../theme"
import "../../services"
import ".."

// SystemPage — Tab 3 of TimeCapsule: Professional, Minimalist & High-Clarity System Monitor.
// Prioritizes immediate legibility, vital stats, and smooth monochrome visual hierarchy.
ColumnLayout {
    id: root

    property bool live: false
    property int dashGap: 8
    spacing: dashGap

    readonly property bool hasVisibleHardware: ConfigManager.timeCapsuleShowCpu || ConfigManager.timeCapsuleShowRam
                                               || ConfigManager.timeCapsuleShowGpu

    // Health levels for status dots only (0 nominal · 1 warning · 2 critical)
    function loadLevel(fraction, warn, crit) {
        if (fraction === null || fraction === undefined) return 0;
        return fraction >= crit ? 2 : (fraction >= warn ? 1 : 0);
    }
    readonly property int cpuLevel: loadLevel(HardwareService.cpuUsage, 0.75, 0.92)
    readonly property int ramLevel: loadLevel(HardwareService.ramUsage, 0.80, 0.92)
    readonly property int diskLevel: loadLevel(HardwareService.diskUsage, 0.85, 0.95)

    function tempText(t) { return (t === null || t === undefined) ? "—" : Math.round(t) + "°C"; }

    function openSystemMonitor() {
        Quickshell.execDetached([ConfigManager.projectDir + "/bin/delo-app", "monitor"]);
        ShellState.closeTimeCapsule();
    }

    // ── 1. TOP CARDS: CPU · RAM · DISK ────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: root.dashGap

        // CPU Card
        DashCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            padding: 10

            ColumnLayout {
                anchors.fill: parent
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    SymbolicIcon {
                        iconSize: Theme.iconSm
                        source: "cpu-symbolic"
                        iconColor: Theme.notchTextSecondary
                    }

                    Text {
                        text: I18n.tr("tc_cpu", "CPU")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }

                    StatusDot { level: root.cpuLevel; Layout.alignment: Qt.AlignVCenter }
                    Item { Layout.fillWidth: true }

                    Text {
                        text: Math.round(HardwareService.cpuUsage * 100) + "%"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(13)
                        font.weight: Font.Bold
                        font.features: { "tnum": 1 }
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }
                }

                // Progress Bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 3
                    radius: 1.5
                    color: Theme.notchSurfaceHover

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.round(parent.width * Math.max(0, Math.min(1.0, HardwareService.cpuUsage)))
                        radius: 1.5
                        color: Theme.notchText
                        Behavior on width { NumberAnimation { duration: Theme.motionBase } }
                    }
                }

                // Subtitle: Temp + Clock
                Text {
                    Layout.fillWidth: true
                    text: (ConfigManager.timeCapsuleShowTemps ? root.tempText(HardwareService.cpuTemp) : "")
                          + (HardwareService.cpuFreq ? "  ·  " + (HardwareService.cpuFreq / 1000).toFixed(1) + " GHz" : "")
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignLeft
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(9)
                    color: Theme.notchTextTertiary
                    renderType: Theme.renderType
                }
            }
        }

        // RAM Card
        DashCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            padding: 10

            ColumnLayout {
                anchors.fill: parent
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    SymbolicIcon {
                        iconSize: Theme.iconSm
                        source: "media-flash-symbolic"
                        iconColor: Theme.notchTextSecondary
                    }

                    Text {
                        text: I18n.tr("tc_memory", "RAM")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }

                    StatusDot { level: root.ramLevel; Layout.alignment: Qt.AlignVCenter }
                    Item { Layout.fillWidth: true }

                    Text {
                        text: Math.round(HardwareService.ramUsage * 100) + "%"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(13)
                        font.weight: Font.Bold
                        font.features: { "tnum": 1 }
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }
                }

                // Progress Bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 3
                    radius: 1.5
                    color: Theme.notchSurfaceHover

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.round(parent.width * Math.max(0, Math.min(1.0, HardwareService.ramUsage)))
                        radius: 1.5
                        color: Theme.notchText
                        Behavior on width { NumberAnimation { duration: Theme.motionBase } }
                    }
                }

                // Subtitle: Used / Total GB
                Text {
                    Layout.fillWidth: true
                    text: HardwareService.ramUsedGb.toFixed(1) + " / " + HardwareService.ramTotalGb.toFixed(1) + " GB"
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignLeft
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(9)
                    font.features: { "tnum": 1 }
                    color: Theme.notchTextTertiary
                    renderType: Theme.renderType
                }
            }
        }

        // Storage Card
        DashCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            padding: 10

            ColumnLayout {
                anchors.fill: parent
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    SymbolicIcon {
                        iconSize: Theme.iconSm
                        source: "drive-harddisk-symbolic"
                        iconColor: Theme.notchTextSecondary
                    }

                    Text {
                        text: I18n.tr("tc_storage", "Disk")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }

                    StatusDot { level: root.diskLevel; Layout.alignment: Qt.AlignVCenter }
                    Item { Layout.fillWidth: true }

                    Text {
                        text: Math.round(HardwareService.diskUsage * 100) + "%"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(13)
                        font.weight: Font.Bold
                        font.features: { "tnum": 1 }
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }
                }

                // Progress Bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 3
                    radius: 1.5
                    color: Theme.notchSurfaceHover

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: Math.round(parent.width * Math.max(0, Math.min(1.0, HardwareService.diskUsage)))
                        radius: 1.5
                        color: Theme.notchText
                        Behavior on width { NumberAnimation { duration: Theme.motionBase } }
                    }
                }

                // Subtitle: Free GB
                Text {
                    Layout.fillWidth: true
                    text: Math.max(0, Math.round(HardwareService.diskTotalGb - HardwareService.diskUsedGb)) + " GB " + (I18n.isRTL ? "متاح" : "free")
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignLeft
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(9)
                    font.features: { "tnum": 1 }
                    color: Theme.notchTextTertiary
                    renderType: Theme.renderType
                }
            }
        }
    }

    // ── 2. SYSTEM VITALS & ENVIRONMENT ────────────────────────────────────────
    DashCard {
        Layout.fillWidth: true
        padding: 10

        RowLayout {
            anchors.fill: parent
            spacing: 12

            // Kernel
            RowLayout {
                spacing: 5
                SymbolicIcon { iconSize: Theme.iconSm; source: "system-run-symbolic"; iconColor: Theme.notchTextTertiary }
                Text {
                    text: HardwareService.kernel ? "Linux " + HardwareService.kernel : "Linux"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(10)
                    font.weight: Font.DemiBold
                    color: Theme.notchTextSecondary
                    renderType: Theme.renderType
                }
            }

            Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 12; color: Theme.notchBorderSubtle }

            // Uptime
            RowLayout {
                spacing: 5
                SymbolicIcon { iconSize: Theme.iconSm; source: "preferences-system-time-symbolic"; iconColor: Theme.notchTextTertiary }
                Text {
                    text: (I18n.isRTL ? "تشغيل: " : "Up: ") + I18n.digits(HardwareService.formatUptime(HardwareService.uptimeSec, I18n.isRTL))
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(10)
                    color: Theme.notchTextSecondary
                    renderType: Theme.renderType
                }
            }

            Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: 12; color: Theme.notchBorderSubtle }

            // Load Average
            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                Text {
                    text: I18n.tr("tc_load", "Load") + ":"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(10)
                    color: Theme.notchTextTertiary
                    renderType: Theme.renderType
                }
                Text {
                    Layout.fillWidth: true
                    text: (HardwareService.loadAvg || []).map(v => Number(v).toFixed(2)).join("  ")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(10)
                    font.features: { "tnum": 1 }
                    color: Theme.notchText
                    renderType: Theme.renderType
                    elide: Text.ElideRight
                }
            }
        }
    }

    // ── 3. BOTTOM SECTION: NETWORK & TOP PROCESSES ────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: root.dashGap

        // Network Traffic Card
        DashCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.horizontalStretchFactor: 45
            padding: 10

            ColumnLayout {
                anchors.fill: parent
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    SymbolicIcon {
                        iconSize: Theme.iconSm
                        source: "network-transmit-receive-symbolic"
                        iconColor: Theme.notchTextSecondary
                    }

                    Text {
                        text: I18n.tr("tc_network", "Network")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }
                }

                // Rates: Download / Upload
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: "↓ " + HardwareService.formatRate(HardwareService.netRx)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: Font.Bold
                            font.features: { "tnum": 1 }
                            color: Theme.notchText
                            renderType: Theme.renderType
                        }
                        Text {
                            text: I18n.tr("tc_download", "Download")
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(9)
                            color: Theme.notchTextTertiary
                            renderType: Theme.renderType
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: "↑ " + HardwareService.formatRate(HardwareService.netTx)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: Font.Bold
                            font.features: { "tnum": 1 }
                            color: Theme.notchTextSecondary
                            renderType: Theme.renderType
                        }
                        Text {
                            text: I18n.tr("tc_upload", "Upload")
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(9)
                            color: Theme.notchTextTertiary
                            renderType: Theme.renderType
                        }
                    }
                }
            }
        }

        // Top Processes Card
        DashCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.horizontalStretchFactor: 55
            padding: 10

            ColumnLayout {
                anchors.fill: parent
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    SymbolicIcon {
                        iconSize: Theme.iconSm
                        source: "utilities-system-monitor-symbolic"
                        iconColor: Theme.notchTextSecondary
                    }

                    Text {
                        Layout.fillWidth: true
                        text: I18n.tr("tc_top_processes", "Top Processes")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }

                    // Open monitor icon button
                    Rectangle {
                        implicitWidth: 18; implicitHeight: 18; radius: 9
                        color: monMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "↗"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            font.weight: Font.Bold
                            color: Theme.notchTextSecondary
                        }
                        MouseArea {
                            id: monMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openSystemMonitor()
                        }
                    }
                }

                // Process Rows (Top 3)
                Repeater {
                    model: (HardwareService.topProcs || []).slice(0, 3)

                    delegate: RowLayout {
                        id: procRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: procRow.modelData.name || ""
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            font.weight: Font.DemiBold
                            color: Theme.notchText
                            elide: Text.ElideRight
                            renderType: Theme.renderType
                        }

                        Text {
                            text: Math.round(procRow.modelData.cpu || 0) + "%"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(9)
                            font.features: { "tnum": 1 }
                            color: Theme.notchTextSecondary
                            renderType: Theme.renderType
                        }
                    }
                }

                // Fallback if no processes data yet
                Text {
                    visible: !(HardwareService.topProcs && HardwareService.topProcs.length > 0)
                    Layout.fillWidth: true
                    text: I18n.tr("tc_processes", "Processes") + "…"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(10)
                    color: Theme.notchTextTertiary
                    renderType: Theme.renderType
                }
            }
        }
    }
}

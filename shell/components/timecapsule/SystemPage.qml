import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../theme"
import "../../services"
import ".."

// SystemPage — the Time capsule's "System" tab: the machine at a glance.
//   Row 1  CPU · GPU · RAM: big percentage, model, 60-second history, the details that
//          matter (temperature, clock, power draw, fan, VRAM, swap); CPU adds its cores.
//   Row 2  Storage (each partition, read/write speed, drive temperature) · Network
//          (download/upload now and since boot, history, interface, local address).
//   Row 3  Kernel · uptime · load · processes, and a button for the full monitor app.
// Everything comes from HardwareService, which samples only while this page is open.
ColumnLayout {
    id: root

    property bool live: false
    property int dashGap: 8
    spacing: dashGap

    function t(ar, en) { return I18n.isRTL ? ar : en; }
    function num(v, digits) { return I18n.digits(Number(v).toFixed(digits || 0)); }
    function temp(v) { return (v === null || v === undefined) ? "—" : I18n.digits(Math.round(v)) + "°"; }
    function pct(f) { return I18n.digits(Math.round((f || 0) * 100)) + "%"; }
    function gb(v) { return I18n.digits(Number(v || 0).toFixed(1)); }
    function level(f, warn, crit) { return f >= crit ? 2 : (f >= warn ? 1 : 0); }
    function rate(b) { return I18n.digits(HardwareService.formatRate(b)); }

    readonly property bool gpu: HardwareService.hasGpu

    // ── Row 1: CPU · GPU · RAM ───────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: root.dashGap

        MetricCard {
            icon: "cpu-symbolic"
            title: root.t("المعالج", "CPU")
            model: HardwareService.cpuName
            value: HardwareService.cpuUsage
            status: root.level(HardwareService.cpuUsage, 0.75, 0.92)
            history: HardwareService.cpuHistory
            stats: [
                [root.t("الحرارة", "Temp"), root.temp(HardwareService.cpuTemp)],
                [root.t("التردد", "Clock"), HardwareService.cpuFreq ? root.num(HardwareService.cpuFreq / 1000, 1) + " GHz" : "—"],
                [root.t("الطاقة", "Power"), HardwareService.cpuPower !== null ? root.num(HardwareService.cpuPower, 0) + " W" : "—"],
                [root.t("الأنوية", "Threads"), I18n.digits(HardwareService.cores.length || "—")]
            ]
            CoreStrip {
                Layout.fillWidth: true
                Layout.preferredHeight: 16
                values: HardwareService.cores
            }
        }

        MetricCard {
            visible: root.gpu
            icon: "video-display-symbolic"
            title: root.t("كرت الشاشة", "GPU")
            model: HardwareService.gpuName
            value: HardwareService.gpuUsage || 0
            status: root.level(HardwareService.gpuUsage || 0, 0.80, 0.95)
            history: HardwareService.gpuHistory
            stats: [
                [root.t("الحرارة", "Temp"), root.temp(HardwareService.gpuTemp)],
                [root.t("الذاكرة", "VRAM"), HardwareService.gpuVramTotal ? root.gb(HardwareService.gpuVramUsed) + " / " + root.gb(HardwareService.gpuVramTotal) + " GB" : "—"],
                [root.t("الطاقة", "Power"), HardwareService.gpuPower !== null
                    ? root.num(HardwareService.gpuPower, 0) + (HardwareService.gpuPowerLimit ? " / " + root.num(HardwareService.gpuPowerLimit, 0) : "") + " W" : "—"],
                [root.t("المروحة", "Fan"), HardwareService.gpuFan !== null ? I18n.digits(HardwareService.gpuFan) + "%" : "—"]
            ]
        }

        MetricCard {
            icon: "memory-symbolic"
            title: root.t("الذاكرة", "Memory")
            model: root.gb(HardwareService.ramTotalGb) + " GB"
            value: HardwareService.ramUsage
            status: root.level(HardwareService.ramUsage, 0.80, 0.92)
            history: HardwareService.ramHistory
            stats: [
                [root.t("مستخدمة", "Used"), root.gb(HardwareService.ramUsedGb) + " GB"],
                [root.t("متاحة", "Free"), root.gb(Math.max(0, HardwareService.ramTotalGb - HardwareService.ramUsedGb)) + " GB"],
                [root.t("التبديل", "Swap"), HardwareService.swapTotalGb > 0
                    ? root.gb(HardwareService.swapUsedGb) + " / " + root.gb(HardwareService.swapTotalGb) + " GB" : root.t("لا يوجد", "None")],
                [root.t("العمليات", "Processes"), I18n.digits(HardwareService.totalTasks || "—")]
            ]
        }
    }

    // ── Row 2: Storage · Network ─────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: root.dashGap

        DashCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            padding: 12

            ColumnLayout {
                anchors.fill: parent
                spacing: 8

                CardHeader {
                    icon: "drive-harddisk-symbolic"
                    title: root.t("التخزين", "Storage")
                    trailing: HardwareService.nvmeTemp !== null ? root.temp(HardwareService.nvmeTemp) : ""
                }

                Repeater {
                    model: HardwareService.mounts
                    delegate: ColumnLayout {
                        id: mnt
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 3
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: mnt.modelData.mount === "/" ? root.t("النظام  /", "System  /") : mnt.modelData.mount
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(11)
                                font.weight: Font.DemiBold
                                color: Theme.notchText
                                renderType: Theme.renderType
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: root.gb(mnt.modelData.used) + " / " + root.gb(mnt.modelData.total) + " GB"
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(10)
                                font.features: { "tnum": 1 }
                                color: Theme.notchTextSecondary
                                renderType: Theme.renderType
                            }
                        }
                        Bar { Layout.fillWidth: true; value: mnt.modelData.percent / 100; status: root.level(mnt.modelData.percent / 100, 0.85, 0.95) }
                    }
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Stat { label: root.t("قراءة", "Read"); value: root.rate(HardwareService.diskRead) }
                    Stat { label: root.t("كتابة", "Write"); value: root.rate(HardwareService.diskWrite) }
                }
            }
        }

        DashCard {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            padding: 12

            ColumnLayout {
                anchors.fill: parent
                spacing: 8

                CardHeader {
                    icon: "network-wired-symbolic"
                    title: root.t("الشبكة", "Network")
                    trailing: HardwareService.netIface
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14
                    BigRate { arrow: "↓"; label: root.t("تنزيل", "Down"); value: root.rate(HardwareService.netRx) }
                    BigRate { arrow: "↑"; label: root.t("رفع", "Up"); value: root.rate(HardwareService.netTx) }
                }

                TrendChart {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    maxValue: 0
                    gridLines: false
                    active: root.live
                    series: [
                        { data: HardwareService.netRxHistory, alpha: 0.9, width: 1.5, fill: true },
                        { data: HardwareService.netTxHistory, alpha: 0.45, width: 1, fill: false }
                    ]
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Stat { label: root.t("منذ التشغيل", "Since boot"); value: "↓ " + I18n.digits(HardwareService.formatBytes(HardwareService.netRxTotal)) + "  ↑ " + I18n.digits(HardwareService.formatBytes(HardwareService.netTxTotal)) }
                    Item { Layout.fillWidth: true }
                    Stat { visible: HardwareService.ip.length > 0; label: root.t("العنوان", "Address"); value: HardwareService.ip }
                }
            }
        }
    }

    // ── Row 3: system line ───────────────────────────────────────────────
    DashCard {
        Layout.fillWidth: true
        padding: 10

        RowLayout {
            anchors.fill: parent
            spacing: 16
            Stat { label: "Linux"; value: HardwareService.kernel || "—" }
            Stat { label: root.t("مدة التشغيل", "Uptime"); value: I18n.digits(HardwareService.formatUptime(HardwareService.uptimeSec, I18n.isRTL)) }
            Stat {
                label: root.t("الحمل", "Load")
                value: I18n.digits((HardwareService.loadAvg || [0, 0, 0]).map(v => Number(v).toFixed(2)).join("  "))
            }
            Item { Layout.fillWidth: true }
            PillButton {
                iconName: "utilities-system-monitor-symbolic"
                text: root.t("مراقب النظام", "System Monitor")
                onClicked: {
                    Quickshell.execDetached([ConfigManager.projectDir + "/bin/delo-app", "monitor"]);
                    ShellState.closeTimeCapsule();
                }
            }
        }
    }

    // ── Building blocks ──────────────────────────────────────────────────
    component CardHeader: RowLayout {
        property string icon: ""
        property string title: ""
        property string trailing: ""
        property int status: -1
        Layout.fillWidth: true
        spacing: 6
        SymbolicIcon { iconSize: Theme.iconSm; source: parent.icon; iconColor: Theme.notchTextSecondary }
        Text {
            text: parent.title
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(12)
            font.weight: Font.DemiBold
            color: Theme.notchText
            renderType: Theme.renderType
        }
        StatusDot { visible: parent.status > 0; level: Math.max(0, parent.status); Layout.alignment: Qt.AlignVCenter }
        Item { Layout.fillWidth: true }
        Text {
            visible: text.length > 0
            text: parent.trailing
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(10)
            font.features: { "tnum": 1 }
            color: Theme.notchTextTertiary
            renderType: Theme.renderType
        }
    }

    component Stat: ColumnLayout {
        property string label: ""
        property string value: ""
        spacing: 0
        Text {
            text: parent.label
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(9)
            color: Theme.notchTextTertiary
            renderType: Theme.renderType
        }
        Text {
            text: parent.value
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(11)
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            color: Theme.notchText
            renderType: Theme.renderType
        }
    }

    component BigRate: RowLayout {
        property string arrow: ""
        property string label: ""
        property string value: ""
        spacing: 6
        Text {
            text: parent.arrow
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(16)
            font.weight: Font.Bold
            color: Theme.notchTextSecondary
            renderType: Theme.renderType
        }
        ColumnLayout {
            spacing: 0
            Text {
                text: parent.parent.value
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(14)
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
                color: Theme.notchText
                renderType: Theme.renderType
            }
            Text {
                text: parent.parent.label
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(9)
                color: Theme.notchTextTertiary
                renderType: Theme.renderType
            }
        }
    }

    component Bar: Rectangle {
        property real value: 0
        property int status: 0
        implicitHeight: 4
        radius: 2
        color: Theme.notchSurfaceHover
        Rectangle {
            height: parent.height
            radius: parent.radius
            width: Math.round(parent.width * Math.max(0, Math.min(1, parent.value)))
            // Monochrome bar; only a nearly full disk or a pegged chip turns amber / red.
            color: parent.status === 2 ? Theme.colors.danger : (parent.status === 1 ? Theme.colors.warning : Theme.notchText)
            Behavior on width { NumberAnimation { duration: Theme.motionBase } }
        }
    }

    component MetricCard: DashCard {
        id: mc
        property string icon: ""
        property string title: ""
        property string model: ""
        property real value: 0
        property int status: 0
        property var history: []
        property var stats: []
        default property alias extra: extraSlot.data

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        Layout.fillHeight: true
        padding: 12

        ColumnLayout {
            anchors.fill: parent
            spacing: 6

            CardHeader { icon: mc.icon; title: mc.title; status: mc.status }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    text: root.pct(mc.value)
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(24)
                    font.weight: Font.Bold
                    font.features: { "tnum": 1 }
                    color: Theme.notchText
                    renderType: Theme.renderType
                }
                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignBottom
                    Layout.bottomMargin: 4
                    horizontalAlignment: Text.AlignRight
                    text: mc.model
                    elide: Text.ElideRight
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(10)
                    color: Theme.notchTextTertiary
                    renderType: Theme.renderType
                }
            }

            TrendChart {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                maxValue: 1.0
                gridLines: false
                active: root.live
                series: [{ data: mc.history, alpha: 0.9, width: 1.5, fill: true }]
            }

            ColumnLayout {
                id: extraSlot
                Layout.fillWidth: true
                visible: children.length > 0
            }

            // The cards share one height: spare room goes here, so the details line up
            // at the bottom of all three.
            Item { Layout.fillHeight: true }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                rowSpacing: 4
                columnSpacing: 8
                Repeater {
                    model: mc.stats
                    delegate: Stat {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        label: modelData[0]
                        value: modelData[1]
                    }
                }
            }
        }
    }
}

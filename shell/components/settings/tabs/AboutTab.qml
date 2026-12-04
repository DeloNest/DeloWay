// About — system information, hardware profile, shortcuts guide and reset.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../../theme"
import "../../../services"
import "../common"
import "../../"

Item {
    id: root

    implicitWidth: 500
    implicitHeight: mainCol.implicitHeight + (Theme.space24 * 2)
    width: parent ? parent.width : implicitWidth
    height: implicitHeight
    LayoutMirroring.enabled: I18n.isRTL
    LayoutMirroring.childrenInherit: true

    property string osDistro: ""
    property string osKernel: ""
    property string osHostname: ""
    property string osCpu: ""
    property string osRam: ""
    property string osGpu: ""
    property string osUptime: ""
    property string osHyprland: ""
    property bool confirmReset: false

    // ── Profiles (scripts/deloway-profile.py) ─────────────────────────
    property var profiles: []
    property string profileStatus: ""
    property string confirmImportPath: ""
    readonly property string profileScript: ConfigManager.projectDir + "/scripts/deloway-profile.py"

    function refreshProfiles() { profileListProc.running = true; }

    Process {
        id: profileListProc
        command: ["python3", root.profileScript, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.profiles = (JSON.parse(this.text).profiles || []).slice(0, 6); } catch (e) { root.profiles = []; }
            }
        }
    }
    Process {
        id: profileExportProc
        command: ["python3", root.profileScript, "export"]
        stdout: StdioCollector {
            onStreamFinished: {
                let r = {};
                try { r = JSON.parse(this.text); } catch (e) {}
                root.profileStatus = r.success
                    ? (I18n.isRTL ? "تم الحفظ في " : "Saved to ") + r.path
                    : (I18n.isRTL ? "تعذّر التصدير: " : "Export failed: ") + (r.error || "");
                root.refreshProfiles();
            }
        }
    }
    Process {
        id: profileImportProc
        stdout: StdioCollector {
            onStreamFinished: {
                let r = {};
                try { r = JSON.parse(this.text); } catch (e) {}
                if (r.success) {
                    // Restart from Hyprland, not as our child: the restart kills this process.
                    Quickshell.execDetached(["python3", ConfigManager.projectDir + "/scripts/deloway_hypr.py", "dispatch", "exec", ConfigManager.projectDir + "/scripts/restart-shell.sh"]);
                } else {
                    root.profileStatus = (I18n.isRTL ? "تعذّر الاستيراد: " : "Import failed: ") + (r.error || "");
                }
            }
        }
    }

    component PillButton: Rectangle {
        id: pill
        property string label: ""
        property bool strong: false
        signal clicked()
        height: 28
        implicitWidth: pillText.implicitWidth + Theme.space24
        radius: 14
        color: pill.strong ? Theme.inverseSurface
             : (pillMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated)
        border.color: pill.strong ? Theme.inverseSurface : Theme.notchBorderSubtle
        border.width: 1
        Text {
            id: pillText
            anchors.centerIn: parent
            text: pill.label
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(11)
            font.weight: Font.DemiBold
            color: pill.strong ? Theme.inverseText : Theme.notchText
        }
        MouseArea {
            id: pillMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }

    Component.onCompleted: { sysInfoProc.running = true; refreshProfiles(); }

    onVisibleChanged: {
        if (visible) {
            sysInfoProc.running = true;
            root.confirmReset = false;
            root.confirmImportPath = "";
            root.refreshProfiles();
        }
    }

    // ── Human-readable hardware text ──────────────────────────────────
    // "Intel(R) Core(TM) i9-9900K CPU @ 3.60GHz" → "Intel Core i9-9900K"
    function cleanCpu(s) {
        return String(s || "").replace(/\((R|TM|tm|r)\)/g, "").replace(/\bCPU\b/g, "")
            .replace(/@.*$/, "").replace(/\b\d+-Core Processor\b/i, "")
            .replace(/with Radeon.*$/i, "").replace(/\s+/g, " ").trim();
    }
    // "NVIDIA Corporation TU116 [GeForce GTX 1660 Ti] (rev a1)" → "NVIDIA GeForce GTX 1660 Ti"
    function cleanGpu(s) {
        s = String(s || "").replace(/\(rev [^)]*\)/g, "").trim();
        const vendor = /nvidia/i.test(s) ? "NVIDIA" : /amd|ati\b|advanced micro/i.test(s) ? "AMD"
                     : /intel/i.test(s) ? "Intel" : "";
        const m = /\[([^\]]+)\]\s*$/.exec(s);                     // the marketing name
        let name = m ? m[1].split("/")[0].trim() : s.replace(/Corporation|Inc\.?|\[AMD\/ATI\]/g, "");
        if (vendor && name.toLowerCase().indexOf(vendor.toLowerCase()) !== 0) name = vendor + " " + name;
        return name.replace(/\([^)]*\)/g, "").replace(/\s+/g, " ").trim();
    }
    // kB from /proc/meminfo → installed size ("32 GB"): MemTotal is a little under it.
    function ramText(kb) {
        const gib = Number(kb) / 1048576;
        if (!gib) return "";
        return I18n.digits(String(Math.ceil(gib))) + (I18n.isRTL ? " غيغابايت" : " GB");
    }
    // seconds → "3 ساعات و12 دقيقة" / "3 h 12 min"
    function uptimeText(sec) {
        sec = Number(sec) || 0;
        if (sec < 60) return I18n.isRTL ? "أقل من دقيقة" : "less than a minute";
        const d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60);
        const parts = [];
        if (I18n.isRTL) {
            // Arabic counting: 1 and 2 are the bare noun (ساعة / ساعتين), 3–10 plural, 11+ singular.
            const ar = (n, one, two, few, many) => n === 1 ? one : n === 2 ? two
                       : I18n.digits(String(n)) + " " + (n <= 10 ? few : many);
            if (d) parts.push(ar(d, "يوم", "يومين", "أيام", "يوماً"));
            if (h) parts.push(ar(h, "ساعة", "ساعتين", "ساعات", "ساعة"));
            if (m || !parts.length) parts.push(ar(m, "دقيقة", "دقيقتين", "دقائق", "دقيقة"));
            return parts.join(" و");
        }
        if (d) parts.push(d + " d");
        if (h) parts.push(h + " h");
        if (m || !parts.length) parts.push(m + " min");
        return parts.join(" ");
    }

    // Process to fetch comprehensive system & hardware info
    Process {
        id: sysInfoProc
        command: [
            "sh", "-c",
            "distro=$(grep PRETTY_NAME /etc/os-release 2>/dev/null | cut -d= -f2 | tr -d '\"'); " +
            "[ -z \"$distro\" ] && distro=$(uname -s); " +
            "kernel=$(uname -r); " +
            "host=$(uname -n); " +
            "cpu=$(grep -m1 'model name' /proc/cpuinfo 2>/dev/null | cut -d: -f2 | xargs); " +
            // Plain numbers and names; formatting (units, language) happens in QML.
            "ram=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null); " +
            "gpu=$(lspci 2>/dev/null | grep -iE 'vga|3d|display' | head -1 | cut -d: -f3- | xargs); " +
            "uptime=$(cut -d. -f1 /proc/uptime 2>/dev/null); " +
            "hypr=$(hyprctl version 2>/dev/null | head -1 | awk '{print $1, $2}'); " +
            "echo \"$distro|$kernel|$host|$cpu|$ram|$gpu|$uptime|$hypr\""
        ]
        stdout: SplitParser {
            onRead: data => {
                var parts = data.trim().split("|");
                if (parts.length >= 8) {
                    root.osDistro = parts[0];
                    root.osKernel = parts[1];
                    root.osHostname = parts[2];
                    root.osCpu = root.cleanCpu(parts[3]);
                    root.osRam = root.ramText(parts[4]);
                    root.osGpu = root.cleanGpu(parts[5]);
                    root.osUptime = root.uptimeText(parts[6]);
                    root.osHyprland = parts[7];
                }
            }
        }
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.space24
        spacing: Theme.space24
        LayoutMirroring.enabled: I18n.isRTL
        LayoutMirroring.childrenInherit: true

        // ── 1. OS & Desktop Environment ──────────────────────────────
        SettingsSection {
            title: I18n.isRTL ? "نظام التشغيل والواجهة" : "OS & Desktop Environment"

            // DeloWay Shell
            SettingsRow {
                title: I18n.tr("about_shell_title")
                subtitle: I18n.isRTL
                    ? "واجهة سطح مكتب بسيطة وواضحة، مصممة لشاشات OLED"
                    : "OLED-first monochrome desktop shell built with Quickshell"
                icon: "applications-system-symbolic"
                showDivider: true

                Rectangle {
                    height: 24
                    implicitWidth: verText.implicitWidth + 16
                    radius: 12
                    color: Theme.notchSurfaceActive
                    border.color: Theme.notchBorderHighlight
                    border.width: 1

                    Text {
                        id: verText
                        anchors.centerIn: parent
                        text: "v2.0 OLED"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(10)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                    }
                }
            }

            // Linux Distribution
            SettingsRow {
                title: I18n.isRTL ? "توزيعة النظام" : "Distribution"
                subtitle: root.osDistro || "Arch Linux"
                icon: "system-symbolic"
                showDivider: true

                Rectangle {
                    height: 24
                    implicitWidth: archText.implicitWidth + 16
                    radius: 12
                    color: Theme.notchSurfaceElevated
                    border.color: Theme.notchBorderSubtle
                    border.width: 1

                    Text {
                        id: archText
                        anchors.centerIn: parent
                        text: "x86_64"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(10)
                        font.weight: Font.Normal
                        color: Theme.notchTextSecondary
                    }
                }
            }

            // Linux Kernel
            SettingsRow {
                title: I18n.isRTL ? "نواة لينكس" : "Linux Kernel"
                subtitle: I18n.ltr(root.osKernel || "Linux")
                icon: "utilities-terminal-symbolic"
                showDivider: true
            }

            // Compositor / Window Manager
            SettingsRow {
                title: I18n.isRTL ? "مدير النوافذ" : "Window Compositor"
                subtitle: I18n.ltr(root.osHyprland || "Hyprland Wayland Compositor")
                icon: "preferences-system-symbolic"
                showDivider: true
            }

            // Hostname
            SettingsRow {
                title: I18n.isRTL ? "اسم الجهاز" : "Device Name"
                subtitle: I18n.ltr(root.osHostname || "localhost")
                icon: "network-server-symbolic"
                showDivider: false
            }
        }

        // ── 2. Hardware Specifications ────────────────────────────────
        SettingsSection {
            title: I18n.isRTL ? "مواصفات العتاد والأجهزة" : "Hardware Specifications"

            // Processor (CPU)
            SettingsRow {
                title: I18n.isRTL ? "المعالج" : "Processor (CPU)"
                subtitle: I18n.ltr(root.osCpu)
                icon: "computer-symbolic"
                showDivider: true
            }

            // Memory (RAM)
            SettingsRow {
                title: I18n.isRTL ? "الذاكرة" : "Memory (RAM)"
                subtitle: root.osRam
                icon: "device-symbolic"
                showDivider: true
            }

            // Graphics (GPU)
            SettingsRow {
                title: I18n.isRTL ? "بطاقة الرسوميات" : "Graphics (GPU)"
                subtitle: I18n.ltr(root.osGpu)
                icon: "video-display-symbolic"
                showDivider: true
            }

            // System Uptime
            SettingsRow {
                title: I18n.isRTL ? "مدة التشغيل" : "System Uptime"
                subtitle: root.osUptime
                icon: "preferences-system-time-symbolic"
                showDivider: false
            }
        }

        // ── Profiles: export / import ────────────────────────────────
        SettingsSection {
            title: I18n.isRTL ? "النسخ الاحتياطي والنقل" : "Backup & Transfer"

            SettingsRow {
                title: I18n.isRTL ? "تصدير الإعدادات" : "Export settings"
                subtitle: root.profileStatus
                    || (I18n.isRTL ? "ملف واحد فيه المظهر والشريط والمجلدات والمنبهات والملاحظات والخلفية"
                                   : "One file with appearance, dock, folders, alarms, notes and wallpaper")
                icon: "document-save-symbolic"
                showDivider: root.profiles.length > 0

                PillButton {
                    label: profileExportProc.running ? "…" : (I18n.isRTL ? "تصدير" : "Export")
                    onClicked: if (!profileExportProc.running) profileExportProc.running = true
                }
            }

            Repeater {
                model: root.profiles
                delegate: SettingsRow {
                    required property var modelData
                    required property int index
                    readonly property bool confirming: root.confirmImportPath === modelData.path
                    title: modelData.name
                    subtitle: confirming
                        ? (I18n.isRTL ? "ستُستبدل إعداداتك الحالية (تُحفظ نسخة منها تلقائياً) ثم تُعاد تشغيل الواجهة"
                                      : "Your current settings are replaced (a copy is kept) and the shell restarts")
                        : I18n.fullDateText(new Date(modelData.mtime * 1000)) + "  ·  " + I18n.fileSize(modelData.size)
                          + (modelData.backup ? (I18n.isRTL ? "  ·  نسخة تلقائية" : "  ·  automatic backup") : "")
                    icon: modelData.backup ? "document-revert-symbolic" : "document-open-symbolic"
                    showDivider: index < root.profiles.length - 1

                    RowLayout {
                        spacing: Theme.space8
                        PillButton {
                            visible: confirming
                            label: I18n.isRTL ? "إلغاء" : "Cancel"
                            onClicked: root.confirmImportPath = ""
                        }
                        PillButton {
                            strong: confirming
                            label: confirming ? (I18n.isRTL ? "تأكيد الاستيراد" : "Confirm import") : (I18n.isRTL ? "استيراد" : "Import")
                            onClicked: {
                                if (!confirming) { root.confirmImportPath = modelData.path; return; }
                                root.confirmImportPath = "";
                                profileImportProc.command = ["python3", root.profileScript, "import", modelData.path];
                                profileImportProc.running = true;
                            }
                        }
                    }
                }
            }
        }

        // ── 3. Reset ─────────────────────────────────────────────────
        SettingsSection {
            title: I18n.isRTL ? "إعادة الضبط" : "Reset"

            // Dangerous Action: Factory Reset
            SettingsRow {
                title: I18n.isRTL ? "إعادة ضبط إعدادات DeloWay" : "Reset DeloWay Settings"
                subtitle: root.confirmReset
                    ? (I18n.isRTL ? "هل أنت متأكد؟ سترجع كل الإعدادات كما كانت أول مرة" : "Are you sure? All user settings will be reverted to defaults")
                    : (I18n.isRTL ? "إرجاع خيارات المظهر والشريط والنوافذ إلى وضعها الأصلي" : "Revert all theme, dock, and window options to defaults")
                icon: "dialog-warning-symbolic"
                iconColor: Theme.colors.urgent
                showDivider: false

                RowLayout {
                    spacing: Theme.space8
                    LayoutMirroring.enabled: I18n.isRTL
                    LayoutMirroring.childrenInherit: true

                    // Cancel confirmation if active
                    Rectangle {
                        visible: root.confirmReset
                        height: 28
                        implicitWidth: cancelText.implicitWidth + Theme.space16
                        radius: 14
                        color: cancelMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated
                        border.color: Theme.notchBorderSubtle
                        border.width: 1

                        Text {
                            id: cancelText
                            anchors.centerIn: parent
                            text: I18n.isRTL ? "إلغاء" : "Cancel"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(11)
                            color: Theme.notchTextSecondary
                        }

                        MouseArea {
                            id: cancelMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.confirmReset = false
                        }
                    }

                    // Reset / Confirm Button
                    Rectangle {
                        height: 28
                        implicitWidth: resetBtnText.implicitWidth + Theme.space24
                        radius: 14
                        color: root.confirmReset
                            ? (resetMa.pressed ? Theme.primaryHover : Theme.inverseSurface)
                            : (resetMa.pressed ? Theme.notchSurfaceActive : (resetMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated))
                        border.color: root.confirmReset ? Theme.inverseSurface : (resetMa.containsMouse ? Theme.notchBorderHighlight : Theme.notchBorderSubtle)
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                        Text {
                            id: resetBtnText
                            anchors.centerIn: parent
                            text: root.confirmReset ? (I18n.isRTL ? "تأكيد الاستعادة" : "Confirm Reset") : (I18n.isRTL ? "استعادة الافتراضي" : "Reset to Defaults")
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(11)
                            font.weight: Font.DemiBold
                            color: root.confirmReset ? Theme.inverseText : (resetMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary)
                        }

                        MouseArea {
                            id: resetMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!root.confirmReset) {
                                    root.confirmReset = true;
                                } else {
                                    ConfigManager.resetToDefaults();
                                    root.confirmReset = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

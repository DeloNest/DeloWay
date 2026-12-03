// Advanced — the technical settings of every page in one place, so the other pages keep
// only what most people change. Each row works exactly as it did on its original page.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../../../services"
import "../../../theme"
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

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Theme.space24
        spacing: Theme.space24
        LayoutMirroring.enabled: I18n.isRTL
        LayoutMirroring.childrenInherit: true

        SettingsSection {
            title: I18n.isRTL ? "الشاشة" : "Display"

            // Color Depth / 10-bit format
            SettingsRow {
                title: I18n.tr("display_color_format")
                subtitle: I18n.tr("display_color_format_desc")
                icon: "applications-graphics-symbolic"
                showDivider: true

                Rectangle {
                    implicitHeight: 28
                    implicitWidth: fmtText.implicitWidth + Theme.space16
                    radius: 14
                    color: Theme.notchSurfaceActive
                    border.color: Theme.notchBorderHighlight
                    border.width: 1

                    Text {
                        id: fmtText

                        anchors.centerIn: parent
                        text: (DisplayService.currentFormat && DisplayService.currentFormat.length > 0) ? (DisplayService.currentFormat + " (10-bit · 1.07B)") : "10-bit Wide Color"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                    }

                }

            }

            // Adaptive Sync (VRR)
            SettingsRow {
                title: I18n.tr("display_vrr")
                subtitle: I18n.tr("display_vrr_desc")
                icon: "speedometer-symbolic"
                showDivider: false

                SettingsToggle {
                    checked: DisplayService.vrrEnabled
                    onToggled: (chk) => {
                        DisplayService.setVrr(chk);
                    }
                }

            }
        }

        SettingsSection {
            title: I18n.isRTL ? "تفاصيل الشبكة" : "Network details"

            // IPv4 Address
            SettingsRow {
                title: I18n.isRTL ? "عنوان IPv4" : "IPv4 Address"
                subtitle: NetworkService.ipDetails.ipv4 || (I18n.isRTL ? "غير متاح" : "Not assigned")
                icon: "network-workgroup-symbolic"
                showDivider: true
            }

            // Default Gateway
            SettingsRow {
                title: I18n.isRTL ? "عنوان الراوتر (البوابة)" : "Default Gateway"
                subtitle: NetworkService.ipDetails.gateway || (I18n.isRTL ? "غير محددة" : "None")
                icon: "network-server-symbolic"
                showDivider: true
            }

            // DNS Servers
            SettingsRow {
                title: I18n.isRTL ? "خوادم أسماء المواقع (DNS)" : "DNS Servers"
                subtitle: (NetworkService.ipDetails.dns && NetworkService.ipDetails.dns.length > 0)
                    ? NetworkService.ipDetails.dns.join(" • ")
                    : (I18n.isRTL ? "تلقائي من الشبكة" : "Automatic DHCP")
                icon: "preferences-system-network-symbolic"
                showDivider: true
            }

            // MAC & Interface
            SettingsRow {
                title: I18n.isRTL ? "منفذ الشبكة وعنوان الجهاز (MAC)" : "Hardware Interface & MAC"
                subtitle: (NetworkService.ipDetails.interface || "wlan0") + " • " + (NetworkService.ipDetails.mac || "00:00:00:00:00:00")
                icon: "drive-harddisk-symbolic"
                showDivider: false
            }
        }

        SettingsSection {
            title: I18n.isRTL ? "النوافذ" : "Windows"

            // Focus Follows Mouse
            SettingsRow {
                title: I18n.isRTL ? "التركيز يتبع الماوس" : "Focus Follows Mouse"
                subtitle: I18n.isRTL ? "نقل التركيز تلقائياً للنافذة بمجرد تحريك المؤشر فوقها" : "Automatically focus window when moving cursor over it"
                icon: "system-search-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setFollowMouse(!ConfigManager.followMouse)

                SettingsToggle {
                    checked: ConfigManager.followMouse
                    onToggled: ch => ConfigManager.setFollowMouse(ch)
                }
            }

            // Dim Inactive Windows
            SettingsRow {
                title: I18n.isRTL ? "تعتيم النوافذ الخلفية" : "Dim Inactive Windows"
                subtitle: I18n.isRTL ? "خفض سطوع النوافذ غير النشطة للتركيز على النافذة الحالية" : "Dim inactive background windows to emphasize current task"
                icon: "display-brightness-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setDimInactive(!ConfigManager.dimInactive)

                SettingsToggle {
                    checked: ConfigManager.dimInactive
                    onToggled: ch => ConfigManager.setDimInactive(ch)
                }
            }

            // Fixed Workspaces Count
            SettingsRow {
                title: I18n.isRTL ? "عدد مساحات العمل الظاهرة دائماً" : "Fixed Workspaces Count"
                subtitle: I18n.isRTL ? "تبقى هذه المساحات ظاهرة حتى وهي فارغة" : "Minimum workspace slots shown permanently"
                icon: "view-paged-symbolic"
                showDivider: false

                SettingsChoice {
                    options: [
                        { "value": 3,  "label": "3" },
                        { "value": 5,  "label": "5" },
                        { "value": 8,  "label": "8" },
                        { "value": 10, "label": "10" }
                    ]
                    current: ConfigManager.workspacesCount
                    onChosen: (v) => ConfigManager.setWorkspacesCount(v)
                }
            }
        }

        SettingsSection {
            title: I18n.isRTL ? "الأداء" : "Performance"

            // Performance Tier
            SettingsRow {
                title: I18n.isRTL ? "التأثيرات المرئية" : "Graphics & Visual Effects"
                subtitle: I18n.isRTL ? "التمويه والظلال ونعومة الحركة؛ الأخف يوفّر جهد بطاقة الرسوميات والبطارية" : "Control blur, acrylic glass, and layered shadow fidelity"
                icon: "power-profile-balanced-symbolic"
                showDivider: true

                SettingsChoice {
                    options: [
                        { "value": 0, "label": I18n.isRTL ? "خفيف" : "Efficient" },
                        { "value": 1, "label": I18n.isRTL ? "متوازن" : "Balanced" },
                        { "value": 2, "label": I18n.isRTL ? "فائق" : "High" }
                    ]
                    current: ConfigManager.performanceTier
                    onChosen: (v) => ConfigManager.setPerformanceTier(v)
                }

            }

        }

        SettingsSection {
            title: I18n.isRTL ? "اللغة والوقت" : "Language & time"

            // Keyboard Layout Switching Shortcut
            SettingsRow {
                title: I18n.isRTL ? "اختصار تغيير لغة الكتابة" : "Switch Layout Shortcut"
                subtitle: I18n.isRTL ? "المفاتيح التي تبدّل بين لغات لوحة المفاتيح" : "Keyboard shortcut to toggle between configured languages"
                icon: "preferences-desktop-keyboard-shortcuts-symbolic"
                showDivider: true

                // Super+Space is the launcher, so it is not offered. "Custom" records any key
                // on the Shortcuts page (switch_layout action).
                SettingsChoice {
                    readonly property var customKeys: {
                        const a = (ShortcutService.actions || []).find(x => x.id === "switch_layout");
                        return a ? ShortcutService.actionKeys(a).join(" + ") : "";
                    }
                    options: [
                        { "value": "alt_shift", "label": "Alt + Shift" },
                        { "value": "ctrl_shift", "label": "Ctrl + Shift" },
                        { "value": "caps", "label": "Caps Lock" },
                        { "value": "custom", "label": (ConfigManager.keyboardSwitch === "custom" && customKeys)
                                                     ? customKeys : (I18n.isRTL ? "مخصص…" : "Custom…") }
                    ]
                    current: ConfigManager.keyboardSwitch
                    onChosen: (v) => {
                        if (v === "custom") ShellState.recordShortcut("switch_layout");
                        else ConfigManager.setKeyboardSwitch(v);
                    }
                }
            }

            // Auto-sync NTP
            SettingsRow {
                title: I18n.isRTL ? "ضبط الوقت تلقائياً" : "Set Time Automatically (NTP)"
                subtitle: I18n.isRTL ? "يأخذ الوقت والتاريخ الصحيحين من الإنترنت" : "Synchronize system clock with network time protocol servers"
                icon: "network-wireless-symbolic"
                showDivider: false

                SettingsToggle {
                    checked: true
                    onToggled: (ch) => {
                        ConfigManager.run(["timedatectl", "set-ntp", ch ? "true" : "false"]);
                    }
                }
            }
        }

        SettingsSection {
            title: I18n.isRTL ? "الموسيقى" : "Music"

            // Quick Music Launch Target
            SettingsRow {
                title: I18n.isRTL ? "ما يفتح عند الضغط على الموسيقى" : "Music Launch Target"
                subtitle: I18n.isRTL ? "التطبيق أو الموقع الذي يفتح عند الضغط على الموسيقى وهي متوقفة" : "App or service launched when clicking idle music capsule"
                icon: "media-optical-audio-symbolic"
                showDivider: true

                RowLayout {
                    spacing: Theme.space4
                    LayoutMirroring.enabled: I18n.isRTL
                    LayoutMirroring.childrenInherit: true

                    Repeater {
                        model: [
                            { id: "spotify", type: "app", label: "Spotify", val: "spotify" },
                            { id: "ytm",     type: "url", label: "YouTube Music", val: "https://music.youtube.com" },
                            { id: "celluloid", type: "app", label: "Celluloid", val: "io.github.celluloid_player.Celluloid" },
                            { id: "mpv",     type: "app", label: "MPV", val: "mpv" }
                        ]
                        delegate: Rectangle {
                            id: targetPill
                            required property var modelData
                            readonly property bool isSelected: {
                                var cur = ConfigManager.musicLaunchTarget;
                                if (!cur) return modelData.id === "spotify";
                                if (modelData.type === "url") return cur.type === "url" && cur.value === modelData.val;
                                return cur.type === "app" && cur.value === modelData.val;
                            }

                            height: 28
                            implicitWidth: targetText.implicitWidth + Theme.space16
                            radius: 14
                            color: targetPill.isSelected ? Theme.notchSurfaceActive : (targetMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                            border.color: targetPill.isSelected ? Theme.notchBorderHighlight : (targetMa.containsMouse ? Theme.notchBorder : Theme.notchBorderSubtle)
                            border.width: 1
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                            Text {
                                id: targetText
                                anchors.centerIn: parent
                                text: targetPill.modelData.label
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(11)
                                font.weight: targetPill.isSelected ? Font.DemiBold : Font.Normal
                                color: targetPill.isSelected ? Theme.notchText : Theme.notchTextSecondary
                            }

                            MouseArea {
                                id: targetMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var cur = Object.assign({}, ConfigManager.musicLaunchTarget || {});
                                    cur.type = targetPill.modelData.type;
                                    cur.value = targetPill.modelData.val;
                                    ConfigManager.setMusicLaunchTarget(cur);
                                }
                            }
                        }
                    }
                }
            }

            // Advanced Music Launch Target
            SettingsRow {
                title: I18n.isRTL ? "رابط موسيقى مخصص" : "Custom Music Target & Flag"
                subtitle: I18n.isRTL ? "اكتب رابط موقع الموسيقى، أو افتحه كتطبيق في نافذة مستقلة (" + I18n.ltr("--app") + ")" : "Define a custom URL or standalone app mode (--app)"
                icon: "media-optical-audio-symbolic"
                showDivider: false

                RowLayout {
                    spacing: Theme.space8
                    LayoutMirroring.enabled: I18n.isRTL
                    LayoutMirroring.childrenInherit: true

                    DeloTextField {
                        id: customUrlInput
                        implicitWidth: 200
                        implicitHeight: 28
                        fontPixelSize: Theme.fontSize(11)
                        placeholderText: "https://music.youtube.com"
                        text: (ConfigManager.musicLaunchTarget && ConfigManager.musicLaunchTarget.value) || ""
                        function saveTarget() {
                            if (text.trim().length > 0) {
                                var cur = Object.assign({}, ConfigManager.musicLaunchTarget || {});
                                cur.type = text.trim().startsWith("http") ? "url" : "app";
                                cur.value = text.trim();
                                ConfigManager.setMusicLaunchTarget(cur);
                            }
                        }
                        onAccepted: saveTarget()
                        onEditingFinished: saveTarget()
                    }

                    Rectangle {
                        id: webAppToggle
                        height: 26
                        implicitWidth: webAppText.implicitWidth + Theme.space16
                        radius: 13
                        readonly property bool isEnabled: (ConfigManager.musicLaunchTarget && ConfigManager.musicLaunchTarget.webApp) === true
                        color: isEnabled ? Theme.notchSurfaceActive : (webAppMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                        border.color: isEnabled ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                        border.width: 1

                        Text {
                            id: webAppText
                            anchors.centerIn: parent
                            text: I18n.isRTL ? "تطبيق مستقل (" + I18n.ltr("--app") + ")" : "Web App (--app)"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            font.weight: webAppToggle.isEnabled ? Font.DemiBold : Font.Normal
                            color: webAppToggle.isEnabled ? Theme.notchText : Theme.notchTextSecondary
                        }

                        MouseArea {
                            id: webAppMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var cur = Object.assign({}, ConfigManager.musicLaunchTarget || {});
                                cur.webApp = !cur.webApp;
                                ConfigManager.setMusicLaunchTarget(cur);
                            }
                        }
                    }
                }
            }
        }
    }
}

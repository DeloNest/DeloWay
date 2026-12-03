// Apps — two sub-sections: Default Apps (the app for each role / file type, and the
// music player) and All Apps (every installed app: info, uninstall, per-app language).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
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

    // "defaults" | "all" | "permissions"
    property string section: ShellState.appInfoId !== "" ? "all" : (ShellState.appsSubSection || "defaults")
    Connections {
        target: ShellState
        // "App Info" from an app menu opens All Apps on that app.
        function onAppInfoIdChanged() {
            if (ShellState.appInfoId === "" || root.section === "all") return;
            // From an app menu: show that app at the top of the list.
            root.section = "all";
            const e = DesktopEntries.byId(ShellState.appInfoId);
            allApps.query = e ? e.name : "";
        }
        function onAppsSubSectionChanged() {
            if (ShellState.appInfoId === "") {
                root.section = ShellState.appsSubSection || "defaults";
            }
        }
    }

    // A role row: what opens it now, and "Change" to pick another (the chooser folds out).
    component DefaultAppRow: ColumnLayout {
        id: row
        property string role: ""
        property string title: ""
        property string subtitle: ""
        property string icon: ""
        property bool expanded: false
        readonly property var current: {
            const id = DefaultApps.currentId(row.role);
            return DefaultApps.options(row.role).find(o => o.desktop.toLowerCase() === id) || null;
        }
        Layout.fillWidth: true
        spacing: 0

        SettingsRow {
            title: row.title
            subtitle: row.subtitle
            icon: row.icon
            showDivider: false
            clickable: true
            onClicked: row.expanded = !row.expanded

            RowLayout {
                spacing: Theme.space8
                AppIcon {
                    visible: !!row.current
                    source: row.current ? row.current.icon : ""
                    iconSize: 18
                }
                Text {
                    text: row.current ? row.current.name : I18n.tr("default_app_none")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    Layout.maximumWidth: 200
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    font.weight: Font.DemiBold
                    renderType: Theme.renderType
                    color: row.current ? Theme.notchText : Theme.notchTextTertiary
                }
                Rectangle {
                    implicitHeight: 26
                    implicitWidth: changeText.implicitWidth + Theme.space16
                    radius: 13
                    color: row.expanded ? Theme.notchSurfaceActive : (changeMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                    border.width: 1
                    border.color: changeMa.containsMouse ? Theme.notchBorder : Theme.notchBorderSubtle
                    Text {
                        id: changeText
                        anchors.centerIn: parent
                        text: row.expanded ? I18n.tr("default_app_done") : I18n.tr("default_app_change")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        renderType: Theme.renderType
                        color: Theme.notchText
                    }
                    MouseArea {
                        id: changeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: row.expanded = !row.expanded
                    }
                }
            }
        }

        DefaultAppChooser {
            visible: row.expanded
            Layout.fillWidth: true
            Layout.leftMargin: Theme.space16
            Layout.rightMargin: Theme.space16
            Layout.bottomMargin: Theme.space12
            role: row.role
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

        // ── Sub-sections ─────────────────────────────────────────────
        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitHeight: 38
            implicitWidth: segRow.implicitWidth + 8
            radius: height / 2
            color: Theme.notchSurface
            border.width: 1
            border.color: Theme.notchBorderSubtle

            RowLayout {
                id: segRow
                anchors.centerIn: parent
                spacing: 4
                Repeater {
                    model: [
                        { id: "defaults", label: I18n.tr("apps_section_defaults") },
                        { id: "all", label: I18n.tr("apps_section_all") },
                        { id: "permissions", label: I18n.tr("apps_section_permissions") }
                    ]
                    delegate: Rectangle {
                        id: seg
                        required property var modelData
                        readonly property bool selected: root.section === seg.modelData.id
                        implicitHeight: 30
                        implicitWidth: segText.implicitWidth + Theme.space24
                        radius: height / 2
                        color: seg.selected ? Theme.inverseSurface : (segMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                        Text {
                            id: segText
                            anchors.centerIn: parent
                            text: seg.modelData.label
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: seg.selected ? Font.DemiBold : Font.Normal
                            renderType: Theme.renderType
                            color: seg.selected ? Theme.inverseText : Theme.notchTextSecondary
                        }
                        MouseArea {
                            id: segMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.section = seg.modelData.id
                        }
                    }
                }
            }
        }

        // ── All Apps ─────────────────────────────────────────────────
        AllAppsList {
            id: allApps
            visible: root.section === "all"
            Layout.fillWidth: true
        }

        // ── Default Apps ─────────────────────────────────────────────
        SettingsSection {
            visible: root.section === "defaults"
            title: I18n.tr("apps_section_defaults")

            // One row per role; the choices come from DefaultApps (same catalog as
            // install.sh and the Setup Wizard). Not-installed choices install on click.
            Repeater {
                model: [
                    { role: "browser", icon: "applications-internet-symbolic", title: I18n.tr("web_browser"),
                      subtitle: I18n.isRTL ? "يفتح الروابط وصفحات الويب" : "Opens web links and pages" },
                    { role: "terminal", icon: "utilities-terminal-symbolic", title: I18n.tr("terminal_emulator"),
                      subtitle: I18n.isRTL ? "يفتح بـ Super+Return ومن سطح المكتب" : "Opened by Super+Return and from the desktop" },
                    { role: "fileManager", icon: "system-file-manager-symbolic", title: I18n.tr("file_manager"),
                      subtitle: I18n.isRTL ? "يفتح المجلدات والملفات" : "Opens folders and files" },
                    { role: "editor", icon: "accessories-text-editor-symbolic", title: I18n.tr("text_editor"),
                      subtitle: I18n.tr("text_editor_desc") },
                    { role: "monitor", icon: "utilities-system-monitor-symbolic", title: I18n.tr("system_monitor"),
                      subtitle: I18n.isRTL ? "يفتح بـ Ctrl+Shift+Esc" : "Opened by Ctrl+Shift+Esc" },
                    { role: "image", icon: "image-x-generic-symbolic", title: I18n.tr("image_viewer"),
                      subtitle: I18n.tr("image_viewer_desc") },
                    { role: "video", icon: "video-x-generic-symbolic", title: I18n.tr("video_player"),
                      subtitle: I18n.tr("video_player_desc") },
                    { role: "pdf", icon: "x-office-document-symbolic", title: I18n.tr("pdf_viewer"),
                      subtitle: I18n.tr("pdf_viewer_desc") },
                    { role: "archive", icon: "package-x-generic-symbolic", title: I18n.tr("archive_manager"),
                      subtitle: I18n.tr("archive_manager_desc") }
                ]

                delegate: DefaultAppRow {
                    required property var modelData
                    role: modelData.role
                    title: modelData.title
                    subtitle: modelData.subtitle
                    icon: modelData.icon
                }
            }
        }

        SettingsSection {
            visible: root.section === "defaults"
            title: I18n.isRTL ? "مشغّل الموسيقى" : "Music Player"

            // Preferred Music Player
            SettingsRow {
                title: I18n.isRTL ? "مشغّل الموسيقى المفضّل" : "Preferred Music Player"
                subtitle: I18n.isRTL ? "المشغّل المعروض عند تعدد المشغّلات النشطة (افتراضي: الأحدث)" : "Player prioritized when multiple players are active (default: latest)"
                icon: "applications-multimedia-symbolic"
                showDivider: false

                RowLayout {
                    spacing: Theme.space4
                    LayoutMirroring.enabled: I18n.isRTL
                    LayoutMirroring.childrenInherit: true

                    Repeater {
                        model: {
                            var list = [{ id: "auto", label: I18n.isRTL ? "تلقائي (الأحدث)" : "Auto (Latest)" }];
                            var seen = new Set(["auto"]);
                            var current = ConfigManager.musicPreferredPlayer || "auto";

                            if (Mpris.players && Mpris.players.values) {
                                for (var i = 0; i < Mpris.players.values.length; i++) {
                                    var p = Mpris.players.values[i];
                                    if (!p) continue;
                                    var pId = (p.desktopEntry || p.identity || "").toLowerCase().replace(/\.desktop$/, "");
                                    if (!pId || seen.has(pId)) continue;
                                    seen.add(pId);
                                    list.push({ id: pId, label: p.identity || p.desktopEntry || pId });
                                }
                            }

                            if (current !== "auto" && !seen.has(current.toLowerCase().replace(/\.desktop$/, ""))) {
                                var cleanCur = current.toLowerCase().replace(/\.desktop$/, "");
                                seen.add(cleanCur);
                                list.push({ id: cleanCur, label: cleanCur });
                            }

                            return list;
                        }

                        delegate: Rectangle {
                            id: playerPill
                            required property var modelData
                            readonly property bool isSelected: (ConfigManager.musicPreferredPlayer || "auto") === modelData.id

                            height: 28
                            implicitWidth: playerText.implicitWidth + Theme.space16
                            radius: 14
                            color: playerPill.isSelected ? Theme.notchSurfaceActive : (playerMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                            border.color: playerPill.isSelected ? Theme.notchBorderHighlight : (playerMa.containsMouse ? Theme.notchBorder : Theme.notchBorderSubtle)
                            border.width: 1
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                            Text {
                                id: playerText
                                anchors.centerIn: parent
                                text: playerPill.modelData.label
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(11)
                                font.weight: playerPill.isSelected ? Font.DemiBold : Font.Normal
                                color: playerPill.isSelected ? Theme.notchText : Theme.notchTextSecondary
                            }

                            MouseArea {
                                id: playerMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: ConfigManager.setMusicPreferredPlayer(playerPill.modelData.id)
                            }
                        }
                    }
                }
            }


        }

        // ── Permissions & Privacy ────────────────────────────────────
        SettingsSection {
            visible: root.section === "permissions"
            title: I18n.isRTL ? "أذونات النظام والخصوصية" : "System Permissions & Privacy"

            // Microphone Access
            SettingsRow {
                title: I18n.isRTL ? "الوصول إلى الميكروفون" : "Microphone Access"
                subtitle: I18n.isRTL ? "السماح للتطبيقات باستخدام وتسجيل أجهزة الصوت" : "Allow applications to access audio input devices"
                icon: "audio-volume-high-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setPermMicrophone(!ConfigManager.permMicrophone)

                SettingsToggle {
                    checked: ConfigManager.permMicrophone
                    onToggled: ch => ConfigManager.setPermMicrophone(ch)
                }
            }

            // Camera Access
            SettingsRow {
                title: I18n.isRTL ? "الوصول إلى الكاميرا" : "Camera Access"
                subtitle: I18n.isRTL ? "السماح للتطبيقات باستخدام كاميرا الويب وأجهزة التقاط الفيديو" : "Allow applications to capture video and access webcams"
                icon: "video-x-generic-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setPermCamera(!ConfigManager.permCamera)

                SettingsToggle {
                    checked: ConfigManager.permCamera
                    onToggled: ch => ConfigManager.setPermCamera(ch)
                }
            }

            // Screen Recording & Sharing
            SettingsRow {
                title: I18n.isRTL ? "تسجيل ومشاركة الشاشة" : "Screen Recording & Sharing"
                subtitle: I18n.isRTL ? "السماح بطلبات بث الشاشة والنوافذ عبر Wayland Portals" : "Allow desktop and window capture via Wayland portal"
                icon: "video-display-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setPermScreenShare(!ConfigManager.permScreenShare)

                SettingsToggle {
                    checked: ConfigManager.permScreenShare
                    onToggled: ch => ConfigManager.setPermScreenShare(ch)
                }
            }

            // Location Services
            SettingsRow {
                title: I18n.isRTL ? "خدمات تحديد الموقع" : "Location Services"
                subtitle: I18n.isRTL ? "تزويد التطبيقات بالموقع الجغرافي للخرائط والطقس" : "Allow applications to query geographic location"
                icon: "weather-sunny-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setPermLocation(!ConfigManager.permLocation)

                SettingsToggle {
                    checked: ConfigManager.permLocation
                    onToggled: ch => ConfigManager.setPermLocation(ch)
                }
            }

            // Background Apps & Startup
            SettingsRow {
                title: I18n.isRTL ? "التطبيقات في الخلفية وبدء التشغيل" : "Background Apps & Startup"
                subtitle: I18n.isRTL ? "السماح للخدمات والتطبيقات بالعمل التلقائي في الخلفية" : "Allow registered applications to run in the background"
                icon: "preferences-system-symbolic"
                showDivider: false
                clickable: true
                onClicked: ConfigManager.setPermBackground(!ConfigManager.permBackground)

                SettingsToggle {
                    checked: ConfigManager.permBackground
                    onToggled: ch => ConfigManager.setPermBackground(ch)
                }
            }
        }

        // ── Per-App Notification Permissions ─────────────────────────
        SettingsSection {
            visible: root.section === "permissions"
            title: I18n.isRTL ? "أذونات إشعارات التطبيقات" : "App Notification Permissions"

            Repeater {
                model: {
                    const list = Array.from(DesktopEntries.applications.values)
                        .filter(e => e && e.id && !e.noDisplay && (e.name || "").length > 0)
                        .sort((a, b) => String(a.name).localeCompare(String(b.name)));
                    return list.slice(0, 20);
                }

                delegate: SettingsRow {
                    id: notifRow
                    required property var modelData
                    required property int index
                    readonly property string appId: (modelData.id || "").toLowerCase().replace(/\.desktop$/, "")
                    readonly property bool allowed: !(ConfigManager.disabledNotificationApps && ConfigManager.disabledNotificationApps[notifRow.appId])

                    title: modelData.name || notifRow.appId
                    subtitle: notifRow.allowed ? (I18n.isRTL ? "الإشعارات مسموح بها" : "Notifications allowed")
                                               : (I18n.isRTL ? "تم كتم إشعارات هذا التطبيق" : "Notifications blocked")
                    appIcon: modelData.icon || ""
                    icon: modelData.icon ? "" : "application-x-executable"
                    showDivider: notifRow.index < 19
                    clickable: true
                    onClicked: ConfigManager.setAppNotificationAllowed(notifRow.appId, !notifRow.allowed)

                    SettingsToggle {
                        checked: notifRow.allowed
                        onToggled: ch => ConfigManager.setAppNotificationAllowed(notifRow.appId, ch)
                    }
                }
            }
        }
    }
}

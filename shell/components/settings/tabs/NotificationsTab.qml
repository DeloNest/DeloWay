import QtQuick
import QtQuick.Layouts
import "../../../theme"
import "../../../services"
import "../../"
import "../common"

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

        // ── 1. General Notification Behavior ─────────────────────────
        SettingsSection {
            title: I18n.isRTL ? "سلوك التنبيهات العامة" : "General Notifications"

            // Do Not Disturb
            SettingsRow {
                title: I18n.isRTL ? "عدم الإزعاج" : "Do Not Disturb"
                subtitle: {
                    if (!ConfigManager.notificationsDnd)
                        return I18n.isRTL ? "معطّل — استقبال التنبيهات بشكل طبيعي" : "Disabled — Receive all notifications normally";
                    if (ConfigManager.dndManual)
                        return I18n.isRTL ? "مفعّل — كتم كافة التنبيهات المنبثقة والأصوات" : "Enabled — Silence all popups and sounds";
                    if (ConfigManager.dndUntil > ConfigManager.dndNow) {
                        const t = I18n.clockText(new Date(ConfigManager.dndUntil), false);
                        return I18n.isRTL ? "مفعّل حتى " + t : "On until " + t;
                    }
                    const end = I18n.clockText(new Date(ConfigManager.nextHour(ConfigManager.dndScheduleTo)), false);
                    return I18n.isRTL ? "مفعّل حسب الجدول حتى " + end : "On by schedule until " + end;
                }
                icon: ConfigManager.notificationsDnd ? "notifications-disabled-symbolic" : "preferences-system-notifications-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setNotificationsDnd(!ConfigManager.notificationsDnd)

                SettingsToggle {
                    checked: ConfigManager.notificationsDnd
                    onToggled: ch => ConfigManager.setNotificationsDnd(ch)
                }
            }

            // Timed DND
            SettingsRow {
                title: I18n.isRTL ? "كتم مؤقت" : "Silence for"
                subtitle: I18n.isRTL ? "يرجع وضع الإشعارات تلقائياً بعد انتهاء المدة" : "Notifications come back on their own afterwards"
                icon: "preferences-system-time-symbolic"
                showDivider: true

                SettingsChoice {
                    options: [
                        { "value": 60,  "label": I18n.isRTL ? "ساعة" : "1 hour" },
                        { "value": 180, "label": I18n.isRTL ? "3 ساعات" : "3 hours" },
                        { "value": -1,  "label": I18n.isRTL ? "حتى الصباح" : "Until morning" }
                    ]
                    current: undefined
                    onChosen: (v) => ConfigManager.setDndFor(v)
                }
            }

            // Scheduled DND
            SettingsRow {
                title: I18n.isRTL ? "جدول عدم الإزعاج" : "Do Not Disturb schedule"
                subtitle: {
                    const f = I18n.clockText(new Date(2000, 0, 1, ConfigManager.dndScheduleFrom), false);
                    const t = I18n.clockText(new Date(2000, 0, 1, ConfigManager.dndScheduleTo), false);
                    return I18n.isRTL ? "كل يوم من " + f + " إلى " + t : "Every day from " + f + " to " + t;
                }
                icon: "weather-clear-night-symbolic"
                showDivider: ConfigManager.dndScheduleEnabled
                clickable: true
                onClicked: ConfigManager.setDndSchedule(!ConfigManager.dndScheduleEnabled)

                SettingsToggle {
                    checked: ConfigManager.dndScheduleEnabled
                    onToggled: ch => ConfigManager.setDndSchedule(ch)
                }
            }

            SettingsRow {
                visible: ConfigManager.dndScheduleEnabled
                title: I18n.isRTL ? "يبدأ" : "Starts"
                icon: "go-next-symbolic"
                showDivider: true

                SettingsChoice {
                    options: [20, 21, 22, 23, 0].map(h => ({ "value": h, "label": I18n.clockText(new Date(2000, 0, 1, h), false) }))
                    current: ConfigManager.dndScheduleFrom
                    onChosen: (v) => ConfigManager.setDndSchedule(true, v)
                }
            }

            SettingsRow {
                visible: ConfigManager.dndScheduleEnabled
                title: I18n.isRTL ? "ينتهي" : "Ends"
                icon: "go-previous-symbolic"
                showDivider: true

                SettingsChoice {
                    options: [5, 6, 7, 8, 9].map(h => ({ "value": h, "label": I18n.clockText(new Date(2000, 0, 1, h), false) }))
                    current: ConfigManager.dndScheduleTo
                    onChosen: (v) => ConfigManager.setDndSchedule(true, undefined, v)
                }
            }

            // Notification Sounds
            SettingsRow {
                title: I18n.isRTL ? "أصوات الإشعارات" : "Notification Sounds"
                subtitle: I18n.isRTL ? "تشغيل صوت تنبيه خفيف عند وصول إشعار جديد" : "Play subtle sound chime when a notification arrives"
                icon: "audio-volume-high-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setNotificationsSound(!ConfigManager.notificationsSound)

                SettingsToggle {
                    checked: ConfigManager.notificationsSound
                    onToggled: ch => ConfigManager.setNotificationsSound(ch)
                }
            }

            // Notification Timeout
            SettingsRow {
                title: I18n.isRTL ? "مهلة بقاء الإشعار" : "Notification Timeout"
                subtitle: I18n.isRTL ? "المدة الزمنية قبل اختفاء بطاقة التنبيه المنبثقة تلقائياً" : "Time before a popup toast banner dismisses automatically"
                icon: "preferences-system-time-symbolic"
                showDivider: false

                SettingsChoice {
                    options: [
                        { "value": 3000,  "label": I18n.isRTL ? "3 ثوانٍ" : "3s" },
                        { "value": 5000,  "label": I18n.isRTL ? "5 ثوانٍ" : "5s" },
                        { "value": 10000, "label": I18n.isRTL ? "10 ثوانٍ" : "10s" }
                    ]
                    current: ConfigManager.notificationsTimeout
                    onChosen: (v) => ConfigManager.setNotificationsTimeout(v)
                }
            }
        }

        // ── 2. Shell & Notch Integration ─────────────────────────────
        SettingsSection {
            title: I18n.isRTL ? "تكامل شل DeloWay والنوتش الذكي" : "Shell & Notch Integration"

            // Notch Notifications Integration
            SettingsRow {
                title: I18n.isRTL ? "تكامل إشعارات النوتش الذكي" : "Smart Notch Notifications"
                subtitle: I18n.isRTL
                    ? "إدراج الإشعارات وتنبيهاتها ضمن مركز إشعارات النوتش العلوي"
                    : "Integrate incoming toasts into the smart notch notification center"
                icon: "preferences-system-notifications-symbolic"
                showDivider: false
                clickable: true
                onClicked: ConfigManager.setNotchNotifications(!ConfigManager.notchNotifications)

                SettingsToggle {
                    checked: ConfigManager.notchNotifications
                    onToggled: ch => {
                        ConfigManager.setNotchNotifications(ch);
                    }
                }
            }
        }

        // ── 3. Application Permissions ───────────────────────────────
        SettingsSection {
            title: I18n.isRTL ? "أذونات التطبيقات" : "App Permissions"

            SettingsRow {
                title: I18n.isRTL ? "إدارة إشعارات التطبيقات الفردية" : "Manage Per-App Notifications"
                subtitle: I18n.isRTL ? "تحديد التطبيقات المسموح لها بعرض الإشعارات والتنبيهات" : "Control which installed apps can send desktop notifications"
                icon: "preferences-system-notifications-symbolic"
                showDivider: false
                clickable: true
                onClicked: ShellState.settingsCurrentPage = "apps"

                Rectangle {
                    height: 28
                    implicitWidth: appPermText.implicitWidth + Theme.space24
                    radius: 14
                    color: appPermMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated
                    border.color: Theme.notchBorderSubtle
                    border.width: 1

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: 6
                        LayoutMirroring.enabled: I18n.isRTL
                        LayoutMirroring.childrenInherit: true

                        Text {
                            id: appPermText
                            text: I18n.isRTL ? "عرض التطبيقات" : "Configure Apps"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(11)
                            font.weight: Font.DemiBold
                            color: Theme.notchText
                        }

                        SymbolicIcon {
                            source: "pan-end-symbolic"
                            iconSize: 10
                            isDirectional: true
                            iconColor: Theme.notchTextSecondary
                        }
                    }

                    MouseArea {
                        id: appPermMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.settingsCurrentPage = "apps"
                    }
                }
            }
        }
    }
}

// Top Bar — Smart Notch workspaces, time capsule and hardware monitor.
import QtQuick
import QtQuick.Layouts
import Quickshell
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
            title: I18n.isRTL ? "مظهر وحجم الكبسولات" : "Capsule Appearance"

            SettingsRow {
                title: I18n.tr("capsule_size")
                subtitle: I18n.tr("capsule_size_desc")
                icon: "zoom-in-symbolic"
                showDivider: true

                SettingsChoice {
                    options: [
                        { "value": "small",    "label": I18n.tr("capsule_size_small") },
                        { "value": "medium",   "label": I18n.tr("capsule_size_medium") },
                        { "value": "standard", "label": I18n.tr("capsule_size_standard") },
                        { "value": "large",    "label": I18n.tr("capsule_size_large") }
                    ]
                    current: ConfigManager.topBarCapsuleSize || "standard"
                    onChosen: (v) => ConfigManager.setTopBarCapsuleSize(v)
                }
            }

            // Which side of the Notch the clock and Quick Settings sit on. Physical and
            // language-independent, so the two choices are drawn in screen order.
            SettingsRow {
                title: I18n.isRTL ? "موضع الساعة والإعدادات السريعة" : "Clock and Quick Settings position"
                subtitle: I18n.isRTL
                    ? "على جانبي الكبسولة الوسطى؛ الأخرى تأخذ الجانب المقابل، والترتيب لا يتغير مع اللغة"
                    : "On either side of the Notch; the other capsule takes the opposite side, in every language"
                icon: "view-dual-symbolic"
                showDivider: false

                SettingsChoice {
                    mirror: false
                    options: [
                        { "value": "clockLeft",  "label": I18n.isRTL ? "الساعة يساراً (افتراضي)" : "Clock left (Default)" },
                        { "value": "clockRight", "label": I18n.isRTL ? "الساعة يميناً" : "Clock right" }
                    ]
                    current: ConfigManager.capsuleOrder
                    onChosen: (v) => ConfigManager.setCapsuleOrder(v)
                }
            }
        }

        SettingsSection {
            title: I18n.isRTL ? "الكبسولة الوسطى" : "Smart Notch"

            // Show Workspaces Indicator
            SettingsRow {
                title: I18n.isRTL ? "إظهار مؤشر مساحات العمل" : "Show Workspaces Indicator"
                subtitle: I18n.isRTL ? "عرض مساحات العمل في الكبسولة الوسطى" : "Display workspace indicator in the smart notch and top bar"
                icon: "view-visible-symbolic"
                showDivider: false
                clickable: true
                onClicked: ConfigManager.setTopBarShowWorkspaces(!ConfigManager.topBarShowWorkspaces)

                SettingsToggle {
                    checked: ConfigManager.topBarShowWorkspaces
                    onToggled: ch => {
                        ConfigManager.setTopBarShowWorkspaces(ch);
                    }
                }
            }

            // Style Selector: icons | numbers_icons
            SettingsRow {
                title: I18n.isRTL ? "نمط مؤشر مساحات العمل" : "Workspace Indicator Style"
                subtitle: I18n.isRTL
                    ? "كيف تظهر مساحات العمل في الكبسولة الوسطى: أيقونات التطبيقات فقط، أو أرقام معها"
                    : "Choose how workspaces appear in the smart notch (app icons only, or numbers with icons)"
                icon: "view-app-grid-symbolic"
                showDivider: true

                SettingsChoice {
                    options: [
                        { "value": "icons",         "label": I18n.isRTL ? "أيقونات (افتراضي)" : "Icons (default)" },
                        { "value": "numbers_icons", "label": I18n.isRTL ? "أرقام + أيقونات" : "Numbers + icons" }
                    ]
                    current: ConfigManager.workspaceIndicatorStyle || "icons"
                    onChosen: (v) => ConfigManager.setWorkspaceIndicatorStyle(v)
                }
            }
        }

        SettingsSection {
            id: timeSection
            title: I18n.isRTL ? "كبسولة الوقت" : "Time Capsule"

            // Show Time & Date Capsule
            SettingsRow {
                title: I18n.isRTL ? "إظهار كبسولة الوقت" : "Show Time & Date Capsule in Notch"
                subtitle: I18n.isRTL
                    ? "كبسولة الساعة في الشريط العلوي، وعند فتحها: معلومات الجهاز ومدير المهام وتطبيقات بدء التشغيل"
                    : "The clock in the top bar; open it for the system, the task manager and startup apps"
                icon: "preferences-system-time-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setTimeCapsuleEnabled(!ConfigManager.timeCapsuleEnabled)

                SettingsToggle {
                    checked: ConfigManager.timeCapsuleEnabled
                    onToggled: ch => ConfigManager.setTimeCapsuleEnabled(ch)
                }
            }

            // Show Seconds in Expanded Clock
            SettingsRow {
                title: I18n.isRTL ? "إظهار الثواني عند فتح كبسولة الوقت" : "Show Seconds in Expanded Clock"
                subtitle: I18n.isRTL ? "تظهر الثواني بجانب الساعات والدقائق" : "Display seconds counter alongside hours and minutes"
                icon: "appointment-soon-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setTimeCapsuleShowSeconds(!ConfigManager.timeCapsuleShowSeconds)

                SettingsToggle {
                    checked: ConfigManager.timeCapsuleShowSeconds
                    onToggled: ch => ConfigManager.setTimeCapsuleShowSeconds(ch)
                }
            }

            // Show Short Date in Compact Capsule
            SettingsRow {
                title: I18n.isRTL ? "إظهار التاريخ بجانب الساعة" : "Show Date in Compact Capsule"
                subtitle: I18n.isRTL ? "يظهر التاريخ بجانب الساعة في الشريط العلوي" : "Show the date next to the time in the top bar"
                icon: "x-office-calendar-symbolic"
                showDivider: ConfigManager.timeCapsuleShowShortDate
                clickable: true
                onClicked: ConfigManager.setTimeCapsuleShowShortDate(!ConfigManager.timeCapsuleShowShortDate)

                SettingsToggle {
                    checked: ConfigManager.timeCapsuleShowShortDate
                    onToggled: ch => ConfigManager.setTimeCapsuleShowShortDate(ch)
                }
            }

            // The date's look — each choice shows today's date as it would appear.
            readonly property date today: new Date()
            function sample(cal, style, weekday) {
                return I18n.compactDate(today, cal, style, weekday);
            }

            SettingsRow {
                visible: ConfigManager.timeCapsuleShowShortDate
                title: I18n.isRTL ? "التقويم" : "Calendar"
                subtitle: I18n.isRTL ? "التاريخ الهجري (أم القرى) أو الميلادي" : "Hijri (Umm al-Qura) or Gregorian date"
                icon: "x-office-calendar-symbolic"
                showDivider: true

                SettingsChoice {
                    options: [
                        { "value": "hijri",     "label": I18n.isRTL ? "هجري" : "Hijri" },
                        { "value": "gregorian", "label": I18n.isRTL ? "ميلادي" : "Gregorian" }
                    ]
                    current: ConfigManager.timeCapsuleDateCalendar
                    onChosen: (v) => ConfigManager.setTimeCapsuleDateCalendar(v)
                }
            }

            SettingsRow {
                visible: ConfigManager.timeCapsuleShowShortDate
                title: I18n.isRTL ? "شكل التاريخ" : "Date style"
                subtitle: I18n.isRTL ? "أرقام فقط، أو اليوم واسم الشهر" : "Numbers only, or the day and the month's name"
                icon: "preferences-desktop-font-symbolic"
                showDivider: true

                SettingsChoice {
                    options: [
                        { "value": "numeric", "label": timeSection.sample(ConfigManager.timeCapsuleDateCalendar, "numeric", false) },
                        { "value": "named",   "label": timeSection.sample(ConfigManager.timeCapsuleDateCalendar, "named", false) }
                    ]
                    current: ConfigManager.timeCapsuleDateStyle
                    onChosen: (v) => ConfigManager.setTimeCapsuleDateStyle(v)
                }
            }

            SettingsRow {
                visible: ConfigManager.timeCapsuleShowShortDate
                title: I18n.isRTL ? "إظهار اسم اليوم" : "Show the weekday"
                subtitle: timeSection.sample(ConfigManager.timeCapsuleDateCalendar, ConfigManager.timeCapsuleDateStyle, true)
                icon: "appointment-soon-symbolic"
                showDivider: false
                clickable: true
                onClicked: ConfigManager.setTimeCapsuleDateWeekday(!ConfigManager.timeCapsuleDateWeekday)

                SettingsToggle {
                    checked: ConfigManager.timeCapsuleDateWeekday
                    onToggled: ch => ConfigManager.setTimeCapsuleDateWeekday(ch)
                }
            }
        }

    }
}

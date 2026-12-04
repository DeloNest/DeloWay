// Windows & Workspaces — Hyprland tiling behaviour and workspace count.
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

        // ── 4. Window Management ─────────────────────────────────────
        SettingsSection {
            title: I18n.isRTL ? "إدارة النوافذ" : "Window Management"

            // Window Gaps
            SettingsRow {
                title: I18n.isRTL ? "تباعد النوافذ" : "Window Gaps"
                subtitle: I18n.isRTL ? "المسافة بين النوافذ وحول حواف الشاشة؛ المسافة عن الكبسولات وشريط المهام ثابتة" : "Space between windows and at the screen sides; the distance to the capsules and dock stays fixed"
                icon: "view-fullscreen-symbolic"
                showDivider: true

                // Inner gap; the screen-side one follows it (twice: the space between two
                // windows is both their inner gaps). The distance to the capsules and the dock
                // stays the same with every choice.
                SettingsChoice {
                    readonly property var outer: ({ 0: 0, 1: 2, 2: 4, 4: 8 })
                    options: [
                        { value: 0, label: I18n.isRTL ? "معدومة" : "None" },
                        { value: 1, label: I18n.isRTL ? "متقاربة" : "Compact" },
                        { value: 2, label: I18n.isRTL ? "متوازنة" : "Balanced" },
                        { value: 4, label: I18n.isRTL ? "واسعة" : "Wide" }
                    ]
                    current: ConfigManager.windowGapsIn
                    onChosen: v => ConfigManager.setWindowGaps(v, outer[v])
                }
            }

            // Window Rounding (Hyprland - Independent from Shell radius)
            SettingsRow {
                title: I18n.isRTL ? "استدارة حواف النوافذ" : "Window Corner Radius"
                subtitle: ConfigManager.windowRounding === 0
                    ? (I18n.isRTL ? "زوايا حادة لكل النوافذ" : "Square corners on every window")
                    : (I18n.isRTL ? "نصف قطر زوايا كل النوافذ: " : "Corner radius of every window: ")
                      + I18n.digits(ConfigManager.windowRounding) + (I18n.isRTL ? " بكسل" : " px")
                icon: "view-fullscreen-symbolic"
                showDivider: true

                // 0–24 px, applied live while dragging (setWindowRounding skips repeats).
                SettingsSlider {
                    implicitWidth: 180
                    from: 0
                    to: ConfigManager.maxWindowRounding
                    stepSize: 1
                    valueSuffix: "px"            // the subtitle spells it out; the label has 38px
                    value: ConfigManager.windowRounding
                    onMoved: v => ConfigManager.setWindowRounding(v)
                }
            }

            // Title-bar buttons (no minimize: Hyprland has none for a window to ask for)
            SettingsRow {
                title: I18n.isRTL ? "أزرار أعلى النوافذ" : "Title-bar buttons"
                subtitle: ConfigManager.windowButtons === "none"
                    ? (I18n.isRTL ? "بدون أزرار: Super+Q للإغلاق، Super+D للتكبير" : "No buttons: Super+Q closes, Super+D maximizes")
                    : (I18n.isRTL ? "الأزرار في شريط عنوان التطبيقات؛ الاختصارات تعمل دائمًا" : "Buttons in app title bars; the shortcuts always work too")
                icon: "window-maximize-symbolic"
                showDivider: true

                SettingsChoice {
                    options: [
                        { "value": "maximize_close", "label": I18n.isRTL ? "تكبير وإغلاق" : "Maximize & close" },
                        { "value": "close",          "label": I18n.isRTL ? "إغلاق فقط" : "Close only" },
                        { "value": "none",           "label": I18n.isRTL ? "بدون (الاختصارات)" : "None (shortcuts)" }
                    ]
                    current: ConfigManager.windowButtons
                    onChosen: (v) => ConfigManager.setWindowButtons(v)
                }
            }

            // Active window border: monochrome steps, each shown with its own colour
            SettingsRow {
                title: I18n.tr("win_border")
                subtitle: I18n.tr("win_border_desc")
                icon: "window-new-symbolic"

                SettingsChoice {
                    readonly property bool dark: ConfigManager.themeMode !== "light"
                    options: ["contrast", "soft", "subtle", "off"].map(v => ({
                        value: v,
                        label: I18n.tr("win_border_" + v),
                        swatch: ConfigManager.borderColor(v, dark)
                    }))
                    current: ConfigManager.activeBorderStyle
                    onChosen: v => ConfigManager.setActiveBorderStyle(v)
                }
            }


        }


        // ── Touchpad & Gestures ─────────────────────────────────────
        SettingsSection {
            title: I18n.tr("win_touchpad_section")

            // Gestures (Overview & Workspace Navigation)
            SettingsRow {
                title: I18n.tr("win_touchpad_gestures")
                subtitle: I18n.tr("win_touchpad_gestures_desc")
                icon: "input-touchpad-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setTouchpadGestures(!ConfigManager.touchpadGestures)

                SettingsToggle {
                    checked: ConfigManager.touchpadGestures
                    onToggled: ch => ConfigManager.setTouchpadGestures(ch)
                }
            }

            // Natural Scroll
            SettingsRow {
                title: I18n.tr("win_touchpad_natural_scroll")
                subtitle: I18n.tr("win_touchpad_natural_scroll_desc")
                icon: "mouse-test-scroll-symbolic"
                showDivider: true
                clickable: true
                onClicked: ConfigManager.setTouchpadNaturalScroll(!ConfigManager.touchpadNaturalScroll)

                SettingsToggle {
                    checked: ConfigManager.touchpadNaturalScroll
                    onToggled: ch => ConfigManager.setTouchpadNaturalScroll(ch)
                }
            }

            // Tap to Click
            SettingsRow {
                title: I18n.tr("win_touchpad_tap_click")
                subtitle: I18n.tr("win_touchpad_tap_click_desc")
                icon: "input-mouse-symbolic"
                showDivider: false
                clickable: true
                onClicked: ConfigManager.setTouchpadTapToClick(!ConfigManager.touchpadTapToClick)

                SettingsToggle {
                    checked: ConfigManager.touchpadTapToClick
                    onToggled: ch => ConfigManager.setTouchpadTapToClick(ch)
                }
            }
        }
    }
}

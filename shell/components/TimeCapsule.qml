import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../theme"
import "../services"
import "./timecapsule"

// TimeCapsule — Top-left status capsule for DeloWay Smart TopBar.
// Compact mode: Crisp bold time + localized short date powered by SystemClock.
// Expanded mode (Phase 2): Big time + full date + Hijri date, monthly calendar, and hardware telemetry.
// Lives inside the unified TopBar window (TopBar.qml) as a plain Item, so its frame is
// composed in the same buffer as the Notch: reflow is a pure scene-graph animation with
// no layer-shell margins, no cross-surface repaint timing and no collision.
Item {
    id: root

    required property ShellScreen targetScreen
    anchors.fill: parent
    visible: ConfigManager.timeCapsuleEnabled

    // Exposed to TopBar for the unified input mask.
    readonly property alias maskItem: notchFrame

    readonly property real earRadius: Theme.notchEarRadius
    readonly property real bottomRadius: Theme.notchRadiusWindow
    readonly property real capsuleGap: Theme.capsuleGap

    // Distance from the screen centre to this capsule's frame edge. Tracks the Notch's
    // live outer width every animation frame, clamped so the capsule never leaves the screen.
    readonly property real notchSlotOffset: {
        const desired = ShellState.smartNotchCurrentWidth / 2 + root.capsuleGap;
        const maxOffset = root.width / 2 - Theme.capsuleEdgeMargin - notchFrame.width;
        return Math.round(Math.max(0, Math.min(desired, maxOffset)));
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.isExpanded
        onActivated: ShellState.closeTimeCapsule()
    }

    // ── Dimensions & State ────────────────────────────────────────────────
    readonly property bool isExpanded: ShellState.timeCapsuleExpanded
    readonly property real compactHeight: Theme.topBarCapsuleHeight
    readonly property real compactWidth: Math.max(132, compactContentRow.implicitWidth + 36)

    // ── Open geometry ─────────────────────────────────────────────────────
    // The open capsule is a system dashboard: System · Tasks · Startup. Width is capped by
    // the room left of the Notch.
    readonly property int dashPad: 14
    readonly property int dashGap: 8
    readonly property real expandedWidth: Math.round(Math.min(Math.round(660 * Math.max(1.0, Theme.fontScale)),
        root.width / 2 - ShellState.smartNotchCurrentWidth / 2 - root.capsuleGap - Theme.capsuleEdgeMargin))
    readonly property int listHeight: 360

    readonly property int tab: ShellState.timeCapsuleTab
    readonly property real activePageHeight: tab === ShellState.tcTasks ? tasksPage.implicitHeight
                                           : (tab === ShellState.tcStartup ? startupPage.implicitHeight : systemPage.implicitHeight)
    property real pageHeight: activePageHeight
    Behavior on pageHeight {
        enabled: root.isExpanded
        NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter }
    }
    readonly property real slideSign: I18n.isRTL ? -1 : 1
    readonly property int slideDistance: 28

    Shortcut {
        sequence: "Ctrl+Tab"
        enabled: root.isExpanded
        onActivated: ShellState.setTimeCapsuleTab((root.tab + 1) % ShellState.tcTabCount)
    }
    Shortcut {
        sequence: "Ctrl+Shift+Tab"
        enabled: root.isExpanded
        onActivated: ShellState.setTimeCapsuleTab((root.tab + ShellState.tcTabCount - 1) % ShellState.tcTabCount)
    }
    // Exact content height from the layout itself (expandedCol never goes invisible, it
    // only fades), so the frame always opens to precisely the size of its sections.
    property real expandedHeight: Math.ceil(expandedCol.implicitHeight + root.dashPad * 2)
    Behavior on expandedHeight {
        enabled: root.isExpanded
        NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter }
    }

    // Day-granular "today" (the seconds clock must not re-evaluate 42 calendar cells/s).
    readonly property string todayKey: TimeKeeperService.dateKey(sysClock.date || new Date())
    property date todayDate: new Date()
    onTodayKeyChanged: root.todayDate = new Date()


    // Single unified motion driver (200ms open, 160ms close)
    property real expandProgress: root.isExpanded ? 1.0 : 0.0
    Behavior on expandProgress {
        NumberAnimation {
            duration: root.isExpanded ? Theme.motionCapsuleOpen : Theme.motionCapsuleClose
            easing.type: root.isExpanded ? Easing.OutCubic : Easing.OutQuad
        }
    }

    // Compact width changes (date shown/hidden, a timer appearing) morph instead of jumping.
    property real animatedCompactWidth: compactWidth
    Behavior on animatedCompactWidth { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
    readonly property real currentWidth: Math.round(root.animatedCompactWidth + (root.expandedWidth - root.animatedCompactWidth) * root.expandProgress)
    readonly property real currentHeight: Math.round(root.compactHeight + (root.expandedHeight - root.compactHeight) * root.expandProgress)
    // Floating panel: keeps the bar's top margin when open (no longer hangs from the edge).
    readonly property real currentY: Theme.topBarMarginTop


    // ── SystemClock: minute precision in compact, seconds in expanded ─────
    SystemClock {
        id: sysClock
        precision: (root.isExpanded && ConfigManager.timeCapsuleShowSeconds) ? SystemClock.Seconds : SystemClock.Minutes
    }

    // ── Localization & Date Helpers ───────────────────────────────────────
    readonly property var arDays: I18n.arDays
    readonly property var arMonths: I18n.arMonths
    readonly property var enDays: I18n.enDays
    readonly property var enMonths: I18n.enMonths
    readonly property var hijriMonthsAr: I18n.hijriMonthsAr
    readonly property var hijriMonthsEn: I18n.hijriMonthsEn

    // Umm al-Qura astronomical month length bitmasks (1440-1455 AH)
    readonly property var ummAlQuraTable: ({
        1440: 698, 1441: 1461, 1442: 1450, 1443: 3413, 1444: 2714,
        1445: 2350, 1446: 622, 1447: 1373, 1448: 2778, 1449: 1748,
        1450: 1701, 1451: 2855, 1452: 2637, 1453: 1197, 1454: 1389, 1455: 2906
    })

    function toArabicDigits(num) {
        if (num === undefined || num === null) return "";
        return num.toString().replace(/\d/g, function(d) {
            return "٠١٢٣٤٥٦٧٨٩"[d];
        });
    }

    function calculateHijriDate(d) {
        if (!d) return { day: 1, month: 1, year: 1448 };
        const epoch = new Date(2018, 8, 11); // 11 Sep 2018 = 1 Muharram 1440
        let diffDays = Math.round((new Date(d.getFullYear(), d.getMonth(), d.getDate()) - epoch) / 86400000);
        let y = 1440, m = 1;
        while (diffDays >= 0 && y <= 1455) {
            let mask = root.ummAlQuraTable[y] || 0;
            let daysInMonth = (mask & (1 << (m - 1))) ? 30 : 29;
            if (diffDays < daysInMonth) {
                return { day: diffDays + 1, month: m, year: y };
            }
            diffDays -= daysInMonth;
            m++;
            if (m > 12) {
                m = 1;
                y++;
            }
        }
        return { day: 1, month: 1, year: 1448 };
    }

    readonly property string formattedHijriDate: {
        const d = sysClock.date;
        if (!d) return "";
        const h = calculateHijriDate(d);
        if (I18n.isRTL) {
            return I18n.digits(h.day) + " " + (hijriMonthsAr[h.month - 1] || "") + " " + I18n.digits(h.year) + " هـ";
        }
        return (hijriMonthsEn[h.month - 1] || "") + " " + h.day + ", " + h.year + " AH";
    }

    // Qt's "h"/"hh" never produce 12-hour digits without an AP marker in the same format,
    // so "h:mm" showed "13:19 م". The I18n helpers compute 12h digits explicitly.
    readonly property string formattedTime: I18n.clockText(sysClock.date, false)

    readonly property string formattedExpandedTime: I18n.clockText(sysClock.date, ConfigManager.timeCapsuleShowSeconds)

    readonly property string expandedClockDigits: {
        const d = sysClock.date;
        if (!d) return "--:--";
        const hh = (ConfigManager.clockFormat === "24h") ? String(d.getHours()).padStart(2, "0") : String(d.getHours() % 12 || 12);
        const ss = ConfigManager.timeCapsuleShowSeconds ? ":" + String(d.getSeconds()).padStart(2, "0") : "";
        return I18n.digits(hh + ":" + String(d.getMinutes()).padStart(2, "0") + ss);
    }

    readonly property string formattedAmPm: I18n.meridiem(sysClock.date)

    readonly property string formattedShortDate: {
        const d = sysClock.date;
        if (!d) return "";
        const dayIdx = d.getDay();
        const monthIdx = d.getMonth();
        const dateNum = d.getDate();
        const useAr = I18n.arabicDigits;
        const dNum = useAr ? root.toArabicDigits(dateNum) : dateNum;

        if (I18n.isRTL) {
            return (arDays[dayIdx] || "") + "، " + dNum + " " + (arMonths[monthIdx] || "");
        }
        return (enDays[dayIdx] || "").slice(0, 3) + ", " + (enMonths[monthIdx] || "").slice(0, 3) + " " + dateNum;
    }

    readonly property string formattedFullDate: {
        const d = sysClock.date;
        if (!d) return "";
        const dayIdx = d.getDay();
        const monthIdx = d.getMonth();
        const dateNum = d.getDate();
        const yearNum = d.getFullYear();
        const useAr = I18n.arabicDigits;
        const dNum = useAr ? root.toArabicDigits(dateNum) : dateNum;
        const yNum = useAr ? root.toArabicDigits(yearNum) : yearNum;

        if (I18n.isRTL) {
            return (arDays[dayIdx] || "") + "، " + dNum + " " + (arMonths[monthIdx] || "") + " " + yNum;
        }
        return (enDays[dayIdx] || "") + ", " + (enMonths[monthIdx] || "") + " " + dateNum + ", " + yearNum;
    }

    onIsExpandedChanged: {
        if (root.isExpanded) {
            ShellState.closeSmartNotch();
            ShellState.closeQuickSettingsCapsule();
        }
    }

    // ── Outer Shape & Notch Framing ───────────────────────────────────────
    NotchFrame {
        id: notchFrame
        // Fixed side, the same in every language: left of the Notch unless Settings → Top
        // Bar swaps the capsules. The edge facing the Notch stays notchSlotOffset px from
        // the screen centre either way.
        x: ConfigManager.clockOnRight ? Math.round(root.width / 2 + root.notchSlotOffset)
                                      : Math.round(root.width / 2 - root.notchSlotOffset - width)
        y: root.currentY
        isExpanded: root.isExpanded
        progress: root.expandProgress
        compactHeight: root.compactHeight
        currentWidth: root.currentWidth
        currentHeight: root.currentHeight
        earRadius: root.earRadius
        attached: false
        bottomRadius: root.bottomRadius

        // ═══════════════════════════════════════════════════════════════════
        // COMPACT VIEW: Time & Date side-by-side (Zero hover effects)
        // ═══════════════════════════════════════════════════════════════════
        Item {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.compactHeight
            opacity: Math.max(0, 1 - root.expandProgress * 3)
            visible: opacity > 0.01

            RowLayout {
                id: compactContentRow
                anchors.centerIn: parent
                spacing: Theme.space8
                LayoutMirroring.enabled: I18n.isRTL
                LayoutMirroring.childrenInherit: true

                // Bold Time
                Text {
                    text: root.formattedTime
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(13)
                    font.weight: Font.Bold
                    // Equal-width digits: the capsule no longer changes width every minute.
                    font.features: { "tnum": 1 }
                    color: Theme.notchText
                    renderType: Theme.renderType
                    Layout.alignment: Qt.AlignVCenter
                }

                // Subtle vertical divider
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 14
                    Layout.alignment: Qt.AlignVCenter
                    color: Theme.notchBorder
                    opacity: 0.55
                    visible: ConfigManager.timeCapsuleShowShortDate
                }

                // Live timer / ringing alarm pill (only when something is running)
                Rectangle {
                    readonly property bool ringing: TimeKeeperService.alarmRinging
                    visible: ringing || TimeKeeperService.timerRunning || TimeKeeperService.timerFinished
                    Layout.alignment: Qt.AlignVCenter
                    implicitWidth: liveRow.implicitWidth + 14
                    implicitHeight: Math.max(22, liveRow.implicitHeight + 6)
                    radius: height / 2
                    color: Theme.notchSurfaceActive

                    Row {
                        id: liveRow
                        anchors.centerIn: parent
                        spacing: 4
                        SymbolicIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconSize: Theme.iconSm
                            source: "alarm-symbolic"
                            iconColor: Theme.notchText
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: TimeKeeperService.alarmRinging
                                  ? I18n.tr("tk_ringing", "Ringing")
                                  : TimeKeeperService.formatClock(TimeKeeperService.timerRemainingSec)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                            color: Theme.notchText
                            renderType: Theme.renderType
                        }
                    }
                }

                // Short Date
                Text {
                    text: root.formattedShortDate
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    font.weight: Font.Medium   // Cairo Regular is too thin at 12 px on a dark pill
                    color: Theme.notchTextSecondary
                    renderType: Theme.renderType
                    Layout.alignment: Qt.AlignVCenter
                    visible: ConfigManager.timeCapsuleShowShortDate
                }

            }

            MouseArea {
                id: compactMa
                // Under the row: the player's buttons take their own clicks, the rest of
                // the capsule still opens it.
                z: -1
                anchors.fill: parent
                hoverEnabled: false
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton
                onClicked: ShellState.toggleTimeCapsule()
                onWheel: (wheel) => {
                    // Settings → Shortcuts → "Open capsules with the wheel"
                    if (!ConfigManager.capsuleWheel) { wheel.accepted = false; return; }
                    wheel.accepted = true;
                    if (wheel.angleDelta.y < 0) {
                        ShellState.openTimeCapsule();
                    } else if (wheel.angleDelta.y > 0) {
                        ShellState.closeTimeCapsule();
                    }
                }
            }
        }

        // ═══════════════════════════════════════════════════════════════════
        // EXPANDED VIEW: Header + Monthly Calendar + Hardware Cards
        // ═══════════════════════════════════════════════════════════════════
        MouseArea {
            anchors.fill: parent
            enabled: root.isExpanded
            acceptedButtons: Qt.NoButton
            onWheel: (wheel) => {
                // Settings → Shortcuts → "Open capsules with the wheel"
                if (!ConfigManager.capsuleWheel) { wheel.accepted = false; return; }
                wheel.accepted = true;
                if (wheel.angleDelta.y < 0) {
                    ShellState.openTimeCapsule();
                } else if (wheel.angleDelta.y > 0) {
                    ShellState.closeTimeCapsule();
                }
            }
        }

        // ═══════════════════════════════════════════════════════════════════
        // EXPANDED VIEW — tabbed mini-dashboard
        //   Header   : clock · date · Hijri · [Time | System] switcher · collapse
        //   Hairline : day progress
        //   Body     : System (hardware) · Tasks (apps, background, services) · Startup
        // ═══════════════════════════════════════════════════════════════════
        ColumnLayout {
            id: expandedCol
            // Laid out once at the open size and revealed by the growing frame (the body
            // clips it): filling the animating frame re-laid it out every frame, so the
            // tabs and the clock overlapped mid-animation and it cost CPU.
            anchors.top: parent.top
            anchors.topMargin: root.dashPad
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.expandedWidth - root.dashPad * 2
            height: implicitHeight
            spacing: root.dashGap
            enabled: root.isExpanded
            opacity: Math.max(0, (root.expandProgress - 0.35) / 0.65)
            LayoutMirroring.enabled: I18n.isRTL
            LayoutMirroring.childrenInherit: true

            // ── Alarm ringing: Stop / Snooze stay reachable here ─────────
            Rectangle {
                Layout.fillWidth: true
                visible: TimeKeeperService.alarmRinging
                implicitHeight: alarmRow.implicitHeight + 16
                radius: Theme.notchRadiusCard
                color: Theme.notchSurfaceActive
                border.color: Theme.notchBorderHighlight
                border.width: 1

                RowLayout {
                    id: alarmRow
                    anchors.fill: parent
                    anchors.margins: 8
                    anchors.leftMargin: 12
                    spacing: 8
                    SymbolicIcon { iconSize: Theme.iconMd; source: "alarm-symbolic"; iconColor: Theme.notchText }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        text: (I18n.isRTL ? "المنبه يرن" : "Alarm ringing") + "  "
                              + I18n.digits(TimeKeeperService.pad2(TimeKeeperService.alarmHour) + ":" + TimeKeeperService.pad2(TimeKeeperService.alarmMinute))
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(13)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }
                    PillButton { minHeight: 28; text: I18n.isRTL ? "غفوة" : "Snooze"; onClicked: TimeKeeperService.snooze() }
                    PillButton { minHeight: 28; primary: true; text: I18n.isRTL ? "إيقاف" : "Stop"; onClicked: TimeKeeperService.dismissAlarm() }
                }
            }

            // ── Header: clock · tabs · collapse ─────────────────────────
            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.space12

                RowLayout {
                    spacing: Theme.space6
                    Text {
                        text: root.expandedClockDigits
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(20)
                        font.weight: Font.Bold
                        font.features: { "tnum": 1 }
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }
                    Text {
                        text: root.formattedAmPm
                        visible: text.length > 0
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        font.weight: Font.DemiBold
                        color: Theme.notchTextSecondary
                        renderType: Theme.renderType
                        Layout.alignment: Qt.AlignBaseline
                    }
                }

                Item { Layout.fillWidth: true }

                TabSwitcher {
                    currentIndex: root.tab
                    tabs: [
                        { label: I18n.isRTL ? "النظام" : "System",        icon: "utilities-system-monitor-symbolic" },
                        { label: I18n.isRTL ? "المهام" : "Tasks",         icon: "view-list-symbolic" },
                        { label: I18n.isRTL ? "بدء التشغيل" : "Startup",  icon: "system-run-symbolic" }
                    ]
                    onActivated: (i) => ShellState.setTimeCapsuleTab(i)
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    implicitWidth: 26
                    implicitHeight: 26
                    radius: 13
                    color: tcCollapseMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface
                    border.color: Theme.notchBorderSubtle
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    SymbolicIcon {
                        anchors.centerIn: parent
                        iconSize: 12
                        source: "go-up-symbolic"
                        iconColor: tcCollapseMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                    }
                    MouseArea {
                        id: tcCollapseMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: ShellState.closeTimeCapsule()
                    }
                }
            }

            // ── Pages ────────────────────────────────────────────────────
            Item {
                id: pageViewport
                Layout.fillWidth: true
                Layout.preferredHeight: root.pageHeight
                clip: true

                SystemPage {
                    id: systemPage
                    readonly property bool current: root.tab === ShellState.tcSystem
                    width: pageViewport.width
                    dashGap: root.dashGap
                    live: root.isExpanded && current
                    enabled: current
                    x: current ? 0 : -root.slideSign * root.slideDistance
                    opacity: current ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on x { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
                    Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
                }
                TasksPage {
                    id: tasksPage
                    readonly property bool current: root.tab === ShellState.tcTasks
                    width: pageViewport.width
                    dashGap: root.dashGap
                    listHeight: root.listHeight
                    live: root.isExpanded && current
                    enabled: current
                    x: current ? 0 : (root.tab > ShellState.tcTasks ? -root.slideSign : root.slideSign) * root.slideDistance
                    opacity: current ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on x { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
                    Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
                }
                StartupPage {
                    id: startupPage
                    readonly property bool current: root.tab === ShellState.tcStartup
                    width: pageViewport.width
                    dashGap: root.dashGap
                    listHeight: root.listHeight
                    live: root.isExpanded && current
                    enabled: current
                    x: current ? 0 : root.slideSign * root.slideDistance
                    opacity: current ? 1 : 0
                    visible: opacity > 0.01
                    Behavior on x { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
                    Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
                }
            }
        }
    }
}

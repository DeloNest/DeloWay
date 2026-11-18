import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../theme"
import "../../services"
import ".."

// CalendarPage — Tab 1 of TimeCapsule: Full-width Monthly Calendar with Hijri & Gregorian overview.
ColumnLayout {
    id: root

    property date today: new Date()
    property int dashGap: 8
    property string selectedKey: TimeKeeperService.dateKey(today)

    spacing: dashGap

    // Keep the selection on "today" across midnight unless user picked another day.
    property string _lastToday: TimeKeeperService.dateKey(today)
    onTodayChanged: {
        const k = TimeKeeperService.dateKey(today);
        if (root.selectedKey === root._lastToday) root.selectedKey = k;
        root._lastToday = k;
    }

    readonly property var daysAr: ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]
    readonly property var daysEn: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var monthsAr: ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]
    readonly property var monthsEn: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    readonly property date selectedDate: {
        const p = root.selectedKey.split("-");
        return new Date(+p[0], +p[1] - 1, +p[2]);
    }

    readonly property var selectedHijri: {
        return root.calculateHijriDate(root.selectedDate);
    }

    // Umm al-Qura astronomical month length bitmasks (1440-1455 AH)
    readonly property var ummAlQuraTable: ({
        1440: 698, 1441: 1461, 1442: 1450, 1443: 3413, 1444: 2714,
        1445: 2350, 1446: 622, 1447: 1373, 1448: 2778, 1449: 1748,
        1450: 1701, 1451: 2855, 1452: 2637, 1453: 1197, 1454: 1389, 1455: 2906
    })

    readonly property var hijriMonthsAr: [
        "محرم", "صفر", "ربيع الأول", "ربيع الآخر", "جمادى الأولى", "جمادى الآخرة",
        "رجب", "شعبان", "رمضان", "شوال", "ذو القعدة", "ذو الحجة"
    ]
    readonly property var hijriMonthsEn: [
        "Muharram", "Safar", "Rabi' I", "Rabi' II", "Jumada I", "Jumada II",
        "Rajab", "Sha'ban", "Ramadan", "Shawwal", "Dhu al-Qi'dah", "Dhu al-Hijjah"
    ]

    function calculateHijriDate(d) {
        if (!d) return { day: 1, month: 1, year: 1448 };
        const epoch = new Date(2018, 8, 11);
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

    readonly property var dayEvents: TimeKeeperService.events.length >= 0 ? TimeKeeperService.eventsFor(root.selectedKey) : []

    // ── 1. MONTH CALENDAR CARD ────────────────────────────────────────────────
    DashCard {
        Layout.fillWidth: true
        padding: 12

        MonthCalendar {
            id: cal
            anchors.fill: parent
            today: root.today
            selectedKey: root.selectedKey
            onDaySelected: (key) => root.selectedKey = key
        }
    }

    // ── 2. SELECTED DAY SUMMARY CARD ──────────────────────────────────────────
    DashCard {
        Layout.fillWidth: true
        padding: 10

        RowLayout {
            anchors.fill: parent
            spacing: 10

            // Big Day Number Disc
            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                radius: 19
                color: (root.selectedKey === TimeKeeperService.dateKey(root.today)) ? Theme.qsTileActive : Theme.notchSurfaceActive
                border.color: Theme.notchBorderHighlight
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: TimeKeeperService.digits(root.selectedDate.getDate())
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(15)
                    font.weight: Font.Bold
                    color: (root.selectedKey === TimeKeeperService.dateKey(root.today)) ? Theme.qsTileIconActive : Theme.notchText
                    renderType: Theme.renderType
                }
            }

            // Date details in Gregorian & Hijri
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    text: I18n.isRTL
                          ? (root.daysAr[root.selectedDate.getDay()] || "") + "، " + TimeKeeperService.digits(root.selectedDate.getDate()) + " " + (root.monthsAr[root.selectedDate.getMonth()] || "") + " " + TimeKeeperService.digits(root.selectedDate.getFullYear())
                          : (root.daysEn[root.selectedDate.getDay()] || "") + ", " + (root.monthsEn[root.selectedDate.getMonth()] || "") + " " + root.selectedDate.getDate() + ", " + root.selectedDate.getFullYear()
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    font.weight: Font.DemiBold
                    color: Theme.notchText
                    renderType: Theme.renderType
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    text: I18n.isRTL
                          ? TimeKeeperService.digits(root.selectedHijri.day) + " " + (root.hijriMonthsAr[root.selectedHijri.month - 1] || "") + " " + TimeKeeperService.digits(root.selectedHijri.year) + " هـ"
                          : (root.hijriMonthsEn[root.selectedHijri.month - 1] || "") + " " + root.selectedHijri.day + ", " + root.selectedHijri.year + " AH"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(11)
                    color: Theme.notchTextSecondary
                    renderType: Theme.renderType
                }
            }

            // Events counter / view notes button
            PillButton {
                minHeight: 28
                iconName: "format-list-unordered-symbolic"
                text: root.dayEvents.length > 0
                      ? TimeKeeperService.digits(root.dayEvents.length) + " " + (I18n.isRTL ? "ملاحظات" : "notes")
                      : (I18n.isRTL ? "الملاحظات" : "Notes")
                onClicked: ShellState.setTimeCapsuleTab(2)
            }
        }
    }
}

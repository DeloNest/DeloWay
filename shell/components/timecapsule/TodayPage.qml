import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../services"
import ".."

// TodayPage — the whole expanded Time capsule: the date and the music, nothing else.
//   Alarm bar  : only while an alarm rings (Stop / Snooze), so the alarm keeps working.
//   Date card  : month and Hijri month · seven days around today (today solid, a picked
//                day outlined, its full Gregorian + Hijri date under the row); ‹ › move by
//                a week.
//   Music card : what MusicService says is playing: cover, title, artist, app, a seek bar
//                and the transport; nothing playing → one button that starts the music
//                app chosen in Settings.
ColumnLayout {
    id: root

    property date today: new Date()
    property int dashGap: 8
    // Only true while this page is on screen: drives the position timer.
    property bool live: false

    spacing: dashGap

    function t(ar, en) { return I18n.isRTL ? ar : en; }

    // ── Week ─────────────────────────────────────────────────────────────
    readonly property string todayKey: TimeKeeperService.dateKey(today)
    property string selectedKey: todayKey
    property int weekOffset: 0
    // Keep following "today" across midnight unless another day was picked.
    property string _lastToday: todayKey
    onTodayKeyChanged: {
        if (root.selectedKey === root._lastToday) { root.selectedKey = root.todayKey; root.weekOffset = 0; }
        root._lastToday = root.todayKey;
    }
    function goToday() { root.weekOffset = 0; root.selectedKey = root.todayKey; }

    readonly property var dayNamesAr: ["أحد", "إثنين", "ثلاثاء", "أربعاء", "خميس", "جمعة", "سبت"]
    readonly property var dayNamesEn: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var weekDays: {
        // Seven days with today in the middle (a calendar week that starts on Saturday put
        // Friday last: the glance was almost all past days). ‹ › move by seven days.
        const base = new Date(root.today.getFullYear(), root.today.getMonth(), root.today.getDate() + root.weekOffset * 7);
        const out = [];
        for (let i = 0; i < 7; i++) {
            const d = new Date(base.getFullYear(), base.getMonth(), base.getDate() - 3 + i);
            out.push({ date: d, key: TimeKeeperService.dateKey(d) });
        }
        return out;
    }
    readonly property string weekHijriLabel: {
        if (!root.hijriOf) return "";
        const a = root.hijriOf(root.weekDays[0].date), b = root.hijriOf(root.weekDays[6].date);
        const months = I18n.isRTL ? I18n.hijriMonthsAr : I18n.hijriMonthsEn;
        const year = I18n.digits(b.year) + (I18n.isRTL ? " هـ" : " AH");
        return a.month === b.month ? months[b.month - 1] + " " + year
                                   : months[a.month - 1] + " – " + months[b.month - 1] + " " + year;
    }
    // Month of the week shown ("ديسمبر 2026", or "ديسمبر – يناير 2027" across a month end).
    readonly property string weekMonthLabel: {
        const a = root.weekDays[0].date, b = root.weekDays[6].date;
        const months = I18n.isRTL ? I18n.arMonths : I18n.enMonths;
        const year = I18n.digits(b.getFullYear());
        return a.getMonth() === b.getMonth() ? months[b.getMonth()] + " " + year
                                             : months[a.getMonth()] + " – " + months[b.getMonth()] + " " + year;
    }
    readonly property date selectedDate: {
        const p = root.selectedKey.split("-");
        return new Date(+p[0], +p[1] - 1, +p[2]);
    }
    // The picked day in full, Gregorian · Hijri: the capsule's only full date line.
    readonly property string selectedLabel: I18n.fullDateText(root.selectedDate) + "  ·  " + root.hijriText(root.selectedDate)
    property var hijriOf: null                     // function(date) → { day, month, year }
    function hijriText(d) {
        if (!root.hijriOf) return "";
        const h = root.hijriOf(d);
        return I18n.isRTL ? I18n.digits(h.day) + " " + (I18n.hijriMonthsAr[h.month - 1] || "") + " " + I18n.digits(h.year) + " هـ"
                          : (I18n.hijriMonthsEn[h.month - 1] || "") + " " + h.day + ", " + h.year + " AH";
    }

    // ── Alarm ringing (the alarm tab is gone: Stop / Snooze live here) ───────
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
                text: root.t("المنبه يرن", "Alarm ringing") + "  " + I18n.digits(TimeKeeperService.pad2(TimeKeeperService.alarmHour) + ":" + TimeKeeperService.pad2(TimeKeeperService.alarmMinute))
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(13)
                font.weight: Font.DemiBold
                color: Theme.notchText
                renderType: Theme.renderType
            }
            PillButton { minHeight: 28; text: root.t("غفوة", "Snooze"); onClicked: TimeKeeperService.snooze() }
            PillButton { minHeight: 28; primary: true; text: root.t("إيقاف", "Stop"); onClicked: TimeKeeperService.dismissAlarm() }
        }
    }

    DashCard {
        Layout.fillWidth: true
        padding: 12

        ColumnLayout {
            anchors.fill: parent
            spacing: 10

            // Month · today · ‹ ›
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        text: root.weekMonthLabel
                        elide: Text.ElideRight
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(15)
                        font.weight: Font.Bold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        visible: text.length > 0
                        text: root.weekHijriLabel
                        elide: Text.ElideRight
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        color: Theme.notchTextSecondary
                        renderType: Theme.renderType
                    }
                }
                PillButton {
                    visible: root.weekOffset !== 0 || root.selectedKey !== root.todayKey
                    text: root.t("اليوم", "Today")
                    onClicked: root.goToday()
                }
                RoundButton { iconName: "go-previous-symbolic"; onClicked: root.weekOffset-- }   // SymbolicIcon mirrors it in Arabic
                RoundButton { iconName: "go-next-symbolic"; onClicked: root.weekOffset++ }
            }

            // The seven days
            RowLayout {
                Layout.fillWidth: true
                spacing: 2

                Repeater {
                    model: root.weekDays
                    delegate: Item {
                        id: dayCell
                        required property var modelData
                        readonly property bool isToday: modelData.key === root.todayKey
                        readonly property bool isSelected: modelData.key === root.selectedKey
                        readonly property bool weekend: modelData.date.getDay() === 5 || modelData.date.getDay() === 6

                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: dayCol.implicitHeight + 4

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.notchRadiusCard - 2
                            color: dayMa.containsMouse && !dayCell.isToday ? Theme.notchSurfaceHover : "transparent"
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                        }

                        Column {
                            id: dayCol
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            anchors.topMargin: 2
                            spacing: 4

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: (I18n.isRTL ? root.dayNamesAr : root.dayNamesEn)[dayCell.modelData.date.getDay()]
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(10)
                                font.weight: dayCell.isToday ? Font.Bold : Font.Medium
                                color: dayCell.isToday ? Theme.notchText
                                       : (dayCell.weekend ? Theme.notchTextTertiary : Theme.notchTextSecondary)
                                renderType: Theme.renderType
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 32
                                height: 32
                                radius: 16
                                color: dayCell.isToday ? Theme.inverseSurface : "transparent"
                                border.width: dayCell.isSelected && !dayCell.isToday ? 1 : 0
                                border.color: Theme.notchBorderHighlight

                                Text {
                                    anchors.centerIn: parent
                                    text: I18n.digits(dayCell.modelData.date.getDate())
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(14)
                                    font.weight: dayCell.isToday || dayCell.isSelected ? Font.Bold : Font.DemiBold
                                    font.features: { "tnum": 1 }
                                    color: dayCell.isToday ? Theme.inverseText : Theme.notchText
                                    renderType: Theme.renderType
                                }
                            }

                            // Hijri day under the Gregorian one
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.hijriOf ? I18n.digits(root.hijriOf(dayCell.modelData.date).day) : ""
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(9)
                                font.features: { "tnum": 1 }
                                color: Theme.notchTextTertiary
                                renderType: Theme.renderType
                            }
                        }

                        MouseArea {
                            id: dayMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectedKey = dayCell.modelData.key
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.notchBorderSubtle }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.selectedLabel
                elide: Text.ElideRight
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(12)
                font.weight: Font.Medium
                color: root.selectedKey === root.todayKey ? Theme.notchTextSecondary : Theme.notchText
                renderType: Theme.renderType
            }
        }
    }

    // ── Music ────────────────────────────────────────────────────────────
    property real position: 0
    property bool scrubbing: false
    property real scrubValue: 0
    readonly property real progress: root.scrubbing ? root.scrubValue
                                     : (MusicService.length > 0 ? Math.min(1, root.position / MusicService.length) : 0)
    Timer {
        interval: 500
        repeat: true
        triggeredOnStart: true
        running: root.live && MusicService.hasPlayer && !root.scrubbing
        onTriggered: root.position = MusicService.position()
    }
    Connections {
        target: MusicService
        function onPlayerChanged() { root.position = MusicService.position(); }
        function onTitleChanged() { root.position = MusicService.position(); }
    }

    DashCard {
        Layout.fillWidth: true
        padding: 12

        Item {
            anchors.fill: parent
            implicitHeight: MusicService.hasPlayer ? playingCol.implicitHeight : idleRow.implicitHeight

            // Playing
            ColumnLayout {
                id: playingCol
                anchors.left: parent.left
                anchors.right: parent.right
                visible: MusicService.hasPlayer
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        implicitWidth: 64
                        implicitHeight: 64
                        radius: 14
                        clip: true
                        color: Theme.notchSurfaceElevated
                        border.color: Theme.notchBorderSubtle
                        border.width: 1

                        Image {
                            id: cover
                            anchors.fill: parent
                            source: MusicService.artUrl
                            fillMode: Image.PreserveAspectCrop
                            sourceSize: Qt.size(128, 128)
                            asynchronous: true
                            visible: status === Image.Ready && MusicService.artUrl.length > 0
                        }
                        SymbolicIcon {
                            anchors.centerIn: parent
                            visible: !cover.visible
                            iconSize: 26
                            source: "audio-x-generic-symbolic"
                            iconColor: Theme.notchTextTertiary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            text: NotificationManager.bidi(MusicService.title || root.t("قيد التشغيل", "Now playing"))
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(14)
                            font.weight: Font.Bold
                            color: Theme.notchText
                            renderType: Theme.renderType
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            visible: text.length > 0
                            text: NotificationManager.bidi(MusicService.artist)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            color: Theme.notchTextSecondary
                            renderType: Theme.renderType
                        }
                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            visible: text.length > 0
                            text: MusicService.appName
                            elide: Text.ElideRight
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            color: Theme.notchTextTertiary
                            renderType: Theme.renderType
                        }
                    }
                }

                // Seek bar + times (always left→right, like every player)
                Item {
                    id: seek
                    Layout.fillWidth: true
                    implicitHeight: 16 + timesRow.implicitHeight
                    visible: MusicService.length > 0
                    LayoutMirroring.enabled: false
                    LayoutMirroring.childrenInherit: true
                    readonly property bool hot: seekMa.containsMouse || root.scrubbing

                    Rectangle {
                        id: seekTrack
                        anchors.left: parent.left
                        anchors.right: parent.right
                        y: 8 - height / 2
                        height: seek.hot ? 6 : 4
                        radius: height / 2
                        color: Theme.notchSurfaceActive
                        Behavior on height { NumberAnimation { duration: Theme.motionFast } }

                        Rectangle {
                            height: parent.height
                            radius: parent.radius
                            width: Math.round(parent.width * root.progress)
                            color: Theme.notchText
                        }
                    }
                    Rectangle {
                        visible: seek.hot && MusicService.canSeek
                        width: 12
                        height: 12
                        radius: 6
                        x: Math.round(Math.max(0, Math.min(seekTrack.width - width, seekTrack.width * root.progress - width / 2)))
                        y: 8 - height / 2
                        color: Theme.notchText
                    }
                    MouseArea {
                        id: seekMa
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 16
                        enabled: MusicService.canSeek
                        hoverEnabled: true
                        cursorShape: MusicService.canSeek ? Qt.PointingHandCursor : Qt.ArrowCursor
                        preventStealing: true
                        function ratio(mx) { return Math.max(0, Math.min(1, mx / width)); }
                        onPressed: (m) => { root.scrubbing = true; root.scrubValue = ratio(m.x); }
                        onPositionChanged: (m) => { if (pressed) root.scrubValue = ratio(m.x); }
                        onReleased: {
                            const sec = root.scrubValue * MusicService.length;
                            MusicService.seek(sec);
                            root.position = sec;
                            root.scrubbing = false;
                        }
                        onCanceled: root.scrubbing = false
                    }
                    RowLayout {
                        id: timesRow
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        Text {
                            text: MusicService.formatTime(root.progress * MusicService.length)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            font.features: { "tnum": 1 }
                            color: Theme.notchTextTertiary
                            renderType: Theme.renderType
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: MusicService.formatTime(MusicService.length)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            font.features: { "tnum": 1 }
                            color: Theme.notchTextTertiary
                            renderType: Theme.renderType
                        }
                    }
                }

                // Transport (never mirrored: ⏮ stays "previous" in every language)
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 18
                    LayoutMirroring.enabled: false
                    LayoutMirroring.childrenInherit: true

                    RoundButton {
                        size: 34
                        iconName: "media-skip-backward-symbolic"
                        enabled: MusicService.canPrev
                        onClicked: MusicService.previous()
                    }
                    RoundButton {
                        size: 42
                        strong: true
                        iconName: MusicService.isPlaying ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                        enabled: MusicService.canToggle
                        onClicked: MusicService.togglePlaying()
                    }
                    RoundButton {
                        size: 34
                        iconName: "media-skip-forward-symbolic"
                        enabled: MusicService.canNext
                        onClicked: MusicService.next()
                    }
                }
            }

            // Nothing playing
            RowLayout {
                id: idleRow
                anchors.left: parent.left
                anchors.right: parent.right
                visible: !MusicService.hasPlayer
                spacing: 12

                Rectangle {
                    implicitWidth: 44
                    implicitHeight: 44
                    radius: 12
                    color: Theme.notchSurfaceElevated
                    border.color: Theme.notchBorderSubtle
                    border.width: 1
                    SymbolicIcon {
                        anchors.centerIn: parent
                        iconSize: 20
                        source: "audio-x-generic-symbolic"
                        iconColor: Theme.notchTextSecondary
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        text: root.t("لا شيء قيد التشغيل", "Nothing playing")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(13)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }
                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        text: root.t("شغّل موسيقاك من هنا", "Start your music from here")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        color: Theme.notchTextSecondary
                        renderType: Theme.renderType
                    }
                }
                PillButton {
                    primary: true
                    minHeight: 30
                    iconName: "media-playback-start-symbolic"
                    text: root.t("تشغيل", "Play")
                    onClicked: ConfigManager.launchMusic()
                }
            }
        }
    }

    // Small round icon button (week arrows, transport).
    component RoundButton: Rectangle {
        id: rb
        property string iconName: ""
        property int size: 26
        property bool strong: false
        signal clicked()
        implicitWidth: size
        implicitHeight: size
        radius: size / 2
        opacity: enabled ? 1 : 0.35
        color: strong ? (rbMa.pressed ? Theme.primaryHover : Theme.inverseSurface)
                      : (rbMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
        scale: rbMa.pressed ? 0.94 : 1
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on scale { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
        SymbolicIcon {
            anchors.centerIn: parent
            iconSize: rb.size >= 40 ? 18 : (rb.size >= 30 ? 16 : 14)
            source: rb.iconName
            iconColor: rb.strong ? Theme.inverseText : Theme.notchText
        }
        MouseArea {
            id: rbMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: rb.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: rb.clicked()
        }
    }
}

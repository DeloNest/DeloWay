import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../theme"
import "../../services"
import ".."

// AlarmPage — Tab 0 of TimeCapsule: dedicated Alarm & Countdown Timer.
// Generous breathing room, clear typography, and responsive controls.
ColumnLayout {
    id: root

    property int dashGap: 8
    spacing: dashGap

    readonly property var tk: TimeKeeperService

    // Minute-precision clock for countdown calculations without high timer churn.
    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property real nowMs: clock.date ? clock.date.getTime() : Date.now()

    // ── 1. ALARM CARD ────────────────────────────────────────────────────────
    DashCard {
        Layout.fillWidth: true
        padding: 12

        ColumnLayout {
            anchors.fill: parent
            spacing: 8

            // Header: Title + Status + Enable Switch
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                SymbolicIcon {
                    iconSize: Theme.iconSm
                    source: "alarm-symbolic"
                    iconColor: root.tk.alarmEnabled ? Theme.notchText : Theme.notchTextSecondary
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    text: I18n.tr("tc_tab_alarm", "Alarm")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    font.weight: Font.DemiBold
                    color: Theme.notchText
                    renderType: Theme.renderType
                }

                // Semantic status dot while ringing
                StatusDot {
                    level: root.tk.alarmRinging ? 1 : 0
                    Layout.alignment: Qt.AlignVCenter
                }

                MonoSwitch {
                    checked: root.tk.alarmEnabled || root.tk.snoozeAt > 0
                    onToggled: (on) => root.tk.setAlarmEnabled(on)
                }
            }

            // Big Clock Display with Nudge Buttons
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 12

                // Decrement button
                Rectangle {
                    implicitWidth: 28; implicitHeight: 28; radius: 14
                    color: decMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface
                    border.color: Theme.notchBorderSubtle
                    border.width: 1
                    opacity: root.tk.alarmRinging ? 0.3 : 1
                    Text {
                        anchors.centerIn: parent
                        text: "−"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(15)
                        font.weight: Font.Bold
                        color: Theme.notchText
                    }
                    MouseArea {
                        id: decMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        enabled: !root.tk.alarmRinging
                        onClicked: root.tk.nudgeAlarm(-5)
                    }
                }

                // Digits (HH:MM)
                Row {
                    LayoutMirroring.enabled: false
                    spacing: 2
                    opacity: root.tk.alarmEnabled || root.tk.alarmRinging ? 1.0 : 0.45
                    Behavior on opacity { NumberAnimation { duration: Theme.motionBase } }

                    Repeater {
                        model: [
                            { text: root.tk.digits(root.tk.pad2(root.tk.alarmHour)),   step: 60, fine: 60 },
                            { text: ":",                               step: 0,  fine: 0 },
                            { text: root.tk.digits(root.tk.pad2(root.tk.alarmMinute)), step: 1,  fine: 5 }
                        ]
                        delegate: Text {
                            id: seg
                            required property var modelData
                            text: modelData.text
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(28)
                            font.weight: Font.Bold
                            font.features: { "tnum": 1 }
                            color: Theme.notchText
                            opacity: segMa.containsMouse && modelData.step > 0 ? 0.75 : 1
                            renderType: Theme.renderType

                            MouseArea {
                                id: segMa
                                anchors.fill: parent
                                enabled: seg.modelData.step > 0 && !root.tk.alarmRinging
                                hoverEnabled: true
                                cursorShape: Qt.SizeVerCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                property real acc: 0
                                onClicked: (m) => root.tk.nudgeAlarm(m.button === Qt.RightButton ? -seg.modelData.step : seg.modelData.step)
                                onWheel: (w) => {
                                    acc += w.angleDelta.y;
                                    if (Math.abs(acc) < 120) return;
                                    const step = (w.modifiers & Qt.ShiftModifier) ? seg.modelData.fine : seg.modelData.step;
                                    root.tk.nudgeAlarm(acc > 0 ? step : -step);
                                    acc = 0;
                                }
                            }
                        }
                    }
                }

                // Increment button
                Rectangle {
                    implicitWidth: 28; implicitHeight: 28; radius: 14
                    color: incMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface
                    border.color: Theme.notchBorderSubtle
                    border.width: 1
                    opacity: root.tk.alarmRinging ? 0.3 : 1
                    Text {
                        anchors.centerIn: parent
                        text: "+"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(15)
                        font.weight: Font.Bold
                        color: Theme.notchText
                    }
                    MouseArea {
                        id: incMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        enabled: !root.tk.alarmRinging
                        onClicked: root.tk.nudgeAlarm(5)
                    }
                }
            }

            // Footer Status & Repeat / Dismiss Actions
            Item {
                Layout.fillWidth: true
                implicitHeight: Math.max(26, alarmStatusRow.implicitHeight, alarmRingingRow.implicitHeight)

                RowLayout {
                    id: alarmStatusRow
                    anchors.fill: parent
                    spacing: 8
                    visible: !root.tk.alarmRinging

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignLeft
                        elide: Text.ElideRight
                        text: root.tk.snoozeAt > 0
                              ? I18n.tr("tk_snooze", "Snooze") + " · " + root.tk.formatIn(root.tk.snoozeAt - root.nowMs)
                              : (root.tk.alarmEnabled
                                 ? I18n.tr("tk_rings_in", "Rings in") + " " + root.tk.formatIn(root.tk.nextAlarmAt - root.nowMs)
                                 : I18n.tr("tk_off", "Off"))
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        color: Theme.notchTextTertiary
                        renderType: Theme.renderType
                    }

                    PillButton {
                        minHeight: 24
                        text: root.tk.alarmRepeatDaily ? I18n.tr("tk_daily", "Daily") : I18n.tr("tk_once", "Once")
                        selected: root.tk.alarmRepeatDaily
                        onClicked: root.tk.setAlarmRepeat(!root.tk.alarmRepeatDaily)
                    }
                }

                RowLayout {
                    id: alarmRingingRow
                    anchors.fill: parent
                    spacing: 8
                    visible: root.tk.alarmRinging

                    PillButton {
                        Layout.fillWidth: true
                        minHeight: 26
                        text: I18n.tr("tk_snooze", "Snooze") + " " + TimeKeeperService.digits(root.tk.snoozeMinutes)
                        onClicked: root.tk.snooze()
                    }
                    PillButton {
                        Layout.fillWidth: true
                        minHeight: 26
                        primary: true
                        text: I18n.tr("tk_stop", "Stop")
                        onClicked: root.tk.dismissAlarm()
                    }
                }
            }
        }
    }

    // ── 2. TIMER CARD ────────────────────────────────────────────────────────
    DashCard {
        Layout.fillWidth: true
        padding: 12

        ColumnLayout {
            anchors.fill: parent
            spacing: 8

            // Header: Title + Done indicator
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                SymbolicIcon {
                    iconSize: Theme.iconSm
                    source: "preferences-system-time-symbolic"
                    iconColor: root.tk.timerRunning ? Theme.notchText : Theme.notchTextSecondary
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignLeft
                    text: I18n.tr("tk_timer", "Timer")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    font.weight: Font.DemiBold
                    color: Theme.notchText
                    renderType: Theme.renderType
                }

                Text {
                    visible: root.tk.timerFinished
                    text: I18n.tr("tk_timer_done", "Time's up")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(11)
                    font.weight: Font.Bold
                    color: Theme.notchText
                    renderType: Theme.renderType
                }
            }

            // Ring Gauge + Preset & Transport Controls
            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                // Countdown Gauge
                RingGauge {
                    id: timerRing
                    readonly property real gaugeSz: 64
                    Layout.preferredWidth: gaugeSz
                    Layout.preferredHeight: gaugeSz
                    stroke: 4
                    readonly property bool onScreen: ShellState.timeCapsuleExpanded && ShellState.timeCapsuleTab === ShellState.tcAlarm
                    animate: onScreen
                    value: root.tk.timerTotalSec > 0 ? root.tk.timerRemainingSec / root.tk.timerTotalSec : 0
                    centerText: root.tk.formatClock(root.tk.timerRemainingSec)

                    SequentialAnimation on opacity {
                        running: root.tk.timerFinished && timerRing.onScreen
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) timerRing.opacity = 1
                        NumberAnimation { to: 0.35; duration: 600; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0;  duration: 600; easing.type: Easing.InOutSine }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !root.tk.timerRunning
                        cursorShape: Qt.SizeVerCursor
                        property real acc: 0
                        onClicked: root.tk.toggleTimer()
                        onWheel: (w) => {
                            acc += w.angleDelta.y;
                            if (Math.abs(acc) < 120) return;
                            root.tk.nudgeTimer(acc > 0 ? 1 : -1);
                            acc = 0;
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    // Presets
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: [1, 5, 10, 15, 25]
                            delegate: PillButton {
                                required property int modelData
                                Layout.fillWidth: true
                                minHeight: 24
                                text: TimeKeeperService.digits(modelData) + (I18n.isRTL ? "د" : "m")
                                selected: !root.tk.timerRunning && root.tk.timerTotalSec === modelData * 60
                                enabled: !root.tk.timerRunning
                                onClicked: root.tk.setTimerMinutes(modelData)
                            }
                        }
                    }

                    // Transport Actions
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        PillButton {
                            Layout.fillWidth: true
                            minHeight: 28
                            primary: true
                            iconName: root.tk.timerRunning ? "media-playback-pause-symbolic" : "media-playback-start-symbolic"
                            text: root.tk.timerRunning ? (I18n.isRTL ? "إيقاف مؤقت" : "Pause") : (I18n.isRTL ? "بدء" : "Start")
                            onClicked: root.tk.toggleTimer()
                        }

                        PillButton {
                            minHeight: 28
                            iconName: "view-refresh-symbolic"
                            text: I18n.isRTL ? "إعادة ضبط" : "Reset"
                            enabled: root.tk.timerRunning || root.tk.timerFinished
                                     || root.tk.timerRemainingSec !== root.tk.timerTotalSec
                            onClicked: root.tk.resetTimer()
                        }
                    }
                }
            }
        }
    }
}

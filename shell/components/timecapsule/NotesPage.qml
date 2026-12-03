import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../theme"
import "../../services"
import ".."

// NotesPage — Tab 2 of TimeCapsule: Notes & Tasks with checkboxes, filter pills, and quick input.
DashCard {
    id: root

    property int dashGap: 8
    property date today: new Date()
    property string todayKey: TimeKeeperService.dateKey(today)
    property int filterMode: 0 // 0: All, 1: Pending, 2: Completed

    padding: 12

    readonly property var allEvents: TimeKeeperService.events.length >= 0 ? TimeKeeperService.events : []

    readonly property var filteredEvents: {
        return allEvents.filter(e => {
            const isDone = e.notified === true || e.completed === true;
            if (root.filterMode === 1) return !isDone;
            if (root.filterMode === 2) return isDone;
            return true;
        }).sort((a, b) => {
            // Sort: pending first, then by date, then by time
            const aDone = a.notified === true || a.completed === true;
            const bDone = b.notified === true || b.completed === true;
            if (aDone !== bDone) return aDone ? 1 : -1;
            const dateComp = (a.date || "").localeCompare(b.date || "");
            if (dateComp !== 0) return dateComp;
            return (a.time || "99:99").localeCompare(b.time || "99:99");
        });
    }

    readonly property int pendingCount: allEvents.filter(e => !(e.notified === true || e.completed === true)).length
    readonly property int completedCount: allEvents.length - pendingCount

    function submitNote() {
        const text = noteInput.text.trim();
        if (!text) return;
        const timeVal = timeInput.text.trim();
        if (TimeKeeperService.addEvent(root.todayKey, text, timeVal)) {
            noteInput.text = "";
            timeInput.text = "";
            noteInput.forceActiveFocus();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── 1. HEADER & FILTER CONTROLS ──────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            SymbolicIcon {
                iconSize: Theme.iconSm
                source: "format-list-unordered-symbolic"
                iconColor: Theme.notchText
            }

            Text {
                text: I18n.tr("tc_tab_notes", "Notes")
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(13)
                font.weight: Font.Bold
                color: Theme.notchText
                renderType: Theme.renderType
            }

            Text {
                text: "•  " + TimeKeeperService.digits(root.pendingCount) + " " + (I18n.isRTL ? "متبقية" : "pending")
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(11)
                color: Theme.notchTextSecondary
                renderType: Theme.renderType
            }

            Item { Layout.fillWidth: true }

            // Filter pills
            Row {
                spacing: 4
                PillButton {
                    minHeight: 22
                    text: I18n.isRTL ? "الكل" : "All"
                    selected: root.filterMode === 0
                    onClicked: root.filterMode = 0
                }
                PillButton {
                    minHeight: 22
                    text: I18n.isRTL ? "المتبقية" : "Pending"
                    selected: root.filterMode === 1
                    onClicked: root.filterMode = 1
                }
                PillButton {
                    minHeight: 22
                    text: I18n.isRTL ? "المكتملة" : "Done"
                    selected: root.filterMode === 2
                    onClicked: root.filterMode = 2
                }
            }
        }

        // ── 2. QUICK ADD COMPOSER ───────────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 34
            radius: 8
            color: Theme.notchSurface
            border.color: noteInput.activeFocus ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
            border.width: 1
            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 6
                spacing: 6

                TextInput {
                    id: noteInput
                    Layout.fillWidth: true
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(11)
                    color: Theme.notchText
                    renderType: Theme.renderType
                    selectByMouse: true
                    onAccepted: root.submitNote()

                    Text {
                        anchors.fill: parent
                        text: I18n.tr("tc_add_note", "Add a note or task…")
                        visible: !parent.text && !parent.activeFocus
                        font.family: parent.font.family
                        font.pixelSize: parent.font.pixelSize
                        color: Theme.notchTextTertiary
                        renderType: Theme.renderType
                    }
                }

                // Time input (optional, e.g. 14:00)
                TextInput {
                    id: timeInput
                    Layout.preferredWidth: 42
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(10)
                    font.features: { "tnum": 1 }
                    color: Theme.notchTextSecondary
                    renderType: Theme.renderType
                    selectByMouse: true
                    maximumLength: 5
                    onAccepted: root.submitNote()

                    Text {
                        anchors.fill: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: "00:00"
                        visible: !parent.text && !parent.activeFocus
                        font.family: parent.font.family
                        font.pixelSize: parent.font.pixelSize
                        color: Theme.notchTextTertiary
                        opacity: 0.6
                        renderType: Theme.renderType
                    }
                }

                // Add button
                Rectangle {
                    implicitWidth: 22
                    implicitHeight: 22
                    radius: 11
                    color: addMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceActive
                    border.color: Theme.notchBorderSubtle
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: "+"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(13)
                        font.weight: Font.Bold
                        color: Theme.notchText
                    }

                    MouseArea {
                        id: addMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.submitNote()
                    }
                }
            }
        }

        // ── 3. TASK LIST ────────────────────────────────────────────────────
        ListView {
            id: taskList
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 180
            clip: true
            spacing: 4
            model: root.filteredEvents
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: rowItem
                required property var modelData
                readonly property bool isDone: modelData.notified === true || modelData.completed === true

                width: ListView.view.width
                height: Math.max(30, taskRowLayout.implicitHeight + 6)
                radius: 8
                color: taskMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                MouseArea {
                    id: taskMa
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.NoButton
                }

                RowLayout {
                    id: taskRowLayout
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8

                    // Checkbox
                    Rectangle {
                        Layout.preferredWidth: 18
                        Layout.preferredHeight: 18
                        radius: 5
                        color: rowItem.isDone ? Theme.qsTileActive : "transparent"
                        border.color: rowItem.isDone ? Theme.qsTileActive : Theme.notchBorder
                        border.width: 1.5

                        Text {
                            anchors.centerIn: parent
                            visible: rowItem.isDone
                            text: "✓"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(11)
                            font.weight: Font.Bold
                            color: Theme.qsTileIconActive
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: TimeKeeperService.toggleEvent(rowItem.modelData.id)
                        }
                    }

                    // Task title
                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: rowItem.modelData.title
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(11)
                        font.weight: rowItem.isDone ? Font.Normal : Font.DemiBold
                        font.strikeout: rowItem.isDone
                        color: rowItem.isDone ? Theme.notchTextTertiary : Theme.notchText
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignLeft
                        renderType: Theme.renderType
                    }

                    // Time pill (if set)
                    Rectangle {
                        visible: rowItem.modelData.time !== ""
                        implicitWidth: timeText.implicitWidth + 8
                        implicitHeight: 18
                        radius: 9
                        color: Theme.notchSurfaceActive

                        Text {
                            id: timeText
                            anchors.centerIn: parent
                            text: TimeKeeperService.digits(rowItem.modelData.time)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(9)
                            font.features: { "tnum": 1 }
                            color: rowItem.isDone ? Theme.notchTextTertiary : Theme.notchTextSecondary
                            renderType: Theme.renderType
                        }
                    }

                    // Date indicator (e.g. "اليوم" or YYYY-MM-DD)
                    Text {
                        visible: rowItem.modelData.date !== root.todayKey
                        text: rowItem.modelData.date
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(9)
                        color: Theme.notchTextTertiary
                        renderType: Theme.renderType
                    }

                    // Delete button
                    Rectangle {
                        implicitWidth: 20
                        implicitHeight: 20
                        radius: 10
                        opacity: taskMa.containsMouse || delMa.containsMouse ? 1 : 0
                        color: delMa.containsMouse ? Theme.notchSurfaceActive : "transparent"
                        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(9)
                            color: Theme.notchTextSecondary
                        }

                        MouseArea {
                            id: delMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: TimeKeeperService.removeEvent(rowItem.modelData.id)
                        }
                    }
                }
            }

            // Empty state
            ColumnLayout {
                anchors.centerIn: parent
                visible: taskList.count === 0
                spacing: 6

                SymbolicIcon {
                    Layout.alignment: Qt.AlignHCenter
                    iconSize: 24
                    source: "emblem-ok-symbolic"
                    iconColor: Theme.notchTextTertiary
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.filterMode === 2
                          ? (I18n.isRTL ? "لا توجد مهام مكتملة" : "No completed tasks")
                          : (root.filterMode === 1
                             ? I18n.tr("tc_all_done", "All tasks completed!")
                             : I18n.tr("tc_no_notes", "No notes or tasks"))
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(11)
                    color: Theme.notchTextTertiary
                    renderType: Theme.renderType
                }
            }
        }
    }
}

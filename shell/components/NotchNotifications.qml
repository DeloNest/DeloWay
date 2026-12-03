import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import "../theme"
import "../services"
import "./notifications"

// NotchNotifications — history tab of the Smart Notch.
// One header line, then a list of shared NotificationCards. Items fade/slide in,
// slide out toward the reading-end edge on dismiss, and the rest glide up (displaced)
// so the list never jumps.
Item {
    id: root

    LayoutMirroring.enabled: I18n.isRTL
    LayoutMirroring.childrenInherit: true

    readonly property int notifCount: NotificationManager.notifications ? NotificationManager.notifications.length : 0
    readonly property real exitSign: I18n.isRTL ? -1 : 1

    property string currentFilter: "all"   // "all" | "critical"
    readonly property var filteredNotifications: {
        const all = NotificationManager.notifications || [];
        if (root.currentFilter === "critical") {
            return all.filter(n => n.urgency === 2);
        }
        return all;
    }
    property var expandedGroups: ({})

    function isGroupExpanded(appName) {
        return !!root.expandedGroups[appName];
    }

    function toggleGroup(appName) {
        const next = Object.assign({}, root.expandedGroups);
        next[appName] = !next[appName];
        root.expandedGroups = next;
    }

    readonly property var groupedNotifications: {
        const all = root.filteredNotifications;
        if (!all || all.length === 0) return [];

        const map = new Map();
        for (let i = 0; i < all.length; i++) {
            const item = all[i];
            const key = item.appName || "DeloOS";
            if (!map.has(key)) {
                map.set(key, []);
            }
            map.get(key).push(item);
        }

        const groups = [];
        for (const [key, items] of map.entries()) {
            groups.push({
                appName: key,
                iconSource: items[0].iconSource || "",
                count: items.length,
                latestItem: items[0],
                items: items
            });
        }
        return groups;
    }

    readonly property int criticalCount: {
        const all = NotificationManager.notifications || [];
        return all.filter(n => n.urgency === 2).length;
    }

    readonly property real requiredWidth: Theme.notchExpandedWidth - 40
    readonly property real requiredHeight: {
        if (root.notifCount === 0) {
            return Math.max(170, emptyCol.implicitHeight + 64);
        }
        const maxBodyH = Math.round(350 * Math.max(1.0, Theme.fontScale));
        return Math.max(170, Math.min(maxBodyH, headerRow.implicitHeight + 20 + list.contentHeight + 16));
    }

    // ── Empty state ──────────────────────────────────────────────────────
    Column {
        id: emptyCol
        anchors.centerIn: parent
        spacing: 10
        opacity: root.notifCount === 0 ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Theme.motionBase } }

        SymbolicIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            source: "preferences-system-notifications-symbolic"
            iconSize: 26
            iconColor: Theme.notchTextTertiary
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: I18n.isRTL ? "لا توجد إشعارات" : "No notifications"
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(12)
            color: Theme.notchTextSecondary
            renderType: Theme.renderType
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.topMargin: 4
        spacing: 8
        opacity: root.notifCount > 0 ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Theme.motionBase } }

        // ── Header: count · filter tabs · clear all ───────────────────────
        RowLayout {
            id: headerRow
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: I18n.notificationsCount(root.notifCount)
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(12)
                font.weight: Font.Medium
                color: Theme.notchTextMeta
                renderType: Theme.renderType
            }

            // Category Filter Pills
            RowLayout {
                spacing: 4
                Layout.leftMargin: 4

                // All
                Rectangle {
                    implicitWidth: allTxt.implicitWidth + 16
                    implicitHeight: Math.max(22, allTxt.implicitHeight + 6)
                    radius: height / 2
                    color: root.currentFilter === "all" ? Theme.notchSurfaceActive : (allMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                    border.color: root.currentFilter === "all" ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                    Text {
                        id: allTxt
                        anchors.centerIn: parent
                        text: I18n.isRTL ? "الكل" : "All"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(10)
                        font.weight: root.currentFilter === "all" ? Font.DemiBold : Font.Normal
                        color: root.currentFilter === "all" ? Theme.notchText : Theme.notchTextSecondary
                    }
                    MouseArea {
                        id: allMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.currentFilter = "all"
                    }
                }

                // Urgent / Critical
                Rectangle {
                    visible: root.criticalCount > 0 || root.currentFilter === "critical"
                    implicitWidth: critRow.implicitWidth + 16
                    implicitHeight: Math.max(22, critRow.implicitHeight + 6)
                    radius: height / 2
                    color: root.currentFilter === "critical" ? Theme.notchSurfaceActive : (critMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                    border.color: root.currentFilter === "critical" ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                    RowLayout {
                        id: critRow
                        anchors.centerIn: parent
                        spacing: 4
                        Rectangle {
                            width: 6; height: 6; radius: 3
                            color: Theme.colors.urgent
                            Layout.alignment: Qt.AlignVCenter
                        }
                        Text {
                            text: (I18n.isRTL ? "عاجل" : "Urgent") + (root.criticalCount > 0 ? (" (" + root.criticalCount + ")") : "")
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            font.weight: root.currentFilter === "critical" ? Font.DemiBold : Font.Normal
                            color: root.currentFilter === "critical" ? Theme.notchText : Theme.notchTextSecondary
                        }
                    }
                    MouseArea {
                        id: critMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.currentFilter = "critical"
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: clearTxt.implicitWidth + 20
                implicitHeight: Math.max(24, clearTxt.implicitHeight + 6)
                radius: height / 2
                color: clearMa.pressed ? Theme.notchSurfaceActive : (clearMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface)
                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                Text {
                    id: clearTxt
                    anchors.centerIn: parent
                    text: I18n.isRTL ? "مسح الكل" : "Clear all"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(11)
                    font.weight: Font.Medium
                    color: clearMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                    renderType: Theme.renderType
                }
                MouseArea {
                    id: clearMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: NotificationManager.clearAll()
                }
            }
        }

        // ── List ─────────────────────────────────────────────────────────
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            model: root.groupedNotifications

            ScrollBar.vertical: ScrollBar {
                id: vbar
                policy: list.contentHeight > list.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                width: 4
                contentItem: Rectangle { implicitWidth: 4; radius: 2; color: Theme.notchBorderHighlight }
            }

            add: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.motionBase; easing.type: Theme.easingEnter }
                    NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: Theme.motionBase; easing.type: Theme.easingEnter }
                }
            }
            remove: Transition {
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; to: 0; duration: Theme.motionFast; easing.type: Theme.easingExit }
                    NumberAnimation { property: "x"; to: root.exitSign * 40; duration: Theme.motionFast; easing.type: Theme.easingExit }
                }
            }
            displaced: Transition {
                NumberAnimation { properties: "x,y"; duration: Theme.motionBase; easing.type: Theme.easingEnter }
                NumberAnimation { property: "opacity"; to: 1; duration: Theme.motionFast }
                NumberAnimation { property: "scale"; to: 1; duration: Theme.motionFast }
            }

            // Grouped / stacked delegate
            delegate: Item {
                id: row
                required property var modelData
                width: list.width
                implicitHeight: colWrapper.implicitHeight

                readonly property bool isGroup: modelData.count > 1
                readonly property bool expanded: isGroup && root.isGroupExpanded(modelData.appName)

                ColumnLayout {
                    id: colWrapper
                    width: parent.width
                    spacing: 4

                    // ── Case A: Single Notification ──
                    Rectangle {
                        visible: !row.isGroup
                        Layout.fillWidth: true
                        Layout.rightMargin: vbar.visible ? 8 : 0
                        implicitHeight: singleCard.implicitHeight + 24
                        radius: Theme.notchRadiusCard
                        color: singleCard.hovered ? Theme.notchSurfaceElevated : Theme.notchSurface
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                        NotificationCard {
                            id: singleCard
                            anchors.fill: parent
                            anchors.margins: 12
                            variant: "card"
                            notif: row.modelData.latestItem
                            onCloseRequested: NotificationManager.dismiss(row.modelData.latestItem.id)
                        }
                    }

                    // ── Case B: Grouped / Stacked Notifications ──
                    Rectangle {
                        visible: row.isGroup
                        Layout.fillWidth: true
                        Layout.rightMargin: vbar.visible ? 8 : 0
                        implicitHeight: groupCol.implicitHeight + 16
                        radius: Theme.notchRadiusCard
                        color: Theme.notchSurface
                        border.color: Theme.notchBorderSubtle
                        border.width: 1

                        ColumnLayout {
                            id: groupCol
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 8

                            // Group Header Bar
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 28
                                radius: 14
                                color: groupHdrMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6
                                    LayoutMirroring.enabled: I18n.isRTL
                                    LayoutMirroring.childrenInherit: true

                                    NotificationIcon {
                                        size: 16
                                        source: row.modelData.iconSource
                                        Layout.alignment: Qt.AlignVCenter
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        text: I18n.isolate(row.modelData.appName)
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(12)
                                        font.weight: Font.DemiBold
                                        color: Theme.notchText
                                        renderType: Theme.renderType
                                        Layout.alignment: Qt.AlignVCenter
                                    }

                                    // Count Pill
                                    Rectangle {
                                        implicitHeight: 18
                                        implicitWidth: countText.implicitWidth + 12
                                        radius: 9
                                        color: Theme.notchSurfaceActive
                                        border.color: Theme.notchBorderHighlight
                                        border.width: 1
                                        Layout.alignment: Qt.AlignVCenter

                                        Text {
                                            id: countText
                                            anchors.centerIn: parent
                                            text: row.modelData.count
                                            font.family: Theme.typography.fontFamily
                                            font.pixelSize: Theme.fontSize(10)
                                            font.weight: Font.Bold
                                            color: Theme.notchText
                                            renderType: Theme.renderType
                                        }
                                    }

                                    Item { Layout.fillWidth: true }

                                    // Expand / Collapse Chevron
                                    SymbolicIcon {
                                        iconSize: 12
                                        source: row.expanded ? "pan-up-symbolic" : "pan-down-symbolic"
                                        iconColor: Theme.notchTextSecondary
                                        Layout.alignment: Qt.AlignVCenter
                                    }

                                    // Clear Group Button
                                    Rectangle {
                                        implicitWidth: 20
                                        implicitHeight: 20
                                        radius: 10
                                        color: clearGrpMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                                        Layout.alignment: Qt.AlignVCenter
                                        z: 2

                                        SymbolicIcon {
                                            anchors.centerIn: parent
                                            iconSize: 10
                                            source: "window-close-symbolic"
                                            iconColor: Theme.notchTextTertiary
                                        }

                                        MouseArea {
                                            id: clearGrpMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                const items = row.modelData.items || [];
                                                for (let i = 0; i < items.length; i++) {
                                                    NotificationManager.dismiss(items[i].id);
                                                }
                                            }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: groupHdrMa
                                    anchors.fill: parent
                                    z: 1
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleGroup(row.modelData.appName)
                                }
                            }

                            // When collapsed: show latest item + stacked peek bars
                            ColumnLayout {
                                visible: !row.expanded
                                Layout.fillWidth: true
                                spacing: 4

                                NotificationCard {
                                    Layout.fillWidth: true
                                    variant: "card"
                                    notif: row.modelData.latestItem
                                    onCloseRequested: NotificationManager.dismiss(row.modelData.latestItem.id)
                                }

                                // Stacked card depth layers (OLED monochrome card stack visual cue)
                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: parent.width - 20
                                    Layout.preferredHeight: 3
                                    radius: 1.5
                                    color: Theme.notchBorderHighlight
                                    opacity: 0.5
                                }
                                Rectangle {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.preferredWidth: parent.width - 36
                                    Layout.preferredHeight: 2
                                    radius: 1
                                    color: Theme.notchBorder
                                    opacity: 0.3
                                }
                            }

                            // When expanded: show all items in this group
                            ColumnLayout {
                                visible: row.expanded
                                Layout.fillWidth: true
                                spacing: 8

                                Repeater {
                                    model: row.modelData.items
                                    delegate: Rectangle {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: subCard.implicitHeight + 16
                                        radius: Theme.notchRadiusCard - 2
                                        color: subCard.hovered ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated
                                        border.color: Theme.notchBorderSubtle
                                        border.width: 1

                                        NotificationCard {
                                            id: subCard
                                            anchors.fill: parent
                                            anchors.margins: 8
                                            variant: "card"
                                            notif: modelData
                                            onCloseRequested: NotificationManager.dismiss(modelData.id)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

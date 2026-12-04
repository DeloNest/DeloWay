import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../../theme"
import "../../services"
import ".."

// StartupPage — apps that open by themselves when the session starts.
// The list is the user's ~/.config/autostart, which DeloWay runs once per session
// (scripts/deloway-startup.py: Hyprland itself does not read that folder). Each entry
// can be switched off (kept, not run) or removed; "Add" picks any installed app.
ColumnLayout {
    id: root

    property bool live: false
    property int dashGap: 8
    property int listHeight: 380
    spacing: dashGap

    function t(ar, en) { return I18n.isRTL ? ar : en; }
    readonly property string script: ConfigManager.projectDir + "/scripts/deloway-startup.py"

    property var entries: []
    property bool adding: false
    property string query: ""

    Process {
        id: lister
        command: ["python3", root.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.entries = JSON.parse(text) || []; } catch (e) { root.entries = []; }
            }
        }
    }
    function refresh() { lister.running = false; lister.running = true; }
    onLiveChanged: if (live) { root.adding = false; root.refresh(); }

    // Changes run one at a time, then the list is read again.
    Process {
        id: changer
        onRunningChanged: if (!running) root.refresh()
    }
    function change(args) {
        if (changer.running) return;
        changer.command = ["python3", root.script].concat(args);
        changer.running = true;
    }

    readonly property var installed: {
        const have = {};
        for (const e of root.entries) have[e.id.toLowerCase()] = true;
        const q = root.query.trim().toLowerCase();
        return Array.from(DesktopEntries.applications.values)
            .filter(a => a && a.id && !a.noDisplay && !have[(a.id.endsWith(".desktop") ? a.id : a.id + ".desktop").toLowerCase()])
            .filter(a => !q || (a.name || "").toLowerCase().includes(q) || a.id.toLowerCase().includes(q))
            .sort((a, b) => (a.name || "").localeCompare(b.name || ""))
            .slice(0, 60);
    }

    // ── Header line ──────────────────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignLeft
            text: root.adding ? root.t("اختر تطبيقًا يفتح مع بدء الجلسة", "Pick an app to open at login")
                              : root.t("تفتح تلقائيًا عند تسجيل الدخول", "Open by themselves when you log in")
            elide: Text.ElideRight
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(11)
            color: Theme.notchTextSecondary
            renderType: Theme.renderType
        }
        PillButton {
            minHeight: 28
            primary: !root.adding
            iconName: root.adding ? "" : "list-add-symbolic"
            text: root.adding ? root.t("رجوع", "Back") : root.t("إضافة تطبيق", "Add app")
            onClicked: { root.adding = !root.adding; root.query = ""; }
        }
    }

    DashCard {
        Layout.fillWidth: true
        Layout.preferredHeight: root.listHeight
        padding: 6

        Item {
            anchors.fill: parent
            implicitHeight: root.listHeight - 12

            // ── The startup list ──
            ListView {
                id: list
                anchors.fill: parent
                visible: !root.adding
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: root.entries

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property var app: ApplicationManager.resolveAppEntry(modelData.id)
                    width: list.width
                    implicitHeight: 46
                    radius: 10
                    color: rowMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                    MouseArea { id: rowMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 10

                        AppIcon {
                            implicitWidth: 28
                            implicitHeight: 28
                            iconSize: 28
                            source: row.modelData.icon || (row.app ? row.app.icon : "")
                            opacity: row.modelData.enabled ? 1 : 0.45
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                text: row.app ? row.app.name : row.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(12)
                                font.weight: Font.DemiBold
                                color: row.modelData.enabled ? Theme.notchText : Theme.notchTextTertiary
                                renderType: Theme.renderType
                            }
                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                text: row.modelData.enabled ? root.t("يفتح مع بدء الجلسة", "Opens at login") : root.t("متوقف", "Off")
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(10)
                                color: Theme.notchTextTertiary
                                renderType: Theme.renderType
                            }
                        }
                        // Remove (on hover)
                        Rectangle {
                            visible: rowMa.containsMouse || rmMa.containsMouse
                            implicitWidth: 26
                            implicitHeight: 26
                            radius: 13
                            color: rmMa.containsMouse ? Theme.notchSurfaceActive : "transparent"
                            SymbolicIcon {
                                anchors.centerIn: parent
                                iconSize: 14
                                source: "user-trash-symbolic"
                                iconColor: rmMa.containsMouse ? Theme.colors.danger : Theme.notchTextSecondary
                            }
                            MouseArea {
                                id: rmMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.change(["remove", row.modelData.id])
                            }
                        }
                        MonoSwitch {
                            checked: row.modelData.enabled
                            onToggled: root.change(["set", row.modelData.id, row.modelData.enabled ? "off" : "on"])
                        }
                    }
                }
            }

            Column {
                anchors.centerIn: parent
                visible: !root.adding && list.count === 0
                spacing: 8
                SymbolicIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    iconSize: 26
                    source: "system-run-symbolic"
                    iconColor: Theme.notchTextTertiary
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.t("لا توجد تطبيقات تبدأ تلقائيًا", "No apps start by themselves")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    color: Theme.notchTextSecondary
                    renderType: Theme.renderType
                }
            }

            // ── Add: search + installed apps ──
            ColumnLayout {
                anchors.fill: parent
                visible: root.adding
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: 10
                    color: Theme.notchSurfaceElevated
                    border.color: search.activeFocus ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                    border.width: 1
                    TextInput {
                        id: search
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        horizontalAlignment: TextInput.AlignLeft
                        text: root.query
                        onTextEdited: root.query = text
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(12)
                        color: Theme.notchText
                        selectionColor: Theme.selectionOutline
                        clip: true
                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            horizontalAlignment: Text.AlignLeft
                            visible: search.text.length === 0
                            text: root.t("ابحث عن تطبيق…", "Search apps…")
                            font: search.font
                            color: Theme.notchTextTertiary
                        }
                    }
                }

                ListView {
                    id: appList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.installed
                    ScrollBar.vertical: ScrollBar {
                        policy: appList.contentHeight > appList.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        width: 4
                        contentItem: Rectangle { implicitWidth: 4; radius: 2; color: Theme.notchBorderHighlight }
                    }
                    delegate: Rectangle {
                        id: appRow
                        required property var modelData
                        width: appList.width - 8
                        implicitHeight: 40
                        radius: 10
                        color: appMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 10
                            AppIcon { implicitWidth: 24; implicitHeight: 24; iconSize: 24; source: appRow.modelData.icon }
                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                text: appRow.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(12)
                                color: Theme.notchText
                                renderType: Theme.renderType
                            }
                            SymbolicIcon { iconSize: 14; source: "list-add-symbolic"; iconColor: Theme.notchTextSecondary; visible: appMa.containsMouse }
                        }
                        MouseArea {
                            id: appMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const id = appRow.modelData.id.endsWith(".desktop") ? appRow.modelData.id : appRow.modelData.id + ".desktop";
                                root.change(["add", id]);
                                root.adding = false;
                            }
                        }
                    }
                }
            }
        }
    }
}

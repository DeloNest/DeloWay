import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../../theme"
import "../../services"
import ".."

// TasksPage — the Time capsule's task manager.
//   Apps        programs with a window (each with everything it started), CPU · memory
//   Background  the user's other processes, grouped by name
//   Services    running systemd --user services
// End = SIGTERM (the app may save and quit); Force end = SIGKILL; services: Stop / Restart.
// Every action needs a second tap within 3 s. What the session needs to stay alive
// (compositor, shell, audio, D-Bus, portals) is marked and has no end button.
// The feed (scripts/deloway-tasks.py) runs only while this page is open.
ColumnLayout {
    id: root

    property bool live: false
    property int dashGap: 8
    property int listHeight: 380
    spacing: dashGap

    function t(ar, en) { return I18n.isRTL ? ar : en; }

    property int section: 0                    // 0 apps · 1 background · 2 services
    property var apps: []
    property var background: []
    property var services: []
    property bool loaded: false

    Process {
        id: feed
        command: ["python3", ConfigManager.projectDir + "/scripts/deloway-tasks.py"]
        running: root.live
        onRunningChanged: if (!running) root.loaded = false
        stdout: SplitParser {
            onRead: (line) => {
                try {
                    const d = JSON.parse(line);
                    root.apps = d.apps || [];
                    root.background = d.background || [];
                    root.services = d.services || [];
                    root.loaded = true;
                } catch (e) {}
            }
        }
    }

    // Two-tap confirmation: the first tap arms "key:action", the second runs it.
    property string armed: ""
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }
    function ask(key, action, run) {
        const id = key + ":" + action;
        if (root.armed !== id) { root.armed = id; disarm.restart(); return; }
        root.armed = "";
        run();
    }
    function endGroup(g, force) {
        if (!g.pids || g.pids.length === 0) return;
        Quickshell.execDetached(["kill", force ? "-KILL" : "-TERM"].concat(g.pids.map(String)));
    }
    function serviceAction(s, action) {
        Quickshell.execDetached(["systemctl", "--user", action, s.unit]);
    }

    function cpuText(v) { return I18n.digits(Number(v || 0).toFixed(v >= 10 ? 0 : 1)) + "%"; }
    function memText(mb) {
        return mb >= 1024 ? I18n.digits((mb / 1024).toFixed(1)) + " GB" : I18n.digits(Math.round(mb || 0)) + " MB";
    }

    // ── Section switch + totals ──────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Repeater {
            model: [
                { label: root.t("التطبيقات", "Apps"), count: root.apps.length },
                { label: root.t("الخلفية", "Background"), count: root.background.length },
                { label: root.t("الخدمات", "Services"), count: root.services.length }
            ]
            delegate: PillButton {
                required property var modelData
                required property int index
                minHeight: 28
                selected: root.section === index
                text: modelData.label + (root.loaded ? "  " + I18n.digits(modelData.count) : "")
                onClicked: root.section = index
            }
        }
        Item { Layout.fillWidth: true }
        Text {
            text: root.t("المعالج · الذاكرة", "CPU · Memory")
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(10)
            color: Theme.notchTextTertiary
            renderType: Theme.renderType
        }
    }

    // ── List ─────────────────────────────────────────────────────────────
    DashCard {
        Layout.fillWidth: true
        Layout.preferredHeight: root.listHeight
        padding: 6

        Item {
            anchors.fill: parent
            implicitHeight: root.listHeight - 12

            ListView {
                id: list
                anchors.fill: parent
                clip: true
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                model: root.section === 0 ? root.apps : (root.section === 1 ? root.background : root.services)
                ScrollBar.vertical: ScrollBar {
                    policy: list.contentHeight > list.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                    width: 4
                    contentItem: Rectangle { implicitWidth: 4; radius: 2; color: Theme.notchBorderHighlight }
                }

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    readonly property bool isService: root.section === 2
                    readonly property string key: isService ? modelData.unit : modelData.key
                    readonly property bool prot: Boolean(modelData.protected)
                    readonly property var entry: (!isService && modelData.cls) ? ApplicationManager.resolveAppEntry(modelData.cls) : null
                    width: list.width - (list.contentHeight > list.height ? 8 : 0)
                    x: (I18n.isRTL && list.contentHeight > list.height) ? 8 : 0
                    implicitHeight: 44
                    radius: 10
                    color: rowMa.containsMouse ? Theme.notchSurfaceHover : "transparent"

                    MouseArea { id: rowMa; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 10

                        // Icon: the app's own, else a neutral glyph
                        Item {
                            implicitWidth: 26
                            implicitHeight: 26
                            AppIcon {
                                anchors.fill: parent
                                visible: row.entry !== null
                                iconSize: 26
                                source: row.entry ? row.entry.icon : ""
                            }
                            Rectangle {
                                anchors.fill: parent
                                visible: row.entry === null
                                radius: 8
                                color: Theme.notchSurfaceElevated
                                SymbolicIcon {
                                    anchors.centerIn: parent
                                    iconSize: 14
                                    source: row.isService ? "emblem-system-symbolic" : "utilities-terminal-symbolic"
                                    iconColor: Theme.notchTextSecondary
                                }
                            }
                        }

                        // Name + detail
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                text: row.entry ? row.entry.name : row.modelData.name
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(12)
                                font.weight: Font.DemiBold
                                color: Theme.notchText
                                renderType: Theme.renderType
                            }
                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                text: row.isService
                                      ? (row.modelData.description || row.modelData.unit)
                                      : (row.modelData.count > 1 ? root.t(I18n.digits(row.modelData.count) + " عمليات", row.modelData.count + " processes")
                                                                 : root.t("عملية واحدة", "1 process"))
                                        + (row.prot ? root.t("  ·  يحتاجها النظام", "  ·  needed by the session") : "")
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(10)
                                color: Theme.notchTextTertiary
                                renderType: Theme.renderType
                            }
                        }

                        // CPU · memory
                        Text {
                            Layout.preferredWidth: 44
                            horizontalAlignment: Text.AlignRight
                            text: root.cpuText(row.modelData.cpu)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(11)
                            font.weight: row.modelData.cpu >= 5 ? Font.Bold : Font.Normal
                            font.features: { "tnum": 1 }
                            color: row.modelData.cpu >= 1 ? Theme.notchText : Theme.notchTextSecondary
                            renderType: Theme.renderType
                        }
                        Text {
                            Layout.preferredWidth: 58
                            horizontalAlignment: Text.AlignRight
                            text: root.memText(row.modelData.mem)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(11)
                            font.features: { "tnum": 1 }
                            color: Theme.notchTextSecondary
                            renderType: Theme.renderType
                        }

                        // Actions (on hover or while one is armed)
                        // Space kept even while hidden, so the numbers never shift on hover.
                        Row {
                            spacing: 4
                            readonly property bool show: !row.prot && (rowMa.containsMouse || root.armed.indexOf(row.key + ":") === 0
                                                                       || a1.hovered || a2.hovered)
                            opacity: show ? 1 : 0
                            enabled: show
                            Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
                            ActionPill {
                                id: a1
                                readonly property string act: row.isService ? "restart" : "end"
                                armed: root.armed === row.key + ":" + act
                                text: armed ? root.t("تأكيد", "Confirm")
                                            : (row.isService ? root.t("إعادة تشغيل", "Restart") : root.t("إنهاء", "End"))
                                onClicked: root.ask(row.key, act, () => row.isService ? root.serviceAction(row.modelData, "restart")
                                                                                      : root.endGroup(row.modelData, false))
                            }
                            ActionPill {
                                id: a2
                                readonly property string act: row.isService ? "stop" : "kill"
                                danger: true
                                armed: root.armed === row.key + ":" + act
                                text: armed ? root.t("تأكيد", "Confirm")
                                            : (row.isService ? root.t("إيقاف", "Stop") : root.t("إنهاء قسري", "Force"))
                                onClicked: root.ask(row.key, act, () => row.isService ? root.serviceAction(row.modelData, "stop")
                                                                                      : root.endGroup(row.modelData, true))
                            }
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: list.count === 0
                text: root.loaded ? root.t("لا شيء هنا", "Nothing here") : root.t("جارٍ القراءة…", "Reading…")
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(12)
                color: Theme.notchTextTertiary
                renderType: Theme.renderType
            }
        }
    }

    component ActionPill: Rectangle {
        id: ap
        property string text: ""
        property bool danger: false
        property bool armed: false
        readonly property bool hovered: apMa.containsMouse
        signal clicked()
        implicitHeight: 26
        implicitWidth: apText.implicitWidth + 18
        radius: 13
        // Semantic red only as text / outline (CLAUDE.md: never a filled surface).
        color: armed && !danger ? Theme.inverseSurface
                                : (apMa.containsMouse || armed ? Theme.notchSurfaceActive : Theme.notchSurfaceElevated)
        border.color: armed ? (danger ? Theme.colors.danger : "transparent") : Theme.notchBorderSubtle
        border.width: 1
        Text {
            id: apText
            anchors.centerIn: parent
            text: ap.text
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(10)
            font.weight: Font.DemiBold
            color: ap.danger ? Theme.colors.danger : (ap.armed ? Theme.inverseText : Theme.notchText)
            renderType: Theme.renderType
        }
        MouseArea {
            id: apMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ap.clicked()
        }
    }
}

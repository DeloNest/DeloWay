import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../services"

// RecorderPanel — Super+R. Pick what to record and start; Super+R again (or the Notch's
// stop button) stops. The choices are remembered (ConfigManager.recorder).
//   What     area · full screen · a window
//   Sound    none · what you hear (system) · microphone
//   Format   MP4 (H.264, 30/60 fps) · GIF
//   3-second countdown (shown big in the middle, never in the video)
// Enter starts, Esc closes. Files go to Videos/Recordings.
PanelWindow {
    id: root

    required property ShellScreen targetScreen
    screen: targetScreen

    anchors { top: true }
    margins { top: Theme.topBarMarginTop + Theme.topBarCapsuleHeight + 12 }

    implicitWidth: card.implicitWidth + 32
    implicitHeight: card.implicitHeight + 32
    color: "transparent"

    WlrLayershell.namespace: "deloway:recorder"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: ShellState.recorderOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    visible: ShellState.recorderOpen || card.opacity > 0.01

    function t(ar, en) { return I18n.isRTL ? ar : en; }
    readonly property var opts: ConfigManager.recorder || ({})
    function set(key, value) { ConfigManager.setRecorderOption(key, value); }

    function start() {
        ShellState.recorderOpen = false;
        // Let the panel leave the screen before the area picker / first frame.
        startDelay.restart();
    }
    Timer { id: startDelay; interval: 220; onTriggered: ScreenshotManager.startRecording() }

    Item {
        anchors.fill: parent
        focus: ShellState.recorderOpen
        Keys.onEscapePressed: ShellState.recorderOpen = false
        Keys.onReturnPressed: root.start()
        Keys.onEnterPressed: root.start()

        Rectangle {
            id: card
            anchors.centerIn: parent
            implicitWidth: col.implicitWidth + 36
            implicitHeight: col.implicitHeight + 32
            radius: 24
            color: Theme.capsuleFill
            border.color: Theme.capsuleBorder
            border.width: 1

            LayoutMirroring.enabled: I18n.isRTL
            LayoutMirroring.childrenInherit: true

            opacity: ShellState.recorderOpen ? 1 : 0
            scale: ShellState.recorderOpen ? 1 : 0.94
            transform: Translate {
                y: ShellState.recorderOpen ? 0 : -12
                Behavior on y { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
            }
            Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
            Behavior on scale { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }

            ColumnLayout {
                id: col
                anchors.centerIn: parent
                spacing: 14

                // Title
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        implicitWidth: 8
                        implicitHeight: 8
                        radius: 4
                        color: Theme.colors.danger            // the universal "record" dot (status-dot size)
                    }
                    Text {
                        text: root.t("تسجيل الشاشة", "Screen recording")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(15)
                        font.weight: Font.Bold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.t("Super+R للبدء والإيقاف", "Super+R starts and stops")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(10)
                        color: Theme.notchTextTertiary
                        renderType: Theme.renderType
                    }
                }

                // What
                RowLayout {
                    spacing: 8
                    BigChoice { icon: "edit-select-all-symbolic";   label: root.t("منطقة", "Area");          value: "area";   current: root.opts.mode; onPicked: root.set("mode", value) }
                    BigChoice { icon: "video-display-symbolic";     label: root.t("الشاشة كاملة", "Screen"); value: "full";   current: root.opts.mode; onPicked: root.set("mode", value) }
                    BigChoice { icon: "window-restore-symbolic";    label: root.t("نافذة", "Window");        value: "window"; current: root.opts.mode; onPicked: root.set("mode", value) }
                }

                // Sound
                OptionRow {
                    label: root.t("الصوت", "Sound")
                    Seg { text: root.t("بدون", "None");          value: "none";   current: root.opts.audio; onPicked: root.set("audio", value) }
                    Seg { text: root.t("صوت الجهاز", "System");   value: "system"; current: root.opts.audio; onPicked: root.set("audio", value) }
                    Seg { text: root.t("المايك", "Microphone");   value: "mic";    current: root.opts.audio; onPicked: root.set("audio", value) }
                }

                // Format + frame rate
                OptionRow {
                    label: root.t("الصيغة", "Format")
                    Seg { text: "MP4"; value: "mp4"; current: root.opts.format; onPicked: root.set("format", value) }
                    Seg { text: "GIF"; value: "gif"; current: root.opts.format; onPicked: root.set("format", value) }
                    Item { implicitWidth: 10 }
                    Seg { text: I18n.digits(30) + root.t(" إطار", " fps"); value: "30"; current: String(root.opts.fps); enabled: root.opts.format !== "gif"; onPicked: root.set("fps", 30) }
                    Seg { text: I18n.digits(60) + root.t(" إطار", " fps"); value: "60"; current: String(root.opts.fps); enabled: root.opts.format !== "gif"; onPicked: root.set("fps", 60) }
                }

                // Countdown
                OptionRow {
                    label: root.t("عدّ تنازلي", "Countdown")
                    Seg { text: root.t("بدون", "Off");      value: "off"; current: root.opts.countdown ? "on" : "off"; onPicked: root.set("countdown", false) }
                    Seg { text: I18n.digits(3) + root.t(" ثوانٍ", " s"); value: "on";  current: root.opts.countdown ? "on" : "off"; onPicked: root.set("countdown", true) }
                }

                // Actions
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Item { Layout.fillWidth: true }
                    ActionButton { text: root.t("إلغاء", "Cancel"); onClicked: ShellState.recorderOpen = false }
                    ActionButton {
                        primary: true
                        text: root.t("ابدأ التسجيل", "Start recording")
                        onClicked: root.start()
                    }
                }
            }
        }
    }

    // ── Building blocks ──────────────────────────────────────────────────
    component BigChoice: Rectangle {
        id: bc
        property string icon: ""
        property string label: ""
        property string value: ""
        property string current: ""
        readonly property bool active: current === value
        signal picked()
        implicitWidth: 112
        implicitHeight: 74
        radius: 16
        color: active ? Theme.qsTileActive : (bcMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface)
        border.color: active ? "transparent" : Theme.notchBorderSubtle
        border.width: 1
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Column {
            anchors.centerIn: parent
            spacing: 6
            SymbolicIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                iconSize: 22
                source: bc.icon
                iconColor: bc.active ? Theme.qsTileIconActive : Theme.notchText
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: bc.label
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(12)
                font.weight: Font.DemiBold
                color: bc.active ? Theme.qsTileIconActive : Theme.notchText
                renderType: Theme.renderType
            }
        }
        MouseArea { id: bcMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: bc.picked() }
    }

    component OptionRow: RowLayout {
        property string label: ""
        default property alias items: segs.data
        Layout.fillWidth: true
        spacing: 12
        Text {
            Layout.preferredWidth: 70
            horizontalAlignment: Text.AlignLeft
            text: parent.label
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(12)
            color: Theme.notchTextSecondary
            renderType: Theme.renderType
        }
        Row { id: segs; spacing: 4 }
        Item { Layout.fillWidth: true }
    }

    component Seg: Rectangle {
        id: sg
        property string text: ""
        property string value: ""
        property string current: ""
        readonly property bool active: current === value
        signal picked()
        implicitWidth: sgText.implicitWidth + 22
        implicitHeight: 30
        radius: 15
        opacity: enabled ? 1 : 0.4
        color: active ? Theme.qsTileActive : (sgMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated)
        border.color: active ? "transparent" : Theme.notchBorderSubtle
        border.width: 1
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Text {
            id: sgText
            anchors.centerIn: parent
            text: sg.text
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(11)
            font.weight: sg.active ? Font.Bold : Font.Medium
            color: sg.active ? Theme.qsTileIconActive : Theme.notchText
            renderType: Theme.renderType
        }
        MouseArea { id: sgMa; anchors.fill: parent; hoverEnabled: true; enabled: sg.enabled; cursorShape: Qt.PointingHandCursor; onClicked: sg.picked() }
    }

    component ActionButton: Rectangle {
        id: ab
        property string text: ""
        property bool primary: false
        signal clicked()
        implicitWidth: abRow.implicitWidth + 28
        implicitHeight: 36
        radius: 18
        color: primary ? (abMa.pressed ? Theme.primaryHover : Theme.inverseSurface)
                       : (abMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated)
        border.color: primary ? "transparent" : Theme.notchBorderSubtle
        border.width: 1
        Row {
            id: abRow
            anchors.centerIn: parent
            spacing: 8
            Rectangle {
                visible: ab.primary
                anchors.verticalCenter: parent.verticalCenter
                width: 8; height: 8; radius: 4
                color: Theme.colors.danger
            }
            Text {
                text: ab.text
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(12)
                font.weight: Font.DemiBold
                color: ab.primary ? Theme.inverseText : Theme.notchText
                renderType: Theme.renderType
            }
        }
        MouseArea { id: abMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ab.clicked() }
    }
}

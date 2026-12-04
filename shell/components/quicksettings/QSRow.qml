import QtQuick
import QtQuick.Layouts
import "../../theme"
import "../../services"
import ".."

// QSRow — list row for networks / devices / outputs / power actions.
//   [icon] Title              [trailing] [✓]
//          subtitle
// `selected` = current connection / default device (soft fill + check mark);
// `busy` = connecting (breathing icon). Expansion content (e.g. password field) can be
// placed in `extra`, which animates open under the row.
Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property string iconName: ""
    property string trailingIcon: ""
    property string trailingText: ""
    property bool selected: false
    property bool busy: false
    property bool danger: false          // destructive action → 6px red dot only
    property alias extra: extraHolder.data
    property bool expanded: false

    signal clicked()

    // One icon family for every list: theme names map to the Quick Settings set.
    function glyph(n) {
        const s = (n || "").toLowerCase();
        if (s.startsWith("qs-")) return n;
        if (s.includes("wired") || s.includes("ethernet")) return "qs-wired";
        if (s.includes("wireless") || s.includes("wifi")) return "qs-wifi";
        if (s.includes("bluetooth")) return "qs-bluetooth";
        if (s.includes("headset") || s.includes("headphone")) return "qs-headphones";
        if (s.includes("display") || s.includes("monitor") || s.includes("hdmi") || s.includes("tv")) return "qs-monitor";
        if (s.includes("microphone") || s.includes("audio-input")) return "qs-mic";
        if (s.includes("volume") || s.includes("speaker") || s.includes("audio")) return "qs-speaker-high";
        if (s.includes("lock")) return "qs-lock";
        if (s.includes("suspend") || s.includes("sleep")) return "qs-moon";
        if (s.includes("log-out") || s.includes("logout")) return "qs-logout";
        if (s.includes("reboot") || s.includes("restart")) return "qs-restart";
        if (s.includes("shutdown")) return "qs-power";
        if (s.includes("power-saver")) return "qs-leaf";
        if (s.includes("performance")) return "qs-bolt";
        if (s.includes("balanced")) return "qs-gauge";
        return n;
    }

    readonly property real rowBaseHeight: Math.max(52, qsTextCol.implicitHeight + 16)
    implicitHeight: root.rowBaseHeight + (root.expanded ? extraHolder.childrenRect.height + 8 : 0)
    Behavior on implicitHeight { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
    radius: Theme.notchRadiusCard
    clip: true
    color: ma.containsMouse || root.expanded ? Theme.qsTileBackgroundHover
           : (root.selected ? Theme.qsTileBackground : "transparent")
    Behavior on color { ColorAnimation { duration: Theme.motionFast } }

    LayoutMirroring.enabled: I18n.isRTL
    LayoutMirroring.childrenInherit: true

    MouseArea {
        id: ma
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.rowBaseHeight
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    RowLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.rowBaseHeight
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 14

        Item {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 20
            implicitHeight: 20
            SymbolicIcon {
                anchors.centerIn: parent
                iconSize: 18
                source: root.glyph(root.iconName)
                iconColor: root.selected ? Theme.notchText : Theme.notchTextSecondary
                SequentialAnimation on opacity {
                    running: root.busy
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) parent.opacity = 1
                    NumberAnimation { to: 0.25; duration: 500; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutSine }
                }
            }
        }

        ColumnLayout {
            id: qsTextCol
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Theme.fontScale > 1.0 ? 1 : 0
            Text {
                Layout.fillWidth: true
                text: NotificationManager.bidi(root.title)
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
                maximumLineCount: 1
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(12)
                font.weight: root.selected ? Font.DemiBold : Font.Medium
                color: Theme.notchText
                renderType: Theme.renderType
            }
            Text {
                Layout.fillWidth: true
                visible: text.length > 0
                text: NotificationManager.bidi(root.subtitle)
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
                maximumLineCount: 1
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(11)
                color: Theme.notchTextSecondary
                renderType: Theme.renderType
            }
        }

        Text {
            visible: text.length > 0
            text: root.trailingText
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(10)
            color: Theme.notchTextTertiary
            renderType: Theme.renderType
        }
        SymbolicIcon {
            visible: root.trailingIcon.length > 0
            iconSize: Theme.iconSm
            source: root.glyph(root.trailingIcon)
            iconColor: Theme.notchTextTertiary
        }
        SymbolicIcon {
            visible: root.selected
            iconSize: 16
            source: "object-select-symbolic"
            iconColor: Theme.notchText
        }
    }

    Item {
        id: extraHolder
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: root.rowBaseHeight
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        opacity: root.expanded ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Theme.motionBase } }
    }
}

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../services"

// DeloWay clipboard (Super+V), in the spirit of the Windows 11 clipboard: one narrow
// panel, one list of cards, click to paste. Pinned clips come first and survive
// "Clear all". Keyboard: ↑/↓ select, Enter paste, Delete remove, Esc close.
PanelWindow {
    id: root

    required property ShellScreen targetScreen
    screen: targetScreen

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "deloway:clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: ShellState.clipboardOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    visible: ShellState.clipboardOpen || card.opacity > 0.005

    property int selectedIndex: 0
    property bool confirmingClear: false

    // Pinned first, then history without the clips already shown as pinned.
    readonly property var entries: {
        const history = ClipboardService.items || [];
        const pinned = ClipboardService.pinnedItems || [];
        const rest = history.filter(h => !ClipboardService.isPinned(h));
        return pinned.concat(rest);
    }

    function paste(item) {
        if (!item) return;
        ShellState.closeClipboard();
        ClipboardService.pasteItem(item);
    }

    function remove(item) {
        if (!item) return;
        if (ClipboardService.isPinned(item)) ClipboardService.unpinItem(item);
        ClipboardService.deleteItem(item);
        root.selectedIndex = Math.max(0, Math.min(root.selectedIndex, root.entries.length - 2));
    }

    function move(step) {
        const n = root.entries.length;
        if (n === 0) return;
        root.selectedIndex = Math.max(0, Math.min(n - 1, root.selectedIndex + step));
        list.positionViewAtIndex(root.selectedIndex, ListView.Contain);
    }

    Connections {
        target: ShellState
        function onClipboardOpenChanged() {
            if (!ShellState.clipboardOpen) return;
            ClipboardService.refresh();
            root.selectedIndex = 0;
            root.confirmingClear = false;
            list.positionViewAtBeginning();
            keys.forceActiveFocus();
        }
    }

    Timer {
        id: clearConfirmTimer
        interval: 3000
        onTriggered: root.confirmingClear = false
    }

    // Click outside closes.
    MouseArea {
        anchors.fill: parent
        onClicked: ShellState.closeClipboard()
    }

    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) ShellState.closeClipboard();
            else if (event.key === Qt.Key_Down) root.move(1);
            else if (event.key === Qt.Key_Up) root.move(-1);
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.paste(root.entries[root.selectedIndex]);
            else if (event.key === Qt.Key_Delete) root.remove(root.entries[root.selectedIndex]);
            else return;
            event.accepted = true;
        }
    }

    Rectangle {
        id: card

        readonly property bool isOpen: ShellState.clipboardOpen
        readonly property int maxListHeight: Math.min(480, root.height * 0.6)

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 96                    // above the dock
        width: Math.min(380, root.width - 32)
        height: header.height + listArea.height + 16
        radius: Theme.notchRadiusWindow
        color: Theme.capsuleFill
        border.color: Theme.capsuleBorder
        border.width: 1
        clip: true

        opacity: isOpen ? 1 : 0
        transform: Translate { y: card.isOpen ? 0 : 12 }
        Behavior on opacity { NumberAnimation { duration: card.isOpen ? 150 : 110; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        LayoutMirroring.enabled: I18n.isRTL
        LayoutMirroring.childrenInherit: true

        MouseArea { anchors.fill: parent }          // clicks inside do not close

        // ── Header: title + Clear all ─────────────────────────────────────
        RowLayout {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 16
            height: 32

            Text {
                Layout.fillWidth: true
                text: I18n.tr("clip_title")
                horizontalAlignment: Text.AlignLeft
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(15)
                font.weight: Font.DemiBold
                color: Theme.notchText
                renderType: Theme.renderType
            }

            Rectangle {
                visible: root.entries.length > 0
                implicitWidth: clearText.implicitWidth + 20
                implicitHeight: 28
                radius: 14
                color: root.confirmingClear ? Theme.inverseSurface
                     : (clearMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated)
                Text {
                    id: clearText
                    anchors.centerIn: parent
                    text: I18n.tr(root.confirmingClear ? "clip_clear_confirm" : "clip_clear_all")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    color: root.confirmingClear ? Theme.inverseText : Theme.notchText
                    renderType: Theme.renderType
                }
                MouseArea {
                    id: clearMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!root.confirmingClear) {
                            root.confirmingClear = true;
                            clearConfirmTimer.restart();
                            return;
                        }
                        root.confirmingClear = false;
                        ClipboardService.wipeHistory(true);   // pinned clips stay
                        root.selectedIndex = 0;
                    }
                }
            }
        }

        // ── List / empty state ────────────────────────────────────────────
        Item {
            id: listArea
            anchors.top: header.bottom
            anchors.topMargin: 8
            anchors.left: parent.left
            anchors.right: parent.right
            height: root.entries.length > 0 ? Math.min(list.contentHeight + 8, card.maxListHeight) : 120

            Column {
                anchors.centerIn: parent
                spacing: 4
                visible: root.entries.length === 0
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: ClipboardService.isAvailable ? I18n.tr("clip_empty") : I18n.tr("clip_unavailable")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(13)
                    color: Theme.notchText
                    renderType: Theme.renderType
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: ClipboardService.isAvailable
                    text: I18n.tr("clip_empty_hint")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    color: Theme.notchTextSecondary
                    renderType: Theme.renderType
                }
            }

            ListView {
                id: list
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.bottomMargin: 8
                spacing: 6
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.entries
                currentIndex: root.selectedIndex

                delegate: Rectangle {
                    id: clip
                    required property var modelData
                    required property int index
                    readonly property bool selected: index === root.selectedIndex
                    readonly property bool pinned: ClipboardService.pinnedItems.length >= 0 && ClipboardService.isPinned(modelData)   // re-evaluates on pin changes
                    readonly property bool isImage: modelData.kind === "image"
                    readonly property bool isColor: modelData.kind === "color"

                    width: ListView.view.width
                    height: Math.max(52, content.implicitHeight + 24)
                    radius: Theme.radiusMedium
                    color: selected ? Theme.notchSurfaceActive
                         : (clipMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated)
                    border.color: selected ? Theme.capsuleBorder : "transparent"
                    border.width: 1

                    MouseArea {
                        id: clipMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: root.selectedIndex = clip.index
                        onClicked: root.paste(clip.modelData)
                    }

                    // Content: image, colour, or text (3 lines max)
                    Item {
                        id: content
                        anchors.left: parent.left
                        anchors.right: actions.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        implicitHeight: clip.isImage ? thumb.height : (clip.isColor ? 24 : label.implicitHeight)

                        Image {
                            id: thumb
                            visible: clip.isImage
                            anchors.left: parent.left
                            width: Math.min(parent.width, 220)
                            height: clip.isImage ? Math.min(120, width * (clip.modelData.height || 1) / Math.max(1, clip.modelData.width || 1)) : 0
                            source: clip.isImage ? (clip.modelData.thumb || "") : ""
                            fillMode: Image.PreserveAspectFit
                            horizontalAlignment: Image.AlignLeft
                            asynchronous: true
                            sourceSize.width: 440
                        }

                        Row {
                            visible: clip.isColor
                            spacing: 8
                            anchors.verticalCenter: parent.verticalCenter
                            Rectangle {
                                width: 18; height: 18; radius: 5
                                anchors.verticalCenter: parent.verticalCenter
                                color: clip.isColor ? clip.modelData.text.trim() : "transparent"   // the copied colour itself
                                border.color: Theme.hairline
                            }
                            Text {
                                textFormat: Text.PlainText
                                anchors.verticalCenter: parent.verticalCenter
                                text: clip.isColor ? clip.modelData.text.trim() : ""
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(13)
                                color: Theme.notchText
                                renderType: Theme.renderType
                            }
                        }

                        Text {
                            id: label
                            visible: !clip.isImage && !clip.isColor
                            width: parent.width
                            text: NotificationManager.bidi(String(clip.modelData.text || "").replace(/\s+$/, ""))
                            wrapMode: Text.Wrap
                            lineHeight: Theme.multilineHeight
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            // No explicit alignment, no mirroring: each clip follows its own
                            // text direction (English left, Arabic right), as in Windows.
                            LayoutMirroring.enabled: false
                            textFormat: Text.PlainText
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(13)
                            color: Theme.notchText
                            renderType: Theme.renderType
                        }
                    }

                    // Pin + delete: shown on hover/selection; the pin stays when pinned.
                    Row {
                        id: actions
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 6
                        anchors.topMargin: 6
                        spacing: 2

                        Repeater {
                            model: [
                                { icon: clip.pinned ? "starred-symbolic" : "non-starred-symbolic",
                                  tip: I18n.tr(clip.pinned ? "clip_unpin" : "clip_pin"),
                                  show: clip.pinned || clip.selected || clipMa.containsMouse, act: "pin" },
                                { icon: "user-trash-symbolic", tip: I18n.tr("clip_delete"),
                                  show: clip.selected || clipMa.containsMouse, act: "delete" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: 28; height: 28; radius: 8
                                opacity: modelData.show ? 1 : 0
                                color: btnMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                                SymbolicIcon {
                                    anchors.centerIn: parent
                                    iconSize: 14
                                    source: modelData.icon
                                    iconColor: Theme.notchText
                                }
                                MouseArea {
                                    id: btnMa
                                    anchors.fill: parent
                                    enabled: parent.modelData.show
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    Accessible.name: parent.modelData.tip
                                    onClicked: parent.modelData.act === "pin" ? ClipboardService.togglePin(clip.modelData)
                                                                             : root.remove(clip.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

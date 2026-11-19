import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../theme"
import "../services"

// FolderContextMenu: right-click popup for category cards in the App Drawer.
PopupWindow {
    id: root

    property var hostWindow: null
    signal actionTriggered(string action, var folder)

    property var folder: null
    property bool _cardVisible: false
    property int _ax: 0
    property int _ay: 0

    color: "transparent"
    visible: false
    grabFocus: true

    HyprlandFocusGrab {
        windows: [ root ]
        active: root.visible
        onCleared: root.hide()
    }

    anchor {
        window: root.hostWindow
        rect.x: root._ax
        rect.y: root._ay
        rect.width: 1
        rect.height: 1
        edges: Edges.Bottom | (I18n.isRTL ? Edges.Left : Edges.Right)
        gravity: Edges.Bottom | (I18n.isRTL ? Edges.Left : Edges.Right)
        adjustment: PopupAdjustment.Slide | PopupAdjustment.Flip
    }

    readonly property int pad: 2
    implicitWidth: menuCard.width + pad * 2
    implicitHeight: menuCard.height + pad * 2

    function openAt(folderGroup, x, y) {
        folder = folderGroup;
        _ax = Math.round(x);
        _ay = Math.round(y);
        anchor.updateAnchor();
        visible = true;
        _cardVisible = true;
    }

    function hide() {
        _cardVisible = false;
        visible = false;
        folder = null;
    }

    onVisibleChanged: {
        if (!visible) {
            _cardVisible = false;
            folder = null;
        }
    }

    Rectangle {
        id: menuCard
        width: Math.round(204 * Math.max(1.0, Theme.fontScale))
        height: menuCol.implicitHeight + 10
        x: root.pad
        y: root.pad
        radius: Theme.radiusLarge
        color: Theme.capsuleFill
        border.color: Theme.capsuleBorder
        border.width: 1
        Behavior on color { ColorAnimation { duration: Theme.motionThemeFade; easing.type: Theme.easingTheme } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionThemeFade; easing.type: Theme.easingTheme } }

        LayoutMirroring.enabled: I18n.isRTL
        LayoutMirroring.childrenInherit: true

        opacity: root._cardVisible ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

        ColumnLayout {
            id: menuCol
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 5
            spacing: 0

            // Header: Folder icon + name
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                spacing: 8

                SymbolicIcon {
                    source: (root.folder && root.folder.icon) ? root.folder.icon : "folder-symbolic"
                    iconSize: 16
                    iconColor: Theme.notchText
                    Layout.alignment: Qt.AlignVCenter
                }

                Text {
                    Layout.fillWidth: true
                    text: root.folder ? (root.folder.name || FolderManager.folderNameOf(root.folder.id)) : ""
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(13)
                    font.weight: Font.DemiBold
                    color: Theme.notchText
                    elide: Text.ElideRight
                    renderType: Theme.renderType
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                Layout.bottomMargin: 4
                Layout.preferredHeight: 1
                color: Theme.notchBorderSubtle
            }

            // Action: Rename folder
            MenuItem {
                icon: "document-edit-symbolic"
                label: I18n.tr("folder_rename")
                onClicked: {
                    const f = root.folder;
                    root.hide();
                    root.actionTriggered("rename", f);
                }
            }

            // Action: Delete folder (only if custom)
            MenuItem {
                visible: root.folder ? FolderManager.canDelete(root.folder.id) : false
                icon: "user-trash-symbolic"
                label: I18n.tr("folder_delete")
                onClicked: {
                    const f = root.folder;
                    root.hide();
                    root.actionTriggered("delete", f);
                }
            }

            // Separator if reset available
            Rectangle {
                visible: FolderManager.hasCustomizations
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                Layout.preferredHeight: 1
                color: Theme.notchBorderSubtle
            }

            // Action: Reset all folders
            MenuItem {
                visible: FolderManager.hasCustomizations
                icon: "edit-undo-symbolic"
                label: I18n.tr("folder_reset_all")
                onClicked: {
                    root.hide();
                    root.actionTriggered("reset", null);
                }
            }
        }
    }

    component MenuItem: Rectangle {
        id: mi
        property string icon: ""
        property string label: ""
        signal clicked()

        Layout.fillWidth: true
        Layout.preferredHeight: 32
        radius: Theme.radiusSmall
        color: miMa.pressed ? Theme.notchSurfaceActive
             : miMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            SymbolicIcon {
                source: mi.icon
                iconSize: 16
                iconColor: miMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                Layout.alignment: Qt.AlignVCenter
            }

            Text {
                Layout.fillWidth: true
                text: mi.label
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(13)
                color: miMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                elide: Text.ElideRight
                renderType: Theme.renderType
            }
        }

        MouseArea {
            id: miMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mi.clicked()
        }
    }
}

import QtQuick
import "../theme"
import "../services"

// DeloWay folder icon, drawn from the active theme's folder colours (neutral greys on the
// built-in themes, the palette's own tones on the colour themes), sharp at any size and
// matching the theme instead of a fixed yellow picture. Special folders carry a small
// symbol on the front (home, trash, downloads, videos, projects…).
//
//   FolderIcon { size: 48; iconName: "user-home" }   // iconName = the desktop item's icon
Item {
    id: root

    property real size: 48
    property string iconName: "folder"

    implicitWidth: size
    implicitHeight: size

    // The back panel is always a shade darker than the front, so the folder has depth in
    // every theme (on the colour themes both folder tokens can be the same tone).
    readonly property color backColor: Qt.darker(frontColor, Theme.isDark ? 1.25 : 1.35)
    readonly property color frontColor: Theme.colors.folderBase
    readonly property color edgeColor: Theme.colors.folderHighlight
    // The symbol needs contrast with the front panel: dark on the light folders of dark
    // themes, light on the dark folders of light themes.
    readonly property color emblemColor: Theme.isDark ? Theme.colors.background : Theme.pureSurface

    readonly property string emblem: {
        const n = String(root.iconName || "").toLowerCase();
        if (n.indexOf("home") >= 0) return "user-home-symbolic";
        if (n.indexOf("trash") >= 0) return "user-trash-symbolic";
        if (n.indexOf("download") >= 0) return "folder-download-symbolic";
        if (n.indexOf("video") >= 0 || n === "media") return "folder-videos-symbolic";
        if (n.indexOf("music") >= 0) return "folder-music-symbolic";
        if (n.indexOf("picture") >= 0 || n.indexOf("photo") >= 0) return "folder-pictures-symbolic";
        if (n.indexOf("document") >= 0 || n === "work") return "folder-documents-symbolic";
        if (n.indexOf("develop") >= 0 || n.indexOf("project") >= 0) return "utilities-terminal-symbolic";
        return "";
    }

    readonly property real r: Math.max(2, Math.round(size * 0.1))

    // Back panel with its tab.
    Rectangle {
        x: Math.round(root.size * 0.06)
        y: Math.round(root.size * 0.1)
        width: Math.round(root.size * 0.4)
        height: Math.round(root.size * 0.2)
        radius: root.r
        color: root.backColor
    }
    Rectangle {
        y: Math.round(root.size * 0.18)
        width: Math.round(root.size)
        height: Math.round(root.size * 0.72)
        radius: root.r
        color: root.backColor
    }

    // Front panel, with a 1 px highlight along its top edge.
    Rectangle {
        id: front
        y: Math.round(root.size * 0.3)
        width: Math.round(root.size)
        height: Math.round(root.size * 0.6)
        radius: root.r
        color: root.frontColor

        Rectangle {
            x: root.r
            width: parent.width - root.r * 2
            height: 1
            color: root.edgeColor
        }

        SymbolicIcon {
            anchors.centerIn: parent
            visible: root.emblem.length > 0
            iconSize: Math.round(root.size * 0.34)
            source: root.emblem
            iconColor: root.emblemColor
        }
    }
}

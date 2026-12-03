import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../theme"
import "../services"
import "."

// Centre capsule → Appearance: themes and wallpapers as two simple grids.
// One click (or Enter) applies; the applied item carries a check, the keyboard/hover
// item an outline. No per-card scaling or fading: everything stays sharp and instant.
// Keys: arrows move (RTL-aware), Enter applies, Tab switches grid, typing filters themes.
Item {
    id: root

    LayoutMirroring.enabled: I18n.isRTL
    LayoutMirroring.childrenInherit: true

    property string subView: ShellState.appearanceSubView || "wallpapers"   // "wallpapers" | "themes"
    readonly property bool isTabActive: ShellState.smartNotchExpanded && ShellState.smartNotchTab === 3
    readonly property bool onThemes: subView === "themes"

    // Grid geometry: the Notch is sized from requiredWidth/requiredHeight.
    readonly property int gridRows: 2
    readonly property int themeCellW: 118
    readonly property int themeCellH: 100
    readonly property int wallCellW: 150
    readonly property int wallCellH: 98
    readonly property int gridHeight: Math.max(themeCellH, wallCellH) * gridRows
    readonly property real requiredWidth: Theme.notchExpandedWidth - 40
    readonly property real requiredHeight: Math.ceil(headerRow.height + 10 + gridHeight + 10 + footerRow.height + 10)

    // Themes the user can pick, narrowed by what was typed (Arabic or English names).
    property string themeFilter: ""
    readonly property var themeIds: ThemeRegistry.ids.filter(id => ThemeRegistry.matches(id, root.themeFilter))

    property int thumbnailGenVersion: 0

    focus: isTabActive
    onIsTabActiveChanged: {
        themeFilter = "";
        if (isTabActive) {
            forceActiveFocus();
            if (wallpaperModel.count === 0) listProc.running = true;
            syncSelection();
        }
    }
    onSubViewChanged: {
        themeFilter = "";
        syncSelection();
    }
    onThemeIdsChanged: if (onThemes) Qt.callLater(syncSelection)

    Connections {
        target: ShellState
        function onAppearanceSubViewChanged() { root.subView = ShellState.appearanceSubView; }
        function onAppearanceNextRequested() { root.move(1); }
        function onAppearancePrevRequested() { root.move(-1); }
        function onAppearanceApplyRequested() { root.applyCurrent(); }
        function onAppearanceToggleViewRequested() { root.toggleSubView(); }
    }
    Connections {
        target: Theme
        function onThemeNameChanged() { if (root.onThemes) root.syncSelection(); }
    }
    // A new wallpaper folder (Settings) lists again next time the page is shown.
    Connections {
        target: ConfigManager
        function onWallpaperFolderChanged() { wallpaperModel.clear(); if (root.isTabActive) listProc.running = true; }
    }

    // ── Selection & actions ─────────────────────────────────────────────────
    readonly property var activeGrid: onThemes ? themeGrid : wallGrid

    function setSubView(v) {
        subView = v;
        ShellState.appearanceSubView = v;
    }
    function toggleSubView() { setSubView(onThemes ? "wallpapers" : "themes"); }

    // Put the selection on the applied item.
    function syncSelection() {
        if (onThemes) {
            let i = root.themeIds.indexOf(Theme.themeName);
            themeGrid.currentIndex = i >= 0 ? i : (root.themeIds.length ? 0 : -1);
            themeGrid.positionViewAtIndex(Math.max(0, themeGrid.currentIndex), GridView.Contain);
        } else {
            for (let i = 0; i < wallpaperModel.count; i++) {
                if (root.isAppliedWallpaper(wallpaperModel.get(i).path)) {
                    wallGrid.currentIndex = i;
                    wallGrid.positionViewAtIndex(i, GridView.Contain);
                    return;
                }
            }
        }
    }

    // Step through the grid; "next" follows the reading direction.
    function move(step) {
        const g = activeGrid;
        if (!g.count) return;
        const next = Math.max(0, Math.min(g.count - 1, (g.currentIndex < 0 ? 0 : g.currentIndex + step)));
        g.currentIndex = next;
        g.positionViewAtIndex(next, GridView.Contain);
    }

    function applyCurrent() {
        if (onThemes) {
            const id = root.themeIds[themeGrid.currentIndex];
            if (id) ConfigManager.setTheme(id);
        } else if (wallGrid.currentIndex >= 0 && wallGrid.currentIndex < wallpaperModel.count) {
            const path = wallpaperModel.get(wallGrid.currentIndex).path;
            if (path) ConfigManager.setWallpaper(path);
        }
    }

    function isAppliedWallpaper(path) {
        const cur = ConfigManager.wallpaper;
        return !!cur && !!path && (cur === path || cur === ConfigManager.fileUrl(path));
    }

    // ── Keyboard ────────────────────────────────────────────────────────────
    Keys.onPressed: (event) => {
        const k = event.key;
        const cols = Math.max(1, Math.floor(activeGrid.width / activeGrid.cellWidth));
        if (k === Qt.Key_Tab || k === Qt.Key_Backtab) { toggleSubView(); }
        else if (k === Qt.Key_Left) { move(I18n.isRTL ? 1 : -1); }
        else if (k === Qt.Key_Right) { move(I18n.isRTL ? -1 : 1); }
        else if (k === Qt.Key_Down) { move(cols); }
        else if (k === Qt.Key_Up) { move(-cols); }
        else if (k === Qt.Key_Return || k === Qt.Key_Enter) { applyCurrent(); }
        else if (k === Qt.Key_Escape) {
            if (themeFilter.length > 0) themeFilter = "";
            else ShellState.closeSmartNotch();
        }
        else if (onThemes && k === Qt.Key_Backspace && themeFilter.length > 0) { themeFilter = themeFilter.slice(0, -1); }
        else if (onThemes && event.text && event.text.length === 1 && event.text >= " "
                 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            themeFilter += event.text;
        }
        else return;
        event.accepted = true;
    }

    // ── Wallpapers: list + background thumbnails (unchanged pipeline) ───────
    ListModel { id: wallpaperModel }

    Process {
        id: listProc
        command: ["setpriv", "--pdeathsig", "TERM", "python3",
                  ConfigManager.projectDir + "/scripts/deloway-wallpaper-cache.py", "--list",
                  "--folder", ConfigManager.wallpaperFolder, "--current", ConfigManager.wallpaper]
        stdout: SplitParser {
            onRead: data => {
                try {
                    const parsed = JSON.parse(data.trim());
                    if (Array.isArray(parsed) && parsed.length > 0) root.populateWallpapers(parsed);
                } catch (e) {
                    console.warn("[Appearance] Cannot read the wallpaper list: " + e);
                }
            }
        }
    }

    Process {
        id: batchThumbProc
        onExited: root.thumbnailGenVersion++
    }

    function populateWallpapers(items) {
        wallpaperModel.clear();
        const missing = [];
        for (const it of items) {
            wallpaperModel.append({
                "name": it.name || "", "name_ar": it.name_ar || "", "path": it.path || "",
                "filename": it.filename || "", "thumb": it.thumb || "", "thumbExists": !!it.thumbExists
            });
            if (!it.thumbExists && it.path) missing.push(it.path);
        }
        if (!onThemes) syncSelection();
        if (missing.length > 0) {
            batchThumbProc.command = ["setpriv", "--pdeathsig", "TERM", "python3",
                                      ConfigManager.projectDir + "/scripts/deloway-wallpaper-cache.py", "--batch"].concat(missing);
            batchThumbProc.running = true;
        }
    }

    // ── Header: segmented switch (Themes | Wallpapers) and, while typing, the filter ──
    Item {
        id: headerRow
        anchors.top: parent.top
        anchors.topMargin: 4
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        height: 32

        Rectangle {
            id: segment
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            height: 30
            width: segRow.implicitWidth + 6
            radius: height / 2
            color: Theme.notchSurface
            border.color: Theme.notchBorderSubtle
            border.width: 1

            Row {
                id: segRow
                anchors.centerIn: parent
                spacing: 2
                Repeater {
                    model: [{ "id": "themes", "label": I18n.tr("themes_title") },
                            { "id": "wallpapers", "label": I18n.tr("wallpapers_title") }]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool on: root.subView === modelData.id
                        width: segLabel.implicitWidth + 24
                        height: 24
                        radius: 12
                        color: on ? Theme.inverseSurface : (segMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                        Text {
                            id: segLabel
                            anchors.centerIn: parent
                            text: modelData.label
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: parent.on ? Font.DemiBold : Font.Normal
                            renderType: Theme.renderType
                            color: parent.on ? Theme.inverseText : Theme.notchTextSecondary
                        }
                        MouseArea {
                            id: segMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.setSubView(parent.modelData.id)
                        }
                    }
                }
            }
        }

        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.onThemes && root.themeFilter.length > 0
            text: I18n.tr("theme_filter_hint") + ": " + root.themeFilter
            textFormat: Text.PlainText
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(12)
            renderType: Theme.renderType
            color: Theme.notchText
        }
    }

    // ── Themes grid ─────────────────────────────────────────────────────────
    GridView {
        id: themeGrid
        anchors.top: headerRow.bottom
        anchors.topMargin: 10
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - 32, Math.max(1, root.themeIds.length) * cellWidth)
        height: root.gridHeight
        visible: root.onThemes
        cellWidth: root.themeCellW
        cellHeight: root.themeCellH
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        keyNavigationEnabled: false
        highlightFollowsCurrentItem: false
        currentIndex: -1
        model: root.themeIds

        delegate: Item {
            id: themeCell
            required property string modelData
            required property int index
            readonly property var pv: ThemeRegistry.preview(modelData)
            readonly property bool applied: Theme.themeName === modelData
            readonly property bool lit: GridView.isCurrentItem || cellMa.containsMouse
            width: themeGrid.cellWidth
            height: themeGrid.cellHeight

            // Preview: the theme's background, a card on it, its text and its accent dot.
            Rectangle {
                id: themeSwatch
                anchors.horizontalCenter: parent.horizontalCenter
                y: 4
                width: parent.width - 12
                height: 62
                radius: Theme.notchRadiusCard
                color: themeCell.pv.base
                border.width: themeCell.lit || themeCell.applied ? 2 : 1
                border.color: themeCell.lit ? Theme.focusRing
                              : (themeCell.applied ? Theme.notchBorderHighlight : Theme.notchBorder)

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 28
                    height: 30
                    radius: Theme.radiusSmall
                    color: themeCell.pv.surface
                    border.color: themeCell.pv.border
                    border.width: 1
                    Rectangle {
                        x: I18n.isRTL ? parent.width - width - 8 : 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.45
                        height: 4
                        radius: 2
                        color: themeCell.pv.text
                    }
                    Rectangle {
                        x: I18n.isRTL ? 8 : parent.width - width - 8
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 4
                        color: themeCell.pv.dot
                    }
                }

                CheckBadge { visible: themeCell.applied }
            }

            Text {
                anchors.top: themeSwatch.bottom
                anchors.topMargin: 6
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 8
                horizontalAlignment: Text.AlignHCenter
                text: ThemeRegistry.name(themeCell.modelData)
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(12)
                font.weight: themeCell.applied ? Font.DemiBold : Font.Normal
                renderType: Theme.renderType
                color: themeCell.applied || themeCell.lit ? Theme.notchText : Theme.notchTextSecondary
            }

            MouseArea {
                id: cellMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    themeGrid.currentIndex = themeCell.index;
                    ConfigManager.setTheme(themeCell.modelData);
                }
            }
        }
    }

    Text {
        anchors.centerIn: themeGrid
        visible: root.onThemes && root.themeIds.length === 0
        text: I18n.tr("theme_no_match")
        font.family: Theme.typography.fontFamily
        font.pixelSize: Theme.fontSize(13)
        renderType: Theme.renderType
        color: Theme.notchTextSecondary
    }

    // ── Wallpapers grid ─────────────────────────────────────────────────────
    GridView {
        id: wallGrid
        anchors.top: headerRow.bottom
        anchors.topMargin: 10
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.floor((parent.width - 32) / cellWidth) * cellWidth
        height: root.gridHeight
        visible: !root.onThemes
        cellWidth: root.wallCellW
        cellHeight: root.wallCellH
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: false
        highlightFollowsCurrentItem: false
        currentIndex: -1
        cacheBuffer: cellHeight * 2
        model: wallpaperModel

        ScrollBar.vertical: ScrollBar {
            policy: wallGrid.contentHeight > wallGrid.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            width: 4
            contentItem: Rectangle { implicitWidth: 4; radius: 2; color: Theme.notchBorderHighlight }
        }

        delegate: Item {
            id: wallCell
            required property int index
            required property string path
            required property string thumb
            required property bool thumbExists
            readonly property bool applied: root.isAppliedWallpaper(path)
            readonly property bool lit: GridView.isCurrentItem || wallMa.containsMouse
            width: wallGrid.cellWidth
            height: wallGrid.cellHeight

            // Thumbnail with a small corner radius and its outline drawn on top, so the
            // picture's corners stay inside the frame without any mask effect.
            Item {
                id: wallFrame
                anchors.centerIn: parent
                width: parent.width - 10
                height: parent.height - 10

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radiusSmall
                    color: Theme.notchSurfaceElevated
                }
                Image {
                    anchors.fill: parent
                    anchors.margins: 1
                    source: (wallCell.thumb && (wallCell.thumbExists || root.thumbnailGenVersion > 0))
                            ? ConfigManager.fileUrl(wallCell.thumb) : ""
                    sourceSize.width: 280
                    sourceSize.height: 180
                    asynchronous: true
                    cache: true
                    fillMode: Image.PreserveAspectCrop
                }
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radiusSmall
                    color: "transparent"
                    border.width: wallCell.lit || wallCell.applied ? 2 : 1
                    border.color: wallCell.lit ? Theme.focusRing
                                  : (wallCell.applied ? Theme.notchBorderHighlight : Theme.notchBorderSubtle)
                }

                CheckBadge { visible: wallCell.applied }
            }

            MouseArea {
                id: wallMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    wallGrid.currentIndex = wallCell.index;
                    ConfigManager.setWallpaper(wallCell.path);
                }
            }
        }
    }

    // ── Footer: the selected item's name and a short hint ───────────────────
    RowLayout {
        id: footerRow
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        height: 22
        spacing: 12

        Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: {
                if (root.onThemes) {
                    const id = root.themeIds[themeGrid.currentIndex];
                    return id ? ThemeRegistry.name(id) : "";
                }
                if (wallGrid.currentIndex >= 0 && wallGrid.currentIndex < wallpaperModel.count) {
                    const it = wallpaperModel.get(wallGrid.currentIndex);
                    return (I18n.isRTL && it.name_ar) ? it.name_ar : (it.name || it.filename);
                }
                return "";
            }
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(12)
            font.weight: Font.DemiBold
            renderType: Theme.renderType
            color: Theme.notchText
        }
        Text {
            text: I18n.tr("appearance_hint")
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(12)
            renderType: Theme.renderType
            color: Theme.notchTextTertiary
        }
    }

    // Applied item: a small check in the top corner (reading direction's end).
    component CheckBadge: Rectangle {
        width: 20
        height: 20
        radius: 10
        z: 5
        anchors.top: parent.top
        anchors.topMargin: 6
        x: I18n.isRTL ? 6 : parent.width - width - 6
        color: Theme.accentFunctional
        border.width: 1.5
        border.color: Theme.notchBackground
        SymbolicIcon {
            anchors.centerIn: parent
            source: "object-select-symbolic"
            iconSize: Theme.iconSm
            iconColor: Theme.accentFunctionalText
        }
    }
}

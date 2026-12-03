import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../theme"
import "../services"
import "./launcher"

// AppDrawer — Start-menu style launcher (toggled by the Super key).
//
//   ┌──────────────────────────────────────────────┐
//   │  (🔍  Search apps, settings and actions… )    │  integrated search pill
//   │  Pinned                                  12   │  = Dock pins (ApplicationManager)
//   │  ▦ ▦ ▦ ▦ ▦ ▦                                   │  6-column grid, ≤3 rows then scroll
//   │  ─────────────────────────────────────────── │
//   │  All apps                               143   │
//   │  ┌Internet┐ ┌Media ┐ ┌System┐                │  category cards → open in place
//   │  │◉◉◉ +5 │ │◉◉◉ +8│ │◉◉◉+15│                │  as a folder page (back button,
//   │  └───────┘ └──────┘ └──────┘                  │  app grid); or A–Z list
//   │  ─────────────────────────────────────────── │
//   │  (W) waleed                       ⚙    ⏻      │  footer
//   └──────────────────────────────────────────────┘
//
// Typing switches to universal search (apps · settings · actions · calculator) via
// LauncherIndex. Floating card anchored bottom-centre above the Dock area, opens with a
// short rise + fade. Right-click any app: the shared AppContextMenu (same as the Dock).
PanelWindow {
    id: root

    required property ShellScreen targetScreen
    screen: targetScreen

    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    // Its own namespace: hyprland.conf turns the compositor's layer slide off for it. That
    // slide moved this full-screen surface in from the nearest edge — the top — over the
    // panel's own rise from the dock.
    WlrLayershell.namespace: "deloway:appdrawer"
    WlrLayershell.layer: WlrLayer.Overlay
    // Multi-monitor targeting: opens on the screen where the interaction happened,
    // or on the focused monitor if opened via global shortcut/IPC.
    readonly property bool isTargetScreen: {
        if (ShellState.appDrawerScreen)
            return ShellState.appDrawerScreen === root.targetScreen;
        if (Hyprland.focusedMonitor && root.targetScreen)
            return Hyprland.monitorFor(root.targetScreen) === Hyprland.focusedMonitor;
        return true;
    }
    WlrLayershell.keyboardFocus: (ShellState.appDrawerOpen && isTargetScreen) ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    readonly property bool isOpen: ShellState.appDrawerOpen && isTargetScreen
    visible: isOpen || panel.opacity > 0.005

    // ── Geometry ─────────────────────────────────────────────────────────
    readonly property int screenW: (root.targetScreen && root.targetScreen.width > 0) ? root.targetScreen.width : (root.width > 100 ? root.width : 1920)
    readonly property int screenH: (root.targetScreen && root.targetScreen.height > 0) ? root.targetScreen.height : (root.height > 100 ? root.height : 1080)

    // Sits adjacent to the Dock on each edge (bottom, left, right) or near bottom
    // if the Dock is disabled. When the Dock auto-hides, it stays revealed while the drawer is open.
    readonly property string dockEdge: (ConfigManager.dockMode !== "disabled")
        ? (["left", "right"].indexOf(ConfigManager.dockPosition) >= 0 ? ConfigManager.dockPosition : "bottom")
        : "none"
    readonly property int dockClearance: Theme.dockClearance // dockEdgeMargin + dockHeight + shellWindowSpacing
    readonly property int edgeGap: Theme.shellWindowSpacing  // 10px token

    readonly property int usableMinX: dockEdge === "left" ? dockClearance : 16
    readonly property int usableMaxX: dockEdge === "right" ? screenW - dockClearance : screenW - 16
    readonly property int usableMinY: Theme.topBarReserved
    readonly property int usableMaxY: dockEdge === "bottom" ? screenH - dockClearance : screenH - 16

    readonly property int maxAvailableWidth: Math.max(300, usableMaxX - usableMinX)
    readonly property int maxAvailableHeight: Math.max(300, usableMaxY - usableMinY)

    readonly property int panelWidth: Math.min(660, maxAvailableWidth)
    readonly property int panelHeight: Math.min(740, maxAvailableHeight)

    readonly property int targetX: {
        let px = 0;
        if (dockEdge === "left") {
            px = usableMinX;
        } else if (dockEdge === "right") {
            px = usableMaxX - panelWidth;
        } else {
            px = Math.round((screenW - panelWidth) / 2);
        }
        return Math.max(usableMinX, Math.min(usableMaxX - panelWidth, px));
    }

    readonly property int targetY: {
        let py = 0;
        if (dockEdge === "bottom" || dockEdge === "none") {
            py = usableMaxY - panelHeight;
        } else {
            py = Math.round((screenH - panelHeight) / 2);
        }
        return Math.max(usableMinY, Math.min(usableMaxY - panelHeight, py));
    }

    readonly property int gridColumns: 6
    readonly property int tileHeight: Math.max(104, Math.round(104 * Math.max(1.0, (Theme.fontScale - 1.0) * 0.5 + 1.0)))
    readonly property int rowHeight: Math.max(46, Math.round(Theme.fontSize(15) + 20))

    // ── Data ─────────────────────────────────────────────────────────────
    property string filterQuery: ""
    readonly property bool searching: filterQuery.trim().length > 0
    readonly property var searchResults: searching ? LauncherIndex.search(filterQuery) : []

    readonly property var pinnedApps: {
        const out = [];
        for (const id of ApplicationManager.pinnedAppIds) {
            const app = ApplicationManager.findApp(id);
            if (app) out.push(app);
        }
        return out;
    }

    readonly property var sortedApps: {
        const locale = I18n.isRTL ? "ar" : "en";
        return LauncherIndex.allApps.slice().sort((a, b) =>
            (a.name || "").localeCompare(b.name || "", locale, { sensitivity: "base" }));
    }

    function letterOf(name) {
        const c = (name || "").trim().charAt(0);
        if (!c) return "#";
        if (/[0-9]/.test(c)) return "#";
        // Alef variants (أ إ آ ٱ) group under one Arabic header, like a dictionary.
        if (/[\u0622\u0623\u0625\u0671]/.test(c)) return "\u0627";
        return c.toUpperCase();
    }

    // ── All apps: category cards (default) or A–Z ────────────────────────
    // Folders: a grid of category cards (LauncherIndex.categoryOf, categoryDefs order,
    // empty categories hidden). Clicking a card opens that folder in place: back button
    // + a grid of app tiles. A–Z: the classic alphabetical list with letter headers.
    readonly property bool byCategory: ConfigManager.drawerGroupBy !== "alpha"
    property string openFolder: ""              // category id shown as a folder page, "" = cards
    readonly property int cardColumns: 3
    readonly property int folderColumns: 5
    readonly property int cardHeight: Math.max(112, Math.round(112 * Math.max(1.0, (Theme.fontScale - 1.0) * 0.5 + 1.0)))

    property bool editingFolderName: false
    onOpenFolderChanged: root.editingFolderName = false

    readonly property var categoryGroups: {
        const _rev = FolderManager.revision;
        const buckets = {};
        for (const app of root.sortedApps) {
            const c = FolderManager.categoryOf(app);
            (buckets[c] = buckets[c] || []).push(app);
        }
        return FolderManager.allFolderDefs
            .filter(d => d.isCustom || (buckets[d.id] && buckets[d.id].length > 0))
            .map(d => ({
                id: d.id,
                icon: d.icon || "folder-symbolic",
                isCustom: d.isCustom,
                name: d.name || FolderManager.folderNameOf(d.id),
                apps: buckets[d.id] || []
            }));
    }
    readonly property var openGroup: {
        if (!root.openFolder) return null;
        return root.categoryGroups.find(g => g.id === root.openFolder) || null;
    }
    function openFolderPage(cat) {
        contextMenu.hide();
        folderContextMenu.hide();
        root.editingFolderName = false;
        root.openFolder = cat;
        root.cursor = root.pinnedApps.length;          // first app in the folder
        folderGrid.positionViewAtBeginning();
    }
    function closeFolderPage() {
        const cat = root.openFolder;
        root.editingFolderName = false;
        root.openFolder = "";
        const idx = root.categoryGroups.findIndex(g => g.id === cat);
        root.cursor = idx >= 0 ? root.pinnedApps.length + idx : -1;   // back on its card
        if (idx >= 0) cardGrid.positionViewAtIndex(idx, GridView.Contain);
    }
    onByCategoryChanged: {
        root.editingFolderName = false;
        root.openFolder = "";
    }

    // A–Z rows (stable keys → the ScriptModel diffs instead of resetting)
    readonly property var listRows: {
        if (root.byCategory) return [];
        const rows = [];
        let last = "";
        for (const app of root.sortedApps) {
            const L = root.letterOf(app.name);
            if (L !== last) { rows.push({ key: "h:" + L, kind: "header", letter: L }); last = L; }
            rows.push({ key: "a:" + app.id, kind: "app", app: app });
        }
        return rows;
    }
    ScriptModel {
        id: listModel
        values: root.listRows
        objectProp: "key"
    }
    readonly property var selectableIndexes: {
        const idx = [];
        for (let i = 0; i < root.listRows.length; i++)
            if (root.listRows[i].kind !== "header") idx.push(i);
        return idx;
    }

    // ── Keyboard selection ───────────────────────────────────────────────
    // Browse: one cursor over [pinned…, section…] where section is the category cards,
    // the open folder's apps, or the A–Z apps. Search: over results.
    property int cursor: -1
    readonly property string sectionKind: !root.byCategory ? "list" : (root.openFolder ? "folder" : "cards")
    readonly property int sectionCount: sectionKind === "list" ? (selectableIndexes ? selectableIndexes.length : 0)
                                      : sectionKind === "folder" ? (openGroup && openGroup.apps ? openGroup.apps.length : 0)
                                      : (categoryGroups ? categoryGroups.length : 0)
    readonly property int sectionColumns: sectionKind === "cards" ? cardColumns : (sectionKind === "folder" ? folderColumns : 1)
    readonly property int browseCount: pinnedApps.length + sectionCount

    function resetCursor() { root.cursor = root.searching ? (searchResults.length > 0 ? 0 : -1) : -1; }
    function moveCursor(delta) {
        const n = root.searching ? searchResults.length : browseCount;
        if (n === 0) return;
        root.cursor = root.cursor < 0 ? (delta > 0 ? 0 : n - 1) : Math.max(0, Math.min(n - 1, root.cursor + delta));
        root.revealCursor();
    }
    function moveVertical(dir) {
        if (root.searching) { moveCursor(dir); return; }
        const p = root.pinnedApps.length;
        if (root.cursor < 0) { moveCursor(dir); return; }
        if (root.cursor < p) {                                   // pinned grid
            const next = root.cursor + dir * root.gridColumns;
            root.cursor = next < 0 ? root.cursor : (next >= p ? (root.sectionCount > 0 ? p : root.cursor) : next);
        } else {                                                 // cards / folder grid / list
            const i = root.cursor - p, c = root.sectionColumns;
            const next = i + dir * c;
            if (next < 0) root.cursor = p > 0 ? p - 1 : root.cursor;       // up into the pinned grid
            else if (next < root.sectionCount) root.cursor = p + next;
            else if (c > 1 && Math.floor(i / c) < Math.floor((root.sectionCount - 1) / c)) root.cursor = p + root.sectionCount - 1;
        }
        root.revealCursor();
    }
    // Left/Right inside grids (reading-direction aware). Returns false when not in a grid.
    function moveHorizontal(physicalDir) {
        if (root.searching || root.cursor < 0) return false;
        const inPinned = root.cursor < root.pinnedApps.length;
        if (!inPinned && root.sectionColumns <= 1) return false;
        moveCursor(I18n.isRTL ? -physicalDir : physicalDir);
        return true;
    }
    function revealCursor() {
        if (root.searching) { searchList.positionViewAtIndex(root.cursor, ListView.Contain); return; }
        const p = root.pinnedApps.length;
        if (root.cursor >= 0 && root.cursor < p) { pinnedGrid.positionViewAtIndex(root.cursor, GridView.Contain); return; }
        if (root.cursor < p) return;
        const i = root.cursor - p;
        if (root.sectionKind === "cards") cardGrid.positionViewAtIndex(i, GridView.Contain);
        else if (root.sectionKind === "folder") folderGrid.positionViewAtIndex(i, GridView.Contain);
        else appList.positionViewAtIndex(root.selectableIndexes[i], ListView.Contain);
    }
    function activateCursor() {
        if (root.searching) {
            if (root.cursor >= 0 && root.cursor < searchResults.length) root.executeResult(searchResults[root.cursor]);
            else if (searchResults.length > 0) root.executeResult(searchResults[0]);
            return;
        }
        const p = root.pinnedApps.length;
        if (root.cursor >= 0 && root.cursor < p) { root.launchApp(root.pinnedApps[root.cursor]); return; }
        if (root.cursor < p) return;
        const i = root.cursor - p;
        if (root.sectionKind === "cards") { const g = root.categoryGroups[i]; if (g) root.openFolderPage(g.id); }
        else if (root.sectionKind === "folder") { if (root.openGroup && root.openGroup.apps[i]) root.launchApp(root.openGroup.apps[i]); }
        else { const row = root.listRows[root.selectableIndexes[i]]; if (row) root.launchApp(row.app); }
    }

    // Shared app menu (same component as the Dock), opened at the pointer.
    AppContextMenu {
        id: contextMenu
        hostWindow: root
        onActionTriggered: (action) => {
            // Anything that brings a window or Settings forward also dismisses the menu's host.
            if (["open", "new", "window", "info", "max", "min"].indexOf(action) >= 0)
                ShellState.closeAppDrawer();
        }
    }
    function openMenu(app, area, mouse) {
        folderContextMenu.hide();
        const p = area.mapToItem(root.contentItem, mouse.x, mouse.y);
        contextMenu.openAt(app, p.x, p.y);
    }

    // Folder context menu for category cards
    FolderContextMenu {
        id: folderContextMenu
        hostWindow: root
        onActionTriggered: (action, folder) => {
            if (action === "rename" && folder) {
                root.openFolderPage(folder.id);
                renameInput.text = folder.name || FolderManager.folderNameOf(folder.id);
                root.editingFolderName = true;
                renameInput.forceActiveFocus();
                renameInput.selectAll();
            } else if (action === "delete" && folder) {
                const id = folder.id;
                if (root.openFolder === id) root.closeFolderPage();
                FolderManager.deleteFolder(id);
            } else if (action === "reset") {
                FolderManager.resetAllFolders();
                if (root.openFolder && !FolderManager.allFolderDefs.some(d => d.id === root.openFolder))
                    root.closeFolderPage();
            }
        }
    }
    function openFolderMenu(group, area, mouse) {
        contextMenu.hide();
        const p = area.mapToItem(root.contentItem, mouse.x, mouse.y);
        folderContextMenu.openAt(group, p.x, p.y);
    }

    // ── Actions ──────────────────────────────────────────────────────────
    function launchApp(app) {
        if (!app) return;
        contextMenu.hide();
        ShellState.closeAppDrawer();
        if (app.id) LauncherIndex.recordLaunch(app.id);
        if (typeof app.execute === "function") app.execute();
        else ApplicationManager.launchApp(app);
    }

    function executeResult(item) {
        if (!item) return;
        contextMenu.hide();
        if (item.type === "app") { root.launchApp(item.data); return; }
        ShellState.closeAppDrawer();
        if (item.type === "calc") {
            if (item.data && item.data.value !== undefined) Quickshell.execDetached(["wl-copy", "--", String(item.data.value)]);
        } else if (item.type === "setting") {
            if (item.id === "settings-main") ShellState.toggleSettingsApp();
            else ShellState.openSettingsTab(item.id);
        } else if (item.type === "action") {
            if (item.id === "lock") ShellState.lock();
            else if (item.id === "logout") Hyprland.dispatch("exit");
            else if (item.id === "restart") Quickshell.execDetached(["systemctl", "reboot"]);
            else if (item.id === "shutdown") Quickshell.execDetached(["systemctl", "poweroff"]);
        }
    }

    function isRunning(app) {
        return !!app && !!app.id && ApplicationManager.getWindowsForApp(app.id).length > 0;
    }

    // ── Open / close lifecycle ───────────────────────────────────────────
    Connections {
        target: ShellState
        function onAppDrawerOpenChanged() {
            contextMenu.hide();
            if (ShellState.appDrawerOpen) {
                root.openFolder = "";
                searchInput.text = ShellState.searchQuery || "";
                root.filterQuery = searchInput.text;
                root.resetCursor();
                pinnedGrid.positionViewAtBeginning();
                appList.positionViewAtBeginning();
                searchInput.forceActiveFocus();
            }
        }
        function onSearchQueryChanged() {
            if (ShellState.appDrawerOpen && ShellState.searchQuery !== "") {
                searchInput.text = ShellState.searchQuery;
                root.filterQuery = ShellState.searchQuery;
                root.resetCursor();
            }
        }
    }

    Timer {
        id: searchDebounce
        interval: 40
        onTriggered: { root.filterQuery = searchInput.text; root.resetCursor(); }
    }

    // Click outside → close (no dimming scrim: the desktop stays visible)
    MouseArea {
        anchors.fill: parent
        enabled: root.isOpen
        onClicked: ShellState.closeAppDrawer()
    }

    // ═════════════════════════════════════════════════════════════════════
    // PANEL
    // ═════════════════════════════════════════════════════════════════════
    Item {
        id: panel
        width: root.panelWidth
        height: root.panelHeight
        x: root.targetX
        y: root.targetY

        // Rises/slides from the dock edge and fades in; sinks back, faster, on close.
        opacity: root.isOpen ? 1 : 0
        transform: Translate {
            x: root.isOpen ? 0 : (root.dockEdge === "left" ? -40 : (root.dockEdge === "right" ? 40 : 0))
            y: root.isOpen ? 0 : (root.dockEdge === "bottom" || root.dockEdge === "none" ? 40 : 0)
            Behavior on x { NumberAnimation { duration: root.isOpen ? 220 : 130; easing.type: root.isOpen ? Easing.OutCubic : Easing.InCubic } }
            Behavior on y { NumberAnimation { duration: root.isOpen ? 220 : 130; easing.type: root.isOpen ? Easing.OutCubic : Easing.InCubic } }
        }
        Behavior on opacity { NumberAnimation { duration: root.isOpen ? 140 : 100; easing.type: root.isOpen ? Easing.OutCubic : Easing.InCubic } }

        // Swallow clicks on the panel so they don't reach the dismiss area
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: contextMenu.hide() }

        Rectangle {
            id: card
            anchors.fill: parent
            radius: Theme.notchRadiusWindow
            color: Theme.capsuleFill
            border.color: Theme.capsuleBorder
            border.width: 1
            Behavior on color { ColorAnimation { duration: Theme.motionThemeFade; easing.type: Theme.easingTheme } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionThemeFade; easing.type: Theme.easingTheme } }

            LayoutMirroring.enabled: I18n.isRTL
            LayoutMirroring.childrenInherit: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Theme.space20
                spacing: Theme.space12

                // ── Search pill ──────────────────────────────────────────
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 48
                    radius: 24
                    color: Theme.notchSurface
                    border.color: searchInput.activeFocus ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                    border.width: 1
                    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 10
                        spacing: 10

                        SymbolicIcon {
                            Layout.alignment: Qt.AlignVCenter
                            iconSize: 18
                            source: "system-search-symbolic"
                            iconColor: Theme.notchTextSecondary
                        }

                        TextInput {
                            id: searchInput
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            clip: true
                            horizontalAlignment: TextInput.AlignLeft   // mirrored to the right in Arabic by the inherited LayoutMirroring
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(16)
                            color: Theme.notchText
                            selectionColor: Theme.notchSurfaceActive
                            selectedTextColor: Theme.notchText
                            onTextChanged: searchDebounce.restart()

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                horizontalAlignment: parent.horizontalAlignment
                                visible: searchInput.text.length === 0
                                text: I18n.isRTL ? "ابحث عن تطبيق أو إعداد أو إجراء…" : "Search apps, settings and actions…"
                                font: searchInput.font
                                color: Theme.notchTextTertiary
                            }

                            Keys.onEscapePressed: {
                                if (contextMenu.visible) contextMenu.hide();
                                else if (root.openFolder && !root.searching) root.closeFolderPage();
                                else ShellState.closeAppDrawer();
                            }
                            // Backspace on an empty search box goes back from a folder.
                            Keys.onPressed: (e) => {
                                if (e.key === Qt.Key_Backspace && searchInput.text.length === 0 && root.openFolder) {
                                    root.closeFolderPage();
                                    e.accepted = true;
                                }
                            }
                            Keys.onReturnPressed: root.activateCursor()
                            Keys.onEnterPressed: root.activateCursor()
                            Keys.onDownPressed: root.moveVertical(1)
                            Keys.onUpPressed: root.moveVertical(-1)
                            Keys.onTabPressed: root.moveCursor(1)
                            Keys.onBacktabPressed: root.moveCursor(-1)
                            // Left/Right move within the pinned grid, the cards and folder grids
                            // (reading-direction aware); elsewhere they edit the search text.
                            Keys.onLeftPressed: (e) => { if (!root.moveHorizontal(-1)) e.accepted = false; }
                            Keys.onRightPressed: (e) => { if (!root.moveHorizontal(1)) e.accepted = false; }
                        }

                        // Clear
                        Rectangle {
                            visible: searchInput.text.length > 0
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: 24
                            implicitHeight: 24
                            radius: 12
                            color: clearMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                            SymbolicIcon {
                                anchors.centerIn: parent
                                iconSize: 12
                                source: "window-close-symbolic"
                                iconColor: Theme.notchTextSecondary
                            }
                            MouseArea {
                                id: clearMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { searchInput.text = ""; searchInput.forceActiveFocus(); }
                            }
                        }
                    }
                }

                // ── Content: browse ⇄ search (cross-fade, no relayout) ───
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    // ===== BROWSE =====
                    ColumnLayout {
                        id: browseView
                        anchors.fill: parent
                        spacing: Theme.space8
                        opacity: root.searching ? 0 : 1
                        visible: opacity > 0.01
                        enabled: !root.searching
                        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

                        SectionLabel {
                            Layout.fillWidth: true
                            text: I18n.tr("pinned")
                            labelSize: 13
                        }

                        GridView {
                            id: pinnedGrid
                            Layout.fillWidth: true
                            Layout.preferredHeight: root.pinnedApps.length === 0
                                ? 64
                                : Math.min(3, Math.ceil(root.pinnedApps.length / root.gridColumns)) * root.tileHeight
                            clip: true
                            interactive: contentHeight > height
                            boundsBehavior: Flickable.StopAtBounds
                            cellWidth: Math.floor(width / root.gridColumns)
                            cellHeight: root.tileHeight
                            model: root.pinnedApps
                            // Direction comes from the card's inherited LayoutMirroring
                            // (setting layoutDirection too would flip it back).

                            delegate: PinnedTile {
                                required property var modelData
                                required property int index
                                width: pinnedGrid.cellWidth
                                height: pinnedGrid.cellHeight
                                app: modelData
                                selected: !root.searching && root.cursor === index
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: root.pinnedApps.length === 0
                                width: parent.width - 40
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                lineHeight: Theme.multilineHeight
                                text: I18n.isRTL ? "لا توجد تطبيقات مثبتة. انقر بالزر الأيمن على أي تطبيق ثم «تثبيت في الشريط»."
                                                 : "No pinned apps. Right-click any app and choose “Pin to Dock”."
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(12)
                                color: Theme.notchTextTertiary
                                renderType: Theme.renderType
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.topMargin: Theme.space4
                            Layout.bottomMargin: Theme.space4
                            implicitHeight: 1
                            color: Theme.notchBorderSubtle
                        }

                        // "All apps" + Folders / A–Z switch + Folder customization buttons
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Theme.space8
                            SectionLabel {
                                Layout.fillWidth: true
                                text: I18n.tr("all_apps")
                                labelSize: 13
                            }

                            // Reset folders button (when customized)
                            Rectangle {
                                visible: root.byCategory && !root.openFolder && FolderManager.hasCustomizations
                                implicitHeight: Math.max(30, Theme.fontSize(12) + 16)
                                implicitWidth: resetFolderRow.implicitWidth + 18
                                radius: implicitHeight / 2
                                color: resetFolderMa.pressed ? Theme.notchSurfaceActive : (resetFolderMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface)
                                border.color: Theme.notchBorderSubtle
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                                RowLayout {
                                    id: resetFolderRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    SymbolicIcon {
                                        source: "edit-undo-symbolic"
                                        iconSize: 13
                                        iconColor: Theme.notchTextSecondary
                                        Layout.alignment: Qt.AlignVCenter
                                    }

                                    Text {
                                        text: I18n.tr("folder_reset_all")
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(12)
                                        font.weight: Font.Medium
                                        color: Theme.notchTextSecondary
                                        renderType: Theme.renderType
                                    }
                                }

                                MouseArea {
                                    id: resetFolderMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: FolderManager.resetAllFolders()
                                }
                            }

                            // "+ New folder" button (when in folders view and not inside an open folder)
                            Rectangle {
                                visible: root.byCategory && !root.openFolder
                                implicitHeight: Math.max(30, Theme.fontSize(12) + 16)
                                implicitWidth: newFolderRow.implicitWidth + 18
                                radius: implicitHeight / 2
                                color: newFolderMa.pressed ? Theme.notchSurfaceActive : (newFolderMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface)
                                border.color: Theme.notchBorderSubtle
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                                RowLayout {
                                    id: newFolderRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    SymbolicIcon {
                                        source: "list-add-symbolic"
                                        iconSize: 13
                                        iconColor: Theme.notchText
                                        Layout.alignment: Qt.AlignVCenter
                                    }

                                    Text {
                                        text: I18n.tr("folder_new")
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(12)
                                        font.weight: Font.Medium
                                        color: Theme.notchText
                                        renderType: Theme.renderType
                                    }
                                }

                                MouseArea {
                                    id: newFolderMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const newId = FolderManager.createFolder("");
                                        root.openFolderPage(newId);
                                        renameInput.text = FolderManager.folderNameOf(newId);
                                        root.editingFolderName = true;
                                        renameInput.forceActiveFocus();
                                        renameInput.selectAll();
                                    }
                                }
                            }

                            ViewSwitch { Layout.alignment: Qt.AlignVCenter }
                        }

                        Item {
                            id: allAppsArea
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            // ── Folders: category cards ─────────────────────────
                            GridView {
                                id: cardGrid
                                anchors.fill: parent
                                visible: opacity > 0.01
                                opacity: root.sectionKind === "cards" ? 1 : 0
                                enabled: root.sectionKind === "cards"
                                scale: root.sectionKind === "cards" ? 1 : 0.97
                                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                interactive: contentHeight > height
                                cellWidth: Math.floor(width / root.cardColumns)
                                cellHeight: root.cardHeight + 8
                                model: root.categoryGroups
                                ScrollBar.vertical: ScrollBar {
                                    policy: cardGrid.contentHeight > cardGrid.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                                    width: 4
                                    contentItem: Rectangle { implicitWidth: 4; radius: 2; color: Theme.notchBorderHighlight }
                                }
                                delegate: FolderCard {
                                    required property var modelData
                                    required property int index
                                    width: cardGrid.cellWidth
                                    height: cardGrid.cellHeight
                                    group: modelData
                                    selected: root.sectionKind === "cards" && root.cursor === root.pinnedApps.length + index
                                }
                            }

                            // ── Folders: an open folder page ───────────────────
                            ColumnLayout {
                                id: folderPage
                                anchors.fill: parent
                                spacing: Theme.space8
                                visible: opacity > 0.01
                                opacity: root.sectionKind === "folder" ? 1 : 0
                                enabled: root.sectionKind === "folder"
                                // Slides in from the reading direction's "forward" side.
                                transform: Translate {
                                    x: root.sectionKind === "folder" ? 0 : (I18n.isRTL ? -24 : 24)
                                    Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                }
                                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    // Back
                                    Rectangle {
                                        implicitWidth: 32
                                        implicitHeight: 32
                                        radius: 16
                                        color: backMa.pressed ? Theme.notchSurfaceActive : (backMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface)
                                        border.color: Theme.notchBorderSubtle
                                        border.width: 1
                                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                        SymbolicIcon {
                                            anchors.centerIn: parent
                                            iconSize: 15
                                            // "Back" points against the reading direction.
                                            source: I18n.isRTL ? "go-next-symbolic" : "go-previous-symbolic"
                                            iconColor: Theme.notchText
                                        }
                                        MouseArea {
                                            id: backMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.editingFolderName = false;
                                                root.closeFolderPage();
                                            }
                                        }
                                    }

                                    // Title (view mode)
                                    Text {
                                        visible: !root.editingFolderName
                                        text: root.openGroup ? (root.openGroup.name || FolderManager.folderNameOf(root.openGroup.id)) : ""
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(17)
                                        font.weight: Font.DemiBold
                                        color: Theme.notchText
                                        renderType: Theme.renderType
                                    }

                                    // Edit mode text input box
                                    Rectangle {
                                        id: renameBox
                                        visible: root.editingFolderName
                                        Layout.preferredWidth: Math.min(220, folderPage.width - 160)
                                        Layout.preferredHeight: 32
                                        radius: Theme.radiusSmall
                                        color: Theme.notchSurface
                                        border.color: Theme.notchBorderHighlight
                                        border.width: 1

                                        TextInput {
                                            id: renameInput
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            verticalAlignment: TextInput.AlignVCenter
                                            font.family: Theme.typography.fontFamily
                                            font.pixelSize: Theme.fontSize(14)
                                            font.weight: Font.DemiBold
                                            color: Theme.notchText
                                            selectByMouse: true
                                            maximumLength: 32
                                            Keys.onReturnPressed: {
                                                if (root.openGroup) FolderManager.renameFolder(root.openGroup.id, text);
                                                root.editingFolderName = false;
                                            }
                                            Keys.onEscapePressed: {
                                                root.editingFolderName = false;
                                            }
                                        }
                                    }

                                    // Confirm rename button
                                    Rectangle {
                                        visible: root.editingFolderName
                                        implicitWidth: 30
                                        implicitHeight: 30
                                        radius: 15
                                        color: confirmRenameMa.pressed ? Theme.notchSurfaceActive : confirmRenameMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface
                                        border.color: Theme.notchBorderSubtle
                                        border.width: 1
                                        SymbolicIcon {
                                            anchors.centerIn: parent
                                            source: "emblem-ok-symbolic"
                                            iconSize: 14
                                            iconColor: Theme.notchText
                                        }
                                        MouseArea {
                                            id: confirmRenameMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.openGroup) FolderManager.renameFolder(root.openGroup.id, renameInput.text);
                                                root.editingFolderName = false;
                                            }
                                        }
                                    }

                                    // Cancel rename button
                                    Rectangle {
                                        visible: root.editingFolderName
                                        implicitWidth: 30
                                        implicitHeight: 30
                                        radius: 15
                                        color: cancelRenameMa.pressed ? Theme.notchSurfaceActive : cancelRenameMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface
                                        border.color: Theme.notchBorderSubtle
                                        border.width: 1
                                        SymbolicIcon {
                                            anchors.centerIn: parent
                                            source: "window-close-symbolic"
                                            iconSize: 13
                                            iconColor: Theme.notchTextSecondary
                                        }
                                        MouseArea {
                                            id: cancelRenameMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                root.editingFolderName = false;
                                            }
                                        }
                                    }

                                    // Edit button (when not editing)
                                    Rectangle {
                                        visible: !root.editingFolderName
                                        implicitWidth: 28
                                        implicitHeight: 28
                                        radius: 14
                                        color: editBtnMa.pressed ? Theme.notchSurfaceActive : editBtnMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                                        SymbolicIcon {
                                            anchors.centerIn: parent
                                            source: "document-edit-symbolic"
                                            iconSize: 14
                                            iconColor: editBtnMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                                        }
                                        MouseArea {
                                            id: editBtnMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                renameInput.text = root.openGroup ? (root.openGroup.name || FolderManager.folderNameOf(root.openGroup.id)) : "";
                                                root.editingFolderName = true;
                                                renameInput.forceActiveFocus();
                                                renameInput.selectAll();
                                            }
                                        }
                                    }

                                    // Delete folder button (when not editing and custom folder)
                                    Rectangle {
                                        visible: !root.editingFolderName && (root.openGroup ? FolderManager.canDelete(root.openGroup.id) : false)
                                        implicitWidth: 28
                                        implicitHeight: 28
                                        radius: 14
                                        color: delBtnMa.pressed ? Theme.notchSurfaceActive : delBtnMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
                                        SymbolicIcon {
                                            anchors.centerIn: parent
                                            source: "user-trash-symbolic"
                                            iconSize: 14
                                            iconColor: delBtnMa.containsMouse ? Theme.colors.urgent : Theme.notchTextSecondary
                                        }
                                        MouseArea {
                                            id: delBtnMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                if (root.openGroup) {
                                                    const id = root.openGroup.id;
                                                    root.closeFolderPage();
                                                    FolderManager.deleteFolder(id);
                                                }
                                            }
                                        }
                                    }

                                    Item { Layout.fillWidth: true }
                                }

                                // Empty folder state
                                Item {
                                    visible: root.openGroup ? root.openGroup.apps.length === 0 : false
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true

                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        spacing: 12

                                        SymbolicIcon {
                                            source: "folder-symbolic"
                                            iconSize: 44
                                            iconColor: Theme.notchTextTertiary
                                            Layout.alignment: Qt.AlignHCenter
                                        }

                                        Text {
                                            text: I18n.tr("folder_empty")
                                            font.family: Theme.typography.fontFamily
                                            font.pixelSize: Theme.fontSize(14)
                                            font.weight: Font.DemiBold
                                            color: Theme.notchTextSecondary
                                            Layout.alignment: Qt.AlignHCenter
                                            renderType: Theme.renderType
                                        }
                                    }
                                }

                                GridView {
                                    id: folderGrid
                                    visible: root.openGroup ? root.openGroup.apps.length > 0 : false
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    clip: true
                                    boundsBehavior: Flickable.StopAtBounds
                                    interactive: contentHeight > height
                                    cellWidth: Math.floor(width / root.folderColumns)
                                    cellHeight: root.tileHeight
                                    model: root.openGroup ? root.openGroup.apps : []
                                    ScrollBar.vertical: ScrollBar {
                                        policy: folderGrid.contentHeight > folderGrid.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                                        width: 4
                                        contentItem: Rectangle { implicitWidth: 4; radius: 2; color: Theme.notchBorderHighlight }
                                    }
                                    delegate: PinnedTile {
                                        required property var modelData
                                        required property int index
                                        width: folderGrid.cellWidth
                                        height: folderGrid.cellHeight
                                        app: modelData
                                        selected: root.sectionKind === "folder" && root.cursor === root.pinnedApps.length + index
                                    }
                                }
                            }

                            // ── A–Z list ────────────────────────────────────────
                            ListView {
                                id: appList
                                anchors.fill: parent
                                visible: root.sectionKind === "list"
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                model: listModel
                                cacheBuffer: 400
                                ScrollBar.vertical: ScrollBar {
                                    policy: appList.contentHeight > appList.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                                    width: 4
                                    contentItem: Rectangle { implicitWidth: 4; radius: 2; color: Theme.notchBorderHighlight }
                                }

                                delegate: Item {
                                    id: rowItem
                                    required property var modelData
                                    required property int index
                                    readonly property string kind: modelData.kind
                                    // Full width; the 8px scrollbar gutter is an anchor margin
                                    // below, so mirroring puts it on the scrollbar's side.
                                    width: appList.width
                                    height: kind === "header" ? Math.max(34, Math.round(Theme.fontSize(14) + 16)) : root.rowHeight

                                    Text {
                                        visible: rowItem.kind === "header"
                                        anchors.left: parent.left
                                        anchors.leftMargin: 12
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 4
                                        text: rowItem.modelData.letter || ""
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(14)
                                        font.weight: Font.Bold
                                        color: Theme.notchTextTertiary
                                        renderType: Theme.renderType
                                    }

                                    AppRow {
                                        visible: rowItem.kind === "app"
                                        anchors.fill: parent
                                        anchors.rightMargin: 8
                                        app: rowItem.kind === "app" ? rowItem.modelData.app : null
                                        selected: !root.searching && root.sectionKind === "list"
                                                  && root.cursor >= root.pinnedApps.length
                                                  && root.selectableIndexes[root.cursor - root.pinnedApps.length] === rowItem.index
                                    }
                                }
                            }
                        }
                    }

                    // ===== SEARCH =====
                    ColumnLayout {
                        id: searchView
                        anchors.fill: parent
                        spacing: Theme.space8
                        opacity: root.searching ? 1 : 0
                        visible: opacity > 0.01
                        enabled: root.searching
                        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

                        SectionLabel {
                            Layout.fillWidth: true
                            text: I18n.isRTL ? "النتائج" : "Results"
                            labelSize: 13
                        }

                        ListView {
                            id: searchList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 2
                            boundsBehavior: Flickable.StopAtBounds
                            model: root.searchResults

                            delegate: ResultRow {
                                required property var modelData
                                required property int index
                                width: searchList.width
                                height: Math.max(54, Math.round(Theme.fontSize(15) + Theme.fontSize(12.5) + 22))
                                nameSize: 15
                                descSize: 12.5
                                resultData: modelData
                                isSelected: root.cursor === index
                                isHovered: resultMa.containsMouse
                                MouseArea {
                                    id: resultMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: (m) => {
                                        if (m.button === Qt.RightButton && modelData.type === "app")
                                            root.openMenu(modelData.data, resultMa, m);
                                        else root.executeResult(modelData);
                                    }
                                }
                            }

                            Column {
                                anchors.centerIn: parent
                                spacing: 8
                                visible: root.searching && root.searchResults.length === 0
                                SymbolicIcon {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    iconSize: 28
                                    source: "system-search-symbolic"
                                    iconColor: Theme.notchTextTertiary
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: I18n.isRTL ? "لا توجد نتائج" : "No results"
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(13)
                                    color: Theme.notchTextSecondary
                                    renderType: Theme.renderType
                                }
                            }
                        }
                    }
                }

                // ── Footer ───────────────────────────────────────────────
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Theme.notchBorderSubtle
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.space8

                    Rectangle {
                        implicitWidth: 32
                        implicitHeight: 32
                        radius: 16
                        color: Theme.inverseSurface         // avatar: neutral, not an accent
                        Text {
                            anchors.centerIn: parent
                            text: (ControlCenterService.userName.charAt(0) || "?").toUpperCase()
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(14)
                            font.weight: Font.Bold
                            color: Theme.inverseText
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: ControlCenterService.userName
                        horizontalAlignment: Text.AlignLeft
                        elide: Text.ElideRight
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(14)
                        font.weight: Font.DemiBold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }
                    FooterButton {
                        iconName: "emblem-system-symbolic"
                        onClicked: { ShellState.closeAppDrawer(); ShellState.openSettingsApp(); }
                    }
                    FooterButton {
                        iconName: "system-shutdown-symbolic"
                        onClicked: { ShellState.closeAppDrawer(); ShellState.openQuickSettingsCapsule("power"); }
                    }
                }
            }
        }
    }

    // ═════════════════════════════════════════════════════════════════════
    // Components
    // ═════════════════════════════════════════════════════════════════════
    // Category card: app-icon preview, name (no app count badges).
    component FolderCard: Item {
        id: fc
        property var group: null
        property bool selected: false
        readonly property int total: group ? group.apps.length : 0
        readonly property int shown: Math.min(4, total)

        Rectangle {
            id: fcBg
            anchors.fill: parent
            anchors.margins: 4
            radius: Theme.notchRadiusCard + 2
            color: fc.selected ? Theme.notchSurfaceActive
                 : (fcMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurface)
            border.color: fc.selected ? Theme.notchBorderHighlight
                        : (fcMa.containsMouse ? Theme.notchBorder : Theme.notchBorderSubtle)
            border.width: 1
            scale: fcMa.pressed ? 0.97 : 1
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
            Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

            // A folder at a glance: its first four apps in a 2×2 tile (32 px icons, the size
            // they are drawn for), and its name. It used to be a row of small icons with
            // most of the card empty.
            RowLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 12

                Rectangle {
                    id: fcTile
                    Layout.alignment: Qt.AlignVCenter
                    readonly property int icon: 32
                    readonly property int gap: 6
                    readonly property int pad: 8
                    implicitWidth: icon * 2 + gap + pad * 2
                    implicitHeight: implicitWidth
                    radius: Theme.notchRadiusCard
                    color: Theme.notchSurfaceElevated
                    border.color: Theme.notchBorderSubtle
                    border.width: 1

                    Grid {
                        x: fcTile.pad
                        y: fcTile.pad
                        columns: 2
                        spacing: fcTile.gap
                        LayoutMirroring.enabled: I18n.isRTL
                        Repeater {
                            model: fc.group ? fc.group.apps.slice(0, fc.shown) : []
                            delegate: AppIcon {
                                required property var modelData
                                width: fcTile.icon
                                height: fcTile.icon
                                iconSize: fcTile.icon
                                source: modelData ? modelData.icon : ""
                            }
                        }
                    }

                    // Empty folder: its own symbol in the middle of the tile.
                    SymbolicIcon {
                        anchors.centerIn: parent
                        visible: fc.total === 0
                        iconSize: Theme.iconLg
                        source: (fc.group && fc.group.icon) ? fc.group.icon : "folder-symbolic"
                        iconColor: Theme.notchTextTertiary
                    }
                }

                Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    text: fc.group ? (fc.group.name || FolderManager.folderNameOf(fc.group.id)) : ""
                    textFormat: Text.PlainText
                    horizontalAlignment: Text.AlignLeft
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    lineHeight: Theme.multilineHeight
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(15)
                    font.weight: Font.DemiBold
                    color: Theme.notchText
                    renderType: Theme.renderType
                }
            }
        }

        MouseArea {
            id: fcMa
            anchors.fill: parent
            anchors.margins: 4
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton) {
                    if (fc.group) root.openFolderMenu(fc.group, fcMa, mouse);
                } else {
                    if (fc.group) root.openFolderPage(fc.group.id);
                }
            }
        }
    }

    // Folders / A–Z segmented switch (persists in ConfigManager.drawerGroupBy)
    component ViewSwitch: Rectangle {
        id: vs
        implicitHeight: Math.max(30, Theme.fontSize(12) + 16)
        implicitWidth: vsRow.implicitWidth + 4
        radius: implicitHeight / 2
        color: Theme.notchSurface
        border.color: Theme.notchBorderSubtle
        border.width: 1

        Row {
            id: vsRow
            anchors.centerIn: parent
            spacing: 0
            Repeater {
                model: [
                    { id: "category", icon: "folder-symbolic",   label: I18n.tr("drawer_view_folders") },
                    { id: "alpha",    icon: "view-list-symbolic", label: I18n.tr("drawer_view_az") }
                ]
                delegate: Rectangle {
                    id: seg
                    required property var modelData
                    readonly property bool on: (ConfigManager.drawerGroupBy || "category") === modelData.id
                    height: vs.implicitHeight - 4
                    width: segRow.implicitWidth + 20
                    radius: height / 2
                    color: seg.on ? Theme.notchSurfaceActive : (segMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    Row {
                        id: segRow
                        anchors.centerIn: parent
                        spacing: 5
                        SymbolicIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            iconSize: 13
                            source: seg.modelData.icon
                            iconColor: seg.on ? Theme.notchText : Theme.notchTextSecondary
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: seg.modelData.label
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: seg.on ? Font.DemiBold : Font.Normal
                            color: seg.on ? Theme.notchText : Theme.notchTextSecondary
                            renderType: Theme.renderType
                        }
                    }
                    MouseArea {
                        id: segMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            contextMenu.hide();
                            ConfigManager.setDrawerGroupBy(seg.modelData.id);
                            root.openFolder = "";
                            root.resetCursor();
                            appList.positionViewAtBeginning();
                            cardGrid.positionViewAtBeginning();
                        }
                    }
                }
            }
        }
    }

    component PinnedTile: Item {
        id: tile
        property var app: null
        property bool selected: false

        Rectangle {
            anchors.fill: parent
            anchors.margins: 3
            radius: Theme.notchRadiusCard
            color: tile.selected ? Theme.notchSurfaceActive : (tileMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
            border.color: tile.selected ? Theme.notchBorderHighlight : "transparent"
            border.width: 1
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        Column {
            anchors.centerIn: parent
            spacing: 6
            width: parent.width - 12

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 46; height: 46
                scale: tileMa.pressed ? 0.92 : 1
                Behavior on scale { NumberAnimation { duration: Theme.motionFast } }
                AppIcon { anchors.fill: parent; iconSize: 46; source: tile.app ? tile.app.icon : "" }
                Rectangle {
                    visible: root.isRunning(tile.app)
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.bottom
                    anchors.topMargin: 1
                    width: 4; height: 4; radius: 2
                    color: Theme.dockDot
                }
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: tile.app ? (tile.app.name || "") : ""
                elide: Text.ElideRight
                maximumLineCount: 1
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(13.5)
                font.weight: tile.selected ? Font.DemiBold : Font.Medium
                color: Theme.notchText
                renderType: Theme.renderType
            }
        }

        MouseArea {
            id: tileMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (m) => {
                if (m.button === Qt.RightButton) root.openMenu(tile.app, tileMa, m);
                else root.launchApp(tile.app);
            }
        }
    }

    component AppRow: Rectangle {
        id: row
        property var app: null
        property bool selected: false

        radius: Theme.notchRadiusCard
        color: row.selected ? Theme.notchSurfaceActive : (rowMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
        border.color: row.selected ? Theme.notchBorderHighlight : "transparent"
        border.width: 1
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 12

            AppIcon {
                Layout.alignment: Qt.AlignVCenter
                iconSize: 30
                source: row.app ? row.app.icon : ""
            }
            Text {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                text: row.app ? (row.app.name || "") : ""
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(15)
                font.weight: row.selected ? Font.DemiBold : Font.Normal
                color: Theme.notchText
                renderType: Theme.renderType
            }
            Rectangle {
                visible: root.isRunning(row.app)
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 5; implicitHeight: 5; radius: 2.5
                color: Theme.dockDot
            }
            SymbolicIcon {
                visible: row.app ? ApplicationManager.isPinned(row.app.id) : false
                Layout.alignment: Qt.AlignVCenter
                iconSize: 14
                source: "view-pin-symbolic"
                iconColor: row.selected ? Theme.notchText : Theme.notchTextSecondary
            }
        }

        MouseArea {
            id: rowMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (m) => {
                if (m.button === Qt.RightButton) root.openMenu(row.app, rowMa, m);
                else root.launchApp(row.app);
            }
        }
    }

    component FooterButton: Rectangle {
        id: fb
        property string iconName: ""
        signal clicked()
        implicitWidth: 32
        implicitHeight: 32
        radius: 16
        color: fbMa.pressed ? Theme.notchSurfaceActive : (fbMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        SymbolicIcon {
            anchors.centerIn: parent
            iconSize: 15
            source: fb.iconName
            iconColor: fbMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
        }
        MouseArea {
            id: fbMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: fb.clicked()
        }
    }
}

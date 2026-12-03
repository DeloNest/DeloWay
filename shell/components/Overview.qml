import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import "../theme"
import "../services"

// Overview (Super+Tab): every workspace as a card on top, the selected workspace's
// windows below. Event-driven (Hyprland.toplevels / workspaces), Theme tokens only.
//
// Keyboard: ← → workspace (or 1–9), ↑ ↓ / Tab window, Enter opens the window (or goes to
// an empty workspace), Delete closes the window, Esc closes the overview.
// Mouse: click a workspace to look at it, double-click to go there; click a window to
// focus it; drag a window onto a workspace card to move it there.
PanelWindow {
    id: root

    required property ShellScreen targetScreen
    screen: targetScreen

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"

    WlrLayershell.namespace: "deloway:overview"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: ShellState.overviewOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    visible: ShellState.overviewOpen || scrim.opacity > 0.01

    // ── Live Hyprland data ──────────────────────────────────────────────────
    readonly property var hyprMonitor: targetScreen ? Hyprland.monitorFor(targetScreen) : (Hyprland.focusedMonitor || null)
    readonly property var hlToplevels: Hyprland.toplevels.values
    readonly property var activeWsObj: hyprMonitor ? hyprMonitor.activeWorkspace : (Hyprland.focusedWorkspace || null)
    readonly property int activeWsId: activeWsObj ? activeWsObj.id : 1

    // Monitor geometry in compositor pixels: the frame the mini layouts are drawn in.
    readonly property var monitorBox: {
        if (root.monitorGeometry) return root.monitorGeometry;
        const o = hyprMonitor && hyprMonitor.lastIpcObject ? hyprMonitor.lastIpcObject : null;
        const sc = o && o.scale ? o.scale : 1;
        return {
            x: o ? (o.x || 0) : 0,
            y: o ? (o.y || 0) : 0,
            w: o && o.width ? o.width / sc : (targetScreen ? targetScreen.width : 1920),
            h: o && o.height ? o.height / sc : (targetScreen ? targetScreen.height : 1080)
        };
    }

    // Window positions/sizes and the monitor frame, read from `hyprctl -j` once per opening
    // (Quickshell's lastIpcObject can still be empty then). Keyed by address without "0x".
    property var geometry: ({})
    property var monitorGeometry: null
    function addrKey(a) { return String(a || "").toLowerCase().replace(/^0x/, ""); }
    Process {
        id: geometryProc
        command: ["sh", "-c", "hyprctl -j clients; echo '@@DELOWAY@@'; hyprctl -j monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = this.text.split("@@DELOWAY@@");
                try {
                    const g = {};
                    for (const c of JSON.parse(parts[0]))
                        g[root.addrKey(c.address)] = { x: c.at[0], y: c.at[1], w: c.size[0], h: c.size[1] };
                    root.geometry = g;
                    const name = root.targetScreen ? root.targetScreen.name : "";
                    const mons = JSON.parse(parts[1] || "[]");
                    const m = mons.find(mm => mm.name === name) || mons.find(mm => mm.focused) || mons[0];
                    if (m) root.monitorGeometry = { x: m.x, y: m.y, w: m.width / (m.scale || 1), h: m.height / (m.scale || 1) };
                } catch (e) {
                    console.warn("[Overview] Cannot read window geometry: " + e);
                }
            }
        }
    }

    property int selectedWorkspaceId: activeWsId
    property int selectedWindowIndex: -1      // keyboard selection in the window grid

    onSelectedWorkspaceIdChanged: root.selectedWindowIndex = -1

    // The overview is created on demand (LazyWindowLoader) — usually already open — so the
    // opening work runs at creation too, not only on later open changes.
    function prepareOpen() {
        // Positions and sizes: refresh Hyprland's snapshot and read exact geometry once.
        Hyprland.refreshToplevels();
        Hyprland.refreshMonitors();
        geometryProc.running = true;
        root.selectedWorkspaceId = root.activeWsId;
        const wins = root.toplevelsByWs[root.activeWsId] || [];
        root.selectedWindowIndex = wins.findIndex(w => w.activated);
        root.draggedAddress = "";
        root.hoveredDropWsId = -1;
        keyScope.forceActiveFocus();
    }
    Component.onCompleted: if (ShellState.overviewOpen) prepareOpen()
    Connections {
        target: ShellState
        function onOverviewOpenChanged() {
            if (ShellState.overviewOpen) root.prepareOpen();
        }
    }

    // ── Drag & drop state ───────────────────────────────────────────────────
    property string draggedAddress: ""
    property string draggedTitle: ""
    property string draggedAppId: ""
    property int hoveredDropWsId: -1

    // ── Workspaces ──────────────────────────────────────────────────────────
    readonly property int staticWsCount: ConfigManager.workspacesCount || 5

    // wsId → windows, each { appId, title, address, activated, wayland, raw, x, y, w, h }
    readonly property var toplevelsByWs: {
        const list = root.hlToplevels;
        const map = {};
        for (let i = 0; i < list.length; i++) {
            const hl = list[i];
            if (!hl) continue;
            const ipc = hl.lastIpcObject || null;

            let wid = 1;
            if (hl.workspace && hl.workspace.id !== undefined) wid = hl.workspace.id;
            else if (ipc && ipc.workspace && ipc.workspace.id !== undefined) wid = ipc.workspace.id;
            if (wid <= 0) continue;

            let appId = "";
            if (hl.wayland && hl.wayland.appId) appId = hl.wayland.appId;
            else if (ipc) appId = ipc.class || ipc.initialClass || "";
            const lower = appId.toLowerCase();
            if (lower === "quickshell" || lower === "org.quickshell" || lower.indexOf("deloway") !== -1) continue;

            const geo = root.geometry[root.addrKey(hl.address)];
            const at = geo ? [geo.x, geo.y] : (ipc && ipc.at ? ipc.at : [0, 0]);
            const size = geo ? [geo.w, geo.h] : (ipc && ipc.size ? ipc.size : [0, 0]);
            const item = {
                appId: appId,
                title: hl.title || "",
                address: hl.address || "",
                activated: hl.activated || false,
                wayland: hl.wayland || null,
                raw: hl,
                x: at[0] || 0,
                y: at[1] || 0,
                w: size[0] || 0,
                h: size[1] || 0
            };
            if (!map[wid]) map[wid] = [];
            map[wid].push(item);
        }
        // Reading order of the real layout: rows top to bottom, then left to right.
        for (const k of Object.keys(map)) {
            map[k].sort((a, b) => (Math.abs(a.y - b.y) > 120) ? a.y - b.y : a.x - b.x);
        }
        return map;
    }

    readonly property var displayWsIds: {
        const ids = [];
        for (let n = 1; n <= root.staticWsCount; n++) ids.push(n);
        for (const k of Object.keys(root.toplevelsByWs)) {
            const wid = parseInt(k);
            if (wid > root.staticWsCount && ids.indexOf(wid) < 0) ids.push(wid);
        }
        if (root.activeWsId > root.staticWsCount && ids.indexOf(root.activeWsId) < 0) ids.push(root.activeWsId);
        ids.sort((a, b) => a - b);
        return ids;
    }

    readonly property var currentWindows: root.toplevelsByWs[root.selectedWorkspaceId] || []

    // ── Actions ─────────────────────────────────────────────────────────────
    function stepWorkspace(delta) {
        const ids = root.displayWsIds;
        const idx = ids.indexOf(root.selectedWorkspaceId);
        const next = Math.max(0, Math.min(ids.length - 1, idx + delta));
        root.selectedWorkspaceId = ids[next];
    }

    function stepWindow(delta) {
        const n = root.currentWindows.length;
        if (n === 0) return;
        root.selectedWindowIndex = root.selectedWindowIndex < 0
            ? (delta > 0 ? 0 : n - 1)
            : (root.selectedWindowIndex + delta + n) % n;
    }

    function focusWindow(address) {
        if (!address) return;
        Hyprland.dispatch("focuswindow address:" + address);
        ShellState.closeOverview();
    }

    function goToWorkspace(wsId) {
        Hyprland.dispatch("workspace " + wsId);
        ShellState.closeOverview();
    }

    function activateSelection() {
        const w = root.currentWindows[root.selectedWindowIndex];
        if (w) root.focusWindow(w.address);
        else root.goToWorkspace(root.selectedWorkspaceId);
    }

    function closeSelection() {
        const w = root.currentWindows[root.selectedWindowIndex];
        if (w && w.address) Hyprland.dispatch("closewindow address:" + w.address);
    }

    function resolveIcon(appId) {
        if (!appId) return "application-x-executable";
        const app = ApplicationManager.findApp(appId);
        if (app && app.icon) return app.icon;
        return appId;           // AppIcon looks it up in the icon theme and pixmaps itself
    }

    // Workspace card under a point of the overview (drag & drop), from the cards' own
    // geometry instead of hard-coded strip positions.
    function checkDropTarget(px, py) {
        for (let i = 0; i < wsRepeater.count; i++) {
            const card = wsRepeater.itemAt(i);
            if (!card) continue;
            const p = card.mapFromItem(contentContainer, px, py);
            if (p.x >= 0 && p.y >= 0 && p.x <= card.width && p.y <= card.height) {
                root.hoveredDropWsId = card.wsId;
                return;
            }
        }
        root.hoveredDropWsId = -1;
    }

    Shortcut {
        sequence: "Super+Tab"
        enabled: ShellState.overviewOpen
        onActivated: ShellState.toggleOverview()
    }
    Shortcut {
        sequence: "Super+O"
        enabled: ShellState.overviewOpen
        onActivated: ShellState.toggleOverview()
    }

    // ── Keyboard ────────────────────────────────────────────────────────────
    Item {
        id: keyScope
        anchors.fill: parent
        focus: ShellState.overviewOpen
        Keys.onPressed: (event) => {
            if (root.draggedAddress !== "") return;
            const k = event.key;
            if (k === Qt.Key_Escape) ShellState.closeOverview();
            else if (k === Qt.Key_Left) root.stepWorkspace(-1);         // the strip is always LTR
            else if (k === Qt.Key_Right) root.stepWorkspace(1);
            else if (k === Qt.Key_Down || (k === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))) root.stepWindow(1);
            else if (k === Qt.Key_Up || k === Qt.Key_Backtab) root.stepWindow(-1);
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) root.activateSelection();
            else if (k === Qt.Key_Delete) root.closeSelection();
            else if (k >= Qt.Key_1 && k <= Qt.Key_9 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                const id = k - Qt.Key_0;
                if (root.displayWsIds.indexOf(id) >= 0) root.selectedWorkspaceId = id;
            } else return;
            event.accepted = true;
        }
    }

    // ── Scrim: dims the desktop so cards and text read on any wallpaper ─────
    Rectangle {
        id: scrim
        anchors.fill: parent
        color: Qt.alpha(Theme.notchBackground, Theme.isDark ? 0.62 : 0.55)
        opacity: ShellState.overviewOpen ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }

        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.closeOverview()
        }
    }

    // ── Content ─────────────────────────────────────────────────────────────
    Item {
        id: contentContainer
        anchors.fill: parent
        opacity: ShellState.overviewOpen ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
        // Slide, not scale: scaling resampled every live preview and all text.
        transform: Translate {
            y: ShellState.overviewOpen ? 0 : -12
            Behavior on y { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
        }

        LayoutMirroring.enabled: I18n.isRTL
        LayoutMirroring.childrenInherit: true

        // Card aspect follows the monitor so the mini layouts are true to scale.
        readonly property real monAspect: root.monitorBox.h > 0 ? root.monitorBox.w / root.monitorBox.h : 16 / 9
        readonly property int stripTop: Theme.topBarReserved + 18
        readonly property int wsCardW: Math.round(Math.min(240, Math.max(170, (width - 96 - (root.displayWsIds.length - 1) * 16) / Math.max(1, root.displayWsIds.length))))
        readonly property int wsHeader: 34
        readonly property int wsCardH: Math.round(wsHeader + (wsCardW - 16) / monAspect + 8)

        // ═══ 1. Workspace strip ═══════════════════════════════════════════
        Row {
            id: wsStrip
            anchors.horizontalCenter: parent.horizontalCenter
            y: contentContainer.stripTop
            spacing: 16
            LayoutMirroring.enabled: false          // workspace 1 on the left, like the Notch

            Repeater {
                id: wsRepeater
                model: root.displayWsIds

                Rectangle {
                    id: wsCard
                    required property int modelData
                    readonly property int wsId: modelData
                    readonly property bool isSelected: root.selectedWorkspaceId === wsId
                    readonly property bool isLiveActive: root.activeWsId === wsId
                    readonly property bool isDropTarget: root.hoveredDropWsId === wsId
                    readonly property var wsWindows: root.toplevelsByWs[wsId] || []

                    width: contentContainer.wsCardW
                    height: contentContainer.wsCardH
                    radius: Theme.radiusLarge
                    color: wsMouse.containsMouse || isDropTarget ? Theme.overviewCardHover : Theme.overviewCard
                    // Selection = selection outline (the functional accent on colour themes);
                    // a drop target gets the same outline while a window hovers over it.
                    border.color: (isSelected || isDropTarget) ? Theme.selectionOutline : Theme.overviewBorder
                    border.width: (isSelected || isDropTarget) ? 2 : 1
                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                    // Header: number, live dot (the workspace you are on), app icons.
                    RowLayout {
                        id: wsHeaderRow
                        x: 10
                        y: 8
                        width: parent.width - 20
                        height: contentContainer.wsHeader - 12
                        spacing: 8
                        LayoutMirroring.enabled: I18n.isRTL

                        Rectangle {
                            implicitWidth: 22
                            implicitHeight: 22
                            radius: 11
                            color: wsCard.isLiveActive ? Theme.accentFunctional : Theme.notchSurfaceElevated
                            Text {
                                anchors.centerIn: parent
                                text: I18n.number(wsCard.wsId)
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(12)
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                                renderType: Theme.renderType
                                color: wsCard.isLiveActive ? Theme.accentFunctionalText : Theme.notchText
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: wsCard.wsWindows.length === 0 ? I18n.tr("overview_empty") : I18n.tr("overview_workspace")
                            textFormat: Text.PlainText
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: wsCard.isSelected ? Font.DemiBold : Font.Normal
                            renderType: Theme.renderType
                            color: wsCard.isSelected ? Theme.notchText : Theme.notchTextSecondary
                            elide: Text.ElideRight
                        }

                        // Up to three app icons of the workspace, at their real colours.
                        Row {
                            spacing: -4
                            LayoutMirroring.enabled: false
                            Repeater {
                                model: wsCard.wsWindows.slice(0, 3)
                                delegate: AppIcon {
                                    required property var modelData
                                    width: Theme.iconMd
                                    height: Theme.iconMd
                                    iconSize: Theme.iconMd
                                    source: root.resolveIcon(modelData.appId)
                                }
                            }
                        }
                    }

                    // Mini layout: every window at its real position and size, scaled.
                    Rectangle {
                        id: well
                        x: 8
                        y: contentContainer.wsHeader
                        width: parent.width - 16
                        height: parent.height - contentContainer.wsHeader - 8
                        radius: Theme.radiusMedium
                        color: Theme.overviewWell
                        border.color: Theme.overviewBorder
                        border.width: 1
                        clip: true

                        readonly property real sx: width / Math.max(1, root.monitorBox.w)
                        readonly property real sy: height / Math.max(1, root.monitorBox.h)

                        Repeater {
                            model: wsCard.wsWindows.slice(0, 8)
                            delegate: Rectangle {
                                id: mini
                                required property var modelData
                                readonly property bool known: modelData.w > 0 && modelData.h > 0
                                // Windows without geometry yet (just opened) get a centred tile.
                                x: known ? Math.round((modelData.x - root.monitorBox.x) * well.sx) : Math.round(well.width * 0.3)
                                y: known ? Math.round((modelData.y - root.monitorBox.y) * well.sy) : Math.round(well.height * 0.25)
                                width: known ? Math.max(14, Math.round(modelData.w * well.sx)) : Math.round(well.width * 0.4)
                                height: known ? Math.max(10, Math.round(modelData.h * well.sy)) : Math.round(well.height * 0.5)
                                radius: Theme.radiusSmall
                                color: Theme.notchSurfaceElevated
                                border.color: modelData.activated ? Theme.notchBorderHighlight : Theme.notchBorder
                                border.width: 1
                                clip: true

                                // One still frame per opening: live capture of every mini
                                // window cost GPU for nothing (the big cards below are live).
                                ScreencopyView {
                                    id: miniCopy
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    captureSource: ShellState.overviewOpen ? (mini.modelData.wayland || mini.modelData.raw) : null
                                    live: false
                                    paintCursor: false
                                    visible: hasContent
                                }
                                AppIcon {
                                    anchors.centerIn: parent
                                    visible: !miniCopy.hasContent
                                    width: Math.min(Theme.iconLg, parent.height - 4)
                                    height: width
                                    iconSize: width
                                    source: root.resolveIcon(mini.modelData.appId)
                                }
                            }
                        }
                    }

                    MouseArea {
                        id: wsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.selectedWorkspaceId = wsCard.wsId
                        onDoubleClicked: root.goToWorkspace(wsCard.wsId)
                    }
                }
            }
        }

        // ═══ 2. Windows of the selected workspace ═════════════════════════
        Item {
            id: windowArea
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 48
            anchors.rightMargin: 48
            anchors.top: wsStrip.bottom
            anchors.topMargin: 28
            anchors.bottom: hintPill.top
            anchors.bottomMargin: 24

            readonly property int n: root.currentWindows.length
            readonly property int cols: n <= 1 ? 1 : (n <= 4 ? 2 : (n <= 9 ? 3 : 4))
            readonly property int rows: Math.max(1, Math.ceil(n / cols))
            readonly property int gap: 20
            readonly property int header: 40
            // Biggest card that fits the area, previews at the monitor's aspect.
            readonly property real cardW: {
                const byW = (width - (cols - 1) * gap) / cols;
                const byH = ((height - (rows - 1) * gap) / rows - header - 16) * contentContainer.monAspect + 16;
                return Math.max(120, Math.min(720, byW, byH));
            }
            readonly property real cardH: (cardW - 16) / contentContainer.monAspect + header + 16

            // Empty workspace
            Column {
                anchors.centerIn: parent
                visible: windowArea.n === 0
                spacing: 14

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 64
                    height: 64
                    radius: 32
                    color: Theme.overviewPanel
                    border.color: Theme.overviewBorder
                    border.width: 1
                    SymbolicIcon {
                        anchors.centerIn: parent
                        source: "window-new-symbolic"
                        iconSize: Theme.iconLg
                        iconColor: Theme.notchTextSecondary
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: I18n.tr("overview_no_windows")
                    textFormat: Text.PlainText
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(15)
                    renderType: Theme.renderType
                    color: Theme.notchText
                }
            }

            Grid {
                id: windowGrid
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                columns: windowArea.cols
                spacing: windowArea.gap
                LayoutMirroring.enabled: false      // same order as the real layout

                Repeater {
                    model: root.currentWindows

                    Rectangle {
                        id: windowCard
                        required property var modelData
                        required property int index
                        readonly property bool isKeySelected: root.selectedWindowIndex === index
                        readonly property bool isBeingDragged: root.draggedAddress === modelData.address
                        readonly property bool lit: cardMouse.containsMouse || isKeySelected

                        width: Math.round(windowArea.cardW)
                        height: Math.round(windowArea.cardH)
                        radius: Theme.radiusLarge
                        color: Theme.overviewCard
                        border.color: lit ? Theme.selectionOutline : (modelData.activated ? Theme.notchBorderHighlight : Theme.overviewBorder)
                        border.width: lit ? 2 : 1
                        opacity: isBeingDragged ? 0.35 : 1.0
                        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

                        // Header: real app icon, title, close.
                        RowLayout {
                            x: 12
                            y: 8
                            width: parent.width - 24
                            height: windowArea.header - 12
                            spacing: 10
                            LayoutMirroring.enabled: I18n.isRTL

                            AppIcon {
                                implicitWidth: Theme.iconLg
                                implicitHeight: Theme.iconLg
                                iconSize: Theme.iconLg
                                source: root.resolveIcon(windowCard.modelData.appId)
                            }
                            Text {
                                Layout.fillWidth: true
                                text: windowCard.modelData.title || windowCard.modelData.appId || ""
                                textFormat: Text.PlainText
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(13)
                                font.weight: Font.DemiBold
                                renderType: Theme.renderType
                                color: Theme.notchText
                                elide: Text.ElideRight
                            }
                            Rectangle {
                                implicitWidth: 26
                                implicitHeight: 26
                                radius: 13
                                visible: windowCard.lit || closeMouse.containsMouse
                                color: closeMouse.containsMouse ? Theme.danger : Theme.notchSurfaceElevated
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                SymbolicIcon {
                                    anchors.centerIn: parent
                                    source: "window-close-symbolic"
                                    iconSize: Theme.iconSm
                                    iconColor: closeMouse.containsMouse ? Theme.textOnDanger : Theme.notchText
                                }
                                MouseArea {
                                    id: closeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (windowCard.modelData.address) Hyprland.dispatch("closewindow address:" + windowCard.modelData.address)
                                }
                            }
                        }

                        // Live preview, letterboxed at the window's own aspect.
                        Rectangle {
                            id: previewBox
                            x: 8
                            y: windowArea.header
                            width: parent.width - 16
                            height: parent.height - windowArea.header - 8
                            radius: Theme.radiusMedium
                            color: Theme.overviewWell
                            clip: true

                            ScreencopyView {
                                id: screencopy
                                anchors.centerIn: parent
                                readonly property real aspect: (sourceSize.width > 0 && sourceSize.height > 0) ? sourceSize.width / sourceSize.height : previewBox.width / Math.max(1, previewBox.height)
                                width: Math.round(Math.min(previewBox.width, previewBox.height * aspect))
                                height: Math.round(Math.min(previewBox.height, previewBox.width / aspect))
                                captureSource: ShellState.overviewOpen ? (windowCard.modelData.wayland || windowCard.modelData.raw) : null
                                live: ShellState.overviewOpen
                                paintCursor: false
                                visible: hasContent
                            }
                            AppIcon {
                                anchors.centerIn: parent
                                visible: !screencopy.hasContent
                                width: 48
                                height: 48
                                iconSize: 48
                                source: root.resolveIcon(windowCard.modelData.appId)
                            }
                        }

                        // Click focuses; drag onto a workspace card moves the window there.
                        MouseArea {
                            id: cardMouse
                            anchors.fill: parent
                            z: -1
                            hoverEnabled: true
                            cursorShape: root.draggedAddress !== "" ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                            property real startX: 0
                            property real startY: 0
                            property bool isDragging: false

                            onEntered: root.selectedWindowIndex = windowCard.index
                            onPressed: (mouse) => { startX = mouse.x; startY = mouse.y; isDragging = false; }
                            onPositionChanged: (mouse) => {
                                if (!pressed) return;
                                if (!isDragging && (Math.abs(mouse.x - startX) > 10 || Math.abs(mouse.y - startY) > 10)) {
                                    isDragging = true;
                                    root.draggedAddress = windowCard.modelData.address;
                                    root.draggedTitle = windowCard.modelData.title;
                                    root.draggedAppId = windowCard.modelData.appId;
                                }
                                if (isDragging) {
                                    const p = mapToItem(contentContainer, mouse.x, mouse.y);
                                    dragGhost.x = p.x - dragGhost.width / 2;
                                    dragGhost.y = p.y - dragGhost.height / 2;
                                    root.checkDropTarget(p.x, p.y);
                                }
                            }
                            onReleased: {
                                if (isDragging) {
                                    if (root.hoveredDropWsId > 0 && root.hoveredDropWsId !== root.selectedWorkspaceId)
                                        Hyprland.dispatch("movetoworkspacesilent " + root.hoveredDropWsId + ",address:" + windowCard.modelData.address);
                                    root.draggedAddress = "";
                                    root.hoveredDropWsId = -1;
                                    isDragging = false;
                                } else {
                                    root.focusWindow(windowCard.modelData.address);
                                }
                            }
                            onCanceled: {
                                root.draggedAddress = "";
                                root.hoveredDropWsId = -1;
                                isDragging = false;
                            }
                        }
                    }
                }
            }
        }

        // ═══ 3. Hint ══════════════════════════════════════════════════════
        Rectangle {
            id: hintPill
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.max(28, Theme.dockClearance)
            implicitWidth: hintRow.implicitWidth + 32
            implicitHeight: 36
            radius: 18
            color: Theme.overviewPanel
            border.color: Theme.overviewBorder
            border.width: 1

            RowLayout {
                id: hintRow
                anchors.centerIn: parent
                spacing: 10
                Text {
                    text: I18n.tr("overview_hint")
                    textFormat: Text.PlainText
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    renderType: Theme.renderType
                    color: Theme.notchTextSecondary
                }
                Rectangle {
                    implicitWidth: escText.implicitWidth + 12
                    implicitHeight: 20
                    radius: 5
                    color: Theme.notchSurfaceElevated
                    Text {
                        id: escText
                        anchors.centerIn: parent
                        text: "Esc"
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(12)
                        font.weight: Font.DemiBold
                        renderType: Theme.renderType
                        color: Theme.notchText
                    }
                }
            }
        }

        // ═══ 4. Drag ghost ════════════════════════════════════════════════
        Rectangle {
            id: dragGhost
            visible: root.draggedAddress !== ""
            width: 200
            height: 64
            radius: Theme.radiusLarge
            color: Theme.overviewHint
            border.color: Theme.selectionOutline
            border.width: 2
            z: 999

            RowLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10
                AppIcon {
                    implicitWidth: 32
                    implicitHeight: 32
                    iconSize: 32
                    source: root.resolveIcon(root.draggedAppId)
                }
                Text {
                    Layout.fillWidth: true
                    text: root.draggedTitle || root.draggedAppId
                    textFormat: Text.PlainText
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    renderType: Theme.renderType
                    color: Theme.notchText
                    elide: Text.ElideRight
                }
            }
        }
    }
}

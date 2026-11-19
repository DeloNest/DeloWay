import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../services"

// Dock: Apps button + pinned favourites + running apps + trash, on the bottom, left or right edge.
//
// Layout contract: every slot has a FIXED size; press, launch bounce and drag-to-reorder
// are transforms only, so the row never reflows and can't jitter. Hover shows a faint
// plate behind the icon and nothing moves.
// Delegates are keyed by app id (ScriptModel of strings), so they survive window
// events and state changes (focus, minimize, urgent) animate instead of re-creating.
//
// Modes (Settings → Dock): always | autohide | disabled
//   autohide     hidden unless the pointer reaches the edge or the dock, or the App
//                Drawer is open (it opens above the dock)
PanelWindow {
    id: root

    required property ShellScreen targetScreen
    screen: targetScreen

    // ── Placement (Settings → Dock → Position) ───────────────────────────
    readonly property string edge: ["left", "right"].indexOf(ConfigManager.dockPosition) >= 0 ? ConfigManager.dockPosition : "bottom"
    readonly property bool isVertical: edge !== "bottom"
    // Unit vector pointing *away* from the screen edge (into the screen).
    readonly property int inwardX: edge === "left" ? 1 : (edge === "right" ? -1 : 0)
    readonly property int inwardY: edge === "bottom" ? -1 : 0

    anchors {
        bottom: true
        top: root.isVertical
        left: root.edge !== "right"
        right: root.edge !== "left"
    }

    // ── Visibility state machine ─────────────────────────────────────────
    readonly property string dockMode: ConfigManager.dockMode
    readonly property bool isAutoHide: dockMode === "autohide"
    readonly property bool hidesItself: isAutoHide

    property bool revealed: false          // edge/dock hover reveal (auto modes)
    property bool dockHovered: false
    readonly property bool isMenuOpen: dockContextMenu.visible
    readonly property bool drawerOpen: ShellState.appDrawerOpen
    readonly property bool dockVisible: !ShellState.shellHidden
        && (!hidesItself || revealed || dockHovered || isMenuOpen || drawerOpen)

    visible: !ShellState.shellHidden
    exclusionMode: (hidesItself || ShellState.shellHidden) ? ExclusionMode.Ignore : ExclusionMode.Normal
    exclusiveZone: (hidesItself || ShellState.shellHidden) ? 0 : Theme.dockExclusiveZoneFor(dockH)

    // ── Geometry ─────────────────────────────────────────────────────────
    readonly property int iconSz: Theme.dockIconSize
    readonly property int dockH: Theme.dockHeight
    readonly property int slotLen: iconSz + 8            // slot length along the dock axis
    readonly property int slotGap: 6
    // Follows Settings → Appearance → corner radius, capped at a full pill.
    readonly property int cardRadius: Math.round(Math.min(dockH / 2, Theme.radiusDock))

    // The card and its gap to the edge: nothing grows on hover, so no headroom. (No hover
    // labels either: the app menu is its own popup surface.)
    implicitHeight: dockH + 12 + slideWrapper.edgeOffset
    implicitWidth: root.isVertical ? dockH + 12 + slideWrapper.edgeOffset : 0
    color: "transparent"

    WlrLayershell.namespace: "deloway:dock"
    WlrLayershell.layer: WlrLayer.Top
    // Never takes keyboard focus. (Toggling layer keyboard interactivity at runtime
    // re-creates the surface and would destroy the context-menu popup.)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Union: the dock card while shown, plus (auto modes) a 2px reveal strip on the
    // edge that stays live while shown, so there's no reveal/hide feedback loop.
    mask: Region {
        item: root.dockVisible ? dockHitBox : triggerStrip
        regions: [ Region { item: triggerStrip } ]
    }

    // ── Reveal / hide hysteresis ─────────────────────────────────────────
    Timer {
        id: showTimer
        interval: 160
        onTriggered: if (root.hidesItself) root.revealed = true
    }
    Timer {
        id: hideTimer
        interval: 420
        onTriggered: {
            if (!root.dockHovered && !triggerHover.hovered && !root.isMenuOpen)
                root.revealed = false;
        }
    }
    onDockModeChanged: {
        showTimer.stop();
        hideTimer.stop();
        root.revealed = false;
    }
    onIsMenuOpenChanged: {
        if (!isMenuOpen && !root.dockHovered && !triggerHover.hovered) hideTimer.restart();
    }
    onDrawerOpenChanged: {
        if (!drawerOpen && !root.dockHovered && !triggerHover.hovered) hideTimer.restart();
    }

    // Pointer over the dock: the gap to the edge (dockHitBox) or the card and its slots
    // (slideWrapper). The slots' MouseAreas take the hover from the hit box, a sibling
    // under them, so its handler alone lost the pointer on every icon: the dock hid,
    // slid out from under the pointer, the hit box saw it again, and it came back.
    // A HoverHandler on the slots' ancestor keeps seeing the pointer over them.
    readonly property bool pointerOnDock: dockHoverHandler.hovered || cardHoverHandler.hovered
    onPointerOnDockChanged: {
        root.dockHovered = pointerOnDock;
        if (pointerOnDock) {
            showTimer.stop();
            hideTimer.stop();
            if (root.hidesItself) root.revealed = true;
        } else if (root.hidesItself && !triggerHover.hovered && !root.isMenuOpen) {
            hideTimer.restart();
        }
    }

    // ── Models (keyed by app id → delegates persist across window events) ─
    readonly property var entryById: {
        const m = {};
        for (const e of ApplicationManager.dockApps) m[e.id] = e;
        return m;
    }
    ScriptModel {
        id: pinnedModel
        values: ApplicationManager.dockApps.filter(e => e.pinned).map(e => e.id)
    }
    ScriptModel {
        id: runningModel
        values: ApplicationManager.dockApps.filter(e => !e.pinned).map(e => e.id)
    }

    // ── Reordering pinned apps by dragging (shared by every slot) ─────────
    // Press a pinned app and move it along the dock: the others step aside, the order is
    // saved on release (ApplicationManager.movePinned). A drag never counts as a click.
    property string dragKey: ""            // the pinned app being dragged
    property int dragFrom: -1
    property real dragDelta: 0             // pointer travel along the dock axis, in pixels
    property bool dropping: false          // the new order is being applied: no slide-back
    readonly property real pinStep: slotLen + slotGap
    // Screen direction of a higher index: an Arabic horizontal dock runs right to left.
    readonly property int pinDir: (I18n.isRTL && !isVertical) ? -1 : 1
    readonly property int dragTo: {
        if (dragKey === "") return -1;
        const last = pinnedModel.values.length - 1;
        return Math.max(0, Math.min(last, dragFrom + Math.round(pinDir * dragDelta / pinStep)));
    }

    // Slots a pinned app steps aside by, to open the gap where the dragged one would land.
    function pinShift(index) {
        if (dragKey === "" || index < 0 || index === dragFrom) return 0;
        if (dragFrom < dragTo && index > dragFrom && index <= dragTo) return -1;
        if (dragFrom > dragTo && index >= dragTo && index < dragFrom) return 1;
        return 0;
    }
    function alongOf(area, mouse) {
        const p = area.mapToItem(dockLayout, mouse.x, mouse.y);
        return root.isVertical ? p.y : p.x;
    }
    function cancelDrag() {
        root.dragKey = "";
        root.dragFrom = -1;
        root.dragDelta = 0;
    }
    function finishDrag() {
        if (root.dragKey === "") return;
        const from = root.dragFrom, to = root.dragTo;
        if (to < 0 || to === from) { root.cancelDrag(); return; }   // slides back
        // Hold the slots where they are until the reordered model lays them out there.
        root.dropping = true;
        dropTimeout.restart();
        ApplicationManager.movePinned(from, to);
    }
    Connections {
        target: pinnedModel
        function onValuesChanged() {
            if (!root.dropping) return;
            root.cancelDrag();
            Qt.callLater(() => root.dropping = false);
        }
    }
    Timer {
        id: dropTimeout
        interval: 600
        onTriggered: if (root.dropping) { root.cancelDrag(); root.dropping = false; }
    }

    // ── Reveal strip on the docked edge ──────────────────────────────────
    Item {
        id: triggerStrip
        x: root.edge === "right" ? parent.width - width : 0
        y: root.edge === "bottom" ? parent.height - height : 0
        width: !root.hidesItself ? 0 : (root.isVertical ? (root.dockVisible ? 12 : 5) : parent.width)
        height: !root.hidesItself ? 0 : (root.isVertical ? parent.height : (root.dockVisible ? 12 : 5))

        HoverHandler {
            id: triggerHover
            onHoveredChanged: {
                if (hovered) {
                    hideTimer.stop();
                    if (!root.dockVisible) showTimer.restart();
                } else {
                    showTimer.stop();
                    if (root.hidesItself && !root.dockHovered && !root.isMenuOpen) hideTimer.restart();
                }
            }
        }
    }

    // ── Hit box: the card plus the gap to the edge ───────────────────────
    Item {
        id: dockHitBox
        x: root.edge === "left" ? 0
           : (root.edge === "right" ? slideWrapper.x : Math.round((parent.width - width) / 2))
        y: root.isVertical ? Math.round((parent.height - height) / 2) : slideWrapper.y
        width: root.isVertical ? (root.edge === "left" ? slideWrapper.x + slideWrapper.width : parent.width - slideWrapper.x)
                               : slideWrapper.width
        height: root.isVertical ? slideWrapper.height : parent.height - slideWrapper.y

        HoverHandler { id: dockHoverHandler }   // → root.pointerOnDock
    }

    // ── Slide container ──────────────────────────────────────────────────
    Item {
        id: slideWrapper
        width: root.isVertical ? root.dockH + 12 : dockCard.width + 24
        height: root.isVertical ? dockCard.height + 24 : root.dockH + 12
        // The card sits 6px inside the wrapper: Theme.dockEdgeMargin from the screen edge.
        readonly property int edgeOffset: Theme.dockEdgeMargin - 6
        x: root.edge === "left" ? edgeOffset : (root.edge === "right" ? parent.width - width - edgeOffset : Math.round((parent.width - width) / 2))
        y: root.isVertical ? Math.round((parent.height - height) / 2) : parent.height - height - edgeOffset

        HoverHandler { id: cardHoverHandler }   // → root.pointerOnDock

        // Slide fully past the edge; opacity trails slightly so nothing lingers at the edge.
        readonly property real hiddenOffset: root.dockVisible ? 0 : root.dockH + 30
        opacity: root.dockVisible ? 1 : 0
        Behavior on opacity {
            NumberAnimation { duration: root.dockVisible ? 180 : 260; easing.type: Easing.OutCubic }
        }
        transform: Translate {
            x: -root.inwardX * slideWrapper.hiddenOffset
            y: -root.inwardY * slideWrapper.hiddenOffset
            Behavior on x { NumberAnimation { duration: root.dockVisible ? 300 : 240; easing.type: root.dockVisible ? Easing.OutQuint : Easing.InOutCubic } }
            Behavior on y { NumberAnimation { duration: root.dockVisible ? 300 : 240; easing.type: root.dockVisible ? Easing.OutQuint : Easing.InOutCubic } }
        }

        // ── Card: glass fill, 1px border, compositor blur ────────────────
        Rectangle {
            id: dockCard
            width: root.isVertical ? root.dockH : dockLayout.implicitWidth + 20
            height: root.isVertical ? dockLayout.implicitHeight + 20 : root.dockH
            x: root.edge === "left" ? 6 : (root.edge === "right" ? parent.width - width - 6 : Math.round((parent.width - width) / 2))
            y: root.isVertical ? Math.round((parent.height - height) / 2) : parent.height - height - 6

            color: Theme.dockGlass
            radius: root.cardRadius
            border.color: Theme.dockBorder
            border.width: 1
            Behavior on color { ColorAnimation { duration: Theme.motionThemeFade; easing.type: Theme.easingTheme } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionThemeFade; easing.type: Theme.easingTheme } }
            Behavior on width { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }
            Behavior on height { NumberAnimation { duration: Theme.motionBase; easing.type: Theme.easingEnter } }

            // Empty dock area: a click dismisses an open app menu. (No wheel binding: scrolling
            // over the dock must never open the App Drawer — Super or the Apps button do.)
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: dockContextMenu.hide()
            }

            GridLayout {
                id: dockLayout
                anchors.centerIn: parent
                flow: root.isVertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
                rowSpacing: root.slotGap
                columnSpacing: root.slotGap
                // Arabic: a horizontal dock starts from the right, like the rest of the shell.
                LayoutMirroring.enabled: I18n.isRTL && !root.isVertical
                LayoutMirroring.childrenInherit: true

                // 0 · Apps button (opens the Start-style App Drawer)
                DockSlot {
                    isLauncher: true
                    appKey: "__apps__"
                }

                // 1 · Pinned favourites
                Repeater {
                    model: pinnedModel
                    delegate: DockSlot {
                        required property string modelData
                        required property int index
                        appKey: modelData
                        pinIndex: index
                        entry: root.entryById[modelData] || null
                    }
                }

                // Faint separator: pinned | running (only when both groups exist)
                Rectangle {
                    visible: pinnedModel.values.length > 0 && runningModel.values.length > 0
                    Layout.alignment: Qt.AlignCenter
                    Layout.preferredWidth: root.isVertical ? Math.round(root.iconSz * 0.55) : 1
                    Layout.preferredHeight: root.isVertical ? 1 : Math.round(root.iconSz * 0.55)
                    color: Theme.dockDividerFaint
                }

                // 2 · Running, not pinned
                Repeater {
                    model: runningModel
                    delegate: DockSlot {
                        required property string modelData
                        appKey: modelData
                        entry: root.entryById[modelData] || null
                    }
                }

                // Divider before the trash
                Rectangle {
                    visible: ConfigManager.dockShowTrash
                    Layout.alignment: Qt.AlignCenter
                    Layout.preferredWidth: root.isVertical ? Math.round(root.iconSz * 0.66) : 1
                    Layout.preferredHeight: root.isVertical ? 1 : Math.round(root.iconSz * 0.66)
                    Layout.leftMargin: root.isVertical ? 0 : 2
                    Layout.rightMargin: root.isVertical ? 0 : 2
                    Layout.topMargin: root.isVertical ? 2 : 0
                    Layout.bottomMargin: root.isVertical ? 2 : 0
                    color: Theme.dockDivider
                }

                // 3 · Trash
                DockSlot {
                    visible: ConfigManager.dockShowTrash
                    isTrash: true
                    appKey: "__trash__"
                }
            }
        }
    }

    // Shared app menu (same component as the App Drawer).
    AppContextMenu {
        id: dockContextMenu
        hostWindow: root
    }

    // ═════════════════════════════════════════════════════════════════════
    // One dock slot (app or trash). Fixed size; all motion is transform-only.
    // ═════════════════════════════════════════════════════════════════════
    component DockSlot: Item {
        id: slot

        property string appKey: ""
        property var entry: null
        property bool isTrash: false
        property bool isLauncher: false
        property int pinIndex: -1              // place among the pinned apps, -1 when not pinned
        readonly property bool isApp: !isTrash && !isLauncher

        // The Apps button reuses the "running + focused" indicator while the drawer is open.
        readonly property bool running: isLauncher ? ShellState.appDrawerOpen : (isApp && Boolean(entry && entry.running))
        readonly property bool active: isLauncher ? ShellState.appDrawerOpen : (isApp && Boolean(entry && entry.isActive))
        readonly property bool urgent: isApp && Boolean(entry && entry.urgent)
        readonly property bool allMinimized: isApp && Boolean(entry && entry.allMinimized)
        readonly property int windowCount: (isApp && entry && entry.windowCount) ? entry.windowCount : 0
        property bool launching: false

        implicitWidth: root.isVertical ? root.dockH : root.slotLen
        implicitHeight: root.isVertical ? root.slotLen : root.dockH
        Layout.preferredWidth: implicitWidth
        Layout.preferredHeight: implicitHeight
        Layout.alignment: Qt.AlignCenter
        z: dragging ? 10 : 1

        // Drag-to-reorder: the dragged slot follows the pointer, the others step aside.
        readonly property bool dragging: root.dragKey !== "" && root.dragKey === appKey
        property real shift: dragging ? root.dragDelta : root.pinStep * root.pinDir * root.pinShift(pinIndex)
        Behavior on shift {
            enabled: !slot.dragging && !root.dropping
            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
        }
        transform: Translate {
            x: root.isVertical ? 0 : slot.shift
            y: root.isVertical ? slot.shift : 0
        }

        onRunningChanged: if (running) launching = false
        Timer { id: launchTimeout; interval: 6000; onTriggered: slot.launching = false }

        // Tonal plate (Windows 11 style): the focused app's well, a fainter one on hover,
        // a little stronger when the focused app is hovered. No motion, no scaling.
        readonly property bool hovered: slotMouse.containsMouse && root.dragKey === ""
        Rectangle {
            anchors.centerIn: parent
            width: root.iconSz + 8
            height: root.iconSz + 8
            radius: Math.min(width / 2, Math.round(root.cardRadius * 0.62))
            color: slot.active ? (slot.hovered ? Theme.dockActiveWellHover : Theme.dockActiveWell)
                               : Theme.dockHoverWell
            opacity: (slot.active || slot.hovered) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        // ── Icon (press + launch bounce; hover only lights the plate) ────
        Item {
            id: iconBox
            anchors.centerIn: parent
            width: root.iconSz
            height: root.iconSz

            property real pressScale: slotMouse.pressed ? 0.90 : 1.0
            Behavior on pressScale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
            property real bounce: 0

            transformOrigin: root.edge === "left" ? Item.Left : (root.edge === "right" ? Item.Right : Item.Bottom)
            scale: pressScale
            transform: Translate {
                x: root.inwardX * iconBox.bounce
                y: root.inwardY * iconBox.bounce
            }
            opacity: slot.allMinimized ? 0.72 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.motionBase } }

            SequentialAnimation {
                id: bounceAnim
                NumberAnimation { target: iconBox; property: "bounce"; to: 10; duration: 200; easing.type: Easing.OutQuad }
                NumberAnimation { target: iconBox; property: "bounce"; to: 0; duration: 380; easing.type: Easing.OutBounce }
            }

            // Apps button: monochrome grid glyph on a tile the size of an app icon
            Rectangle {
                anchors.fill: parent
                anchors.margins: Math.round(root.iconSz * 0.06)
                visible: slot.isLauncher
                radius: Math.round(width * 0.26)
                color: Theme.notchSurface
                border.color: Theme.notchBorder
                border.width: 1
                // 3×3 dot grid drawn in QML: theme-independent and always monochrome.
                Grid {
                    anchors.centerIn: parent
                    columns: 3
                    readonly property int cell: Math.max(4, Math.round(root.iconSz * 0.10))
                    spacing: Math.max(3, Math.round(root.iconSz * 0.065))
                    Repeater {
                        model: 9
                        Rectangle {
                            width: parent.cell
                            height: parent.cell
                            radius: Math.round(parent.cell * 0.3)
                            color: Theme.notchText
                        }
                    }
                }
            }
            AppIcon {
                anchors.fill: parent
                visible: slot.isApp
                iconSize: root.iconSz
                source: slot.entry ? slot.entry.icon : ""
            }
            Image {
                anchors.centerIn: parent
                visible: slot.isTrash
                width: Math.round(parent.width * 0.92)
                height: width
                source: slot.isTrash ? "file://" + ConfigManager.projectDir + "/assets/icons/apps/deloway-trash.svg" : ""
                sourceSize.width: width * 2
                sourceSize.height: height * 2
                smooth: true
                fillMode: Image.PreserveAspectFit
            }
        }

        // ── Running indicator: pill hugging the docked edge ──────────────
        //   focused      long bright pill
        //   running      short dim pill (a bit longer with several windows)
        //   minimized    same, faded
        //   urgent       6px pulsing danger dot (semantic colour, ≤ 8px)
        //   launching    breathing dim dot until the first window maps
        Item {
            id: indicator
            // Settings → Dock → indicator: every running app, the active one only, or none.
            // An app asking for attention (urgent, red) always shows.
            visible: !slot.isTrash && (slot.running || slot.launching)
                     && (slot.urgent || ConfigManager.dockIndicator === "all"
                         || (ConfigManager.dockIndicator === "active" && slot.active))
            readonly property real len: slot.urgent ? 6
                : slot.active ? Math.round(root.iconSz * 0.38)
                : (slot.windowCount > 1 ? 11 : 5)
            readonly property real thick: slot.urgent ? 6 : 3
            // Anchored against the edge, centred along the axis.
            width: root.isVertical ? thick : len
            height: root.isVertical ? len : thick
            x: root.edge === "left" ? 3 : (root.edge === "right" ? parent.width - width - 3 : Math.round((parent.width - width) / 2))
            y: root.isVertical ? Math.round((parent.height - height) / 2) : parent.height - height - 3
            Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
            Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }

            opacity: slot.allMinimized ? 0.45 : 1
            Behavior on opacity { NumberAnimation { duration: Theme.motionBase } }

            Rectangle {
                id: pill
                anchors.fill: parent
                radius: Math.min(width, height) / 2
                color: slot.urgent ? Theme.colors.urgent : (slot.active ? Theme.dockIndicator : Theme.dockIndicatorIdle)
                Behavior on color { ColorAnimation { duration: Theme.motionBase } }

                SequentialAnimation on opacity {
                    running: slot.urgent || (slot.launching && !slot.running)
                    loops: Animation.Infinite
                    alwaysRunToEnd: true
                    NumberAnimation { to: 0.35; duration: 520; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 520; easing.type: Easing.InOutSine }
                }
            }
        }

        // ── Input ────────────────────────────────────────────────────────
        // Extends over half the gap on each side so hover never drops between icons.
        MouseArea {
            id: slotMouse
            anchors.fill: parent
            anchors.leftMargin: root.isVertical ? 0 : -root.slotGap / 2
            anchors.rightMargin: root.isVertical ? 0 : -root.slotGap / 2
            anchors.topMargin: root.isVertical ? -root.slotGap / 2 : 0
            anchors.bottomMargin: root.isVertical ? -root.slotGap / 2 : 0
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            preventStealing: true
            cursorShape: slot.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor

            // Hover = the plate only, no floating labels. The name stays available to
            // assistive tech.
            Accessible.role: Accessible.Button
            Accessible.name: slot.isTrash ? I18n.tr("trash_title")
                           : slot.isLauncher ? I18n.tr("app_menu_title")
                           : (slot.entry ? (slot.entry.name || slot.entry.id) : "")

            // Drag-to-reorder (pinned apps, left button): starts after 8px along the dock.
            property real pressAlong: 0
            property bool dragged: false
            onPressed: (mouse) => {
                slotMouse.dragged = false;
                slotMouse.pressAlong = root.alongOf(slotMouse, mouse);
            }
            onPositionChanged: (mouse) => {
                if (slot.pinIndex < 0 || !(slotMouse.pressedButtons & Qt.LeftButton) || root.dropping) return;
                const d = root.alongOf(slotMouse, mouse) - slotMouse.pressAlong;
                if (!slot.dragging) {
                    if (Math.abs(d) < 8 || root.dragKey !== "") return;
                    slotMouse.dragged = true;
                    dockContextMenu.hide();
                    root.dragFrom = slot.pinIndex;
                    root.dragKey = slot.appKey;
                }
                root.dragDelta = d;
            }
            onReleased: if (slot.dragging) root.finishDrag()
            onCanceled: if (slot.dragging) root.cancelDrag()

            onClicked: (mouse) => {
                if (slotMouse.dragged) return;
                if (slot.isTrash) {
                    if (mouse.button === Qt.LeftButton) ApplicationManager.run(["xdg-open", "trash://"]);
                    return;
                }
                if (slot.isLauncher) {
                    dockContextMenu.hide();
                    if (mouse.button === Qt.LeftButton) ShellState.toggleAppDrawer(root.targetScreen);
                    return;
                }
                if (!slot.entry) return;
                if (mouse.button === Qt.RightButton) {
                    dockContextMenu.openFor(slot.entry, slot,
                        root.edge === "left" ? "right" : (root.edge === "right" ? "left" : "above"));
                    return;
                }
                dockContextMenu.hide();
                if (mouse.button === Qt.MiddleButton) {
                    ApplicationManager.newWindow(slot.entry);
                    slot.launching = !slot.running;
                    if (slot.launching) launchTimeout.restart();
                    bounceAnim.restart();
                    return;
                }
                if (!slot.running) {
                    slot.launching = true;
                    launchTimeout.restart();
                    bounceAnim.restart();
                }
                ApplicationManager.clickDockApp(slot.entry);
            }
        }

        Component.onDestruction: if (slot.dragging) root.cancelDrag()
    }
}

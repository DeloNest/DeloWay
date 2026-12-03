import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../theme"
import "../services"

// WorkspaceIndicator — Dynamic workspace dots/icons/pills for the smart notch.
// Event-driven: Hyprland.toplevels + Hyprland.rawEvent + Hyprland.focusedWorkspace.
// OLED identity: Theme tokens only. Wheel scroll is consumed by the Notch.
Item {
    id: root

    property var    hyprMonitor:    null
    property int    staticCount:    ConfigManager.workspacesCount   // default 5
    property string indicatorStyle: "icons"          // "icons" | "numbers_icons"
    property bool   reduceMotion:   false

    implicitWidth:  wsRow.implicitWidth
    implicitHeight: wsRow.implicitHeight

    // ── Live active workspace ─────────────────────────────────────────────
    readonly property var activeWsObj: root.hyprMonitor ? root.hyprMonitor.activeWorkspace : null
    readonly property int activeWsId:  activeWsObj ? activeWsObj.id : (Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1)

    onActiveWsIdChanged: coalesceTimer.restart()
    onIndicatorStyleChanged: coalesceTimer.restart()
    onStaticCountChanged: coalesceTimer.restart()

    // ── Coalesced state ───────────────────────────────────────────────────
    property var displayIds: [1]
    property var topsByWs: ({})

    // Single-shot 16ms timer: collapses rapid bursts of Hyprland events into 1 update per frame
    Timer {
        id: coalesceTimer
        interval: 16
        repeat: false
        onTriggered: root.recalculate()
    }

    // Hyprland IPC event listener (event-driven, zero polling)
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const n = event.name;
            if (n === "movewindow" || n === "movewindowv2" || n === "workspace"
                || n === "workspacev2" || n === "activewindow" || n === "activewindowv2"
                || n === "closewindow" || n === "openwindow" || n === "focusedmon") {
                coalesceTimer.restart();
            }
        }
    }

    // Monitor changes to Hyprland.toplevels
    Connections {
        target: Hyprland.toplevels
        function onValuesChanged() {
            coalesceTimer.restart();
        }
    }

    Component.onCompleted: root.recalculate()

    function recalculate() {
        const _list = Hyprland.toplevels.values;
        const map   = {};
        for (let i = 0; i < _list.length; i++) {
            const hl = _list[i];
            if (!hl) continue;

            let wid = 0;
            if (hl.workspace && hl.workspace.id !== undefined) {
                wid = hl.workspace.id;
            } else if (hl.lastIpcObject && hl.lastIpcObject.workspace && hl.lastIpcObject.workspace.id !== undefined) {
                wid = hl.lastIpcObject.workspace.id;
            }
            if (wid <= 0) continue;

            let appId = "";
            if (hl.wayland && hl.wayland.appId) {
                appId = hl.wayland.appId;
            } else if (hl.lastIpcObject) {
                appId = hl.lastIpcObject.class || hl.lastIpcObject.initialClass || "";
            }

            // Ignore DeloWay's own surfaces / windows
            const lowerApp = appId.toLowerCase();
            if (lowerApp === "quickshell" || lowerApp === "org.quickshell" || lowerApp.indexOf("deloway") !== -1)
                continue;

            const item = {
                appId:     appId,
                title:     hl.title || "",
                activated: hl.activated || false,
                address:   hl.address || "",
                close: function() {
                    if (hl.wayland && hl.wayland.close) {
                        hl.wayland.close();
                    } else if (hl.address) {
                        Hyprland.dispatch("closewindow address:" + hl.address);
                    }
                }
            };

            if (!map[wid]) map[wid] = [];
            map[wid].push(item);
        }

        // Visible workspaces: 1 … staticCount always (Settings → Advanced → number of
        // workspaces), plus any higher workspace that has windows or is active.
        const act = root.activeWsId;
        const visibleMap = {};
        for (let n = 1; n <= root.staticCount; n++) visibleMap[n] = true;
        if (act > 0) visibleMap[act] = true;
        for (const key of Object.keys(map)) {
            const wid = parseInt(key);
            if (wid > 0 && map[wid] && map[wid].length > 0) visibleMap[wid] = true;
        }

        const ids = [];
        for (const key of Object.keys(visibleMap)) {
            ids.push(parseInt(key));
        }
        ids.sort((a, b) => a - b);

        if (ids.length === 0) {
            ids.push(act > 0 ? act : 1);
        }

        root.topsByWs = map;
        if (!arraysEqual(root.displayIds, ids)) {
            root.displayIds = ids;
        }
    }

    function arraysEqual(a, b) {
        if (!a || !b || a.length !== b.length) return false;
        for (let i = 0; i < a.length; i++) {
            if (a[i] !== b[i]) return false;
        }
        return true;
    }

    // ── Helpers ──────────────────────────────────────────────────────────
    function iconForToplevel(top) {
        if (!top || !top.appId) return "";
        const app = ApplicationManager.findApp(top.appId);
        return app ? (app.icon || top.appId) : top.appId;
    }

    // Returns the primary toplevel (activated window first, else tops[0])
    function primaryToplevel(tops) {
        if (!tops || tops.length === 0) return null;
        for (const t of tops) { if (t && t.activated) return t; }
        return tops[0];
    }

    // Returns the secondary toplevel (different app if possible, else null: strictly one icon per app)
    function secondaryToplevel(tops) {
        if (!tops || tops.length < 2) return null;
        const primary = primaryToplevel(tops);
        if (!primary) return null;
        const pAppId = (primary.appId || "").toLowerCase();
        const pIcon = iconForToplevel(primary);
        for (const t of tops) {
            if (!t || t === primary) continue;
            const tAppId = (t.appId || "").toLowerCase();
            if (tAppId && pAppId && tAppId === pAppId) continue;
            const sIcon = iconForToplevel(t);
            if (sIcon && sIcon === pIcon) continue;
            return t;
        }
        return null;
    }

    // No wheel handler here on purpose: scrolling over the workspace dots falls through to
    // the Notch, where scroll-down expands and scroll-up collapses (same as every capsule).
    // Workspaces switch by clicking a dot (or Super+number).

    // ── Row ───────────────────────────────────────────────────────────────
    RowLayout {
        id: wsRow
        spacing:         Theme.wsIndicatorSpacing
        // Always LTR (workspace 1 on the left), pinned locally: a layoutDirection alone
        // is flipped by any mirrored ancestor.
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true

        Repeater {
            model: root.displayIds

            delegate: WorkspaceItem {
                required property int modelData

                readonly property var myTops:      root.topsByWs[modelData] || []
                readonly property var myPrimary:   root.primaryToplevel(myTops)
                readonly property var mySecondary: root.secondaryToplevel(myTops)

                wsId:          modelData
                isActive:      modelData === root.activeWsId
                hasTops:       myTops.length > 0
                tops:          myTops
                style:         root.indicatorStyle
                primaryIcon:   root.iconForToplevel(myPrimary)
                secondaryIcon: root.iconForToplevel(mySecondary)
                reduceMotion:  root.reduceMotion

                onSwitchRequested:   (id) => Hyprland.dispatch("workspace " + id)
                onCloseAllRequested: (id) => {
                    for (const t of myTops) { if (t && t.close) t.close(); }
                }
            }
        }
    }
}

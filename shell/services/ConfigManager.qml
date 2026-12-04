pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "."
import "../theme"

Item {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || "/home"
    // Repo root: DELOWAY_DIR (hyprland.conf / deloway-session), older aliases, then the
    // parent of the loaded shell dir unless it is the ~/.config/deloway/shell link.
    readonly property string projectDir: {
        const env = Quickshell.env("DELOWAY_DIR") || Quickshell.env("DELOWAY_ROOT") || Quickshell.env("DELOWAY_HOME");
        if (env) return env;
        const shellDir = String(Quickshell.shellDir || "").replace(/\/+$/, "");
        if (shellDir.endsWith("/shell") && !shellDir.startsWith(homeDir + "/.config/"))
            return shellDir.slice(0, -"/shell".length);
        return "/usr/share/deloway";            // a packaged install
    }
    readonly property string userConfigDir: homeDir + "/.config/deloway"
    // Scratch files (previews, annotated copies): $XDG_RUNTIME_DIR is private to this user
    // and cleared at logout; /tmp is shared and its fixed names can be pre-created by others.
    readonly property string runtimeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/deloway"
    readonly property string markerPath: userConfigDir + "/setup_done"
    readonly property string fallbackConfigPath: projectDir + "/config/deloway.json"
    readonly property string configPath: {
        const envPath = Quickshell.env("DELOWAY_CONFIG");
        if (envPath && envPath.length > 0) return envPath;
        return userConfigDir + "/deloway.json";
    }

    // Theme Settings. themeName is the user's choice: "dark", "glass", "light", or a
    // colour theme id (shell/theme/pack/<id>.json); all are always available. Theme.qml falls
    // back to the default (shell/theme/tokens.json → defaultTheme) for anything it cannot
    // show; themeMode follows the theme actually shown.
    property string themeName: Theme.defaultTheme
    readonly property string themeMode: Theme.isDark ? "dark" : "light"
    // The colour themes are part of DeloWay: always on (kept as a property for the IPC/UI).
    readonly property bool moreThemes: true
    readonly property string hyprThemeConfigPath: userConfigDir + "/hypr-theme.conf"
    readonly property color accentColor: Theme.colors.accent
    property string wallpaper: projectDir + "/assets/wallpapers/01-noir-gradient.png"
    // The user's own wallpaper folder (Settings → Wallpaper); "" = DeloWay's wallpapers only.
    property string wallpaperFolder: ""
    property real fontSizeScale: 1.0
    property string fontFamily: "Cairo"
    property int transparencyLevel: 85
    property int elementRadius: 8
    property int performanceTier: 1 // 0=Efficient, 1=Balanced, 2=High
    property bool applySystemTheme: true

    // Desktop Settings (§5.8)
    // What the desktop shows — "traditional" (icons) | "widgets" — and whether it shows it
    // at all. Hiding leaves an empty desktop (wallpaper only) without forgetting the mode.
    // ("clean" used to be a third mode meaning "empty"; it maps to showDesktopContent.)
    property string desktopMode: "traditional"
    property bool showDesktopContent: false
    property bool desktopSnapToGrid: true     // desktop icons snap to the grid when dropped
    property var enabledWidgets: ["clock", "weather", "system_monitor", "notes"]
    property var widgetPositions: ({
        "clock": { "x": 60, "y": 70 },
        "weather": { "x": 380, "y": 70 },
        "system_monitor": { "x": 60, "y": 280 },
        "notes": { "x": 380, "y": 280 }
    })

    // Dock Settings
    property string dockMode: "always" // "always" | "autohide" | "disabled"
    property bool dockAutoHide: dockMode === "autohide"
    property bool dockEnabled: dockMode !== "disabled"
    property string dockPosition: "bottom"
    property int dockIconSize: 38
    property bool dockShowTrash: true
    // Dots under running apps: "all" (every running app, the active one longer), "active"
    // (the focused app only) or "none". Monochrome: the identity's active colour; red stays
    // reserved for an app asking for attention.
    property string dockIndicator: "all"
    // null until the user pins/unpins: the Dock then shows the chosen default apps
    // (ApplicationManager.defaultPinnedAppIds). [] is a real choice — an empty Dock.
    property var pinnedApps: null

    // TopBar Settings
    property string topBarCapsuleSize: "standard" // "small" | "medium" | "standard" | "large"
    property bool topBarShowBrand: true
    property bool topBarShowWorkspaces: true
    property string clockFormat: "12h"
    property int workspacesCount: 5
    property string workspaceIndicatorStyle: "icons" // "icons" | "numbers_icons"
    // Sides of the top bar capsules around the Notch. Physical and the same in every
    // language: "clockLeft" (default: clock left, Quick Settings right) | "clockRight".
    property string capsuleOrder: "clockLeft"
    // Scrolling the wheel over a capsule opens (down) or closes (up) it
    property bool capsuleWheel: true
    // Keyboard shortcuts changed in Settings → Shortcuts: {action id: ["MODS|KEY", …]}
    // ([] = no shortcut); ShortcutService applies them over config/shortcuts.json.
    property var shortcutOverrides: ({})
    readonly property bool clockOnRight: capsuleOrder === "clockRight"
    property bool timeCapsuleEnabled: true
    property bool timeCapsuleShowHijri: true
    property string timeCapsuleWeekStart: "saturday" // "saturday" | "sunday" | "monday"
    property bool timeCapsuleShowSeconds: true
    property bool timeCapsuleShowShortDate: true
    // The date next to the folded clock: calendar, numbers or month name, weekday or not.
    property string timeCapsuleDateCalendar: "hijri"    // "hijri" | "gregorian"
    property string timeCapsuleDateStyle: "numeric"     // "numeric" | "named"
    property bool timeCapsuleDateWeekday: false
    property bool timeCapsuleShowCpu: true
    property bool timeCapsuleShowRam: true
    property bool timeCapsuleShowGpu: true
    property bool timeCapsuleShowTemps: true

    // Windows & Hyprland Settings
    // Active window border, in monochrome steps (Settings → Windows): "contrast" (white on
    // dark / slate on light), "soft", "subtle" or "off" (like the inactive windows).
    property string activeBorderStyle: "contrast"
    // Title-bar buttons in apps: "maximize_close" | "close" | "none" (shortcuts only).
    property string windowButtons: "maximize_close"
    property int windowGapsIn: 2              // "Balanced" (Settings → Windows)
    property int windowGapsOut: 4
    property int windowRounding: 10
    readonly property int maxWindowRounding: 24
    property bool followMouse: true
    property bool dimInactive: false
    property bool touchpadGestures: true
    property bool touchpadNaturalScroll: false
    property bool touchpadTapToClick: true

    // Notifications
    // Do Not Disturb = the manual switch, OR a timed "for 1 hour" window, OR the nightly
    // schedule. Everything that silences notifications reads notificationsDnd.
    property bool dndManual: false
    property real dndUntil: 0                    // epoch ms; 0 = no timed DND
    property bool dndScheduleEnabled: false
    property int dndScheduleFrom: 23             // hour, 0–23
    property int dndScheduleTo: 7
    property real dndScheduleSkipUntil: 0        // "turn off" during the schedule: skip until it ends
    property real dndNow: Date.now()
    readonly property bool dndInSchedule: {
        if (!dndScheduleEnabled || dndScheduleFrom === dndScheduleTo) return false;
        const h = new Date(dndNow).getHours();
        return dndScheduleFrom < dndScheduleTo ? (h >= dndScheduleFrom && h < dndScheduleTo)
                                               : (h >= dndScheduleFrom || h < dndScheduleTo);
    }
    readonly property bool notificationsDnd: dndManual || dndUntil > dndNow
                                             || (dndInSchedule && dndNow >= dndScheduleSkipUntil)
    Timer {
        interval: 30000
        repeat: true
        running: root.dndUntil > 0 || root.dndScheduleEnabled
        triggeredOnStart: true
        onTriggered: {
            root.dndNow = Date.now();
            if (root.dndUntil > 0 && root.dndUntil <= root.dndNow) root.dndUntil = 0;
        }
    }
    // Next time the clock reaches `hour`:00 (today or tomorrow), as epoch ms.
    function nextHour(hour) {
        const d = new Date();
        d.setHours(hour, 0, 0, 0);
        if (d.getTime() <= Date.now()) d.setDate(d.getDate() + 1);
        return d.getTime();
    }
    property int notificationsTimeout: 5000
    property bool notificationsSound: false
    property bool notchNotifications: true
    property string drawerGroupBy: "category"   // App Drawer › All apps: "category" (folders) | "alpha" (A–Z)

    // Power Settings (§5.9)
    property string powerProfile: "balanced"
    property int sleepTimeout: 30
    property int suspendTimeout: 60
    property string lidAction: "suspend" // "suspend" | "lock" | "ignore"
    property string powerButtonAction: "prompt" // "prompt" | "suspend" | "poweroff"

    // Application Permissions & Privacy
    property bool permMicrophone: true
    property bool permCamera: true
    property bool permScreenShare: true
    property bool permLocation: true
    property bool permBackground: true
    property var disabledNotificationApps: ({})

    // Default Applications (§5.9)
    property string defaultBrowser: "brave"
    property string defaultTerminal: "kitty"
    property string defaultFileManager: "thunar"
    property string defaultEditor: "org.gnome.TextEditor"
    property string defaultMonitor: "missioncenter"
    // Defaults by file type (xdg-mime, applied by DefaultApps): a desktop id, "@browser"
    // (follows the default browser), or "" = never chosen in DeloWay (the catalog
    // default is applied once it is installed).
    property string defaultImageViewer: ""
    property string defaultVideoPlayer: ""
    property string defaultPdfViewer: ""
    property string defaultArchiveManager: ""
    property bool fileTypeDefaultsApplied: false   // first run of the by-type defaults done

    // Music Settings (P10)
    property string musicPreferredPlayer: "auto"
    // Devices paired for Notch → Share (LocalSend): [{fingerprint, alias, deviceType,
    // deviceModel, ip, port, protocol}]. null = never set (LocalSendService then offers the
    // LocalSend app's own favourites once).
    property var shareDevices: null
    property var musicLaunchTarget: ({ "type": "app", "value": "spotify", "webApp": false })
    // Screen recorder (Super+R): the last choices, used again next time.
    property var recorder: ({ "mode": "area", "audio": "none", "format": "mp4", "fps": 60, "countdown": false })

    // System & Localization Settings
    property string uiLanguage: "en"
    // Digits everywhere — the shell and Qt/KDE apps (LC_NUMERIC): "western" 0123 or
    // "eastern" ٠١٢٣. An explicit choice: it used to be a clock option (defaulting to
    // Eastern) that the whole shell silently followed in Arabic.
    property string numberFormat: "western"
    property var keyboardLayouts: ["us", "ara"]
    // Layout switch: an XKB toggle ("alt_shift" | "ctrl_shift" | "caps"), which can use a
    // lone modifier combination, or "custom": a Hyprland bind recorded for the
    // switch_layout action in Settings → Shortcuts (then no XKB toggle, so it never fires twice).
    property string keyboardSwitch: "alt_shift"
    readonly property var keyboardSwitchXkb: ({ "alt_shift": "grp:alt_shift_toggle",
                                               "ctrl_shift": "grp:ctrl_shift_toggle",
                                               "caps": "grp:caps_toggle", "custom": "" })
    property string updateChannel: "dev"

    // Setup Wizard State
    property bool setupCompleted: true

    // runtimeDir is under $XDG_RUNTIME_DIR, which logind empties at every login.
    Process {
        running: true
        command: ["mkdir", "-p", "-m", "700", root.runtimeDir]
    }

    FileView {
        id: markerFile
        path: root.markerPath
        atomicWrites: true
        printErrors: false      // absent until the Setup Wizard finishes
    }

    // Shipped template (config/deloway.json): read synchronously, because it is needed the
    // moment a first run is detected.
    FileView {
        id: fallbackFile
        path: root.fallbackConfigPath
        blockLoading: true
    }

    FileView {
        id: configFile
        path: root.configPath
        watchChanges: true
        preload: true
        atomicWrites: true      // written by writeConfigNow(): temp file + rename, never half a file
        printErrors: false      // a missing file is the first run, handled in onLoadFailed

        onTextChanged: {
            const raw = text();
            if (!raw || !raw.trim()) return;
            if (raw === root._lastWritten) return;   // our own save: nothing new to apply
            root.loadFromText(raw);
            // Apply compositor-side settings from what was actually loaded (the startup
            // sync used to run before the async file load and pushed the built-in defaults).
            hyprSyncDebounce.restart();
        }

        // No deloway.json yet (fresh install, installer skipped, or file deleted): start from
        // the shipped template, whose setupCompleted is false, so the Setup Wizard opens.
        // This used to race the async load in Component.onCompleted and lose: the built-in
        // defaults (setupCompleted: true) won, the wizard never showed and the Dock came up
        // with a hardcoded pin list.
        onLoadFailed: (error) => {
            if (error === FileViewError.FileNotFound) {
                root.setupCompleted = false;
                root.loadFromText(fallbackFile.text());
            } else {
                console.warn("[Deloway] Cannot read " + root.configPath + " (error " + error
                             + "); using the built-in defaults.");
            }
            hyprSyncDebounce.restart();
        }
    }

    FileView {
        id: hyprThemeFile
        path: root.hyprThemeConfigPath
        watchChanges: false
        preload: false
        atomicWrites: true
        printErrors: false
    }

    Timer {
        id: hyprSyncDebounce
        interval: 200
        repeat: false
        onTriggered: {
            root.syncThemeToCompositor();
            root.syncHyprlandWindowSettings();
            root.syncHyprlandVisualEffects();
        }
    }

    Timer {
        id: deferredSyncTimer
        interval: Theme.motionThemeFade
        repeat: false
        onTriggered: {
            root.syncThemeToCompositor();
            root.syncHyprlandWindowSettings();
            root.syncHyprlandVisualEffects();
        }
    }

    Component.onCompleted: {
        root.syncThemeToCompositor();
        root.syncHyprlandWindowSettings();
        root.syncHyprlandVisualEffects();
    }

    function syncThemeToCompositor() {
        let content = "";
        const isGlass = Theme.isGlass;
        if (isGlass) {
            // brightness 0.6 dims the blurred backdrop so text on Glass stays readable
            // over a bright wallpaper (white text ≥ 7:1 even on pure white).
            content = "# Deloway Theme: Glass\n" +
                      "decoration:blur:size = 18\n" +
                      "decoration:blur:passes = 4\n" +
                      "decoration:blur:brightness = 0.6\n" +
                      "decoration:blur:vibrancy = 0.35\n" +
                      "decoration:blur:noise = 0.02\n" +
                      "decoration:blur:contrast = 1.05\n" +
                      "decoration:blur:ignore_opacity = true\n" +
                      "layerrule = blur on, match:namespace deloway-capsule\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway-capsule\n" +
                      "layerrule = blur_popups on, match:namespace deloway-capsule\n" +
                      "layerrule = blur on, match:namespace deloway:dock\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:dock\n" +
                      "layerrule = blur_popups on, match:namespace deloway:dock\n" +
                      "layerrule = blur on, match:namespace deloway:appdrawer\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:appdrawer\n" +
                      "layerrule = blur_popups on, match:namespace deloway:appdrawer\n" +
                      "layerrule = blur on, match:namespace deloway:desktop-menu\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:desktop-menu\n" +
                      "layerrule = blur_popups on, match:namespace deloway:desktop-menu\n" +
                      "layerrule = blur on, match:namespace deloway:settings-v2\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:settings-v2\n" +
                      "layerrule = blur_popups on, match:namespace deloway:settings-v2\n" +
                      "layerrule = blur on, match:namespace deloway:launcher\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:launcher\n" +
                      "layerrule = blur_popups on, match:namespace deloway:launcher\n" +
                      "layerrule = blur on, match:namespace deloway:clipboard\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:clipboard\n" +
                      "layerrule = blur_popups on, match:namespace deloway:clipboard\n" +
                      "layerrule = blur on, match:namespace deloway:notification-toast\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:notification-toast\n" +
                      "layerrule = blur_popups on, match:namespace deloway:notification-toast\n" +
                      "layerrule = blur on, match:namespace deloway:sessionmenu\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:sessionmenu\n" +
                      "layerrule = blur_popups on, match:namespace deloway:sessionmenu\n" +
                      "layerrule = blur on, match:namespace deloway:cheatsheet\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:cheatsheet\n" +
                      "layerrule = blur_popups on, match:namespace deloway:cheatsheet\n" +
                      "layerrule = blur on, match:namespace deloway:screenshot-overlay\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:screenshot-overlay\n" +
                      "layerrule = blur_popups on, match:namespace deloway:screenshot-overlay\n" +
                      "layerrule = blur on, match:namespace deloway:setup-wizard\n" +
                      "layerrule = ignore_alpha 0.20, match:namespace deloway:setup-wizard\n" +
                      "layerrule = blur_popups on, match:namespace deloway:setup-wizard\n" +
                      "windowrule = opacity 0.85 0.85, match:class ^(kitty)$\n" +
                      "windowrule = no_blur off, match:class ^(org.gnome.Nautilus)$\n";
        } else if (!Theme.isDark) {
            content = "# Deloway Theme: Light (Clean high-contrast neutrals)\n" +
                      "decoration:blur:size = 8\n" +
                      "decoration:blur:passes = 2\n" +
                      "decoration:blur:brightness = 1.0\n" +
                      "decoration:blur:vibrancy = 0.0\n";
        } else {
            content = "# Deloway Theme: Dark (Default solid OLED)\n" +
                      "decoration:blur:size = 8\n" +
                      "decoration:blur:passes = 2\n" +
                      "decoration:blur:brightness = 1.0\n" +
                      "decoration:blur:vibrancy = 0.0\n";
        }

        hyprThemeFile.setText(content);

        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE");
        if (sig && sig.length > 0) {
            root.run(["hyprctl", "-i", sig, "reload"]);
        } else {
            root.run(["hyprctl", "reload"]);
        }
    }

    // Graphics & Visual Effects tier → compositor effects (blur on/off / shadows).
    // Blur size/passes/brightness/vibrancy are owned exclusively by hypr-theme.conf.
    function syncHyprlandVisualEffects() {
        const t = root.performanceTier;
        const pairs = [
            ["decoration:blur:enabled", t >= 1 ? "true" : "false"],
            ["decoration:shadow:enabled", t >= 1 ? "true" : "false"]
        ];
        if (t >= 1) {
            pairs.push(["decoration:shadow:range", t >= 2 ? 22 : 14]);
        }
        root.hyprKeywords(pairs);
    }

    // `hyprctl reload` (e.g. after editing hyprland.conf) resets every runtime keyword
    // back to the file's values; re-apply the user's Settings choices afterwards.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") {
                root.syncHyprlandWindowSettings();
                root.syncHyprlandVisualEffects();
            }
        }
    }

    // ── Command helpers ──────────────────────────────────────────────────
    // Side-effect commands run as independent detached processes. (They previously all
    // shared `saveProcess`, and each exec() replaced the one before it — so multi-command
    // setters kept only their LAST command, which was usually the config write. Result:
    // gaps/rounding/focus/dim, default apps, wallpaper GTK keys… never actually applied.)
    function run(cmd) {
        // hyprctl keyword / --batch / dispatch / reload are classic-syntax commands that
        // Hyprland 0.57's Lua config refuses: scripts/deloway_hypr.py runs them on either.
        if (cmd.length > 1 && cmd[0] === "hyprctl") {
            let rest = cmd.slice(1);
            if (rest[0] === "-i") rest = rest.slice(2);
            const verb = rest[0] === "--batch" ? "batch" : rest[0];
            if (["keyword", "batch", "dispatch", "reload"].indexOf(verb) >= 0) {
                cmd = ["python3", root.projectDir + "/scripts/deloway_hypr.py", verb].concat(rest.slice(1));
            }
        }
        Quickshell.execDetached(cmd);
    }

    // Several Hyprland keywords in ONE hyprctl call (atomic, one round-trip).
    function hyprKeywords(pairs) {
        const batch = pairs.map(p => "keyword " + p[0] + " " + p[1]).join(" ; ");
        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE");
        if (sig && sig.length > 0) {
            root.run(["hyprctl", "-i", sig, "--batch", batch]);
        } else {
            root.run(["hyprctl", "--batch", batch]);
        }
    }

    // Qt colour → Hyprland colour literal (rgba(rrggbbaa)); "#ffffff" is not accepted.
    function hyprColor(c) {
        const q = Qt.color(c);
        const h = v => ("0" + Math.round(v * 255).toString(16)).slice(-2);
        return "rgba(" + h(q.r) + h(q.g) + h(q.b) + h(q.a) + ")";
    }

    function syncHyprlandWindowSettings() {
        try {
            const pairs = [
                ["general:gaps_in", root.windowGapsIn],
                ["general:gaps_out", root.windowGapsOut],
                ["decoration:rounding", root.windowRounding],
                ["input:follow_mouse", root.followMouse ? 1 : 0],
                ["input:kb_options", root.keyboardSwitchXkb[root.keyboardSwitch] || ""],
                ["decoration:dim_inactive", root.dimInactive ? "true" : "false"],
                ["input:touchpad:natural_scroll", root.touchpadNaturalScroll ? 1 : 0],
                ["input:touchpad:tap-to-click", root.touchpadTapToClick ? 1 : 0],
                ["gestures:workspace_swipe_distance", root.touchpadGestures ? 300 : 0],
                // Hyprland's own text (group bars, error bar) in the UI typeface
                ["misc:font_family", root.fontFamily],
                ["group:groupbar:font_family", root.fontFamily]
            ];
            // Window borders follow the theme mode (they used to stay white on light) and the
            // chosen step of the active border.
            const dark = root.themeMode !== "light";
            const hex = c => c.replace("#", "");
            pairs.push(["general:col.active_border", "rgba(" + hex(root.borderColor(root.activeBorderStyle, dark)) + "dd)"]);
            pairs.push(["general:col.inactive_border", "rgba(" + hex(root.borderColor("inactive", dark)) + "cc)"]);
            root.hyprKeywords(pairs);
        } catch (err) {
            console.warn("[Deloway] Failed to sync Hyprland settings: " + err);
        }
    }

    function loadFromText(raw) {
        try {
            const cfg = JSON.parse(raw);
            if (cfg.theme) {
                if (cfg.theme.themeName) {
                    const tn = String(cfg.theme.themeName).toLowerCase().trim();
                    if (root.isKnownTheme(tn)) root.themeName = tn;
                } else if (cfg.theme.mode) {
                    root.themeName = cfg.theme.mode === "light" ? "light" : "dark";
                }
                // Legacy accentColor compatibility: safely ignored in strict monochrome identity
                if (cfg.theme.wallpaper !== undefined && String(cfg.theme.wallpaper).trim().length > 0)
                    // The bundled wallpapers became PNGs (same names): follow the move.
                    root.wallpaper = String(cfg.theme.wallpaper).replace(/(\/assets\/wallpapers\/0[1-6]-[a-z-]+)\.jpeg$/, "$1.png");
                if (cfg.theme.wallpaperFolder !== undefined) root.wallpaperFolder = String(cfg.theme.wallpaperFolder || "");
                if (cfg.theme.fontSizeScale !== undefined) root.fontSizeScale = cfg.theme.fontSizeScale;
                if (cfg.theme.fontFamily !== undefined) root.fontFamily = cfg.theme.fontFamily;
                if (cfg.theme.transparencyLevel !== undefined) root.transparencyLevel = cfg.theme.transparencyLevel;
                if (cfg.theme.elementRadius !== undefined) root.elementRadius = cfg.theme.elementRadius;
                if (cfg.theme.performanceTier !== undefined) root.performanceTier = cfg.theme.performanceTier;
                if (cfg.theme.applySystemTheme !== undefined) root.applySystemTheme = cfg.theme.applySystemTheme;
            }
            if (cfg.desktop) {
                if (cfg.desktop.mode === "traditional" || cfg.desktop.mode === "widgets") {
                    root.desktopMode = cfg.desktop.mode;
                    root.showDesktopContent = cfg.desktop.showContent !== undefined ? !!cfg.desktop.showContent : true;
                } else if (cfg.desktop.mode === "clean") {
                    root.showDesktopContent = false;     // legacy empty mode
                }
                if (cfg.desktop.snapToGrid !== undefined) root.desktopSnapToGrid = !!cfg.desktop.snapToGrid;
                if (cfg.desktop.widgetPositions) root.widgetPositions = cfg.desktop.widgetPositions;
                if (cfg.desktop.enabledWidgets) root.enabledWidgets = cfg.desktop.enabledWidgets;
            }
            if (cfg.dock) {
                if (cfg.dock.mode) {
                    // "intellihide" (hide when a window covers the Dock) was removed: → always.
                    root.dockMode = cfg.dock.mode === "intellihide" ? "always" : cfg.dock.mode;
                } else if (cfg.dock.enabled === false) {
                    root.dockMode = "disabled";
                } else if (cfg.dock.autoHide !== undefined) {
                    root.dockMode = cfg.dock.autoHide ? "autohide" : "always";
                }
                if (cfg.dock.position) root.dockPosition = cfg.dock.position;
                if (cfg.dock.iconSize) root.dockIconSize = cfg.dock.iconSize;
                if (cfg.dock.showTrash !== undefined) root.dockShowTrash = !!cfg.dock.showTrash;
                if (["all", "active", "none"].indexOf(cfg.dock.indicator) >= 0) {
                    root.dockIndicator = cfg.dock.indicator;
                } else {
                    // Before: an on/off "underline" and a colour list whose last entry was "none"
                    root.dockIndicator = (cfg.dock.showUnderline === false || cfg.dock.indicatorColor === "none")
                                         ? "none" : "all";
                }
                if (Array.isArray(cfg.dock.pinnedApps)) root.pinnedApps = cfg.dock.pinnedApps;
            }
            if (cfg.drawer && (cfg.drawer.groupBy === "category" || cfg.drawer.groupBy === "alpha")) {
                root.drawerGroupBy = cfg.drawer.groupBy;
            }
            if (cfg.topBar) {
                if (cfg.topBar.capsuleSize && ["small", "medium", "standard", "large"].indexOf(cfg.topBar.capsuleSize) !== -1)
                    root.topBarCapsuleSize = cfg.topBar.capsuleSize;
                if (cfg.topBar.showBrand !== undefined) root.topBarShowBrand = cfg.topBar.showBrand;
                if (cfg.topBar.showWorkspaces !== undefined) root.topBarShowWorkspaces = cfg.topBar.showWorkspaces;
                if (cfg.topBar.clockFormat) root.clockFormat = cfg.topBar.clockFormat;
                if (cfg.topBar.workspacesCount) root.workspacesCount = cfg.topBar.workspacesCount;
                if (cfg.topBar.workspaceIndicatorStyle !== undefined) {
                    const raw = String(cfg.topBar.workspaceIndicatorStyle).trim();
                    if (raw === "numbers" || raw === "numbers_icons")
                        root.workspaceIndicatorStyle = "numbers_icons";
                    else
                        root.workspaceIndicatorStyle = "icons"; // "icons", "dots", missing/unknown -> "icons"
                }
                if (cfg.topBar.capsuleOrder === "clockLeft" || cfg.topBar.capsuleOrder === "clockRight")
                    root.capsuleOrder = cfg.topBar.capsuleOrder;
                if (cfg.topBar.capsuleWheel !== undefined) root.capsuleWheel = !!cfg.topBar.capsuleWheel;
                if (cfg.topBar.timeCapsuleEnabled !== undefined) root.timeCapsuleEnabled = cfg.topBar.timeCapsuleEnabled;
                if (cfg.topBar.timeCapsuleShowHijri !== undefined) root.timeCapsuleShowHijri = cfg.topBar.timeCapsuleShowHijri;
                if (cfg.topBar.timeCapsuleWeekStart) root.timeCapsuleWeekStart = cfg.topBar.timeCapsuleWeekStart;
                if (cfg.topBar.timeCapsuleShowSeconds !== undefined) root.timeCapsuleShowSeconds = cfg.topBar.timeCapsuleShowSeconds;
                if (cfg.topBar.timeCapsuleShowShortDate !== undefined) root.timeCapsuleShowShortDate = cfg.topBar.timeCapsuleShowShortDate;
                if (cfg.topBar.timeCapsuleDateCalendar === "hijri" || cfg.topBar.timeCapsuleDateCalendar === "gregorian") root.timeCapsuleDateCalendar = cfg.topBar.timeCapsuleDateCalendar;
                if (cfg.topBar.timeCapsuleDateStyle === "numeric" || cfg.topBar.timeCapsuleDateStyle === "named") root.timeCapsuleDateStyle = cfg.topBar.timeCapsuleDateStyle;
                if (cfg.topBar.timeCapsuleDateWeekday !== undefined) root.timeCapsuleDateWeekday = !!cfg.topBar.timeCapsuleDateWeekday;
                if (cfg.topBar.timeCapsuleShowCpu !== undefined) root.timeCapsuleShowCpu = cfg.topBar.timeCapsuleShowCpu;
                if (cfg.topBar.timeCapsuleShowRam !== undefined) root.timeCapsuleShowRam = cfg.topBar.timeCapsuleShowRam;
                if (cfg.topBar.timeCapsuleShowGpu !== undefined) root.timeCapsuleShowGpu = cfg.topBar.timeCapsuleShowGpu;
                if (cfg.topBar.timeCapsuleShowTemps !== undefined) root.timeCapsuleShowTemps = cfg.topBar.timeCapsuleShowTemps;
            }
            if (cfg.shortcuts && typeof cfg.shortcuts === "object" && !Array.isArray(cfg.shortcuts))
                root.shortcutOverrides = cfg.shortcuts;
            if (cfg.windows) {
                if (root.borderStyles.indexOf(cfg.windows.activeBorderStyle) >= 0)
                    root.activeBorderStyle = cfg.windows.activeBorderStyle;
                if (["maximize_close", "close", "none"].indexOf(cfg.windows.windowButtons) >= 0)
                    root.windowButtons = cfg.windows.windowButtons;
                if (cfg.windows.gapsIn !== undefined) root.windowGapsIn = cfg.windows.gapsIn;
                if (cfg.windows.gapsOut !== undefined) root.windowGapsOut = cfg.windows.gapsOut;
                // Earlier presets (Balanced 6/10, Wide 12/18, the old default 5/10) → today's.
                // Older presets → today's options (None 0/0, Compact 1/2, Balanced 2/4, Wide 4/8).
                const oldGaps = { "5/10": [2, 4], "6/10": [2, 4], "3/6": [1, 2], "10/18": [4, 8],
                                  "12/18": [4, 8], "8/16": [4, 8] }[root.windowGapsIn + "/" + root.windowGapsOut];
                if (oldGaps) { root.windowGapsIn = oldGaps[0]; root.windowGapsOut = oldGaps[1]; }
                if (cfg.windows.rounding !== undefined) root.windowRounding = cfg.windows.rounding;
                if (cfg.windows.followMouse !== undefined) root.followMouse = cfg.windows.followMouse;
                if (cfg.windows.dimInactive !== undefined) root.dimInactive = cfg.windows.dimInactive;
                if (cfg.windows.touchpadGestures !== undefined) root.touchpadGestures = cfg.windows.touchpadGestures;
                if (cfg.windows.touchpadNaturalScroll !== undefined) root.touchpadNaturalScroll = cfg.windows.touchpadNaturalScroll;
                if (cfg.windows.touchpadTapToClick !== undefined) root.touchpadTapToClick = cfg.windows.touchpadTapToClick;
            }
            if (cfg.notifications) {
                if (cfg.notifications.dnd !== undefined) root.dndManual = !!cfg.notifications.dnd;
                if (cfg.notifications.dndUntil) root.dndUntil = Number(cfg.notifications.dndUntil) || 0;
                if (cfg.notifications.dndSchedule) {
                    const ds = cfg.notifications.dndSchedule;
                    root.dndScheduleEnabled = !!ds.enabled;
                    if (ds.from !== undefined) root.dndScheduleFrom = ds.from;
                    if (ds.to !== undefined) root.dndScheduleTo = ds.to;
                }
                root.dndNow = Date.now();
                if (cfg.notifications.timeout) root.notificationsTimeout = cfg.notifications.timeout;
                if (cfg.notifications.sound !== undefined) root.notificationsSound = cfg.notifications.sound;
                if (cfg.notifications.notch !== undefined) root.notchNotifications = cfg.notifications.notch;
            }
            if (cfg.power) {
                if (cfg.power.profile) root.powerProfile = cfg.power.profile;
                if (cfg.power.sleepTimeout !== undefined) root.sleepTimeout = cfg.power.sleepTimeout;
                if (cfg.power.suspendTimeout !== undefined) root.suspendTimeout = cfg.power.suspendTimeout;
                if (cfg.power.lidAction) root.lidAction = cfg.power.lidAction;
                if (cfg.power.powerButtonAction) root.powerButtonAction = cfg.power.powerButtonAction;
            }
            if (cfg.permissions) {
                if (cfg.permissions.microphone !== undefined) root.permMicrophone = cfg.permissions.microphone;
                if (cfg.permissions.camera !== undefined) root.permCamera = cfg.permissions.camera;
                if (cfg.permissions.screenShare !== undefined) root.permScreenShare = cfg.permissions.screenShare;
                if (cfg.permissions.location !== undefined) root.permLocation = cfg.permissions.location;
                if (cfg.permissions.background !== undefined) root.permBackground = cfg.permissions.background;
                if (cfg.permissions.disabledNotificationApps) root.disabledNotificationApps = cfg.permissions.disabledNotificationApps;
            }
            if (cfg.defaultApps) {
                if (cfg.defaultApps.browser) root.defaultBrowser = cfg.defaultApps.browser;
                if (cfg.defaultApps.terminal) root.defaultTerminal = cfg.defaultApps.terminal;
                if (cfg.defaultApps.fileManager) root.defaultFileManager = cfg.defaultApps.fileManager;
                if (cfg.defaultApps.editor) root.defaultEditor = cfg.defaultApps.editor;
                if (cfg.defaultApps.monitor) root.defaultMonitor = cfg.defaultApps.monitor;
                if (cfg.defaultApps.image) root.defaultImageViewer = cfg.defaultApps.image;
                if (cfg.defaultApps.video) root.defaultVideoPlayer = cfg.defaultApps.video;
                if (cfg.defaultApps.pdf) root.defaultPdfViewer = cfg.defaultApps.pdf;
                if (cfg.defaultApps.archive) root.defaultArchiveManager = cfg.defaultApps.archive;
                root.fileTypeDefaultsApplied = !!cfg.defaultApps.fileTypesApplied;
            }
            if (cfg.recorder && typeof cfg.recorder === "object")
                root.recorder = Object.assign({}, root.recorder, cfg.recorder);
            if (cfg.music) {
                if (cfg.music.preferredPlayer !== undefined) root.musicPreferredPlayer = cfg.music.preferredPlayer;
                if (cfg.music.launchTarget !== undefined) root.musicLaunchTarget = cfg.music.launchTarget;
            }
            if (cfg.share && Array.isArray(cfg.share.devices)) root.shareDevices = cfg.share.devices;
            if (cfg.system) {
                if (cfg.system.uiLanguage) root.uiLanguage = cfg.system.uiLanguage;
                // (topBar.timeCapsuleArabicDigits is not carried over: it was a default, not a choice.)
                if (cfg.system.numberFormat === "eastern" || cfg.system.numberFormat === "western")
                    root.numberFormat = cfg.system.numberFormat;
                if (cfg.system.keyboardLayouts) root.keyboardLayouts = cfg.system.keyboardLayouts;
                if (cfg.system.keyboardSwitch in root.keyboardSwitchXkb) root.keyboardSwitch = cfg.system.keyboardSwitch;
                if (cfg.system.updateChannel) root.updateChannel = cfg.system.updateChannel;
            }
            if (cfg.setupCompleted !== undefined) {
                root.setupCompleted = cfg.setupCompleted;
            }
            const initialLang = (root.uiLanguage === "ar") ? "ar" : "en_US:en";
            root.run(["hyprctl", "keyword", "env", "LANGUAGE," + initialLang]);
            root.run(["dbus-update-activation-environment", "--systemd", "LANGUAGE=" + initialLang]);
            updateGtkThemes();
        } catch (err) {
            console.warn("[Deloway] Failed to parse config JSON: " + err);
        }
    }


    // A theme id the user may pick now: a built-in, or a pack id while the pack is on
    // (whether its file exists is Theme.qml's call: it falls back to the default).
    function isKnownTheme(id) {
        if (Theme.builtinIds.indexOf(id) >= 0) return true;
        return /^[a-z0-9]+(-[a-z0-9]+)*$/.test(id);
    }

    function setTheme(name) {
        if (!name) return;
        const target = String(name).toLowerCase().trim();
        if (!root.isKnownTheme(target)) {
            console.warn("[ConfigManager] Unknown theme:", name);
            return;
        }
        const prevTheme = Theme.themeName;
        const wasDeferred = deferredSyncTimer.running;
        root.themeName = target;
        saveConfig();

        deferredSyncTimer.stop();

        // When leaving Glass (to Dark or Light), defer compositor sync by Theme.motionThemeFade
        // so surface colors reach 100% opacity before Hyprland drops the blur layer rules.
        // Switching INTO Glass or between dark/light stays immediate.
        // Rapid successive calls restart the timer, so the last call wins.
        if ((prevTheme === "glass" || wasDeferred) && !Theme.isGlass && Theme.motionThemeFade > 0) {
            deferredSyncTimer.interval = Theme.motionThemeFade;
            deferredSyncTimer.restart();
        } else {
            syncThemeToCompositor();
            syncHyprlandWindowSettings();
            syncHyprlandVisualEffects();
        }

        if (root.applySystemTheme) {
            updateGtkThemes();
        }
    }

    function setThemeMode(mode) {
        if (!mode) return;
        const target = String(mode).toLowerCase().trim();
        if (target !== "dark" && target !== "light" && target !== "glass") return;
        setTheme(target);
    }

    function setAccentColor(col) {
        // Deprecated: DeloWay is strictly monochrome (Dark/Light only)
    }

    function setApplySystemTheme(val) {
        root.applySystemTheme = val;
        saveConfig();
        if (val) {
            updateGtkThemes();
        }
    }

    function setPerformanceTier(tier) {
        if (tier < 0 || tier > 2) return;
        root.performanceTier = tier;
        syncHyprlandVisualEffects();
        saveConfig();
    }

    // Qt theming integration (kdeglobals/qt6ct) - delegated to system theme engine

    // Coalesce rapid changes (mode + font + radius) into one toolkit re-theme.
    Timer {
        id: themeApplyDebounce
        interval: 150
        repeat: false
        onTriggered: gtkThemeProcess.exec(["python3", root.projectDir + "/scripts/deloway-theme-apply.py",
                                           "--theme", Theme.themeName,
                                           "--more-themes", "on",
                                           "--font-scale", String(root.fontSizeScale),
                                           "--radius", String(root.elementRadius)])
    }

    function updateGtkThemes() {
        if (!root.applySystemTheme) return;
        // Pass the mode explicitly: deloway.json / theme.json are written asynchronously
        // (debounced), so the script could otherwise read the previous mode.
        themeApplyDebounce.restart();
    }

    function setDockMode(mode) {
        if (["always", "autohide", "disabled"].indexOf(mode) < 0) return;
        root.dockMode = mode;
        saveConfig();
    }

    function setDockAutoHide(val) {
        root.setDockMode(val ? "autohide" : "always");
    }

    function setDockEnabled(val) {
        if (!val) {
            root.setDockMode("disabled");
        } else {
            root.setDockMode(root.dockAutoHide ? "autohide" : "always");
        }
    }

    function setDockIconSize(sz) {
        root.dockIconSize = sz;
        saveConfig();
    }

    function setDockIndicator(val) {
        if (["all", "active", "none"].indexOf(val) < 0) return;
        root.dockIndicator = val;
        saveConfig();
    }

    function setDockShowTrash(val) {
        root.dockShowTrash = !!val;
        saveConfig();
    }

    // The switches everywhere: on = manual DND; off = clear every source, and if the
    // schedule is what keeps it on, skip the rest of tonight's window.
    function setNotificationsDnd(val) {
        root.dndNow = Date.now();
        if (val) {
            root.dndManual = true;
        } else {
            root.dndManual = false;
            root.dndUntil = 0;
            if (root.dndInSchedule) root.dndScheduleSkipUntil = root.nextHour(root.dndScheduleTo);
        }
        saveConfig();
    }

    // Timed DND: minutes > 0, or -1 for "until the morning" (the schedule's end hour).
    function setDndFor(minutes) {
        root.dndNow = Date.now();
        root.dndManual = false;
        root.dndUntil = minutes === -1 ? root.nextHour(root.dndScheduleTo) : Date.now() + minutes * 60000;
        saveConfig();
    }

    function setDndSchedule(enabled, from, to) {
        root.dndScheduleEnabled = !!enabled;
        if (from !== undefined) root.dndScheduleFrom = from;
        if (to !== undefined) root.dndScheduleTo = to;
        root.dndScheduleSkipUntil = 0;
        root.dndNow = Date.now();
        saveConfig();
    }

    function setNotificationsSound(val) {
        root.notificationsSound = !!val;
        saveConfig();
    }

    function setDrawerGroupBy(mode) {
        if (mode !== "category" && mode !== "alpha") return;
        root.drawerGroupBy = mode;
        saveConfig();
    }

    function setNotchNotifications(val) {
        root.notchNotifications = !!val;
        saveConfig();
    }

    function setTopBarCapsuleSize(sz) {
        if (!sz || (sz !== "small" && sz !== "medium" && sz !== "standard" && sz !== "large")) return;
        if (root.topBarCapsuleSize === sz) return;
        root.topBarCapsuleSize = sz;
        saveConfig();
    }

    function setTopBarShowWorkspaces(val) {
        root.topBarShowWorkspaces = !!val;
        saveConfig();
    }

    function setNotificationsTimeout(ms) {
        root.notificationsTimeout = Math.max(1000, Math.min(20000, ms));
        saveConfig();
    }

    function setClockFormat(fmt) {
        root.clockFormat = fmt;
        saveConfig();
    }

    function setWindowGaps(gapsIn, gapsOut) {
        root.windowGapsIn = Math.max(0, Math.min(30, gapsIn));
        root.windowGapsOut = Math.max(0, Math.min(40, gapsOut));
        root.hyprKeywords([["general:gaps_in", root.windowGapsIn], ["general:gaps_out", root.windowGapsOut]]);
        saveConfig();
    }

    function setWindowRounding(r) {
        r = Math.max(0, Math.min(root.maxWindowRounding, Math.round(r)));
        if (r === root.windowRounding) return;     // the slider reports every pixel of a drag
        root.windowRounding = r;
        root.run(["hyprctl", "keyword", "decoration:rounding", String(root.windowRounding)]);
        saveConfig();
    }

    function setFollowMouse(val) {
        root.followMouse = val;
        root.run(["hyprctl", "keyword", "input:follow_mouse", val ? "1" : "0"]);
        saveConfig();
    }

    function setDimInactive(val) {
        root.dimInactive = val;
        root.run(["hyprctl", "keyword", "decoration:dim_inactive", val ? "true" : "false"]);
        saveConfig();
    }

    function setTouchpadGestures(val) {
        root.touchpadGestures = val;
        root.run(["hyprctl", "keyword", "gestures:workspace_swipe_distance", val ? "300" : "0"]);
        saveConfig();
    }

    function setTouchpadNaturalScroll(val) {
        root.touchpadNaturalScroll = val;
        root.run(["hyprctl", "keyword", "input:touchpad:natural_scroll", val ? "1" : "0"]);
        saveConfig();
    }

    function setTouchpadTapToClick(val) {
        root.touchpadTapToClick = val;
        root.run(["hyprctl", "keyword", "input:touchpad:tap-to-click", val ? "1" : "0"]);
        saveConfig();
    }

    readonly property var borderStyles: ["contrast", "soft", "subtle", "off"]

    // Border colours as #rrggbb (the same steps on the Settings swatches), per mode.
    // "off" is the inactive border: the focused window is not set apart.
    function borderColor(style, dark) {
        if (Theme.hasAccent) {
            const pal = Theme.colors;
            const pack = { contrast: String(Theme.windowActiveBorder), soft: pal.textSecondary, subtle: pal.borderHighlight,
                           off: String(Theme.windowInactiveBorder), inactive: String(Theme.windowInactiveBorder) };
            return pack[style] || pack.contrast;
        }
        const steps = dark ? { contrast: "#ffffff", soft: "#a3a3a3", subtle: "#5c5c5c", off: "#444444", inactive: "#444444" }
                           : { contrast: "#0f172a", soft: "#64748b", subtle: "#cbd5e1", off: "#c8c8c8", inactive: "#c8c8c8" };
        return steps[style] || steps.contrast;
    }

    // Applied at once in every GTK app (GSettings through the settings portal); the theme
    // engine keeps it on every later run.
    function setWindowButtons(v) {
        if (["maximize_close", "close", "none"].indexOf(v) < 0) return;
        root.windowButtons = v;
        saveConfig();
        root.run(["python3", root.projectDir + "/scripts/deloway-theme-apply.py", "--window-buttons", v]);
    }

    function setActiveBorderStyle(style) {
        if (root.borderStyles.indexOf(style) < 0) return;
        root.activeBorderStyle = style;
        root.syncHyprlandWindowSettings();
        saveConfig();
    }

    // Factory reset of the options exposed in Settings. Goes through the setters so
    // compositor keywords, GTK theming and theme files are re-applied, not just saved.
    function resetToDefaults() {
        setTheme(Theme.defaultTheme);
        setFontSizeScale(1.0);
        setElementRadius(8);
        setPerformanceTier(1);
        setDockMode("always");
        setDockPosition("bottom");
        setDockIconSize(48);
        setDockIndicator("all");
        setDockShowTrash(true);
        setActiveBorderStyle("contrast");
        setWindowGaps(2, 4);           // "Balanced", as config/deloway.json
        setWindowRounding(10);
        setFollowMouse(true);
        setDimInactive(false);
        setTouchpadGestures(true);
        setTouchpadNaturalScroll(false);
        setTouchpadTapToClick(true);
        setWorkspacesCount(5);
        setWorkspaceIndicatorStyle("icons");
        setCapsuleOrder("clockLeft");
        setTopBarShowWorkspaces(true);
        setNotificationsDnd(false);
        setNotificationsSound(false);
        setNotificationsTimeout(5000);
        setNotchNotifications(true);
        setSleepTimeout(30);
        setSuspendTimeout(60);
        setLidAction("suspend");
        setPowerButtonAction("prompt");
        root.permMicrophone = true;
        root.permCamera = true;
        root.permScreenShare = true;
        root.permLocation = true;
        root.permBackground = true;
        root.disabledNotificationApps = {};
        setClockFormat("12h");
    }

    // Choosing what the desktop shows also shows it. "clean" (legacy, IPC) = hide it.
    function setDesktopMode(mode) {
        if (mode === "clean") { root.setShowDesktopContent(false); return; }
        if (mode !== "widgets" && mode !== "traditional") return;
        root.desktopMode = mode;
        root.showDesktopContent = true;
        saveConfig();
    }

    function setDesktopSnapToGrid(val) {
        root.desktopSnapToGrid = !!val;
        saveConfig();
    }

    function setShowDesktopContent(val) {
        root.showDesktopContent = !!val;
        saveConfig();
    }

    function setShareDevices(list) {
        root.shareDevices = Array.isArray(list) ? list : [];
        saveConfig();
    }

    function setWidgetPosition(widgetId, x, y) {
        var pos = Object.assign({}, root.widgetPositions);
        pos[widgetId] = { "x": Math.round(x), "y": Math.round(y) };
        root.widgetPositions = pos;
        saveConfig();
    }

    function toggleWidget(widgetId) {
        var arr = root.enabledWidgets.slice();
        var idx = arr.indexOf(widgetId);
        if (idx >= 0) {
            arr.splice(idx, 1);
        } else {
            arr.push(widgetId);
        }
        root.enabledWidgets = arr;
        saveConfig();
    }

    function isWidgetEnabled(widgetId) {
        return root.enabledWidgets.includes(widgetId);
    }

    function setWallpaperFolder(path) {
        root.wallpaperFolder = String(path || "").replace(/^file:\/\//, "").trim();
        saveConfig();
    }

    function setWallpaper(path) {
        if (!path || String(path).trim().length === 0) return;
        var cleanPath = String(path).trim();
        if (cleanPath.startsWith("picture-uri:")) {
            cleanPath = cleanPath.substring(12).trim();
        }
        if (cleanPath.startsWith("'") && cleanPath.endsWith("'")) {
            cleanPath = cleanPath.substring(1, cleanPath.length - 1);
        }
        if (cleanPath.startsWith('"') && cleanPath.endsWith('"')) {
            cleanPath = cleanPath.substring(1, cleanPath.length - 1);
        }
        if (cleanPath.startsWith("file://")) {
            cleanPath = decodeURIComponent(cleanPath.substring(7));
        }
        if (cleanPath.length === 0) return;
        if (cleanPath === root.wallpaper) return;

        root.wallpaper = cleanPath;
        saveConfig();

        // Sync with GNOME GSettings so external tools and image viewers stay in sync
        var uri = root.fileUrl(cleanPath);
        root.run(["gsettings", "set", "org.gnome.desktop.background", "picture-uri", uri]);
        root.run(["gsettings", "set", "org.gnome.desktop.background", "picture-uri-dark", uri]);
    }

    // A local path (or a file:// URL someone stored unencoded) as a correct file:// URL.
    // Plain "file://" + path broke on "#" and "?" — "#silver surfer#.jpeg" was read as
    // the fragment "silver surfer#.jpeg" of the folder — so such wallpapers never loaded.
    function fileUrl(path) {
        if (!path) return "";
        let p = String(path);
        if (p.startsWith("file://")) {
            try { p = decodeURIComponent(p.substring(7)); } catch (e) { p = p.substring(7); }
        }
        if (!p.startsWith("/")) return String(path);   // another scheme: leave it alone
        return "file://" + encodeURI(p).replace(/#/g, "%23").replace(/\?/g, "%3F");
    }

    function setFontSizeScale(scale) {
        root.fontSizeScale = Math.max(0.7, Math.min(1.5, scale));
        saveConfig();
        if (root.applySystemTheme) {
            updateGtkThemes();
        }
    }

    function setFontFamily(family) {
        if (!family || root.fontFamily === family) return;
        root.fontFamily = family;
        saveConfig();
        root.hyprKeywords([["misc:font_family", family], ["group:groupbar:font_family", family]]);
        if (root.applySystemTheme) {
            updateGtkThemes();
        }
    }

    function setTransparencyLevel(level) {
        root.transparencyLevel = Math.max(0, Math.min(100, Math.round(level)));
        saveConfig();
    }

    function setElementRadius(r) {
        root.elementRadius = Math.max(0, Math.min(24, Math.round(r)));
        saveConfig();
        // App corner radii follow the shell's (passed to the theme script as --radius)
        if (root.applySystemTheme) updateGtkThemes();
    }

    function setCapsuleWheel(val) {
        root.capsuleWheel = !!val;
        saveConfig();
    }

    function setShortcutOverrides(o) {
        root.shortcutOverrides = o || {};
        // A key recorded for switch_layout on the Shortcuts page makes it the switch;
        // removing it falls back to Alt+Shift so the layouts stay reachable.
        const own = root.shortcutOverrides.switch_layout;
        const hasKey = Array.isArray(own) && own.length > 0;
        if (hasKey && root.keyboardSwitch !== "custom") {
            root.keyboardSwitch = "custom";
            root.run(["hyprctl", "keyword", "input:kb_options", ""]);
        } else if (!hasKey && root.keyboardSwitch === "custom") {
            root.keyboardSwitch = "alt_shift";
            root.run(["hyprctl", "keyword", "input:kb_options", root.keyboardSwitchXkb.alt_shift]);
        }
        saveConfig();
    }

    function setCapsuleOrder(order) {
        if (order !== "clockLeft" && order !== "clockRight") return;
        root.capsuleOrder = order;
        saveConfig();
    }

    function setWorkspaceIndicatorStyle(style) {
        let normalized = "icons";
        if (style === "numbers_icons" || style === "numbers")
            normalized = "numbers_icons";
        else if (style === "icons")
            normalized = "icons";
        else
            return;

        if (root.workspaceIndicatorStyle === normalized) return;
        root.workspaceIndicatorStyle = normalized;
        saveConfig();
    }

    function setWorkspacesCount(count) {
        const val = Math.max(1, Math.min(10, Math.round(count)));
        root.workspacesCount = val;
        saveConfig();
    }

    function setTimeCapsuleEnabled(enabled) {
        root.timeCapsuleEnabled = !!enabled;
        saveConfig();
    }

    function setTimeCapsuleShowHijri(val) {
        root.timeCapsuleShowHijri = !!val;
        saveConfig();
    }

    function setTimeCapsuleWeekStart(val) {
        if (val !== "saturday" && val !== "sunday" && val !== "monday") return;
        root.timeCapsuleWeekStart = val;
        saveConfig();
    }

    function setTimeCapsuleShowSeconds(val) {
        root.timeCapsuleShowSeconds = !!val;
        saveConfig();
    }

    function setTimeCapsuleShowShortDate(val) {
        root.timeCapsuleShowShortDate = !!val;
        saveConfig();
    }

    function setTimeCapsuleDateCalendar(val) {
        if (val !== "hijri" && val !== "gregorian") return;
        root.timeCapsuleDateCalendar = val;
        saveConfig();
    }

    function setTimeCapsuleDateStyle(val) {
        if (val !== "numeric" && val !== "named") return;
        root.timeCapsuleDateStyle = val;
        saveConfig();
    }

    function setTimeCapsuleDateWeekday(val) {
        root.timeCapsuleDateWeekday = !!val;
        saveConfig();
    }

    // Qt/KDE apps take their digits from LC_NUMERIC; GTK apps print Western digits.
    readonly property string numericLocale: root.numberFormat === "eastern" ? "ar_SA.UTF-8" : "en_US.UTF-8"

    // GTK4 / libadwaita lays an app out right to left from the default language's script,
    // which comes from LC_CTYPE — not from the translations (LANGUAGE), as GTK3 and Qt do:
    // with LC_CTYPE en_US, GNOME Calendar, Loupe, Papers… showed Arabic text in a left-to-
    // right window. Arabic UI → an Arabic LC_CTYPE, only when that locale is generated
    // (a missing one falls back to C: no UTF-8 at all).
    property bool arabicLocaleAvailable: false
    readonly property string ctypeLocale: (root.uiLanguage !== "en" && root.arabicLocaleAvailable)
                                          ? "ar_SA.UTF-8" : "en_US.UTF-8"
    Process {
        running: true
        command: ["sh", "-c", "locale -a 2>/dev/null | grep -qi '^ar_SA\\.utf-\\?8$'"]
        onExited: exitCode => root.arabicLocaleAvailable = exitCode === 0
    }
    // Into Hyprland (what it starts) and D-Bus/systemd activation (apps started by the bus)
    onCtypeLocaleChanged: {
        root.run(["hyprctl", "keyword", "env", "LC_CTYPE," + root.ctypeLocale]);
        root.run(["dbus-update-activation-environment", "--systemd", "LC_CTYPE=" + root.ctypeLocale]);
    }

    function setNumberFormat(fmt) {
        if (fmt !== "eastern" && fmt !== "western") return;
        root.numberFormat = fmt;
        saveConfig();
        // Apps started from now on (Hyprland, D-Bus/systemd, next session).
        root.run(["hyprctl", "keyword", "env", "LC_NUMERIC," + root.numericLocale]);
        root.run(["dbus-update-activation-environment", "--systemd", "LC_NUMERIC=" + root.numericLocale]);
        root.run(["python3", root.projectDir + "/scripts/deloway-locale-apply.py",
                  "--lang", root.uiLanguage, "--numbers", fmt, "--env-only"]);
    }

    function setTimeCapsuleShowCpu(val) {
        root.timeCapsuleShowCpu = !!val;
        saveConfig();
    }

    function setTimeCapsuleShowRam(val) {
        root.timeCapsuleShowRam = !!val;
        saveConfig();
    }

    function setTimeCapsuleShowGpu(val) {
        root.timeCapsuleShowGpu = !!val;
        saveConfig();
    }

    function setTimeCapsuleShowTemps(val) {
        root.timeCapsuleShowTemps = !!val;
        saveConfig();
    }

    function setDockPosition(pos) {
        if (pos !== "bottom" && pos !== "left" && pos !== "right") return;
        root.dockPosition = pos;
        saveConfig();
    }

    function setPinnedApps(apps) {
        root.pinnedApps = apps;
        saveConfig();
    }

    // Back to the chosen default apps (browser, terminal, file manager).
    function resetPinnedApps() {
        root.pinnedApps = null;
        saveConfig();
    }

    function setPowerProfile(prof) {
        if (["power-saver", "balanced", "performance"].indexOf(prof) < 0) return;
        root.powerProfile = prof;
        ControlCenterService.setPowerProfile(prof);   // powerprofilesctl set + read-back
        saveConfig();
    }

    function setSleepTimeout(min) {
        root.sleepTimeout = min;
        saveConfig();
    }

    function setSuspendTimeout(min) {
        root.suspendTimeout = min;
        saveConfig();
    }

    function setLidAction(action) {
        root.lidAction = action;
        saveConfig();
    }

    function setPowerButtonAction(action) {
        root.powerButtonAction = action;
        saveConfig();
    }

    function setPermMicrophone(val) { root.permMicrophone = !!val; saveConfig(); }
    function setPermCamera(val) { root.permCamera = !!val; saveConfig(); }
    function setPermScreenShare(val) { root.permScreenShare = !!val; saveConfig(); }
    function setPermLocation(val) { root.permLocation = !!val; saveConfig(); }
    function setPermBackground(val) { root.permBackground = !!val; saveConfig(); }

    function setAppNotificationAllowed(appId, allowed) {
        if (!appId) return;
        const key = appId.toLowerCase().replace(/\.desktop$/, "");
        const map = Object.assign({}, root.disabledNotificationApps || {});
        if (allowed) {
            delete map[key];
        } else {
            map[key] = true;
        }
        root.disabledNotificationApps = map;
        saveConfig();
    }

    // Stores the choice (what delo-app launches) and makes it the XDG default. The value may
    // be a desktop id or an executable; the XDG defaults need the exact desktop file, so it is
    // resolved (building "<value>.desktop" named files that do not exist: brave.desktop,
    // dolphin.desktop). The Dock's default pins follow browser/terminal/file manager.
    function setDefaultApp(cat, value) {
        if (!value) return;
        const clean = value.replace(/\.desktop$/, "");
        const entry = ApplicationManager.resolveAppEntry(clean);
        const desktopFile = (entry ? entry.id.replace(/\.desktop$/, "") : clean) + ".desktop";
        if (cat === "image" || cat === "video" || cat === "pdf" || cat === "archive") {
            // By file type; "@browser" follows the default browser.
            const id = (clean === "@browser") ? clean : desktopFile.replace(/\.desktop$/, "");
            if (cat === "image") root.defaultImageViewer = id;
            else if (cat === "video") root.defaultVideoPlayer = id;
            else if (cat === "pdf") root.defaultPdfViewer = id;
            else root.defaultArchiveManager = id;
            DefaultApps.applyFileType(cat, id);
        } else if (cat === "browser") {
            root.defaultBrowser = clean;
            root.run(["xdg-settings", "set", "default-web-browser", desktopFile]);
            root.run(["xdg-mime", "default", desktopFile, "x-scheme-handler/http", "x-scheme-handler/https", "text/html"]);
            // Types left to the browser move with it.
            if (root.defaultImageViewer === "@browser") DefaultApps.applyFileType("image", "@browser");
            if (root.defaultVideoPlayer === "@browser") DefaultApps.applyFileType("video", "@browser");
            if (root.defaultPdfViewer === "@browser") DefaultApps.applyFileType("pdf", "@browser");
        } else if (cat === "terminal") {
            root.defaultTerminal = clean;
            // KDE apps' "Open Terminal Here" (Dolphin) reads it from kdeglobals
            root.run(["python3", root.projectDir + "/scripts/deloway_dolphin.py", "terminal", clean]);
        } else if (cat === "fileManager") {
            root.defaultFileManager = clean;
            // Folders, the trash and "show in folder" (FileManager1) all follow the choice.
            root.run(["python3", root.projectDir + "/scripts/deloway-theme-apply.py", "--file-manager", desktopFile.replace(/\.desktop$/, "")]);
        } else if (cat === "editor") {
            root.defaultEditor = clean;
            // Plain text and every script / source type: text/plain alone left shell
            // scripts to the terminal (kitty-open) and C files to vim.
            DefaultApps.applyFileType("editor", desktopFile.replace(/\.desktop$/, ""));
        } else if (cat === "monitor") {
            root.defaultMonitor = clean;
        } else {
            return;
        }
        saveConfig();
    }

    function setFileTypeDefaultsApplied() {
        root.fileTypeDefaultsApplied = true;
        saveConfig();
    }

    function setMusicPreferredPlayer(player) {
        root.musicPreferredPlayer = player || "auto";
        saveConfig();
    }

    function setRecorderOption(key, value) {
        const r = Object.assign({}, root.recorder);
        r[key] = value;
        root.recorder = r;
        saveConfig();
    }

    function setMusicLaunchTarget(target) {
        if (!target) return;
        root.musicLaunchTarget = target;
        saveConfig();
    }

    property bool _musicLaunching: false
    Timer {
        id: musicLaunchDebounce
        interval: 3000
        repeat: false
        onTriggered: root._musicLaunching = false
    }

    function launchMusic() {
        if (root._musicLaunching) return;
        root._musicLaunching = true;
        musicLaunchDebounce.restart();

        const target = root.musicLaunchTarget || ({ "type": "app", "value": "spotify", "webApp": false });
        // Values come from a free-text Settings field: they are passed to sh as
        // positional arguments ("$1"), never concatenated into the script.
        if (target.type === "url" && target.value) {
            let url = target.value.trim();
            if (!/^[a-z][a-z0-9+.-]*:\/\//i.test(url)) url = "https://" + url;
            if (target.webApp) {
                root.run(["sh", "-c",
                    'for b in brave chromium google-chrome google-chrome-stable thorium-browser; do ' +
                    'command -v "$b" >/dev/null 2>&1 && exec "$b" --app="$1"; done; exec xdg-open "$1"',
                    "sh", url]);
            } else {
                root.run(["xdg-open", url]);
            }
        } else if (target.type === "app" && target.value) {
            const val = target.value.trim();
            const app = ApplicationManager.findApp(val);
            if (app && typeof app.execute === "function") {
                app.execute();
            } else if (/^[A-Za-z0-9._-]+$/.test(val)) {
                root.run(["sh", "-c", 'gtk-launch "$1" 2>/dev/null || exec "$1"', "sh", val]);
            } else {
                console.warn("[ConfigManager] music launch target is not an app id:", val);
            }
        }
    }

    function setUiLanguage(lang) {
        if (lang !== "en" && lang !== "ar") return;
        root.uiLanguage = lang;
        saveConfig();
        const langVal = (lang === "ar") ? "ar" : "en_US:en";
        root.run(["hyprctl", "keyword", "env", "LANGUAGE," + langVal]);
        root.run(["dbus-update-activation-environment", "--systemd", "LANGUAGE=" + langVal]);
        localeApplyProcess.lang = lang;
        localeApplyProcess.exec(["python3", root.projectDir + "/scripts/deloway-locale-apply.py", "--lang", lang,
                                 "--numbers", root.numberFormat]);
        if (root.applySystemTheme) {
            updateGtkThemes();
        }
        // The result notification is posted by localeApplyProcess.onExited, so a failed
        // apply no longer announces success.
    }

    function setKeyboardLayouts(layouts) {
        if (!Array.isArray(layouts) || layouts.length === 0) return;
        root.keyboardLayouts = layouts;
        saveConfig();
        const layoutStr = layouts.join(",");
        root.run(["hyprctl", "keyword", "input:kb_layout", layoutStr]);
    }

    // Preset → XKB toggle, and drop a recorded switch_layout key so both never fire.
    // "custom" → no XKB toggle; the key itself is recorded on the Shortcuts page.
    function setKeyboardSwitch(mode) {
        if (!(mode in root.keyboardSwitchXkb)) return;
        root.keyboardSwitch = mode;
        root.run(["hyprctl", "keyword", "input:kb_options", root.keyboardSwitchXkb[mode]]);
        if (mode !== "custom" && root.shortcutOverrides && root.shortcutOverrides.switch_layout) {
            const o = Object.assign({}, root.shortcutOverrides);
            delete o.switch_layout;
            root.setShortcutOverrides(o);
        }
        saveConfig();
    }

    function setUpdateChannel(channel) {
        if (channel !== "dev" && channel !== "stable") return;
        if (root.updateChannel === channel) return;
        root.updateChannel = channel;
        saveConfig();
        if (typeof UpdateService !== "undefined") {
            UpdateService.checkForUpdates();
        }
    }

    // Coalesce bursts (e.g. resetToDefaults → 20 setters) into one full write.
    Timer {
        id: saveDebounce
        interval: 120
        repeat: false
        onTriggered: root.writeConfigNow()
    }
    function saveConfig() {
        saveDebounce.restart();
    }

    function writeConfigNow() {
        const configData = {
            theme: {
                themeName: root.themeName,
                mode: root.themeMode,
                wallpaper: root.wallpaper,
                wallpaperFolder: root.wallpaperFolder,
                fontSizeScale: root.fontSizeScale,
                fontFamily: root.fontFamily,
                transparencyLevel: root.transparencyLevel,
                elementRadius: root.elementRadius,
                performanceTier: root.performanceTier,
                applySystemTheme: root.applySystemTheme
            },
            desktop: {
                mode: root.desktopMode,
                showContent: root.showDesktopContent,
                snapToGrid: root.desktopSnapToGrid,
                widgetPositions: root.widgetPositions,
                enabledWidgets: root.enabledWidgets
            },
            dock: {
                mode: root.dockMode,
                autoHide: root.dockAutoHide,
                enabled: root.dockEnabled,
                position: root.dockPosition,
                iconSize: root.dockIconSize,
                showTrash: root.dockShowTrash,
                indicator: root.dockIndicator,
                pinnedApps: root.pinnedApps
            },
            topBar: {
                capsuleSize: root.topBarCapsuleSize,
                showBrand: root.topBarShowBrand,
                showWorkspaces: root.topBarShowWorkspaces,
                clockFormat: root.clockFormat,
                workspacesCount: root.workspacesCount,
                workspaceIndicatorStyle: root.workspaceIndicatorStyle,
                capsuleOrder: root.capsuleOrder,
                timeCapsuleEnabled: root.timeCapsuleEnabled,
                timeCapsuleShowHijri: root.timeCapsuleShowHijri,
                timeCapsuleWeekStart: root.timeCapsuleWeekStart,
                timeCapsuleShowSeconds: root.timeCapsuleShowSeconds,
                timeCapsuleShowShortDate: root.timeCapsuleShowShortDate,
                timeCapsuleDateCalendar: root.timeCapsuleDateCalendar,
                timeCapsuleDateStyle: root.timeCapsuleDateStyle,
                timeCapsuleDateWeekday: root.timeCapsuleDateWeekday,
                timeCapsuleShowCpu: root.timeCapsuleShowCpu,
                timeCapsuleShowRam: root.timeCapsuleShowRam,
                timeCapsuleShowGpu: root.timeCapsuleShowGpu,
                timeCapsuleShowTemps: root.timeCapsuleShowTemps,
                capsuleWheel: root.capsuleWheel
            },
            shortcuts: root.shortcutOverrides,
            windows: {
                activeBorderStyle: root.activeBorderStyle,
                windowButtons: root.windowButtons,
                gapsIn: root.windowGapsIn,
                gapsOut: root.windowGapsOut,
                rounding: root.windowRounding,
                followMouse: root.followMouse,
                dimInactive: root.dimInactive,
                touchpadGestures: root.touchpadGestures,
                touchpadNaturalScroll: root.touchpadNaturalScroll,
                touchpadTapToClick: root.touchpadTapToClick
            },
            notifications: {
                dnd: root.dndManual,
                dndUntil: root.dndUntil,
                dndSchedule: { enabled: root.dndScheduleEnabled, from: root.dndScheduleFrom, to: root.dndScheduleTo },
                timeout: root.notificationsTimeout,
                sound: root.notificationsSound,
                notch: root.notchNotifications
            },
            drawer: {
                groupBy: root.drawerGroupBy
            },
            power: {
                profile: root.powerProfile,
                sleepTimeout: root.sleepTimeout,
                suspendTimeout: root.suspendTimeout,
                lidAction: root.lidAction,
                powerButtonAction: root.powerButtonAction
            },
            permissions: {
                microphone: root.permMicrophone,
                camera: root.permCamera,
                screenShare: root.permScreenShare,
                location: root.permLocation,
                background: root.permBackground,
                disabledNotificationApps: root.disabledNotificationApps
            },
            defaultApps: {
                browser: root.defaultBrowser,
                terminal: root.defaultTerminal,
                fileManager: root.defaultFileManager,
                editor: root.defaultEditor,
                monitor: root.defaultMonitor,
                image: root.defaultImageViewer,
                video: root.defaultVideoPlayer,
                pdf: root.defaultPdfViewer,
                archive: root.defaultArchiveManager,
                fileTypesApplied: root.fileTypeDefaultsApplied
            },
            recorder: root.recorder,
            music: {
                preferredPlayer: root.musicPreferredPlayer,
                launchTarget: root.musicLaunchTarget
            },
            share: {
                devices: root.shareDevices
            },
            system: {
                uiLanguage: root.uiLanguage,
                numberFormat: root.numberFormat,
                keyboardLayouts: root.keyboardLayouts,
                keyboardSwitch: root.keyboardSwitch,
                updateChannel: root.updateChannel
            },
            setupCompleted: root.setupCompleted
        };

        // Atomic write through the FileView (it used to be a bash heredoc: not atomic, so
        // a crash mid-write left a truncated deloway.json, and a quote in the path broke it).
        const jsonStr = JSON.stringify(configData, null, 2) + "\n";
        root._lastWritten = jsonStr;
        configFile.setText(jsonStr);
    }
    property string _lastWritten: ""

    function completeSetup() {
        root.setupCompleted = true;
        saveConfig();
        markerFile.setText("done\n");
    }


    Process {
        id: gtkThemeProcess
    }

    Process {
        id: localeApplyProcess
        property string lang: "en"
        stderr: StdioCollector { id: localeApplyErr }
        onExited: (exitCode) => {
            const ar = localeApplyProcess.lang === "ar";
            if (exitCode === 0) {
                NotificationManager.postNotification(
                    ar ? "إعدادات اللغة" : "Language Settings",
                    ar ? "تم تغيير لغة النظام" : "System Language Changed",
                    ar ? "تُطبَّق اللغة على البرامج بعد إعادة تسجيل الدخول، والمفتوحة منها بعد إعادة تشغيلها"
                       : "Language will be applied to applications after re-login, and to running apps after restarting them",
                    "preferences-desktop-locale");
            } else {
                const tail = (localeApplyErr.text || "").trim().split("\n").slice(-1)[0] || ("exit " + exitCode);
                NotificationManager.postNotification(
                    ar ? "إعدادات اللغة" : "Language Settings",
                    ar ? "تعذّر تطبيق لغة النظام" : "Could not apply the system language",
                    tail, "dialog-warning-symbolic");
            }
        }
    }

    Process {
        id: wallpaperGsettingsMonitorProc
        // Tethered: dies with the shell (it used to be orphaned on every restart).
        command: ["python3", root.projectDir + "/scripts/deloway-tether.py",
                  "gsettings", "monitor", "org.gnome.desktop.background", "picture-uri"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                var line = data.trim();
                if (line.length > 0) {
                    root.setWallpaper(line);
                }
            }
        }
    }
}


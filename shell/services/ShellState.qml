import "."
import QtQuick
pragma Singleton

QtObject {
    id: root

    property bool appDrawerOpen: false
    property bool launcherOpen: false
    property string launcherQuery: ""
    property bool settingsAppOpen: false
    property bool sessionMenuOpen: false
    property bool lockScreenActive: false
    property bool setupWizardOpen: false
    property bool smartNotchExpanded: false
    property int smartNotchTab: 0
    property real smartNotchCurrentWidth: 200
    property string searchQuery: ""
    property string appearanceSubView: "wallpapers"
    property bool timeCapsuleExpanded: false
    // 0 = Time & Utilities, 1 = System & Hardware. Survives open/close.
    property int timeCapsuleTab: 0
    // Time capsule tabs, by name (code never hard-codes the numbers).
    readonly property int tcSystem: 0
    readonly property int tcTasks: 1
    readonly property int tcStartup: 2
    readonly property int tcTabCount: 3
    property bool quickSettingsCapsuleExpanded: false
    property string quickSettingsCapsuleView: "main"
    // ── Clipboard Manager ───────────────────────────────────────────────
    property bool clipboardOpen: false
    property string clipboardFilter: "all"
    property string clipboardQuery: ""
    // ── Overview (Mission Control) ──────────────────────────────────────
    property bool overviewOpen: false
    // ── Quick Look (macOS-style file preview) ───────────────────────────
    property bool quickLookOpen: false
    property string quickLookPath: ""
    // ── Screenshot Markup & Annotator ───────────────────────────────────
    property bool annotatorOpen: false
    property string annotatorImagePath: ""
    // ── Settings navigation registry (single source of truth) ───────────
    // Sidebar groups, page order, icons and source files all come from here, so the
    // sidebar and the page loader can never disagree.
    // Bluetooth is listed only when the machine has an adapter (as Windows does); it comes
    // back as soon as one is plugged in (NetworkService watches udev).
    readonly property var settingsGroups: [{
        "id": "connectivity",
        "pages": BluetoothService.available ? ["network", "bluetooth"] : ["network"]
    }, {
        "id": "personalization",
        "pages": ["appearance", "wallpaper", "topbar", "dock"]
    }, {
        "id": "system",
        "pages": ["sound", "display", "windows", "shortcuts", "notifications", "power", "apps", "time_language", "updates", "advanced", "about"]
    }]
    readonly property var settingsPages: ({
        "sound": {
            "icon": "audio-volume-high-symbolic",
            "file": "AudioTab.qml"
        },
        "network": {
            "icon": NetworkService.wifiAvailable ? "network-wireless-symbolic" : "network-ethernet-symbolic",
            "file": "NetworkTab.qml"
        },
        "bluetooth": {
            "icon": "bluetooth-active-symbolic",
            "file": "BluetoothTab.qml"
        },
        "appearance": {
            "icon": "applications-graphics-symbolic",
            "file": "AppearanceTab.qml"
        },
        "wallpaper": {
            "icon": "preferences-desktop-wallpaper-symbolic",
            "file": "WallpaperTab.qml"
        },
        "topbar": {
            "icon": "preferences-desktop-display-symbolic",
            "file": "TopBarTab.qml"
        },
        "dock": {
            "icon": "view-app-grid-symbolic",
            "file": "DockTab.qml"
        },
        "display": {
            "icon": "video-display-symbolic",
            "file": "DisplayTab.qml"
        },
        "windows": {
            "icon": "window-new-symbolic",
            "file": "WindowsTab.qml"
        },
        "shortcuts": {
            "icon": "preferences-desktop-keyboard-shortcuts-symbolic",
            "file": "ShortcutsTab.qml"
        },
        "notifications": {
            "icon": "preferences-system-notifications-symbolic",
            "file": "NotificationsTab.qml"
        },
        "power": {
            "icon": "system-shutdown-symbolic",
            "file": "PowerTab.qml"
        },
        "apps": {
            "icon": "applications-system-symbolic",
            "file": "AppsTab.qml"
        },
        "time_language": {
            "icon": "preferences-desktop-locale-symbolic",
            "file": "TimeLanguageTab.qml"
        },
        "updates": {
            "icon": "software-update-available-symbolic",
            "file": "UpdatesTab.qml"
        },
        "advanced": {
            "icon": "preferences-other-symbolic",
            "file": "AdvancedTab.qml"
        },
        "about": {
            "icon": "help-about-symbolic",
            "file": "AboutTab.qml"
        }
    })
    // Old / external ids (launcher shortcuts, desktop menu, IPC, saved state) → current page.
    readonly property var settingsAliases: ({
        "connectivity": "network",
        "wifi": "network",
        "hotspot": "network",
        "desktop": "wallpaper",
        "workspaces": "windows",
        "system": "about",
        "applications": "apps",
        "default_apps": "apps",
        "music": "apps",
        "language": "time_language",
        "time": "time_language",
        "keyboard": "shortcuts",
        "keybindings": "shortcuts",
        "theme": "appearance",
        "monitors": "display",
        "screen": "display",
        "screens": "display",
        "audio": "sound",
        "microphone": "sound",
        "mic": "sound",
        "volume": "sound"
    })
    property string activeSettingsTab: "network"
    property bool settingsFullScreen: false
    // Settings → Apps shows a details card for this desktop id (set by the app menu).
    property string appInfoId: ""
    property bool screenshotToolOpen: false
    property bool recorderOpen: false       // Super+R panel (ScreenshotManager.toggleRecorder)
    // ── Cheat Sheet ────────────────────────────────────────
    property bool cheatSheetOpen: false
    // ── Shell Visibility / Immersion Mode (Super key toggle) ────────
    property bool shellHidden: false

    signal setupWizardStepRequested(int step) // open (or move) the wizard to a step
    signal appearanceNextRequested()
    signal appearancePrevRequested()
    signal appearanceApplyRequested()
    signal appearanceToggleViewRequested()
    signal settingsScrollRequested(real position)

    function openSmartNotch(tab) {
        timeCapsuleExpanded = false;
        quickSettingsCapsuleExpanded = false;
        launcherOpen = false;
        appDrawerOpen = false;
        cheatSheetOpen = false;
        sessionMenuOpen = false;
        if (tab !== undefined && tab !== null && tab !== "")
            smartNotchTab = parseInt(tab) || 0;

        smartNotchExpanded = true;
    }

    function closeSmartNotch() {
        smartNotchExpanded = false;
    }

    function toggleSmartNotch() {
        if (!smartNotchExpanded)
            openSmartNotch();
        else
            closeSmartNotch();
    }

    function toggleNotifications() {
        if (smartNotchExpanded && smartNotchTab === 1)
            closeSmartNotch();
        else
            openSmartNotch(1);
    }

    function setSmartNotchTab(index) {
        smartNotchTab = parseInt(index) || 0;
    }

    function appearanceNext() {
        appearanceNextRequested();
    }

    function appearancePrev() {
        appearancePrevRequested();
    }

    function appearanceApply() {
        appearanceApplyRequested();
    }

    function appearanceToggleView() {
        appearanceToggleViewRequested();
    }

    function openAppearance(view) {
        if (view === "themes")
            appearanceSubView = "themes";
        else
            appearanceSubView = "wallpapers";
        openSmartNotch(3);
    }

    function setTimeCapsuleTab(tab) {
        timeCapsuleTab = Math.max(0, Math.min(tcTabCount - 1, parseInt(tab) || 0));
    }

    function openTimeCapsule() {
        smartNotchExpanded = false;
        quickSettingsCapsuleExpanded = false;
        launcherOpen = false;
        appDrawerOpen = false;
        cheatSheetOpen = false;
        sessionMenuOpen = false;
        timeCapsuleExpanded = true;
    }

    function closeTimeCapsule() {
        timeCapsuleExpanded = false;
    }

    function toggleTimeCapsule() {
        if (!timeCapsuleExpanded)
            openTimeCapsule();
        else
            closeTimeCapsule();
    }

    function openQuickSettingsCapsule(viewName) {
        smartNotchExpanded = false;
        timeCapsuleExpanded = false;
        launcherOpen = false;
        appDrawerOpen = false;
        cheatSheetOpen = false;
        sessionMenuOpen = false;
        quickSettingsCapsuleView = viewName || "main";
        quickSettingsCapsuleExpanded = true;
    }

    function closeQuickSettingsCapsule() {
        quickSettingsCapsuleExpanded = false;
    }

    function toggleQuickSettingsCapsule(viewName) {
        if (!quickSettingsCapsuleExpanded) {
            smartNotchExpanded = false;
            timeCapsuleExpanded = false;
            launcherOpen = false;
            appDrawerOpen = false;
            cheatSheetOpen = false;
            sessionMenuOpen = false;
            quickSettingsCapsuleView = viewName || "main";
            quickSettingsCapsuleExpanded = true;
        } else {
            if (viewName && quickSettingsCapsuleView !== viewName)
                quickSettingsCapsuleView = viewName;
            else
                quickSettingsCapsuleExpanded = false;
        }
    }

    function openHotspot() {
        openQuickSettingsCapsule("hotspot");
    }

    // Aliases directing legacy calls to the capsule exclusively
    function toggleQuickSettings() {
        toggleQuickSettingsCapsule("main");
    }

    function openSetupWizard(step) {
        setupWizardOpen = true;
        setupWizardStepRequested(step || 0);
    }

    function closeSetupWizard() {
        setupWizardOpen = false;
    }

    // ── Search Launcher (Spotlight / Raycast) ───────────────────────────
    function openLauncher(initialQuery) {
        appDrawerOpen = false;
        quickSettingsCapsuleExpanded = false;
        timeCapsuleExpanded = false;
        cheatSheetOpen = false;
        sessionMenuOpen = false;
        clipboardOpen = false;
        launcherQuery = (typeof initialQuery === "string") ? initialQuery : "";
        launcherOpen = true;
    }

    function closeLauncher() {
        launcherOpen = false;
        launcherQuery = "";
    }

    function toggleLauncher() {
        if (!launcherOpen)
            openLauncher();
        else
            closeLauncher();
    }

    // ── Quick Look ───────────────────────────────────────────────────────
    function openQuickLook(filePath) {
        if (!filePath) return;
        quickLookPath = filePath;
        quickLookOpen = true;
    }

    function closeQuickLook() {
        quickLookOpen = false;
        quickLookPath = "";
    }

    function toggleQuickLook(filePath) {
        if (quickLookOpen && (!filePath || quickLookPath === filePath)) {
            closeQuickLook();
        } else if (filePath) {
            openQuickLook(filePath);
        }
    }

    // ── Screenshot Markup ────────────────────────────────────────────────
    function openAnnotator(imagePath) {
        if (!imagePath) return;
        annotatorImagePath = imagePath;
        annotatorOpen = true;
    }

    function closeAnnotator() {
        annotatorOpen = false;
        annotatorImagePath = "";
    }

    // ── App Drawer ───────────────────────────────────────────────────────
    property var appDrawerScreen: null

    function openAppDrawer(initialQuery, screen) {
        launcherOpen = false;
        quickSettingsCapsuleExpanded = false;
        searchQuery = (typeof initialQuery === "string") ? initialQuery : "";
        appDrawerScreen = screen || null;
        appDrawerOpen = true;
    }

    function toggleAppDrawer(screen) {
        if (!appDrawerOpen) {
            launcherOpen = false;
            quickSettingsCapsuleExpanded = false;
            searchQuery = "";
            appDrawerScreen = screen || null;
            appDrawerOpen = true;
        } else {
            if (screen && appDrawerScreen && appDrawerScreen !== screen) {
                appDrawerScreen = screen;
            } else {
                appDrawerOpen = false;
                appDrawerScreen = null;
                searchQuery = "";
            }
        }
    }

    function closeAppDrawer() {
        appDrawerOpen = false;
        appDrawerScreen = null;
        searchQuery = "";
    }

    function openClipboard(filter, query) {
        launcherOpen = false;
        quickSettingsCapsuleExpanded = false;
        appDrawerOpen = false;
        if (filter !== undefined && filter !== "") clipboardFilter = filter;
        if (query !== undefined && query !== "") clipboardQuery = query;
        clipboardOpen = true;
    }

    function toggleClipboard() {
        if (!clipboardOpen) {
            launcherOpen = false;
            quickSettingsCapsuleExpanded = false;
            appDrawerOpen = false;
        }
        clipboardOpen = !clipboardOpen;
    }

    function closeClipboard() {
        clipboardOpen = false;
    }

    // A page that is not listed now (Bluetooth without an adapter) opens Network instead.
    function settingsPageListed(id) {
        return settingsGroups.some((g) => {
            return g.pages.indexOf(id) >= 0;
        });
    }

    function resolveSettingsTab(tabId) {
        if (!tabId)
            return "network";

        const id = settingsPages[tabId] ? tabId : settingsAliases[tabId];
        return (id && settingsPages[id] && settingsPageListed(id)) ? id : "network";
    }

    function toggleSettingsFullscreen() {
        settingsFullScreen = !settingsFullScreen;
    }

    function toggleSettingsApp() {
        if (settingsAppOpen) {
            settingsAppOpen = false;
            settingsFullScreen = false;
        } else {
            settingsAppOpen = true;
        }
    }

    function openSettingsApp() {
        settingsAppOpen = true;
    }

    function openAppInfo(desktopId) {
        appInfoId = desktopId || "";
        openSettingsTab("apps");
        settingsScrollRequested(0);
    }

    property string appsSubSection: "defaults"

    // Set by other pages ("custom keyboard switch…"): the Shortcuts page starts recording
    // this action as soon as it is shown, then clears it.
    property string pendingShortcutRecord: ""
    function recordShortcut(actionId) {
        root.pendingShortcutRecord = actionId;
        root.openSettingsTab("shortcuts");
    }

    function openSettingsTab(tabId) {
        if (tabId === "permissions" || tabId === "privacy") {
            appsSubSection = "permissions";
            tabId = "apps";
        } else if (tabId === "all_apps") {
            appsSubSection = "all";
            tabId = "apps";
        } else if (tabId === "apps") {
            appsSubSection = "defaults";
        }
        activeSettingsTab = resolveSettingsTab(tabId);
        settingsAppOpen = true;
    }

    function closeSettingsApp() {
        settingsAppOpen = false;
        settingsFullScreen = false;
    }

    function scrollSettings(pos) {
        settingsScrollRequested(pos);
    }

    function openScreenshot() {
        screenshotToolOpen = true;
    }

    function openScreenshotTool() {
        screenshotToolOpen = true;
    }

    function closeScreenshot() {
        screenshotToolOpen = false;
    }

    function toggleScreenshot() {
        screenshotToolOpen = !screenshotToolOpen;
    }

    function toggleCheatSheet() {
        if (!cheatSheetOpen) {
            appDrawerOpen = false;
            quickSettingsCapsuleExpanded = false;
        }
        cheatSheetOpen = !cheatSheetOpen;
    }

    function openCheatSheet() {
        appDrawerOpen = false;
        quickSettingsCapsuleExpanded = false;
        cheatSheetOpen = true;
    }

    function closeCheatSheet() {
        cheatSheetOpen = false;
    }

    // ── Overview (Mission Control) ─────────────────────────
    function toggleOverview() {
        if (!overviewOpen) {
            closeAll();
            overviewOpen = true;
        } else {
            overviewOpen = false;
        }
    }

    function openOverview() {
        closeAll();
        overviewOpen = true;
    }

    function closeOverview() {
        overviewOpen = false;
    }

    // ── Sidebars ───────────────────────────────────────────
    function toggleLeftSidebar() {
        toggleAppDrawer();
    }

    function toggleRightSidebar() {
        toggleQuickSettingsCapsule("main");
    }

    function toggleSessionMenu() {
        if (!sessionMenuOpen) {
            appDrawerOpen = false;
            quickSettingsCapsuleExpanded = false;
        }
        sessionMenuOpen = !sessionMenuOpen;
    }

    function closeSessionMenu() {
        sessionMenuOpen = false;
    }

    function toggleShell() {
        if (!shellHidden) {
            closeAll();
            shellHidden = true;
        } else {
            shellHidden = false;
        }
    }

    function setShellHidden(val) {
        if (val) {
            closeAll();
            shellHidden = true;
        } else {
            shellHidden = false;
        }
    }

    function lock() {
        closeAll();
        lockScreenActive = true;
    }

    function closeAll() {
        launcherOpen = false;
        appDrawerOpen = false;
        smartNotchExpanded = false;
        timeCapsuleExpanded = false;
        quickSettingsCapsuleExpanded = false;
        sessionMenuOpen = false;
        settingsAppOpen = false;
        screenshotToolOpen = false;
        cheatSheetOpen = false;
        overviewOpen = false;
    }

}

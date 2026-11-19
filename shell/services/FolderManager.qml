pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

Item {
    id: root

    readonly property string userConfigDir: {
        const envConfig = Quickshell.env("XDG_CONFIG_HOME");
        if (envConfig && envConfig.length > 0) return envConfig + "/deloway";
        return Quickshell.env("HOME") + "/.config/deloway";
    }
    readonly property string configFilePath: userConfigDir + "/drawer-folders.json"

    property var customFolders: []
    property var folderNames: ({})
    property var appFolders: ({})
    property int revision: 0

    FileView {
        id: foldersFile
        path: root.configFilePath
        watchChanges: true
        preload: true
        atomicWrites: true
        printErrors: false

        onTextChanged: {
            const raw = text();
            if (!raw || !raw.trim()) return;
            if (raw === root._lastWritten) return;
            root.loadFromText(raw);
        }

        onLoadFailed: {
            root.customFolders = [];
            root.folderNames = {};
            root.appFolders = {};
            root.revision++;
        }
    }

    property string _lastWritten: ""

    function loadFromText(raw) {
        try {
            const parsed = JSON.parse(raw);
            if (parsed && typeof parsed === "object") {
                root.customFolders = Array.isArray(parsed.customFolders) ? parsed.customFolders : [];
                root.folderNames = (parsed.folderNames && typeof parsed.folderNames === "object") ? parsed.folderNames : {};
                root.appFolders = (parsed.appFolders && typeof parsed.appFolders === "object") ? parsed.appFolders : {};
                root.revision++;
            }
        } catch (e) {
            console.warn("[DeloWay] Failed to parse drawer-folders.json: " + e);
        }
    }

    function saveConfig() {
        try {
            const payload = {
                customFolders: root.customFolders,
                folderNames: root.folderNames,
                appFolders: root.appFolders
            };
            const jsonStr = JSON.stringify(payload, null, 2) + "\n";
            root._lastWritten = jsonStr;
            Quickshell.execDetached(["mkdir", "-p", root.userConfigDir]);
            foldersFile.setText(jsonStr);
            root.revision++;
        } catch (e) {
            console.warn("[DeloWay] Failed to save drawer-folders.json: " + e);
        }
    }

    function cleanAppId(appOrId) {
        if (!appOrId) return "";
        let id = "";
        if (typeof appOrId === "string") id = appOrId;
        else id = appOrId.desktopId || appOrId.id || "";
        return id.toLowerCase().replace(/\.desktop$/, "").trim();
    }

    function isCustomFolder(folderId) {
        if (!folderId) return false;
        return root.customFolders.some(f => f.id === folderId);
    }

    function folderNameOf(folderId) {
        if (!folderId) return "";
        if (root.folderNames && root.folderNames[folderId] && root.folderNames[folderId].trim().length > 0)
            return root.folderNames[folderId].trim();
        const cf = root.customFolders.find(f => f.id === folderId);
        if (cf && cf.name) return cf.name;
        return I18n.tr("drawer_cat_" + folderId);
    }

    function categoryOf(app) {
        if (!app) return "other";
        const cId = cleanAppId(app);
        if (cId && root.appFolders && root.appFolders[cId]) {
            const target = root.appFolders[cId];
            if (isCustomFolder(target) || LauncherIndex.categoryDefs.some(d => d.id === target)) {
                return target;
            }
        }
        return LauncherIndex.categoryOf(app);
    }

    function isAppMoved(app) {
        const cId = cleanAppId(app);
        return !!(cId && root.appFolders && root.appFolders[cId]);
    }

    function defaultCategoryOf(app) {
        return LauncherIndex.categoryOf(app);
    }

    readonly property bool hasCustomizations: {
        const _rev = root.revision;
        return (root.customFolders && root.customFolders.length > 0)
            || (root.folderNames && Object.keys(root.folderNames).length > 0)
            || (root.appFolders && Object.keys(root.appFolders).length > 0);
    }

    function canDelete(folderId) {
        return isCustomFolder(folderId);
    }

    readonly property var allFolderDefs: {
        const _rev = root.revision;
        const defaults = (LauncherIndex.categoryDefs || []).map(d => ({
            id: d.id,
            icon: d.icon,
            isCustom: false,
            name: root.folderNameOf(d.id)
        }));
        const customs = (root.customFolders || []).map(f => ({
            id: f.id,
            icon: f.icon || "folder-symbolic",
            isCustom: true,
            name: f.name || root.folderNameOf(f.id)
        }));
        return defaults.concat(customs);
    }

    function createFolder(name) {
        let n = (name || "").trim();
        if (n.length === 0) n = I18n.tr("folder_new");
        if (n.length > 32) n = n.slice(0, 32);

        const newId = "custom_" + Date.now();
        const newFolder = {
            id: newId,
            name: n,
            icon: "folder-symbolic"
        };
        root.customFolders = root.customFolders.concat([newFolder]);
        const names = Object.assign({}, root.folderNames);
        names[newId] = n;
        root.folderNames = names;
        saveConfig();
        return newId;
    }

    function renameFolder(folderId, newName) {
        if (!folderId) return;
        let n = (newName || "").trim();
        if (n.length > 32) n = n.slice(0, 32);

        const names = Object.assign({}, root.folderNames);
        if (n.length === 0 || n === I18n.tr("drawer_cat_" + folderId)) {
            delete names[folderId];
        } else {
            names[folderId] = n;
        }
        root.folderNames = names;

        if (isCustomFolder(folderId)) {
            root.customFolders = root.customFolders.map(f => {
                if (f.id === folderId) {
                    return { id: f.id, name: n.length > 0 ? n : f.name, icon: f.icon };
                }
                return f;
            });
        }
        saveConfig();
    }

    function deleteFolder(folderId) {
        if (!folderId || !isCustomFolder(folderId)) return;

        root.customFolders = root.customFolders.filter(f => f.id !== folderId);

        const names = Object.assign({}, root.folderNames);
        delete names[folderId];
        root.folderNames = names;

        // Revert all apps assigned to this custom folder to automatic default
        const apps = Object.assign({}, root.appFolders);
        for (const k in apps) {
            if (apps[k] === folderId) {
                delete apps[k];
            }
        }
        root.appFolders = apps;

        saveConfig();
    }

    function moveAppToFolder(appOrId, folderId) {
        const cId = cleanAppId(appOrId);
        if (!cId || !folderId) return;

        const apps = Object.assign({}, root.appFolders);
        const appObj = (appOrId && appOrId.categories !== undefined) ? appOrId : AppActions.entryFor(appOrId);
        const defCat = LauncherIndex.categoryOf(appObj);
        if (folderId === defCat) {
            delete apps[cId];
        } else {
            apps[cId] = folderId;
        }
        root.appFolders = apps;
        saveConfig();
    }

    function restoreAppToDefault(appOrId) {
        const cId = cleanAppId(appOrId);
        if (!cId) return;

        const apps = Object.assign({}, root.appFolders);
        delete apps[cId];
        root.appFolders = apps;
        saveConfig();
    }

    function resetAllFolders() {
        root.customFolders = [];
        root.folderNames = {};
        root.appFolders = {};
        saveConfig();
    }

    Component.onCompleted: {
        const raw = foldersFile.text();
        if (raw && raw.trim().length > 0) loadFromText(raw);
    }
}

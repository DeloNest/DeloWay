pragma Singleton
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "../services"
import "ThemeData.js" as ThemeData

// The themes the user can pick: the built-ins always, the "More themes" pack only while it
// is enabled. Pack files are listed and read only then (nothing is read with the pack off);
// a new theme is a new pack/<id>.json, picked up without code changes. Preview colours for
// the Themes view and the setup wizard come from here, so components never read raw theme
// data themselves.
Singleton {
    id: root

    readonly property bool packEnabled: ConfigManager.moreThemes === true

    FolderListModel {
        id: packFolder
        folder: root.packEnabled ? "file://" + Theme.themeDir + "pack" : ""
        nameFilters: ["*.json"]
        showDirs: false
        sortField: FolderListModel.Name
    }

    Instantiator {
        id: packLoaders
        model: root.packEnabled ? packFolder : null
        delegate: FileView {
            required property string filePath
            path: filePath
            blockLoading: true
            printErrors: false
        }
    }

    // Valid pack themes, sorted by family then English name (stable in both languages).
    readonly property var packThemes: {
        const out = [];
        for (let i = 0; i < packLoaders.count; i++) {
            const view = packLoaders.objectAt(i);
            if (!view) continue;
            try {
                const t = JSON.parse(view.text());
                if (t && t.group === "pack" && ThemeData.isValidId(t.id) && t.name
                        && String(view.path).endsWith("/" + t.id + ".json"))
                    out.push(t);
            } catch (e) {
                console.warn("[ThemeRegistry] Skipping " + view.path + ": " + e);
            }
        }
        out.sort((a, b) => (a.family + " " + a.name.en).localeCompare(b.family + " " + b.name.en));
        return out;
    }

    readonly property var packIds: packThemes.map(t => t.id)
    readonly property var ids: Theme.builtinIds.concat(packEnabled ? packIds : [])

    function raw(id) {
        if (Theme.builtinIds.indexOf(id) >= 0) return Theme.builtinRaw[id];
        for (let i = 0; i < packThemes.length; i++)
            if (packThemes[i].id === id) return packThemes[i];
        return null;
    }

    function isBuiltin(id) {
        return Theme.builtinIds.indexOf(id) >= 0;
    }

    // Display name in the UI language. The built-ins keep their translated I18n names.
    function name(id) {
        if (id === "dark") return I18n.tr("theme_dark");
        if (id === "glass") return I18n.tr("theme_glass");
        if (id === "light") return I18n.tr("theme_light");
        return ThemeData.displayName(raw(id), I18n.isRTL);
    }

    // Short description: the built-ins' own line, "More themes" for the pack.
    function description(id) {
        if (id === "dark") return I18n.tr("theme_dark_desc");
        if (id === "glass") return I18n.tr("theme_glass_desc");
        if (id === "light") return I18n.tr("theme_light_desc");
        return I18n.tr("more_themes");
    }

    // True when the filter text matches the theme's id or its name in either language.
    function matches(id, filter) {
        const f = String(filter || "").trim().toLowerCase();
        if (!f) return true;
        const t = raw(id);
        const hay = [id, name(id), t && t.name ? t.name.en : "", t && t.name ? t.name.ar : ""].join(" ").toLowerCase();
        return hay.indexOf(f) >= 0;
    }

    // Colours of a theme's mini preview. Built-ins keep the exact preview tokens they always
    // had; pack themes show their own surfaces, text and accent.
    function preview(id) {
        if (id === "dark")
            return { "base": Theme.themeDarkBackground, "surface": Theme.themeDarkSurface, "border": Theme.themeDarkBorder,
                     "text": Theme.themeDarkText, "textSecondary": Theme.themeDarkTextSecondary,
                     "dot": Theme.themeDarkTextSecondary, "glass": false };
        if (id === "glass")
            return { "base": Theme.themeGlassBackground, "surface": Theme.themeGlassSurface, "border": Theme.themeGlassBorder,
                     "text": Theme.themeGlassText, "textSecondary": Theme.themeGlassTextSecondary,
                     "dot": Theme.themeDarkTextSecondary, "glass": true };
        if (id === "light")
            return { "base": Theme.themeLightBackground, "surface": Theme.themeLightSurface, "border": Theme.themeLightBorder,
                     "text": Theme.themeLightText, "textSecondary": Theme.themeLightTextSecondary,
                     "dot": Theme.themeLightTextSecondary, "glass": false };
        const t = raw(id);
        if (!t)
            return preview("dark");
        return { "base": t.surface.base, "surface": t.surface.layer1, "border": t.border.normal,
                 "text": t.text.primary, "textSecondary": t.text.secondary,
                 "dot": t.accent ? t.accent.color : t.text.secondary, "glass": false };
    }
}

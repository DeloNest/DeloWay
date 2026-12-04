pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Hyprland dispatchers on both config generations. Hyprland 0.57 runs every
// `dispatch X` as Lua `hl.dispatch(X)`, so the classic "workspace 3" must become
// `hl.dsp.focus({ workspace = "3" })`. The shell keeps writing the classic form and calls
// Hypr.dispatch() instead of Hyprland.dispatch(); scripts/deloway_hypr.py is the same
// translation for helpers and keywords (keep the two in step).
Singleton {
    id: root

    // deloway-session exports DELOWAY_HYPR_LUA; a shell started some other way asks Hyprland.
    property bool lua: Quickshell.env("DELOWAY_HYPR_LUA") === "1"

    Process {
        running: Quickshell.env("DELOWAY_HYPR_LUA") !== "1" && Quickshell.env("DELOWAY_HYPR_LUA") !== "0"
        command: ["hyprctl", "version", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const v = JSON.parse(text);
                    const m = String(v.tag || v.version || "").match(/(\d+)\.(\d+)/);
                    if (m) root.lua = Number(m[1]) > 0 || Number(m[2]) >= 57;
                } catch (e) {}
            }
        }
    }

    function str(s) {
        return '"' + String(s).replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n") + '"';
    }

    // The Lua expression for a classic dispatcher line ("movetoworkspacesilent 7,address:0x1").
    function toLua(line) {
        const text = String(line).trim();
        const sp = text.indexOf(" ");
        const name = (sp < 0 ? text : text.slice(0, sp)).toLowerCase();
        const arg = sp < 0 ? "" : text.slice(sp + 1).trim();
        const a = arg.length ? arg.split(",").map(x => x.trim()) : [];
        const win = i => (a.length > i && a[i]) ? "{ window = " + str(a[i]) + " }" : "";
        switch (name) {
        case "exec":            return "hl.dsp.exec_cmd(" + str(arg) + ")";
        case "global":          return "hl.dsp.global(" + str(arg) + ")";
        case "workspace":       return "hl.dsp.focus({ workspace = " + str(arg) + " })";
        case "focuswindow":     return "hl.dsp.focus({ window = " + str(arg) + " })";
        case "movetoworkspace":
        case "movetoworkspacesilent":
            return "hl.dsp.window.move({ workspace = " + str(a[0]) + (a[1] ? ", window = " + str(a[1]) : "")
                   + (name.endsWith("silent") ? ", follow = false" : "") + " })";
        case "closewindow":
        case "killactive":      return "hl.dsp.window.close(" + win(0) + ")";
        case "fullscreen":      return "hl.dsp.window.fullscreen({ mode = " + str(a[0] === "1" ? "maximized" : "fullscreen") + " })";
        case "togglefloating":  return "hl.dsp.window.float({ action = \"toggle\"" + (a[0] ? ", window = " + str(a[0]) : "") + " })";
        case "submap":          return "hl.dsp.submap(" + str(arg) + ")";
        case "sendshortcut":
            return "hl.dsp.send_shortcut({ mods = " + str(a[0] || "") + ", key = " + str(a[1] || "")
                   + ((a[2] && a[2] !== "activewindow") ? ", window = " + str(a[2]) : "") + " })";
        case "dpms":            return "hl.dsp.dpms({ action = " + str(a[0] || "toggle") + " })";
        case "exit":            return "hl.dsp.exit()";
        }
        console.warn("Hypr: no Lua translation for dispatcher", name);
        return "";
    }

    function dispatch(line) {
        if (!root.lua) {
            Hyprland.dispatch(line);
            return;
        }
        const expr = root.toLua(line);
        if (expr) Hyprland.dispatch(expr);
    }
}

.pragma library

// Expands a theme file (themes/<id>.json, pack/<id>.json) with the rules in tokens.json.
// Mirrors expand() in scripts/deloway_themes.py; tests compare the two outputs.

const ID_RE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

function isValidId(id) {
    return typeof id === "string" && ID_RE.test(id);
}

function lookup(theme, path) {
    let cur = theme;
    const parts = path.split(".");
    for (let i = 0; i < parts.length; i++) {
        if (cur === null || typeof cur !== "object" || cur[parts[i]] === undefined || cur[parts[i]] === null)
            return undefined;
        cur = cur[parts[i]];
    }
    return cur;
}

function resolve(theme, spec) {
    if (spec !== null && typeof spec === "object")
        return resolve(theme, theme.isDark ? spec.dark : spec.light);
    if (typeof spec === "string" && spec.charAt(0) !== "#" && spec.indexOf("(") < 0) {
        const alts = spec.split("|");
        for (let i = 0; i < alts.length; i++) {
            const v = lookup(theme, alts[i]);
            if (v !== undefined)
                return v;
        }
        return undefined;
    }
    return spec;
}

function section(tokens, theme, name) {
    const out = {};
    const rules = tokens.derive[name];
    for (const key in rules) {
        const v = resolve(theme, rules[key]);
        if (v !== undefined)
            out[key] = v;
    }
    const ov = (theme.overrides && theme.overrides[name]) || {};
    for (const key in ov)
        out[key] = ov[key];
    return out;
}

function expand(tokens, raw) {
    const t = JSON.parse(JSON.stringify(raw));
    if (!t.inverse)
        t.inverse = section(tokens, t, "inverse");
    const names = ["colors", "shell", "window", "gtk", "kde", "qt", "terminal"];
    for (let i = 0; i < names.length; i++)
        t[names[i]] = section(tokens, t, names[i]);
    const ansi = t.ansi || [];
    const shellAnsi = t.overrides && t.overrides.shellAnsi;
    if (shellAnsi) {
        t.shellAnsi = shellAnsi;
    } else {
        t.shellAnsi = {};
        for (let i = 0; i < ansi.length; i++)
            t.shellAnsi["color" + i] = ansi[i];
    }
    t.isGlass = !!(t.material && t.material.kind === "glass");
    t.mode = t.isGlass ? "glass" : (t.isDark ? "dark" : "light");
    return t;
}

// The name a theme shows in the UI, in the current language.
function displayName(raw, rtl) {
    if (!raw || !raw.name)
        return "";
    return (rtl ? raw.name.ar : raw.name.en) || raw.name.en || raw.id || "";
}

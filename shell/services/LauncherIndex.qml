pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "."

Item {
    id: root

    // Revision counter to force reactivity when DesktopEntries scans complete
    property int _entriesRevision: 0

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root._entriesRevision++;
        }
    }

    // Measured index build time in milliseconds
    property real buildTimeMs: 0

    // ─────────────────────────────────────────────────────────────────────
    // State Persistence: ~/.local/state/deloway/launcher-state.json
    // ─────────────────────────────────────────────────────────────────────
    readonly property string stateDirPath: Quickshell.env("HOME") + "/.local/state/deloway"
    readonly property string stateFilePath: stateDirPath + "/launcher-state.json"

    property var stateData: ({ "usage": {} })

    FileView {
        id: stateFile
        path: root.stateFilePath
        watchChanges: false
        preload: true
        atomicWrites: true      // temp file + rename: a crash never leaves half a JSON file
        printErrors: false      // absent until the first launch is recorded

        onTextChanged: {
            root.loadState();
        }
    }

    // FileView writes the file but not its directory (fresh install, wiped state dir).
    Process {
        running: true
        command: ["mkdir", "-p", root.stateDirPath]
    }

    function loadState() {
        try {
            const raw = stateFile.text();
            if (raw && raw.trim().length > 2) {
                const parsed = JSON.parse(raw);
                if (parsed && typeof parsed === "object" && parsed.usage) {
                    stateData = parsed;
                    return;
                }
            }
        } catch (e) {
            // Ignore parse errors, fallback to empty
        }
        stateData = { "usage": {} };
    }

    Timer {
        id: saveDebounceTimer
        interval: 2000
        repeat: false
        onTriggered: root.writeStateNow()
    }

    function recordLaunch(appId) {
        if (!appId) return;
        const cleanId = appId.toLowerCase().replace(/\.desktop$/, "");
        const curUsage = (stateData && stateData.usage) ? stateData.usage : {};
        const prev = curUsage[cleanId] || { count: 0, lastUsed: 0 };
        curUsage[cleanId] = {
            count: (prev.count || 0) + 1,
            lastUsed: Date.now()
        };
        stateData = { "usage": curUsage };
        saveDebounceTimer.restart();
    }

    function writeStateNow() {
        try {
            const jsonStr = JSON.stringify(stateData || { "usage": {} }, null, 2);
            stateFile.setText(jsonStr);
        } catch (e) {
            // Ignore write errors
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Safe Math Calculator (Zero eval, Recursive Descent Parser)
    // ─────────────────────────────────────────────────────────────────────
    function evaluateMath(expr) {
        if (!expr) return null;
        const clean = expr.trim();
        const hasMathOp = /[\+\-\*\/\%\^\(\)]/.test(clean) ||
                          /\b(sqrt|abs|sin|cos|tan|log|ln|floor|ceil|round|pi|e)\b/i.test(clean);
        if (!hasMathOp) return null;
        if (!/^[\d\s\+\-\*\/\%\^\(\)\.\,a-zA-Z]+$/.test(clean)) return null;

        let pos = 0;
        const len = clean.length;

        function peek() {
            while (pos < len && clean[pos] === " ") pos++;
            return pos < len ? clean[pos] : null;
        }

        function getWord() {
            let start = pos;
            while (pos < len && /[a-zA-Z_]/.test(clean[pos])) pos++;
            return clean.slice(start, pos).toLowerCase();
        }

        function getNumber() {
            let start = pos;
            let hasDot = false;
            while (pos < len && (/[0-9]/.test(clean[pos]) || (clean[pos] === "." && !hasDot))) {
                if (clean[pos] === ".") hasDot = true;
                pos++;
            }
            return parseFloat(clean.slice(start, pos));
        }

        function parseExpr() {
            let left = parseTerm();
            while (true) {
                let ch = peek();
                if (ch === "+") { pos++; left = left + parseTerm(); }
                else if (ch === "-") { pos++; left = left - parseTerm(); }
                else break;
            }
            return left;
        }

        function parseTerm() {
            let left = parseFactor();
            while (true) {
                let ch = peek();
                if (ch === "*") { pos++; left = left * parseFactor(); }
                else if (ch === "/") {
                    pos++;
                    let denom = parseFactor();
                    if (denom === 0) throw new Error("ZeroDivision");
                    left = left / denom;
                }
                else if (ch === "%") { pos++; left = left % parseFactor(); }
                else break;
            }
            return left;
        }

        function parseFactor() {
            let left = parseUnary();
            let ch = peek();
            if (ch === "^") {
                pos++;
                let right = parseFactor();
                return Math.pow(left, right);
            }
            return left;
        }

        function parseUnary() {
            let ch = peek();
            if (ch === "+") { pos++; return parseUnary(); }
            if (ch === "-") { pos++; return -parseUnary(); }
            return parsePrimary();
        }

        function parsePrimary() {
            let ch = peek();
            if (ch === null) throw new Error("EOF");
            if (ch === "(") {
                pos++;
                let val = parseExpr();
                if (peek() !== ")") throw new Error("NoClosingParen");
                pos++;
                return val;
            }
            if (/[0-9\.]/.test(ch)) return getNumber();
            if (/[a-zA-Z]/.test(ch)) {
                let word = getWord();
                if (word === "pi") return Math.PI;
                if (word === "e") return Math.E;
                if (peek() === "(") {
                    pos++;
                    let arg = parseExpr();
                    if (peek() !== ")") throw new Error("NoClosingParen");
                    pos++;
                    switch (word) {
                        case "sqrt": return Math.sqrt(arg);
                        case "abs":  return Math.abs(arg);
                        case "sin":  return Math.sin(arg);
                        case "cos":  return Math.cos(arg);
                        case "tan":  return Math.tan(arg);
                        case "log":  return Math.log10(arg);
                        case "ln":   return Math.log(arg);
                        case "floor": return Math.floor(arg);
                        case "ceil":  return Math.ceil(arg);
                        case "round": return Math.round(arg);
                        default: throw new Error("UnknownFunc");
                    }
                }
                throw new Error("UnknownId");
            }
            throw new Error("BadChar");
        }

        try {
            let res = parseExpr();
            if (peek() !== null) return null;
            if (typeof res === "number" && !isNaN(res) && isFinite(res)) {
                return Math.abs(res - Math.round(res)) < 1e-12
                    ? Math.round(res).toString()
                    : Number(res.toFixed(8)).toString();
            }
            return null;
        } catch (e) {
            return null;
        }
    }

    // ─────────────────────────────────────────────────────────────────────
    // Instant Unit & Currency Conversion Evaluator
    // ─────────────────────────────────────────────────────────────────────
    function evaluateConversions(query) {
        if (!query) return null;
        const q = query.trim().toLowerCase();

        // Rates relative to USD = 1.0
        const rates = {
            "usd": 1.0, "dollar": 1.0, "$": 1.0, "دولار": 1.0,
            "sar": 3.75, "riyal": 3.75, "ريال": 3.75, "رس": 3.75,
            "eur": 0.92, "euro": 0.92, "€": 0.92, "يورو": 0.92,
            "gbp": 0.79, "pound": 0.79, "£": 0.79, "باوند": 0.79, "جنيه": 0.79,
            "aed": 3.6725, "dirham": 3.6725, "درهم": 3.6725,
            "kwd": 0.308, "dinar": 0.308, "دينار": 0.308,
            "jpy": 155.0, "yen": 155.0, "¥": 155.0, "ين": 155.0,
            "cny": 7.23, "yuan": 7.23, "يوان": 7.23,
            "try": 34.5, "lira": 34.5, "ليرة": 34.5
        };
        const currLabels = {
            "usd": "USD", "dollar": "USD", "$": "USD", "دولار": "USD",
            "sar": "SAR", "riyal": "SAR", "ريال": "SAR", "رس": "SAR",
            "eur": "EUR", "euro": "EUR", "€": "EUR", "يورو": "EUR",
            "gbp": "GBP", "pound": "GBP", "£": "GBP", "باوند": "GBP", "جنيه": "GBP",
            "aed": "AED", "dirham": "AED", "درهم": "AED",
            "kwd": "KWD", "dinar": "KWD", "دينار": "KWD",
            "jpy": "JPY", "yen": "JPY", "¥": "JPY", "ين": "JPY",
            "cny": "CNY", "yuan": "CNY", "يوان": "CNY",
            "try": "TRY", "lira": "TRY", "ليرة": "TRY"
        };

        const lengthUnits = {
            "km": 1000, "kilometer": 1000, "kilometers": 1000, "كيلو": 1000, "كم": 1000,
            "m": 1, "meter": 1, "meters": 1, "متر": 1, "م": 1,
            "cm": 0.01, "centimeter": 0.01, "centimeters": 0.01, "سم": 0.01, "سنتيمتر": 0.01,
            "mm": 0.001, "millimeter": 0.001, "ملم": 0.001,
            "mi": 1609.344, "mile": 1609.344, "miles": 1609.344, "ميل": 1609.344,
            "yd": 0.9144, "yard": 0.9144, "yards": 0.9144, "ياردة": 0.9144,
            "ft": 0.3048, "foot": 0.3048, "feet": 0.3048, "قدم": 0.3048,
            "in": 0.0254, "inch": 0.0254, "inches": 0.0254, "بوصة": 0.0254, "انش": 0.0254
        };

        const weightUnits = {
            "kg": 1000, "kilogram": 1000, "kilograms": 1000, "كيلو": 1000, "كجم": 1000,
            "g": 1, "gram": 1, "grams": 1, "جرام": 1, "جم": 1,
            "mg": 0.001, "milligram": 0.001, "ملجم": 0.001,
            "lb": 453.592, "lbs": 453.592, "pound": 453.592, "pounds": 453.592, "رطل": 453.592, "باوند": 453.592,
            "oz": 28.3495, "ounce": 28.3495, "ounces": 28.3495, "اونصة": 28.3495, "أونصة": 28.3495
        };

        const dataUnits = {
            "b": 1, "byte": 1, "bytes": 1, "بايت": 1,
            "kb": 1024, "kilobyte": 1024, "كيلوبايت": 1024,
            "mb": 1048576, "megabyte": 1048576, "ميجابايت": 1048576,
            "gb": 1073741824, "gigabyte": 1073741824, "جيجابايت": 1073741824,
            "tb": 1099511627776, "terabyte": 1099511627776, "تيرابايت": 1099511627776
        };

        const m = q.match(/^([0-9\.]+)\s*([a-zA-Z\u0600-\u06FF€$£¥]+)\s*(?:to|in|into|إلى|الى|في|\s)\s*([a-zA-Z\u0600-\u06FF€$£¥]+)$/);
        if (!m) return null;

        const val = parseFloat(m[1]);
        if (isNaN(val)) return null;
        const u1 = m[2].toLowerCase();
        const u2 = m[3].toLowerCase();

        // 1. Currency
        if (rates[u1] !== undefined && rates[u2] !== undefined) {
            const inUsd = val / rates[u1];
            const outVal = inUsd * rates[u2];
            const code1 = currLabels[u1] || u1.toUpperCase();
            const code2 = currLabels[u2] || u2.toUpperCase();
            const formatted = Math.abs(outVal - Math.round(outVal)) < 0.005 ? Math.round(outVal).toString() : outVal.toFixed(2);
            return {
                result: formatted + " " + code2,
                desc: val + " " + code1 + " = " + formatted + " " + code2,
                value: formatted
            };
        }

        // 2. Temperature
        const isC = (u1 === "c" || u1 === "celsius" || u1 === "مئوي");
        const isF = (u1 === "f" || u1 === "fahrenheit" || u1 === "فهرنهايت");
        const isK = (u1 === "k" || u1 === "kelvin" || u1 === "كلفن");
        const toC = (u2 === "c" || u2 === "celsius" || u2 === "مئوي");
        const toF = (u2 === "f" || u2 === "fahrenheit" || u2 === "فهرنهايت");
        const toK = (u2 === "k" || u2 === "kelvin" || u2 === "كلفن");

        if ((isC || isF || isK) && (toC || toF || toK)) {
            let kelvin = 0;
            if (isC) kelvin = val + 273.15;
            else if (isF) kelvin = (val - 32) * (5/9) + 273.15;
            else kelvin = val;

            let outVal = 0;
            let targetUnit = "";
            if (toC) { outVal = kelvin - 273.15; targetUnit = "°C"; }
            else if (toF) { outVal = (kelvin - 273.15) * (9/5) + 32; targetUnit = "°F"; }
            else { outVal = kelvin; targetUnit = "K"; }

            const formatted = Number(outVal.toFixed(2)).toString();
            return {
                result: formatted + " " + targetUnit,
                desc: val + " → " + formatted + " " + targetUnit,
                value: formatted
            };
        }

        // 3. Length
        if (lengthUnits[u1] !== undefined && lengthUnits[u2] !== undefined) {
            const inMeters = val * lengthUnits[u1];
            const outVal = inMeters / lengthUnits[u2];
            const formatted = Number(outVal.toFixed(4)).toString();
            return {
                result: formatted + " " + u2,
                desc: val + " " + u1 + " = " + formatted + " " + u2,
                value: formatted
            };
        }

        // 4. Weight
        if (weightUnits[u1] !== undefined && weightUnits[u2] !== undefined) {
            const inGrams = val * weightUnits[u1];
            const outVal = inGrams / weightUnits[u2];
            const formatted = Number(outVal.toFixed(4)).toString();
            return {
                result: formatted + " " + u2,
                desc: val + " " + u1 + " = " + formatted + " " + u2,
                value: formatted
            };
        }

        // 5. Data
        if (dataUnits[u1] !== undefined && dataUnits[u2] !== undefined) {
            const inBytes = val * dataUnits[u1];
            const outVal = inBytes / dataUnits[u2];
            const formatted = Number(outVal.toFixed(4)).toString();
            return {
                result: formatted + " " + u2.toUpperCase(),
                desc: val + " " + u1.toUpperCase() + " = " + formatted + " " + u2.toUpperCase(),
                value: formatted
            };
        }

        return null;
    }


    // ─────────────────────────────────────────────────────────────────────
    // Normalization & Helpers
    // ─────────────────────────────────────────────────────────────────────
    function normalizeText(text) {
        if (!text) return "";
        return text.toString().toLowerCase()
            .replace(/[\u064B-\u065F\u0670]/g, "")
            .replace(/[أإآٱ]/g, "ا")
            .replace(/ة/g, "ه")
            .replace(/ى/g, "ي")
            .trim();
    }

    function isSubsequence(needle, haystack) {
        if (!needle || !haystack) return false;
        let nIdx = 0, hIdx = 0;
        while (nIdx < needle.length && hIdx < haystack.length) {
            if (needle[nIdx] === haystack[hIdx]) {
                nIdx++;
            }
            hIdx++;
        }
        return nIdx === needle.length;
    }

    function isSubSetting(app) {
        if (!app) return false;
        const cats = app.categories || [];
        const hasSettingCat = cats.some(c =>
            c === "DesktopSettings" ||
            c === "X-XFCE-SettingsDialog" ||
            c === "X-XFCE-PersonalSettings" ||
            c === "X-GNOME-NetworkSettings"
        );
        if (hasSettingCat) return true;
        const id = (app.id || "").toLowerCase();
        if (id.includes("breezestyleconfig") || id.includes("darklystyleconfig") || id.includes("kcm_") || id.includes("geo-handler") || id === "thunar-settings") {
            return true;
        }
        return false;
    }

    // ─────────────────────────────────────────────────────────────────────
    // Applications Index
    // ─────────────────────────────────────────────────────────────────────
    readonly property var allApps: {
        const startTime = Date.now();
        const _rev = _entriesRevision;
        const raw = Array.from(DesktopEntries.applications.values);
        const seen = new Set();
        const list = [];

        // DeloWay built-ins (Settings; the App Store while pamac-manager is installed,
        // standing in for pamac's own entry), defined once in ApplicationManager.
        const builtinKeywords = {
            "settings": ["settings", "preferences", "config", "control", "اعدادات", "إعدادات", "تفضيلات", "ضبط"],
            "store": ["store", "apps", "software", "packages", "install", "pamac", "pkg", "متجر", "تطبيقات", "برامج"]
        };
        for (const b of ApplicationManager.builtinApps) {
            list.push({
                id: b.id,
                name: b.name,
                genericName: b.comment,
                icon: b.icon,
                categories: b.categories,
                comment: b.comment,
                keywords: builtinKeywords[b.id] || [],
                startupClass: b.startupClass,
                execBasename: b.id === "store" ? "pamac-manager" : "settings",
                isWebApp: false,
                isSubSetting: false,
                execute: b.execute
            });
            seen.add(b.id);
        }
        if (ApplicationManager.storeAvailable) seen.add(ApplicationManager.storeEntryId.toLowerCase());

        // All system desktop entries actually installed on disk
        for (let i = 0; i < raw.length; i++) {
            const app = raw[i];
            if (!app || !app.name || !app.id || app.noDisplay) continue;

            const cleanId = app.id.toLowerCase().replace(/\.desktop$/, "");
            if (seen.has(cleanId) || seen.has(app.id)) continue;

            seen.add(cleanId);
            seen.add(app.id);

            // Determine if web app and command basename
            const execStr = app.execString || "";
            const isWeb = execStr.includes("--app-id") || execStr.includes("--profile-directory");
            let execBase = "";
            if (execStr.trim().length > 0) {
                const firstToken = execStr.trim().split(/\s+/)[0];
                execBase = firstToken.replace(/.*\//, "").toLowerCase();
            }

            const item = {
                id: app.id,
                name: app.name,
                genericName: app.genericName || "",
                icon: app.icon || "application-x-executable",
                categories: app.categories || ["All"],
                comment: app.comment || "",
                keywords: app.keywords || [],
                startupClass: app.startupClass || "",
                execBasename: execBase,
                isWebApp: isWeb,
                isSubSetting: false,
                actions: app.actions || [],
                desktopEntry: app,
                execute: function() { ApplicationManager.runEntry(app); }
            };
            item.isSubSetting = root.isSubSetting(item);
            list.push(item);
        }

        root.buildTimeMs = Date.now() - startTime;
        return list;
    }

    // ── App Drawer folders ─────────────────────────────────────────────
    // freedesktop `Categories=` → one folder per app. Order matters: the FIRST folder
    // whose key set intersects the app's categories wins (e.g. an IDE that is also a
    // "TextEditor" lands in Development, a game launcher tagged "Network" in Games).
    // Display order in the drawer is the order below; empty folders are hidden.
    readonly property var categoryDefs: [
        { id: "internet",    icon: "web-browser-symbolic",
          keys: ["Network", "WebBrowser", "Email", "Chat", "InstantMessaging", "IRCClient", "FileTransfer", "P2P", "News"] },
        { id: "media",       icon: "applications-multimedia-symbolic",
          keys: ["AudioVideo", "Audio", "Video", "Player", "Recorder", "Music", "Tuner", "TV"] },
        { id: "office",      icon: "x-office-document-symbolic",
          keys: ["Office", "WordProcessor", "Spreadsheet", "Presentation", "Calendar", "ContactManagement", "Finance", "Viewer"] },
        { id: "graphics",    icon: "applications-graphics-symbolic",
          keys: ["Graphics", "2DGraphics", "3DGraphics", "RasterGraphics", "VectorGraphics", "Photography", "Scanning"] },
        { id: "development", icon: "applications-engineering-symbolic",
          keys: ["Development", "IDE", "Debugger", "RevisionControl", "WebDevelopment", "GUIDesigner", "Profiling"] },
        { id: "games",       icon: "applications-games-symbolic",
          keys: ["Game", "Emulator"] },
        { id: "education",   icon: "applications-science-symbolic",
          keys: ["Education", "Science", "Math", "Languages", "Dictionary"] },
        { id: "system",      icon: "applications-system-symbolic",
          keys: ["System", "Settings", "Monitor", "PackageManager", "TerminalEmulator", "FileManager",
                 "HardwareSettings", "DesktopSettings", "Security"] },
        { id: "utilities",   icon: "applications-utilities-symbolic",
          keys: ["Utility", "Accessories", "Archiving", "Compression", "TextEditor", "Calculator", "Clock"] },
        { id: "other",       icon: "folder-symbolic", keys: [] }
    ]
    // Classification priority (differs from display order on purpose).
    readonly property var _categoryPriority: ["games", "development", "graphics", "media", "office",
                                              "internet", "education", "system", "utilities"]

    function categoryOf(app) {
        if (!app) return "other";
        const cats = (app.categories || []).map(c => String(c));
        if (cats.length > 0) {
            for (const id of root._categoryPriority) {
                const def = root.categoryDefs.find(d => d.id === id);
                if (def && def.keys.some(k => cats.indexOf(k) >= 0)) return id;
            }
        }
        // Browser web apps (PWAs) rarely declare categories — they're internet apps.
        if (app.isWebApp || /^(brave|chrome|chromium|msedge)-/i.test(String(app.id || ""))) return "internet";
        return "other";
    }

    // Filtered apps for drawer categories
    function getFilteredApps(category, filterQuery) {
        const q = filterQuery ? filterQuery.trim() : "";
        const normQ = normalizeText(q);
        const cat = category || "All";

        return allApps.filter(app => {
            // Category filtering
            if (cat === "All") {
                // Filter out sub-settings in "All" view per rule 3
                if (app.isSubSetting && !normQ) return false;
            } else if (cat === "System") {
                // System category includes both regular System apps and sub-settings
                const isSys = app.categories && app.categories.some(c => c.toLowerCase() === "system");
                if (!isSys && !app.isSubSetting) return false;
            } else {
                if (!app.categories) return false;
                const matchCat = app.categories.some(c => c.toLowerCase().includes(cat.toLowerCase()));
                if (!matchCat) return false;
            }

            // Query matching if provided
            if (normQ) {
                const score = scoreApp(app, normQ);
                return score > 0;
            }

            return true;
        });
    }

    // ─────────────────────────────────────────────────────────────────────
    // Scoring & Search Algorithm
    // ─────────────────────────────────────────────────────────────────────
    function scoreApp(app, normQ) {
        if (!normQ || !app) return 0;

        const normName = normalizeText(app.name);
        const normGeneric = normalizeText(app.genericName || "");
        const normStartup = normalizeText(app.startupClass || "");
        const normExec = normalizeText(app.execBasename || "");

        let score = 0;

        // 1. Name match (Highest priority)
        if (normName === normQ) {
            score += 1000;
        } else if (normName.startsWith(normQ)) {
            score += 800;
        } else {
            const words = normName.split(/\s+/);
            if (words.some(w => w.startsWith(normQ))) {
                score += 600;
            } else if (normName.includes(normQ)) {
                score += 400;
            } else if (normQ.length >= 2 && isSubsequence(normQ, normName)) {
                score += 25;
            }
        }

        // 2. Generic name match
        if (normGeneric) {
            if (normGeneric === normQ) score += 350;
            else if (normGeneric.startsWith(normQ)) score += 300;
            else if (normGeneric.includes(normQ)) score += 200;
        }

        // 3. Keywords match
        if (app.keywords && app.keywords.length > 0) {
            for (let i = 0; i < app.keywords.length; i++) {
                const normKw = normalizeText(app.keywords[i]);
                if (normKw === normQ) { score += 200; break; }
                else if (normKw.startsWith(normQ)) { score += 150; break; }
                else if (normKw.includes(normQ)) { score += 100; break; }
            }
        }

        // 4. StartupWMClass (low weight, prefix only)
        if (normStartup && normStartup.startsWith(normQ)) {
            score += 80;
        }

        // 5. Exec basename (lowest weight, prefix only, IGNORED if isWebApp)
        if (!app.isWebApp && normExec && normExec.startsWith(normQ)) {
            score += 40;
        }

        // 6. Frequency & recency weight boost from state
        if (score > 0 && stateData && stateData.usage) {
            const cleanId = (app.id || "").toLowerCase().replace(/\.desktop$/, "");
            const usage = stateData.usage[cleanId];
            if (usage && usage.count > 0) {
                score += Math.min(usage.count * 5, 50);
            }
        }

        return score;
    }

    // ─────────────────────────────────────────────────────────────────────
    // Settings & System Actions
    // ─────────────────────────────────────────────────────────────────────
    readonly property var settingsIndex: [
        {
            "id": "settings-main",
            "type": "setting",
            "name": I18n.isRTL ? "إعدادات النظام" : "System Settings",
            "desc": I18n.isRTL ? "فتح نافذة إعدادات DeloWay الرئيسية" : "Open DeloWay system settings",
            "icon": "settings-symbolic",
            "keywords": ["settings", "preferences", "config", "control", "اعدادات", "إعدادات", "تفضيلات", "ضبط"]
        },
        {
            "id": "appearance",
            "type": "setting",
            "name": I18n.isRTL ? "المظهر والسمة" : "Appearance & Theme",
            "desc": I18n.isRTL ? "الوضع الداكن، الفاتح، والشفافية" : "Dark Mode, Light Mode, Contrast",
            "icon": "applications-graphics-symbolic",
            "keywords": ["theme", "dark", "light", "color", "appearance", "مظهر", "سمة", "داكن", "فاتح", "الوان", "اعدادات", "إعدادات"]
        },
        {
            "id": "desktop",
            "type": "setting",
            "name": I18n.isRTL ? "سطح المكتب والخلفية" : "Desktop & Wallpaper",
            "desc": I18n.isRTL ? "أوضاع سطح المكتب، الأيقونات، والودجات" : "Desktop mode, icons, widgets, and wallpaper",
            "icon": "user-home-symbolic",
            "keywords": ["desktop", "wallpaper", "background", "icons", "clean", "widgets", "خلفية", "سطح المكتب", "ايقونات"]
        },
        {
            "id": "dock",
            "type": "setting",
            "name": I18n.isRTL ? "شريط المهام" : "Dock Settings",
            "desc": I18n.isRTL ? "أوضاع العرض، الإخفاء التلقائي، ومقاس الأيقونات" : "Dock mode, auto-hide, icon size",
            "icon": "view-app-grid-symbolic",
            "keywords": ["dock", "taskbar", "autohide", "size", "pin", "شريط", "مهام", "اخفاء"]
        },
        {
            "id": "topbar",
            "type": "setting",
            "name": I18n.isRTL ? "الشريط العلوي والكبسولات" : "Top Bar & Capsules",
            "desc": I18n.isRTL ? "صيغة الساعة، مساحات العمل، وشعار النظام" : "Clock format, workspaces count, brand logo",
            "icon": "preferences-system-symbolic",
            "keywords": ["topbar", "bar", "clock", "workspaces", "brand", "علوي", "شريط", "ساعة", "كبسولة"]
        },
        {
            "id": "windows",
            "type": "setting",
            "name": I18n.isRTL ? "إدارة النوافذ" : "Window Management",
            "desc": I18n.isRTL ? "حدود النوافذ، الفراغات، واستدارة الزوايا" : "Active borders, gaps, corner rounding",
            "icon": "view-fullscreen-symbolic",
            "keywords": ["window", "border", "gaps", "rounding", "hyprland", "نوافذ", "حدود", "فراغات"]
        },
        {
            "id": "shortcuts",
            "type": "setting",
            "name": I18n.isRTL ? "اختصارات لوحة المفاتيح" : "Keyboard Shortcuts",
            "desc": I18n.isRTL ? "دليل الاختصارات وورقة مفتاح Super" : "Keybindings reference and Super key cheat sheet",
            "icon": "preferences-desktop-keyboard-shortcuts-symbolic",
            "keywords": ["shortcuts", "keys", "hotkeys", "keyboard", "super", "اختصارات", "لوحة", "مفاتيح"]
        },
        {
            "id": "network",
            "type": "setting",
            "name": I18n.isRTL ? "الشبكة والواي فاي" : "Network & Wi-Fi",
            "desc": I18n.isRTL ? "الواي فاي، إيثرنت، وعنوان IP" : "Wi-Fi, Ethernet, IP address, signal",
            "icon": "network-wireless-symbolic",
            "keywords": ["network", "wifi", "internet", "ethernet", "ip", "شبكة", "واي فاي", "انترنت"]
        },
        {
            "id": "bluetooth",
            "type": "setting",
            "name": I18n.isRTL ? "البلوتوث" : "Bluetooth",
            "desc": I18n.isRTL ? "أجهزة البلوتوث، الاقتران، والمحولات" : "Bluetooth devices, pairing, adapters",
            "icon": "bluetooth-active-symbolic",
            "keywords": ["bluetooth", "pair", "device", "audio", "بلوتوث", "اقتران", "سماعات"]
        },
        {
            "id": "power",
            "type": "setting",
            "name": I18n.isRTL ? "الطاقة والبطارية" : "Power & Battery",
            "desc": I18n.isRTL ? "أنماط الطاقة، توقيت السكون، والبطارية" : "Power profiles, sleep timeout, battery status",
            "icon": "power-profile-balanced-symbolic",
            "keywords": ["power", "battery", "sleep", "profile", "طاقة", "بطارية", "سكون"]
        },
        {
            "id": "notifications",
            "type": "setting",
            "name": I18n.isRTL ? "الإشعارات" : "Notifications",
            "desc": I18n.isRTL ? "عدم الإزعاج، واللافتات" : "Do Not Disturb, banners, sounds",
            "icon": "preferences-system-notifications-symbolic",
            "keywords": ["notification", "dnd", "timeout", "alert", "اشعارات", "ازعاج", "تنبيه"]
        },
        {
            "id": "applications",
            "type": "setting",
            "name": I18n.isRTL ? "التطبيقات الافتراضية" : "Default Applications",
            "desc": I18n.isRTL ? "المتصفح، الطرفية، ومدير الملفات الافتراضي" : "Default browser, terminal, file manager",
            "icon": "applications-other-symbolic",
            "keywords": ["apps", "default", "browser", "terminal", "تطبيقات", "افتراضية", "متصفح", "طرفية"]
        },
        {
            "id": "about",
            "type": "setting",
            "name": I18n.isRTL ? "حول DeloWay" : "About DeloWay",
            "desc": I18n.isRTL ? "معلومات النظام، النواة، ومحرك Wayland" : "System info, kernel version, Wayland engine",
            "icon": "dialog-information-symbolic",
            "keywords": ["about", "deloos", "deloway", "system", "kernel", "حول", "نظام", "نواة"]
        }
    ]

    readonly property var systemActions: [
        {
            "id": "lock",
            "type": "action",
            "name": I18n.isRTL ? "قفل الشاشة" : "Lock Screen",
            "desc": I18n.isRTL ? "قفل جلسة Wayland الحالية" : "Lock current Wayland session",
            "icon": "changes-prevent-symbolic",
            "keywords": ["lock", "screen", "session", "sleep", "قفل", "شاشة", "جلسة"]
        },
        {
            "id": "logout",
            "type": "action",
            "name": I18n.isRTL ? "تسجيل الخروج" : "Log Out",
            "desc": I18n.isRTL ? "إنهاء الجلسة والعودة لمدير الدخول" : "Exit desktop session to display manager",
            "icon": "system-log-out-symbolic",
            "keywords": ["logout", "log out", "exit", "quit", "خروج", "تسجيل", "انهاء"]
        },
        {
            "id": "restart",
            "type": "action",
            "name": I18n.isRTL ? "إعادة تشغيل النظام" : "Restart System",
            "desc": I18n.isRTL ? "إعادة تشغيل الحاسوب بأمان" : "Reboot the computer safely",
            "icon": "system-reboot-symbolic",
            "keywords": ["restart", "reboot", "اعادة", "تشغيل", "ريستارت"]
        },
        {
            "id": "shutdown",
            "type": "action",
            "name": I18n.isRTL ? "إيقاف التشغيل" : "Shut Down",
            "desc": I18n.isRTL ? "إطفاء الحاسوب بالكامل" : "Power off the computer",
            "icon": "system-shutdown-symbolic",
            "keywords": ["shutdown", "power off", "turn off", "halt", "ايقاف", "اطفاء", "اغلاق"]
        },
        {
            "id": "sleep",
            "type": "action",
            "name": I18n.isRTL ? "سكون النظام" : "Sleep / Suspend",
            "desc": I18n.isRTL ? "تعليق النظام وحفظ الطاقة" : "Suspend system to RAM",
            "icon": "weather-clear-night-symbolic",
            "keywords": ["sleep", "suspend", "hibernate", "سكون", "تعليق", "نوم"]
        },
        {
            "id": "theme-light",
            "type": "action",
            "name": I18n.isRTL ? "تفعيل النمط الفاتح" : "Light Theme",
            "desc": I18n.isRTL ? "تحويل مظهر الواجهة إلى النمط الفاتح" : "Switch desktop theme to Light",
            "icon": "weather-clear-symbolic",
            "keywords": ["theme", "light", "فاتح", "مضيء", "ثيم"]
        },
        {
            "id": "theme-dark",
            "type": "action",
            "name": I18n.isRTL ? "تفعيل النمط الداكن" : "Dark Theme",
            "desc": I18n.isRTL ? "تحويل مظهر الواجهة إلى النمط الداكن OLED" : "Switch desktop theme to Dark OLED",
            "icon": "weather-clear-night-symbolic",
            "keywords": ["theme", "dark", "oled", "داكن", "اسود", "مظلم", "ثيم"]
        },
        {
            "id": "theme-glass",
            "type": "action",
            "name": I18n.isRTL ? "تفعيل النمط الزجاجي" : "Glass Theme",
            "desc": I18n.isRTL ? "تحويل مظهر الواجهة إلى النمط الزجاجي الشفاف" : "Switch desktop theme to Translucent Glass",
            "icon": "view-reveal-symbolic",
            "keywords": ["theme", "glass", "acrylic", "زجاجي", "شفاف", "ثيم"]
        },
        {
            "id": "screenshot",
            "type": "action",
            "name": I18n.isRTL ? "أداة لقطة الشاشة" : "Screenshot Tool",
            "desc": I18n.isRTL ? "التقاط صورة لنافذة أو منطقة أو الشاشة كاملة" : "Capture area, active window, or full screen",
            "icon": "camera-photo-symbolic",
            "keywords": ["screenshot", "capture", "snip", "لقطة", "شاشة", "تصوير"]
        },
        {
            "id": "record",
            "type": "action",
            "name": I18n.isRTL ? "تسجيل الشاشة فيديو" : "Screen Recorder",
            "desc": I18n.isRTL ? "تسجيل فيديو أو صورة GIF للشاشة" : "Record video (MP4) or GIF of your screen",
            "icon": "media-record-symbolic",
            "keywords": ["record", "recorder", "video", "gif", "تسجيل", "فيديو", "شاشة"]
        }
    ]

    // ─────────────────────────────────────────────────────────────────────
    // Search (Unified Scored Results)
    // ─────────────────────────────────────────────────────────────────────
    function search(query) {
        const q = query ? query.trim() : "";
        if (!q) return [];
        const normQ = normalizeText(q);
        const results = [];

        // 1. Instant Conversions evaluation
        const convRes = evaluateConversions(q);
        if (convRes !== null) {
            results.push({
                "id": "conv-result",
                "type": "calc",
                "name": "= " + convRes.result,
                "desc": convRes.desc + " • " + (I18n.isRTL ? "اضغط Enter للنسخ إلى الحافظة" : "Press Enter to copy to clipboard"),
                "icon": "preferences-system-time-symbolic",
                "isAppIcon": false,
                "score": 10000,
                "data": { "value": convRes.value }
            });
        }

        // 2. Safe Calculator evaluation
        const mathRes = evaluateMath(q);
        if (mathRes !== null && (!convRes || convRes.result !== mathRes)) {
            results.push({
                "id": "calc-result",
                "type": "calc",
                "name": "= " + mathRes,
                "desc": q + " • " + (I18n.isRTL ? "اضغط Enter للنسخ إلى الحافظة" : "Press Enter to copy to clipboard"),
                "icon": "accessories-calculator-symbolic",
                "isAppIcon": false,
                "score": 9999,
                "data": { "value": mathRes }
            });
        }

        // 3. Applications (scored)
        for (let i = 0; i < allApps.length; i++) {
            const app = allApps[i];
            const s = scoreApp(app, normQ);
            if (s > 0) {
                // Description: genericName or category, never raw English comment
                let desc = app.genericName;
                if (!desc && app.categories && app.categories.length > 0) {
                    desc = app.categories[0];
                }
                if (!desc) {
                    desc = I18n.isRTL ? "تطبيق" : "Application";
                }

                results.push({
                    "id": app.id,
                    "type": "app",
                    "name": app.name,
                    "desc": desc,
                    "icon": app.icon,
                    "isAppIcon": true,
                    "score": s,
                    "data": app
                });
            }
        }

        // 4. Settings
        for (let i = 0; i < settingsIndex.length; i++) {
            const s = settingsIndex[i];
            // A page hidden for missing hardware (Bluetooth without an adapter) is not offered
            if (ShellState.settingsPages[s.id] && !ShellState.settingsPageListed(s.id)) continue;
            const normName = normalizeText(s.name);
            const normDesc = normalizeText(s.desc);
            const matchesKw = s.keywords.some(k => normalizeText(k).includes(normQ));

            if (normName.includes(normQ) || normDesc.includes(normQ) || matchesKw) {
                let score = 300;
                if (normName === normQ) score = 950;
                else if (normName.startsWith(normQ)) score = 750;
                else if (matchesKw) score = 500;

                results.push({
                    "id": s.id,
                    "type": "setting",
                    "name": s.name,
                    "desc": s.desc,
                    "icon": s.icon,
                    "isAppIcon": false,
                    "score": score,
                    "data": s
                });
            }
        }

        // 5. System actions
        for (let i = 0; i < systemActions.length; i++) {
            const a = systemActions[i];
            const normName = normalizeText(a.name);
            const normDesc = normalizeText(a.desc);
            const matchesKw = a.keywords.some(k => normalizeText(k).includes(normQ));

            if (normName.includes(normQ) || normDesc.includes(normQ) || matchesKw) {
                let score = 250;
                if (normName === normQ) score = 900;
                else if (normName.startsWith(normQ)) score = 700;

                results.push({
                    "id": a.id,
                    "type": "action",
                    "name": a.name,
                    "desc": a.desc,
                    "icon": a.icon,
                    "isAppIcon": false,
                    "score": score,
                    "data": a
                });
            }
        }

        // 6. User Files & Desktop Items (Space to preview with Quick Look)
        if (typeof DesktopManager !== "undefined" && DesktopManager.allItems) {
            const items = DesktopManager.allItems;
            for (let i = 0; i < items.length; i++) {
                const item = items[i];
                if (!item || !item.name) continue;
                const normName = normalizeText(item.name);
                if (normName.includes(normQ)) {
                    let score = 220;
                    if (normName === normQ) score = 880;
                    else if (normName.startsWith(normQ)) score = 680;

                    results.push({
                        "id": "file-" + (item.path || item.id),
                        "type": "file",
                        "name": item.name,
                        "desc": (item.path || "") + " • " + (I18n.isRTL ? "اضغط Space للمعاينة" : "Press Space to preview"),
                        "icon": item.icon || "document-open-symbolic",
                        "isAppIcon": false,
                        "score": score,
                        "data": { "path": item.path, "name": item.name }
                    });
                }
            }
        }

        // Sort by score descending
        results.sort((a, b) => b.score - a.score);

        return results;
    }

    Component.onCompleted: {
        loadState();
    }
}

# DeloWay Architecture & Development Guidelines for AI Agents

> **CRITICAL ARCHITECTURAL DIRECTIVE: STRICT MONOCHROME IDENTITY**
> DeloWay is an OLED-first, high-contrast monochrome desktop shell. It strictly possesses only two theme modes: **Dark** (pure OLED blacks and neutral grays) and **Light** (crisp high-contrast neutrals).
>
> **There is NO decorative accent color system.** The built-in themes have no accent at all. The optional "More themes" pack may colour functional states only (see §1.4). Any decorative colored accent is an architectural bug.

---

## 1. Visual Identity & Contrast Rules

1. **Monochrome Hierarchy**:
   - Visual hierarchy, elevation, and focus are established strictly through **luminance (brightness)**, **font weights**, **layering**, and **opacity/alpha**, NEVER through decorative colors.
   - Active/selected states use neutral contrast:
     - In **Dark Mode**: Solid white (`#ffffff`) or high-luminance surface with black text (`#000000`).
     - In **Light Mode**: Solid dark slate (`#0f172a` / `#111827`) with white text (`#ffffff`).

2. **Semantic Colors Strictly Restricted**:
   - Only three semantic colors are permitted across the entire system:
     - **Danger / Urgent**: Red (`#ef4444` / `Theme.colors.urgent`) for destructive actions, errors, and removal.
     - **Warning**: Amber / Yellow (`#f59e0b` / `Theme.colors.warning`) for alerts and cautions.
     - **Success / Online**: Green (`#10b981` / `Theme.colors.success`) for connectivity and task completion.
   - **Scale Restriction**: Semantic colors must ONLY be used in tiny indicators (status dots $\le 8\text{px}$, warning badges, icon glyphs). They must **NEVER** be used as large surface fills or dominant container backgrounds.

3. **No Hardcoded Hex Colors in Components**:
   - All colors must reference tokens from `shell/theme/Theme.qml` (e.g., `Theme.notchText`, `Theme.notchBackground`, `Theme.colors.surface`, `Theme.colors.borderHighlight`).
   - Adding or modifying tokens must occur exclusively in `Theme.qml` and the theme data files: `shell/theme/themes/{dark,glass,light}.json` (built-in), `shell/theme/pack/<id>.json` ("More themes") and `shell/theme/tokens.json` (how a theme file becomes shell, GTK, KDE, Qt and kitty colours; read by `ThemeData.js` and `scripts/deloway_themes.py`).

4. **"More themes" pack (optional, off by default)**:
   - The built-in Dark, Glass and Light themes stay strictly monochrome. Popular palettes (Catppuccin, Nord, …) live in `shell/theme/pack/`, one JSON file per theme with its official source URL and licence; adding one needs no code change.
   - A pack palette's accent is used ONLY for functional states: the active workspace, a switched-on toggle, a selection outline, the focus ring (and the active window border). Components reach it only through `Theme.accentFunctional`, `Theme.toggleOn`, `Theme.focusRing`, `Theme.selectionOutline`, `Theme.wsActiveBg`, `Theme.qsTileActive`; never through raw theme data. `check-theme.sh` enforces this.
   - Text tokens must meet WCAG AA on every surface level (`python3 scripts/deloway_themes.py contrast`); a failing official value is adjusted and listed under `adjusted` in the theme file.

---

## 2. Process & Runtime Constraints

1. **Zero Hot-Reload Policy**:
   - Never rely on or trigger Quickshell hot-reloading (`qs -r` or saving while watching). Quickshell has a registered upstream multi-threaded crash trace during live QML reloads.
   - Always perform a clean process restart:
     ```bash
     killall quickshell; sleep 1.5; hyprctl dispatch exec "quickshell -p /home/waleed/Projects/Deloway/shell"
     ```
   - Verify logs after restart with:
     ```bash
     qs log -p /home/waleed/Projects/Deloway/shell
     ```
     Ensure **zero new warnings or error stack traces**.

2. **Mandatory Theme Pre-flight Validation**:
   - Before committing any changes, you MUST run:
     ```bash
     ./scripts/check-theme.sh
     ```
   - The test must report `100% Monochrome compliance. Zero accent violations found.` with exit code `0`.

3. **Sequential Execution & Verification**:
   - Implement tasks sequentially. Stop and provide empirical evidence (clean `qs log`, screenshots via `grim`) after modifying major components.
   - Keep git commits atomic and well-documented.

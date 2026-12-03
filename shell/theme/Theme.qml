pragma Singleton
import QtQuick
import Quickshell
import "../services"

Item {
    id: root

    // ── Single source of truth: ConfigManager.themeMode (persisted in deloway.json).
    // Everything here is DERIVED — nothing assigns mode/colors imperatively, and
    // nothing is read from or written to theme.json at runtime any more (that file
    // used to override the mode and fed scaled font sizes back in as the base).
    // The typeof guard stays: Theme and ConfigManager import each other.
    readonly property string themeName: {
        if (typeof ConfigManager !== "undefined" && ConfigManager.themeName) {
            const t = ConfigManager.themeName;
            if (t === "dark" || t === "glass" || t === "light") return t;
        }
        return "dark";
    }
    readonly property bool isGlass: themeName === "glass"
    readonly property string mode: (typeof ConfigManager !== "undefined" && ConfigManager.themeMode === "light")
                                   ? "light" : (themeName === "light" ? "light" : "dark")
    readonly property bool isDark: mode === "dark"
    readonly property real fontScale: (typeof ConfigManager !== "undefined" && ConfigManager.fontSizeScale)
                                     ? ConfigManager.fontSizeScale : 1.0
    readonly property string fontFamily: (typeof ConfigManager !== "undefined" && ConfigManager.fontFamily)
                                         ? ConfigManager.fontFamily : "Cairo"

    function fontSize(baseSize) {
        return Math.max(12, Math.round(baseSize * root.fontScale));
    }


    // -------------------------------------------------------------------------
    // Performance Tiers (NewPlan.md §3)
    // 0 = Efficient (No blur, opacity-only fades, no heavy shadows)
    // 1 = Balanced  (Controlled blur on primary layer, standard motion)
    // 2 = High      (Full Mica/Acrylic glass, layered shadows, full curves)
    // -------------------------------------------------------------------------
    readonly property int performanceTier: (typeof ConfigManager !== "undefined" && ConfigManager.performanceTier !== undefined)
                                           ? ConfigManager.performanceTier : 1

    readonly property bool enableShadows: performanceTier >= 1
    readonly property bool reduceMotion: performanceTier === 0

    // -------------------------------------------------------------------------
    // Motion Tokens (NewPlan.md §4.4)
    // Two canonical durations only. Standardized cubic curves.
    // -------------------------------------------------------------------------
    readonly property int motionFast: 120
    readonly property int motionBase: (performanceTier === 0) ? 140 : 220
    readonly property int motionLong: (performanceTier === 0) ? 0 : 360
    readonly property int motionStagger: (performanceTier === 0) ? 0 : 40
    readonly property int motionThemeFade: (performanceTier === 0) ? 0 : 200
    readonly property int easingTheme: Easing.InOutQuad
    readonly property int motionWallpaperFade: (performanceTier === 0) ? 0 : 400
    readonly property int easingWallpaper: Easing.OutCubic
    readonly property int easingEnter: Easing.OutCubic
    readonly property int easingExit: Easing.InCubic

    // -------------------------------------------------------------------------
    // OOBE Setup Wizard Tokens
    // -------------------------------------------------------------------------
    readonly property color oobeBackdropDark: Qt.rgba(0, 0, 0, 0.65)
    readonly property color oobeBackdropLight: Qt.rgba(0, 0, 0, 0.35)
    readonly property int oobePanelWidth: 860
    readonly property int oobePanelHeight: 620
    readonly property real oobeLetterSpacing: 3.0

    // Appearance Tab Card Tokens (refined Apple-like restraint)
    readonly property color cardBorderSelected: isDark ? Qt.rgba(1, 1, 1, 0.38) : Qt.rgba(0, 0, 0, 0.32)
    readonly property color cardBorderUnselected: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color cardBorderHover: isDark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(0, 0, 0, 0.16)

    // -------------------------------------------------------------------------
    // Radius Tokens (NewPlan.md §4.2)
    // 3 canonical values only: Small (buttons, inputs), Medium (cards), Large (windows, Dock, Notch).
    // -------------------------------------------------------------------------
    // "Shell Corner Radius" (Settings → Appearance) scales every card/tile/control radius.
    // 8px = 1.0 (design default); 4px ≈ 0.67 (sharp); 14px = 1.5 (rounded).
    // Outer capsule/notch/dock silhouettes are geometry, not "corners", and stay fixed.
    readonly property real radiusScale: {
        const r = (typeof ConfigManager !== "undefined" && ConfigManager.elementRadius !== undefined) ? ConfigManager.elementRadius : 8;
        return Math.max(0.5, Math.min(1.6, 1 + (r - 8) / 12));
    }
    function scaledRadius(base) { return Math.round(base * root.radiusScale); }

    readonly property int radiusSmall: scaledRadius(6)
    readonly property int radiusMedium: scaledRadius(10)
    readonly property int radiusLarge: scaledRadius(14)

    // -------------------------------------------------------------------------
    // Spacing Tokens (NewPlan.md §4.3) - 8pt Grid
    // -------------------------------------------------------------------------
    readonly property int space4: 4
    readonly property int space6: 6
    readonly property int space8: 8
    readonly property int space12: 12
    readonly property int space16: 16
    readonly property int space20: 20
    readonly property int space24: 24
    readonly property int space48: 48

    // Legacy palette, re-based on neutral greys (was blue-slate: #101318, #1b202c,
    // #9da7be…). Tertiary/muted text meet WCAG AA on their surfaces.
    readonly property var darkPalette: ({
        "background": "#000000",
        "backgroundAlt": "#0a0a0a",
        "surface": "#0d0d0d",
        "surfaceLayer1": "#0d0d0d",
        "surfaceLayer2": "#141414",
        "surfaceCard": "#0d0d0d",
        "surfaceElevated": "#141414",
        "surfaceHover": "#1c1c1c",
        "surfaceActive": "#262626",
        "surfaceVariant": "#0a0a0a",
        "border": "#262626",
        "borderSubtle": "#1a1a1a",
        "borderHighlight": "#404040",
        "primary": "#ffffff",
        "primaryHover": "#e5e5e5",
        "primaryActive": "#d4d4d4",
        "accent": "#ffffff",
        "accentSecondary": "#a3a3a3",
        "accentText": "#000000",
        "text": "#ffffff",
        "textPrimary": "#ffffff",
        "textSecondary": "#a3a3a3",
        "textTertiary": "#808080",
        "textMuted": "#808080",
        "activeIndicator": "#ffffff",
        "urgent": "#ef4444",
        "danger": "#ef4444",
        "warning": "#f59e0b",
        "success": "#10b981",
        "folderBase": "#d4d4d4",
        "folderAccent": "#a3a3a3",
        "folderHighlight": "#e5e5e5",
        "folderEmblem": "#ffffff",
        "selectionForeground": "#000000",
        "selectionBackground": "#e5e5e5",
        "cursor": "#ffffff",
        "cursorTextColor": "#000000",
        "urlColor": "#d4d4d4",
        "activeTabForeground": "#000000",
        "activeTabBackground": "#ffffff",
        "inactiveTabForeground": "#a3a3a3",
        "inactiveTabBackground": "#141414",
        "tabBarBackground": "#000000",
        "selectionFill": "#ffffff",
        "selectionAlpha": 0.16,
        "selectionBorder": "#ffffff",
        "selectionBorderAlpha": 0.35,
        "hoverFill": "#ffffff",
        "hoverAlpha": 0.08
    })

    readonly property var lightPalette: ({
        "background": "#f5f5f5",
        "backgroundAlt": "#ebebeb",
        "surface": "#ffffff",
        "surfaceLayer1": "#ffffff",
        "surfaceLayer2": "#fafafa",
        "surfaceCard": "#ffffff",
        "surfaceElevated": "#ffffff",
        "surfaceHover": "#f0f0f0",
        "surfaceActive": "#e5e5e5",
        "surfaceVariant": "#fafafa",
        "border": "#d4d4d4",
        "borderSubtle": "#e5e5e5",
        "borderHighlight": "#a3a3a3",
        "primary": "#0f172a",
        "primaryHover": "#262626",
        "primaryActive": "#404040",
        "accent": "#0f172a",
        "accentSecondary": "#525252",
        "accentText": "#ffffff",
        "text": "#111827",
        "textPrimary": "#111827",
        "textSecondary": "#525252",
        "textTertiary": "#6b6b6b",
        "textMuted": "#6b6b6b",
        "activeIndicator": "#0f172a",
        "urgent": "#ef4444",
        "danger": "#ef4444",
        "warning": "#d97706",
        "success": "#059669",
        "folderBase": "#525252",
        "folderAccent": "#404040",
        "folderHighlight": "#737373",
        "folderEmblem": "#ffffff",
        "selectionForeground": "#ffffff",
        "selectionBackground": "#0f172a",
        "cursor": "#0f172a",
        "cursorTextColor": "#ffffff",
        "urlColor": "#262626",
        "activeTabForeground": "#ffffff",
        "activeTabBackground": "#0f172a",
        "inactiveTabForeground": "#525252",
        "inactiveTabBackground": "#fafafa",
        "tabBarBackground": "#f5f5f5",
        "selectionFill": "#0f172a",
        "selectionAlpha": 0.12,
        "selectionBorder": "#0f172a",
        "selectionBorderAlpha": 0.25,
        "hoverFill": "#0f172a",
        "hoverAlpha": 0.06
    })

    readonly property var glassPalette: ({
        "background": "#000000",
        "backgroundAlpha": 0.60,
        "shellBase": "#1e1e1e",
        "shellAlpha": 0.38,
        "backgroundAlt": "#0a0a0a",
        "surface": "#0d0d0d",
        "surfaceLayer1": "#0d0d0d",
        "surfaceLayer2": "#141414",
        "surfaceCard": "#0d0d0d",
        "surfaceElevated": "#141414",
        "surfaceHover": "#1c1c1c",
        "surfaceActive": "#262626",
        "surfaceVariant": "#0a0a0a",
        "border": "#262626",
        "borderSubtle": "#1a1a1a",
        "borderHighlight": "#404040",
        "primary": "#ffffff",
        "primaryHover": "#e5e5e5",
        "primaryActive": "#d4d4d4",
        "accent": "#ffffff",
        "accentSecondary": "#a3a3a3",
        "accentText": "#000000",
        "text": "#ffffff",
        "textPrimary": "#ffffff",
        "textSecondary": "#a3a3a3",
        "textTertiary": "#8e8e8e",
        "textMuted": "#8e8e8e",
        "activeIndicator": "#ffffff",
        "urgent": "#ef4444",
        "danger": "#ef4444",
        "warning": "#f59e0b",
        "success": "#10b981",
        "folderBase": "#d4d4d4",
        "folderAccent": "#a3a3a3",
        "folderHighlight": "#e5e5e5",
        "folderEmblem": "#ffffff",
        "selectionForeground": "#000000",
        "selectionBackground": "#e5e5e5",
        "cursor": "#ffffff",
        "cursorTextColor": "#000000",
        "urlColor": "#d4d4d4",
        "activeTabForeground": "#000000",
        "activeTabBackground": "#ffffff",
        "inactiveTabForeground": "#a3a3a3",
        "inactiveTabBackground": "#141414",
        "tabBarBackground": "#000000",
        "selectionFill": "#ffffff",
        "selectionAlpha": 0.16,
        "selectionBorder": "#ffffff",
        "selectionBorderAlpha": 0.35,
        "hoverFill": "#ffffff",
        "hoverAlpha": 0.08
    })

    readonly property var darkAnsi: ({
        "color0": "#383a42",
        "color1": "#e06c75",
        "color2": "#7ec794",
        "color3": "#deb06c",
        "color4": "#6cb6eb",
        "color5": "#c678dd",
        "color6": "#56b6c2",
        "color7": "#dcdcdc",
        "color8": "#767676",
        "color9": "#f08080",
        "color10": "#8ae6a4",
        "color11": "#e5c07b",
        "color12": "#80c8ff",
        "color13": "#d896ec",
        "color14": "#70d4e0",
        "color15": "#ffffff"
    })

    readonly property var lightAnsi: ({
        "color0": "#18181b",
        "color1": "#b91c1c",
        "color2": "#166534",
        "color3": "#854d0e",
        "color4": "#1d4ed8",
        "color5": "#7e22ce",
        "color6": "#0e7490",
        "color7": "#71717a",
        "color8": "#52525b",
        "color9": "#dc2626",
        "color10": "#15803d",
        "color11": "#a16207",
        "color12": "#2563eb",
        "color13": "#9333ea",
        "color14": "#155e75",
        "color15": "#09090b"
    })

    readonly property var glassAnsi: ({
        "color0": "#404040",
        "color1": "#e06c75",
        "color2": "#7ec794",
        "color3": "#deb06c",
        "color4": "#6cb6eb",
        "color5": "#c678dd",
        "color6": "#56b6c2",
        "color7": "#dcdcdc",
        "color8": "#8e8e8e",
        "color9": "#f08080",
        "color10": "#8ae6a4",
        "color11": "#e5c07b",
        "color12": "#80c8ff",
        "color13": "#d896ec",
        "color14": "#70d4e0",
        "color15": "#ffffff"
    })

    readonly property var ansi: isGlass ? glassAnsi : (isDark ? darkAnsi : lightAnsi)

    readonly property var colors: isGlass ? glassPalette : (isDark ? darkPalette : lightPalette)

    // ── Mode-aware tokens that replace raw `isDark ? "#hex" : "#hex"` in components ──
    readonly property color inverseSurface: isDark ? "#ffffff" : "#0f172a"   // selected pill / primary fill
    readonly property color inverseText: isDark ? "#000000" : "#ffffff"      // text/knob on inverseSurface
    readonly property color textSelection: isDark ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(0, 0, 0, 0.20)
    readonly property color selectedSurface: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
    readonly property color toggleKnobOff: isDark ? "#ffffff" : "#737373"
    readonly property color wallpaperTint: isDark ? Qt.alpha(colors.background, 0.15) : Qt.alpha(colors.text, 0.07)
    readonly property color captionScrim: Qt.alpha(notchBackground, 0.85)   // text strips over images
    readonly property color modalScrim: Qt.rgba(0, 0, 0, 0.60)             // neutral dim behind dialogs
    // On-image tokens: text and scrims drawn over a wallpaper/photo are mode-independent.
    readonly property color onImageText: "#ffffff"
    // Desktop icon names: white on at least 58% black reads at 4.5:1 or better even over
    // a white wallpaper; hovered / selected names darken further instead of losing it.
    readonly property color imageLabelScrim: Qt.rgba(0, 0, 0, 0.58)
    readonly property color imageLabelScrimActive: Qt.rgba(0, 0, 0, 0.76)
    // Hovered / selected desktop icons: a light fill and a two-tone ring (dark outside,
    // light inside) — one of the two lines shows on a white, a black or a busy wallpaper.
    readonly property color imageSelectionFill: Qt.rgba(1, 1, 1, 0.16)
    readonly property color imageHoverFill: Qt.rgba(1, 1, 1, 0.10)
    readonly property color imageRingOuter: Qt.rgba(0, 0, 0, 0.45)
    readonly property color imageRingInner: Qt.rgba(1, 1, 1, 0.60)
    readonly property color imageHoverRingOuter: Qt.rgba(0, 0, 0, 0.22)
    readonly property color imageHoverRingInner: Qt.rgba(1, 1, 1, 0.28)
    readonly property color imageScrimSoft: Qt.rgba(0, 0, 0, 0.28)
    readonly property color imageScrim: Qt.rgba(0, 0, 0, 0.40)
    readonly property color imageScrimStrong: Qt.rgba(0, 0, 0, 0.65)
    readonly property color primaryHover: colors.primaryHover

    // Direct color accessors for cleaner QML code
    readonly property color accent: colors.accent || (isDark ? "#ffffff" : "#0f172a")
    readonly property color textOnAccent: isDark ? "#000000" : "#ffffff"
    readonly property color textOnPrimary: isDark ? "#000000" : "#ffffff"
    readonly property color textOnDanger: "#ffffff"                     // on red hover fills
    readonly property color pureSurface: isDark ? "#000000" : "#ffffff"  // edge-to-edge black / white cards
    readonly property color annotationInk: "#ffffff"                     // screenshot markup strokes
    readonly property color urgent: colors.urgent || "#ef4444"
    readonly property color danger: colors.danger || urgent
    readonly property color warning: colors.warning || "#f59e0b"


    // Fluent materials — opacity used for Mica / Acrylic surfaces

    // Reactive overlays — derive from text so they invert with the theme mode
    readonly property color overlayHover: Qt.alpha(colors.text, 0.065)
    readonly property color overlayHoverStrong: Qt.alpha(colors.text, 0.10)
    readonly property color hairline: Qt.alpha(colors.text, 0.08)

    // -------------------------------------------------------------------------
    // Dynamic Deep Black / Notch Surface Tokens (Unified OLED / Clean Light)
    // -------------------------------------------------------------------------
    readonly property color notchBackground: isDark ? "#000000" : "#ffffff"
    readonly property real capsuleAlpha: isGlass ? 0.38 : 1.0
    readonly property color capsuleBackground: isGlass ? "#1e1e1e" : (isDark ? "#000000" : "#ffffff")
    readonly property color capsuleFill: isGlass
        ? Qt.rgba(capsuleBackground.r, capsuleBackground.g, capsuleBackground.b, capsuleAlpha)
        : (isDark ? "#000000" : "#ffffff")
    readonly property color capsuleBorder: isGlass
        ? Qt.rgba(1, 1, 1, 0.14)
        : (isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10))
    // Application windows (Settings, Setup Wizard, etc.) use 0.60 opacity in Glass mode
    // combined with deep 4-pass 18px blur to provide a visible frosted glass look while
    // maintaining crisp text contrast across backgrounds.
    // ── Overview (Mission Control) ─────────────────────────────────────
    // Glass keeps its own deeper, slightly opaque greys so thumbnails stay legible over
    // the blur; dark and light reuse the notch surfaces.
    readonly property color overviewBorder: isGlass ? capsuleBorder : notchBorder
    readonly property color overviewPanel: isGlass ? capsuleFill : notchBackground
    readonly property color overviewCard: isGlass ? Qt.rgba(0.08, 0.08, 0.08, 0.88) : notchBackground
    readonly property color overviewCardHover: isGlass ? Qt.rgba(0.11, 0.11, 0.11, 0.92) : notchSurfaceHover
    readonly property color overviewCardActive: isGlass ? Qt.rgba(0.14, 0.14, 0.14, 0.94) : notchSurfaceActive
    readonly property color overviewWell: isGlass ? Qt.rgba(0.04, 0.04, 0.04, 0.70) : notchSurface
    readonly property color overviewThumbBase: isGlass ? Qt.rgba(1, 1, 1, 0.10) : pureSurface
    readonly property color overviewHint: isGlass ? Qt.rgba(0.12, 0.12, 0.12, 0.85) : notchSurfaceHover

    readonly property real windowAlpha: isGlass ? (glassPalette.backgroundAlpha || 0.60) : 1.0
    readonly property color windowFill: isGlass
        ? Qt.rgba(capsuleBackground.r, capsuleBackground.g, capsuleBackground.b, windowAlpha)
        : (isDark ? "#000000" : "#ffffff")
    readonly property color windowBorder: isGlass
        ? Qt.rgba(1, 1, 1, 0.16)
        : (isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10))
    readonly property color windowCardFill: isGlass
        ? Qt.rgba(0, 0, 0, 0.20)
        : notchSurface
    readonly property color windowCardBorder: isGlass
        ? Qt.rgba(1, 1, 1, 0.08)
        : notchBorderSubtle
    readonly property color notchText: isDark ? "#ffffff" : "#0f172a"
    readonly property color notchTextSecondary: colors.textSecondary
    readonly property color notchTextTertiary: colors.textTertiary
    // Reading-text tokens for dense surfaces (notifications). OPAQUE neutral greys instead of
    // alpha: alpha text over black/blur renders thin and washed-out with native hinting,
    // especially for Arabic strokes. Body ≈ 88% luminance, meta ≈ 70% (dark mode).
    readonly property color notchTextBody: isDark ? Qt.rgba(0.88, 0.88, 0.88, 1) : Qt.rgba(0.14, 0.14, 0.14, 1)
    readonly property color notchTextMeta: isDark ? Qt.rgba(0.70, 0.70, 0.70, 1) : Qt.rgba(0.34, 0.34, 0.34, 1)
    readonly property color notchSurface: isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.04)
    readonly property color notchSurfaceElevated: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07)
    readonly property color notchSurfaceHover: isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color notchSurfaceActive: isDark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.12)
    readonly property color notchBorder: isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color notchBorderSubtle: isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color notchBorderHighlight: isDark ? Qt.rgba(1, 1, 1, 0.25) : Qt.rgba(0, 0, 0, 0.18)
    readonly property color notchShadow: isGlass
        ? Qt.rgba(0, 0, 0, 0.12)
        : (isDark ? Qt.rgba(0, 0, 0, 0.50) : Qt.rgba(0, 0, 0, 0.12))
    readonly property int notchRadiusWindow: 26
    readonly property int notchRadiusPanel: scaledRadius(16)
    readonly property int notchRadiusCard: scaledRadius(12)
    readonly property int notchRadiusPill: scaledRadius(8)
    readonly property int radiusDock: scaledRadius(18)

    // Theme Preview Tokens (for Theme selection in Appearance Tab)
    readonly property color themeDarkBackground: darkPalette.background
    readonly property color themeDarkSurface: darkPalette.surfaceLayer2
    readonly property color themeDarkBorder: darkPalette.border
    readonly property color themeDarkText: darkPalette.textPrimary
    readonly property color themeDarkTextSecondary: darkPalette.textSecondary

    readonly property color themeGlassBackground: darkPalette.backgroundAlt
    readonly property color themeGlassSurface: Qt.rgba(0.118, 0.118, 0.118, 0.38)
    readonly property color themeGlassBorder: Qt.rgba(1, 1, 1, 0.14)
    readonly property color themeGlassText: darkPalette.textPrimary
    readonly property color themeGlassTextSecondary: darkPalette.textSecondary

    readonly property color themeLightBackground: lightPalette.background
    readonly property color themeLightSurface: lightPalette.surface
    readonly property color themeLightBorder: lightPalette.border
    readonly property color themeLightText: lightPalette.textPrimary
    readonly property color themeLightTextSecondary: lightPalette.textSecondary

    // Dock Tokens (Unified with OLED Notch/Capsule aesthetic)
    readonly property color dockGlass: capsuleFill
    readonly property color dockBorder: capsuleBorder
    readonly property color dockDot: isDark ? Qt.rgba(1, 1, 1, 0.95) : Qt.rgba(0, 0, 0, 0.85)
    readonly property color dockDivider: notchBorderHighlight
    readonly property color dockDividerFaint: notchBorder               // pinned | running
    readonly property color dockIndicator: dockDot                        // focused app pill
    readonly property color dockIndicatorIdle: isDark ? Qt.rgba(1, 1, 1, 0.50) : Qt.rgba(0, 0, 0, 0.42)
    readonly property color dockActiveWell: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color dockActiveWellHover: isDark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.09)
    readonly property color dockHoverWell: isDark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.045)

    // Semantic Component Tokens (Dark / Light adaptive)
    readonly property color calendarPast: isDark ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.45)
    readonly property color calendarFuture: isDark ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.45)

    // Quick Settings Capsule Tokens (4px unit grid, refined scale)
    readonly property int qsTileHeight: 52
    readonly property int qsTileRadius: scaledRadius(16)
    readonly property int qsCardRadius: scaledRadius(16)
    readonly property int qsPadding: 12

    readonly property color qsTileBackground: isDark ? Qt.rgba(1, 1, 1, 0.05) : Qt.rgba(0, 0, 0, 0.04)
    readonly property color qsTileBackgroundHover: isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.07)
    readonly property color qsTileBorder: isDark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color qsTileIconCircleInactive: isDark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.07)
    readonly property color qsTileActive: isDark ? "#ffffff" : colors.textPrimary
    readonly property color qsTileIconActive: isDark ? "#000000" : "#ffffff"
    readonly property color qsSliderTrack: notchSurfaceElevated
    readonly property color qsSliderTrackHover: notchSurfaceHover
    readonly property color notchSliderFill: isDark ? "#ffffff" : "#0f172a"
    readonly property color qsSliderFill: notchSliderFill
    readonly property color qsSliderIconActive: isDark ? "#000000" : "#ffffff"

    // Workspace Indicator Tokens (collapsed Notch)
    // Every state has a FIXED slot width that never depends on hover, so hovering can
    // never change the row width (and therefore never resizes the Notch).
    readonly property int wsDotSize:            7     // empty workspace dot
    readonly property int wsEmptySlot:          12    // fixed slot around the dot (hit target)
    readonly property int wsCircleSize:         32    // occupied workspace (as tall as the active pill)
    readonly property int wsPillHeight:         32    // active workspace
    readonly property int wsPillBase:           32    // pill width: number only (active, no icons)
    readonly property int wsPillIconGap:        5     // gap between number and icon area in pill
    readonly property int wsIconSizeSingle:     20    // icon size when 1 shown (circle or pill)
    readonly property int wsIconSizeDouble:     17    // each icon size when 2 overlapping
    readonly property int wsIconOverlapOffset:  11    // horizontal offset of 2nd icon centre
    readonly property int wsBadgeSize:          14
    readonly property int wsIndicatorSpacing:   6

    // kept for back-compat

    // Workspace colours — OLED monochrome identity
    readonly property color wsActiveBg:    isDark ? "#ffffff" : "#0f172a"
    readonly property color wsActiveText:  isDark ? "#000000" : "#ffffff"
    readonly property color wsOccupiedBg:  isDark ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(0, 0, 0, 0.09)
    readonly property color wsEmptyBg:     isDark ? Qt.rgba(1, 1, 1, 0.28) : Qt.rgba(0, 0, 0, 0.22)

    // Top-bar capsule size & discrete scale token (small | medium | standard | large)
    readonly property string topBarCapsuleSize: (typeof ConfigManager !== "undefined" && ConfigManager.topBarCapsuleSize)
                                                ? ConfigManager.topBarCapsuleSize : "standard"
    readonly property real capsuleScale: {
        switch (topBarCapsuleSize) {
            case "small":    return 0.82;
            case "medium":   return 0.91;
            case "large":    return 1.14;
            case "standard":
            default:         return 1.0;
        }
    }

    readonly property int topBarMarginTop: 8
    readonly property int topBarCapsuleHeight: {
        const raw = Math.round(44 * capsuleScale);
        return Math.min(52, Math.max(34, raw));
    }
    // Fixed distance between a window's frame and the top capsules or the dock, whatever the
    // window gaps are. Hyprland places windows at exclusiveZone + gaps_out, so both zones
    // subtract gaps_out: "None" no longer lets windows touch the shell, "Wide" no longer
    // pushes them away from it.
    readonly property int shellWindowSpacing: 10
    readonly property int windowGapsOut: (typeof ConfigManager !== "undefined") ? ConfigManager.windowGapsOut : 0
    // Capsules end at 8 + 44 = 52px; windows start 10px below them.
    readonly property int topBarExclusiveZone: Math.max(0, topBarMarginTop + topBarCapsuleHeight
                                                         + shellWindowSpacing - windowGapsOut)
    readonly property int topBarReserved: 54 // where content below the bar may start (toasts, drawer)

    // Top-bar capsule geometry (single source of truth for Notch + side capsules).
    // Side capsules are positioned INSIDE their own fixed layer surface relative to
    // the screen centre, so reflow never depends on runtime layer-shell margin updates.
    readonly property int notchEarRadius: 18
    readonly property int notchExpandedWidth: 600
    readonly property int capsuleGap: space20        // minimum clearance between notch and a side capsule
    readonly property int capsuleEdgeMargin: space8  // minimum clearance between a capsule and the screen edge

    readonly property int dockEdgeMargin: 8          // screen edge → dock card
    readonly property int dockIconSize: (typeof ConfigManager !== "undefined" && ConfigManager.dockIconSize > 0)
                                        ? ConfigManager.dockIconSize : 48
    readonly property int dockHeight: dockIconSize + 20                  // the card's thickness
    function dockExclusiveZoneFor(dockHeight) {
        return Math.max(0, dockEdgeMargin + (dockHeight > 0 ? dockHeight : 68)
                           + shellWindowSpacing - windowGapsOut);   // 86 − gaps_out
    }
    // Screen edge → just above the dock card, with the distance windows keep from it
    // (the App Drawer opens there).
    readonly property int dockClearance: dockEdgeMargin + dockHeight + shellWindowSpacing

    property var baseRadius: ({
        "xsmall": 4,
        "small": 6,
        "medium": 10,
        "large": 14,
        "xlarge": 18,
        "pill": 9999,
        "barCard": 12,
        "barPill": 8,
        "barTile": 7,
        "tooltip": 7,
        "dockCard": 16,
        "dockItem": 11,
        "none": 0
    })

    readonly property var radius: {
        const out = {};
        for (const k in root.baseRadius) {
            const v = root.baseRadius[k];
            out[k] = (k === "pill" || k === "none") ? v : Math.round(v * root.radiusScale);
        }
        return out;
    }

    property var spacing: ({
        "xsmall": 4,
        "small": 8,
        "medium": 12,
        "large": 16,
        "xlarge": 24,
        "panel": 18,
        "gutter": 14,
        "tight": 10,
        "fine": 6,
        "inset": 5,
        "tiny": 3,
        "micro": 2,
        "none": 0
    })

    // High-fidelity typography rendering helpers
    readonly property int renderType: Text.NativeRendering

    // Line spacing for wrapped text. Cairo's own spacing is 1.87× its size (Latin fonts are
    // ~1.2×), which spreads paragraphs apart. Bring any font down to 1.5× (still room for
    // Arabic diacritics); fonts already tighter keep their natural spacing (1.0).
    // Use as: lineHeight: Theme.multilineHeight on every Text with a wrapMode.
    readonly property real targetLineSpacing: 1.5
    property FontMetrics _lineMetrics: FontMetrics { font.family: root.fontFamily; font.pixelSize: 100 }
    readonly property real multilineHeight: _lineMetrics.lineSpacing > 0
        ? Math.min(1.0, targetLineSpacing * 100 / _lineMetrics.lineSpacing) : 1.0
    readonly property int hintingPreference: Font.PreferFullHinting

    property var baseTypography: ({
        "fontFamily": root.fontFamily,
        "fontFamilies": ["Cairo", "SF Pro", "SF Arabic", "Readex Pro", "Rubik", "Noto Kufi Arabic", "Inter", "sans-serif"],
        "terminalFont": "JetBrainsMono Nerd Font",

        // Semantic Type Scale (Minimum 12px, high legibility for Cairo)
        "scaleDisplay":       { "size": 18, "weight": 600 },   // Font.DemiBold (panel / view headers)
        "scaleTitle":         { "size": 15, "weight": 600 },   // Font.DemiBold (card titles, section headers)
        "scaleSubhead":       { "size": 14, "weight": 500 },   // Font.Medium (subtitles, prominent labels)
        "scaleBody":          { "size": 13, "weight": 400 },   // Font.Normal (regular body text)
        "scaleBodyMedium":    { "size": 13.5, "weight": 500 }, // Font.Medium (app names, buttons, list items)
        "scaleCaption":       { "size": 12, "weight": 400 },   // Font.Normal (secondary metadata, min 12px)
        "scaleCaptionMedium": { "size": 12, "weight": 500 },   // Font.Medium (badges, timestamps)
        "scaleMenuTitle":     { "size": 13, "weight": 600 },   // Font.DemiBold (context menu items)

        // Legacy compat keys (enforced >= 12px)
        "fontSizeSmall":   12,
        "fontSizeRegular": 13.5,
        "fontSizeMedium":  15,
        "fontSizeLarge":   18,
        "fontSizeTitle":   22
    })

    readonly property var typography: ({
        "fontFamily": root.fontFamily,
        "fontFamilies": baseTypography.fontFamilies || ["Cairo", "SF Pro", "SF Arabic", "Readex Pro", "Rubik", "Noto Kufi Arabic", "Inter", "sans-serif"],
        "terminalFont": baseTypography.terminalFont || "JetBrainsMono Nerd Font",

        // Scaled Semantic Type Scale (Minimum 12px strictly enforced)
        "scaleDisplay":       { "size": Math.max(14, Math.round((baseTypography.scaleDisplay.size || 18) * root.fontScale)), "weight": 600 },
        "scaleTitle":         { "size": Math.max(13, Math.round((baseTypography.scaleTitle.size || 15) * root.fontScale)), "weight": 600 },
        "scaleSubhead":       { "size": Math.max(12, Math.round((baseTypography.scaleSubhead.size || 14) * root.fontScale)), "weight": 500 },
        "scaleBody":          { "size": Math.max(12, Math.round((baseTypography.scaleBody.size || 13) * root.fontScale)), "weight": 400 },
        "scaleBodyMedium":    { "size": Math.max(12, Math.round((baseTypography.scaleBodyMedium.size || 13.5) * root.fontScale)), "weight": 500 },
        "scaleCaption":       { "size": Math.max(12, Math.round((baseTypography.scaleCaption.size || 12) * root.fontScale)), "weight": 400 },
        "scaleCaptionMedium": { "size": Math.max(12, Math.round((baseTypography.scaleCaptionMedium.size || 12) * root.fontScale)), "weight": 500 },
        "scaleMenuTitle":     { "size": Math.max(12, Math.round((baseTypography.scaleMenuTitle.size || 13) * root.fontScale)), "weight": 600 },

        // Legacy compat keys (Scaled dynamically, min 12px)
        "fontSizeSmall":   Math.max(12, Math.round((baseTypography.fontSizeSmall || 12) * root.fontScale)),
        "fontSizeRegular": Math.max(12, Math.round((baseTypography.fontSizeRegular || 13.5) * root.fontScale)),
        "fontSizeMedium":  Math.max(12, Math.round((baseTypography.fontSizeMedium || 15) * root.fontScale)),
        "fontSizeLarge":   Math.max(12, Math.round((baseTypography.fontSizeLarge || 18) * root.fontScale)),
        "fontSizeTitle":   Math.max(12, Math.round((baseTypography.fontSizeTitle || 22) * root.fontScale))
    })

    // Unified Typography Helpers
    readonly property int fontDisplaySize: typography.scaleDisplay.size
    readonly property int fontTitleSize: typography.scaleTitle.size
    readonly property int fontSubheadSize: typography.scaleSubhead.size
    readonly property int fontBodySize: typography.scaleBody.size
    readonly property int fontCaptionSize: typography.scaleCaption.size
}

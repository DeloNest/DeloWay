pragma Singleton
import QtQuick
import Quickshell

// Clean, human names for PipeWire audio devices.
//
// PipeWire describes a device as "<card> <profile>", the profile translated by its own
// locale files ("HyperX Cloud III مِجْساميّ تناظري" = Analog Stereo, "… مِجْساميّ رقمي
// (HDMI) [LS27AG55x]" = Digital Stereo over HDMI to that screen, "… أحادي" = Mono).
// name(node) keeps only the device itself; kind(node) says, in DeloWay's own words, how it
// is connected when that matters (HDMI / DisplayPort screen, digital S/PDIF output).
Singleton {
    id: root

    // Profile words PipeWire appends, in English and in its Arabic translation.
    readonly property var profileWords: /\s*(\b(analog|digital|pro|surround|stereo|mono|duplex|input|output)\b|\d\.\d|مِجْساميّ|مجسامي|مِجسامي|تناظري|تناظريّ|رقمي|رقميّ|أحادي|أحاديّ|محيطي|دخل|خرج)+\s*$/i

    function props(n) {
        return (n && n.properties) ? n.properties : ({});
    }

    // "HDMI", "DisplayPort", "S/PDIF" or "" from the description / node name.
    function connection(n) {
        const s = ((n && n.description) || "") + " " + ((n && n.name) || "");
        if (/hdmi/i.test(s)) return "hdmi";
        if (/displayport|\bdp\b/i.test(s)) return "dp";
        if (/iec958|s\/?pdif|optical/i.test(s)) return "spdif";
        return "";
    }

    // The screen a HDMI/DP output goes to: the "[LS27AG55x]" part of the description.
    function screenName(n) {
        const m = (((n && n.description) || "").match(/\[([^\]]+)\]/));
        return m ? m[1].trim() : "";
    }

    function name(n) {
        if (!n) return "—";
        let d = String(n.description || n.nickname || n.name || "").trim();
        const conn = root.connection(n);
        const screen = root.screenName(n);
        // A HDMI/DP output is named after its screen, not the graphics card's sound chip.
        if ((conn === "hdmi" || conn === "dp") && screen.length > 0)
            return screen;
        // Drop the profile PipeWire appended: its own profile text first, then known words.
        const prof = String(root.props(n)["device.profile.description"] || "").trim();
        d = d.replace(/\s*\[[^\]]*\]\s*$/, "");                  // [screen]
        d = d.replace(/\s*\((hdmi|displayport|iec958|s\/?pdif)[^)]*\)\s*$/i, "");
        if (prof.length > 0 && d.endsWith(prof)) d = d.slice(0, d.length - prof.length);
        d = d.replace(/\s*\([^)]*\)\s*$/, "");
        let prev = "";
        while (prev !== d) { prev = d; d = d.replace(root.profileWords, ""); }
        d = d.trim();
        if (/^built-?in audio$/i.test(d)) return I18n.tr("audio_builtin");
        return d.length > 0 ? d : String(n.nickname || n.name || "—");
    }

    // Short "how it is connected" line, or "" for an ordinary headset / speakers.
    function kind(n) {
        switch (root.connection(n)) {
        case "hdmi": return I18n.tr("audio_via_hdmi");
        case "dp": return I18n.tr("audio_via_dp");
        case "spdif": return I18n.tr("audio_via_spdif");
        default: return "";
        }
    }
}

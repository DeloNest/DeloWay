pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// AudioMixerService — Per-App Volume Management for PipeWire / PulseAudio
// Tracks active application playback streams (sink-inputs) and exposes reactive
// controls to set independent app volume levels and mutes without polling.
Item {
    id: root

    property var appStreams: []
    readonly property bool hasStreams: appStreams.length > 0
    property int activeRecordingCount: 0
    readonly property bool hasRecordingStream: activeRecordingCount > 0

    // Coalesced refresh timer
    Timer {
        id: refreshDebounce
        interval: 100
        repeat: false
        onTriggered: refreshProcess.running = true
    }

    function refresh() {
        if (!refreshDebounce.running) {
            refreshDebounce.start();
        }
    }

    // Process to parse active sink inputs and source outputs (recording streams)
    Process {
        id: refreshProcess
        command: ["sh", "-c", "pactl list sink-inputs; echo '---DELOWAY_SEPARATOR---'; pactl list source-outputs"]
        property string rawOutput: ""

        stdout: SplitParser {
            splitMarker: ""
            onRead: function(data) {
                refreshProcess.rawOutput += data;
            }
        }

        onExited: function(exitCode) {
            if (exitCode === 0) {
                const parts = refreshProcess.rawOutput.split("---DELOWAY_SEPARATOR---");
                root._parseSinkInputs(parts[0] || "");
                root._parseSourceOutputs(parts[1] || "");
            }
            refreshProcess.rawOutput = "";
        }
    }

    function _parseSourceOutputs(text) {
        if (!text) {
            root.activeRecordingCount = 0;
            return;
        }
        const matches = text.match(/^Source Output #\d+/gm);
        root.activeRecordingCount = matches ? matches.length : 0;
    }

    function _parseSinkInputs(text) {
        if (!text) {
            root.appStreams = [];
            return;
        }

        const lines = text.split("\n");
        const results = [];
        let cur = null;

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            const m = line.match(/^Sink Input #(\d+)/);
            if (m) {
                if (cur && cur.name) results.push(cur);
                cur = {
                    id: parseInt(m[1]),
                    name: "",
                    binary: "",
                    icon: "",
                    volume: 1.0,
                    muted: false
                };
                continue;
            }
            if (!cur) continue;

            const trimmed = line.trim();
            if (trimmed.startsWith("Mute:")) {
                cur.muted = trimmed.toLowerCase().indexOf("yes") >= 0;
            } else if (trimmed.startsWith("Volume:")) {
                const vm = trimmed.match(/(\d+)%/);
                if (vm) {
                    cur.volume = Math.max(0.0, Math.min(1.0, parseInt(vm[1]) / 100.0));
                }
            } else if (trimmed.startsWith("application.name =")) {
                const parts = trimmed.split("=");
                if (parts.length > 1) {
                    cur.name = parts[1].replace(/^[ "]+|[ "]+$/g, "");
                }
            } else if (trimmed.startsWith("application.icon_name =")) {
                const parts = trimmed.split("=");
                if (parts.length > 1) {
                    cur.icon = parts[1].replace(/^[ "]+|[ "]+$/g, "");
                }
            } else if (trimmed.startsWith("application.process.binary =")) {
                const parts = trimmed.split("=");
                if (parts.length > 1) {
                    cur.binary = parts[1].replace(/^[ "]+|[ "]+$/g, "");
                }
            } else if (trimmed.startsWith("media.name =") && !cur.name) {
                const parts = trimmed.split("=");
                if (parts.length > 1) {
                    cur.name = parts[1].replace(/^[ "]+|[ "]+$/g, "");
                }
            }
        }
        if (cur && cur.name) results.push(cur);

        // Normalize display names and icons
        for (let j = 0; j < results.length; j++) {
            const item = results[j];
            if (!item.icon) {
                const key = (item.binary || item.name || "").toLowerCase();
                if (key.indexOf("spotify") >= 0) item.icon = "spotify";
                else if (key.indexOf("helium") >= 0) item.icon = "helium";
                else if (key.indexOf("firefox") >= 0) item.icon = "firefox";
                else if (key.indexOf("chrome") >= 0) item.icon = "google-chrome";
                else if (key.indexOf("brave") >= 0) item.icon = "brave-browser";
                else if (key.indexOf("mpv") >= 0) item.icon = "mpv";
                else if (key.indexOf("vlc") >= 0) item.icon = "vlc";
                else item.icon = "applications-multimedia";
            }
        }

        root.appStreams = results;
    }

    // Set app stream volume (0.0 .. 1.0)
    function setAppVolume(sinkInputId, fraction) {
        const pct = Math.round(Math.max(0, Math.min(1.0, fraction)) * 100);
        const proc = Qt.createQmlObject('import Quickshell.Io; Process {}', root, "volProc");
        proc.exec(["pactl", "set-sink-input-volume", String(sinkInputId), pct + "%"]);

        // Optimistically update local array
        const list = root.appStreams.slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === sinkInputId) {
                list[i].volume = fraction;
                if (list[i].muted && fraction > 0) list[i].muted = false;
                break;
            }
        }
        root.appStreams = list;
    }

    // Toggle app stream mute
    function toggleAppMute(sinkInputId) {
        const proc = Qt.createQmlObject('import Quickshell.Io; Process {}', root, "muteProc");
        proc.exec(["pactl", "set-sink-input-mute", String(sinkInputId), "toggle"]);

        // Optimistically update local array
        const list = root.appStreams.slice();
        for (let i = 0; i < list.length; i++) {
            if (list[i].id === sinkInputId) {
                list[i].muted = !list[i].muted;
                break;
            }
        }
        root.appStreams = list;
    }

    // Real-time event listener via pactl subscribe. It never exits by itself, and nothing
    // stopped it when the shell quit: every shell restart left one more `pactl subscribe`
    // running (18 after a day). --pdeathsig makes the kernel end it when the shell goes.
    Process {
        id: eventProcess
        command: ["setpriv", "--pdeathsig", "TERM", "--", "pactl", "subscribe"]
        running: true

        stdout: SplitParser {
            onRead: function(line) {
                if (line.indexOf("sink-input") >= 0 || line.indexOf("sink") >= 0 ||
                    line.indexOf("source-output") >= 0 || line.indexOf("source") >= 0) {
                    root.refresh();
                }
            }
        }
        onExited: {
            // Auto restart listener if it exits
            restartTimer.start();
        }
    }

    Timer {
        id: restartTimer
        interval: 2000
        repeat: false
        onTriggered: eventProcess.running = true
    }

    Component.onCompleted: {
        root.refresh();
    }
}

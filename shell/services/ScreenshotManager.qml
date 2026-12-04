pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

Item {
    id: root

    property bool isCapturing: false
    property string lastScreenshotPath: ""

    // ── Screen Recording State ───────────────────────────────────────────
    property bool isRecording: false
    property int recordElapsed: 0
    property string recordingFormat: "mp4"

    signal screenshotSaved(string filePath)
    signal recordingStarted()
    signal recordingStopped(string filePath)

    Timer {
        id: recordTimer
        interval: 1000
        repeat: true
        running: root.isRecording
        onTriggered: root.recordElapsed++
    }

    Process {
        id: captureProcess
        stdout: SplitParser {
            onRead: function(data) {
                const line = data.trim();
                if (line.length > 0 && line.startsWith("/")) {
                    root.lastScreenshotPath = line;
                    root.screenshotSaved(line);
                    NotificationManager.postScreenshotNotification(line);
                }
            }
        }
        onExited: {
            root.isCapturing = false;
        }
    }

    // ── Recording: record.sh `start` runs for the whole recording and reports each step,
    // so this state is always right (Super+R from Hyprland, the Notch stop button, a
    // window closed under the recorder…). `stop` is a separate short call.
    property string recordPhase: "idle"     // idle · selecting · countdown · recording · encoding
    property int recordCountdown: 0
    property string lastRecordingPath: ""

    Process {
        id: recordProcess
        stdout: SplitParser {
            onRead: function(data) {
                const line = data.trim();
                if (line === "SELECTING") {
                    root.recordPhase = "selecting";
                } else if (line.startsWith("COUNTDOWN ")) {
                    root.recordPhase = "countdown";
                    root.recordCountdown = parseInt(line.split(" ")[1]) || 0;
                } else if (line.startsWith("RECORDING_STARTED")) {
                    root.recordCountdown = 0;
                    root.recordPhase = "recording";
                    root.recordElapsed = 0;
                    root.isRecording = true;
                    root.recordingStarted();
                } else if (line === "ENCODING") {
                    root.isRecording = false;
                    root.recordPhase = "encoding";
                } else if (line.startsWith("RECORDING_SAVED ")) {
                    const path = line.slice("RECORDING_SAVED ".length);
                    root.lastRecordingPath = path;
                    root.recordingStopped(path);
                    NotificationManager.postNotification(
                        I18n.isRTL ? "تسجيل الشاشة" : "Screen Recording",
                        I18n.isRTL ? "حُفظ التسجيل في مجلد الفيديو ← Recordings" : "Saved to Videos → Recordings",
                        path,
                        "media-record-symbolic"
                    );
                } else if (line.startsWith("FAILED_TO_START")) {
                    NotificationManager.postNotification(
                        I18n.isRTL ? "تسجيل الشاشة" : "Screen Recording",
                        I18n.isRTL ? "تعذّر بدء التسجيل" : "The recording could not start",
                        "", "dialog-warning-symbolic");
                }
            }
        }
        onExited: {
            root.isRecording = false;
            root.recordCountdown = 0;
            root.recordPhase = "idle";
        }
    }
    Process { id: stopProcess }

    function captureArea() {
        if (root.isCapturing) return;
        root.isCapturing = true;
        captureProcess.exec([ConfigManager.projectDir + "/scripts/screenshot.sh", "area"]);
    }

    function captureWindow() {
        if (root.isCapturing) return;
        root.isCapturing = true;
        captureProcess.exec([ConfigManager.projectDir + "/scripts/screenshot.sh", "window"]);
    }

    function captureFullScreen() {
        if (root.isCapturing) return;
        root.isCapturing = true;
        captureProcess.exec([ConfigManager.projectDir + "/scripts/screenshot.sh", "full"]);
    }

    // opts: { mode: area|full|window, audio: none|system|mic, format: mp4|gif, fps: 30|60,
    // countdown: bool }; missing keys come from Settings (ConfigManager.recorder).
    function startRecording(opts) {
        if (recordProcess.running) return;
        const o = Object.assign({}, ConfigManager.recorder || {}, (typeof opts === "object" && opts) ? opts : {});
        root.recordingFormat = o.format || "mp4";
        recordProcess.exec([ConfigManager.projectDir + "/scripts/record.sh", "start",
                            "--mode", String(o.mode || "area"), "--audio", String(o.audio || "none"),
                            "--format", String(o.format || "mp4"), "--fps", String(o.fps || 60),
                            "--countdown", o.countdown ? "3" : "0"]);
    }

    function stopRecording() {
        stopProcess.exec([ConfigManager.projectDir + "/scripts/record.sh", "stop"]);
    }

    // Super+R: stop a running recording, otherwise open the recorder panel.
    function toggleRecorder() {
        if (root.isRecording || root.recordPhase === "countdown") root.stopRecording();
        else if (root.recordPhase === "idle") ShellState.recorderOpen = !ShellState.recorderOpen;
    }
}

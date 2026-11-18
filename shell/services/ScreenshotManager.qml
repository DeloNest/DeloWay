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

    Process {
        id: recordProcess
        property string rawOutput: ""

        stdout: SplitParser {
            onRead: function(data) {
                recordProcess.rawOutput += data + "\n";
            }
        }

        onExited: function(code) {
            const out = recordProcess.rawOutput;
            if (out.indexOf("RECORDING_STARTED") >= 0) {
                root.isRecording = true;
                root.recordElapsed = 0;
                root.recordingStarted();
            } else if (out.indexOf("RECORDING_SAVED") >= 0) {
                root.isRecording = false;
                const m = out.match(/RECORDING_SAVED\s+([^\s\n]+)/);
                if (m && m[1]) {
                    const savedPath = m[1];
                    root.recordingStopped(savedPath);
                    NotificationManager.postNotification(
                        I18n.isRTL ? "تسجيل الشاشة" : "Screen Recording",
                        I18n.isRTL ? "تم حفظ التسجيل بنجاح" : "Recording saved successfully",
                        savedPath,
                        "media-record-symbolic"
                    );
                }
            } else if (out.indexOf("NOT_RECORDING") >= 0 || out.indexOf("CANCELLED") >= 0) {
                root.isRecording = false;
            }
            recordProcess.rawOutput = "";
        }
    }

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

    function startRecording(mode, format) {
        if (root.isRecording) return;
        root.recordingFormat = format || "mp4";
        const m = mode || "area";
        const f = format || "mp4";
        recordProcess.exec([ConfigManager.projectDir + "/scripts/record.sh", "start", m, f]);
    }

    function stopRecording() {
        if (!root.isRecording) return;
        recordProcess.exec([ConfigManager.projectDir + "/scripts/record.sh", "stop"]);
    }
}

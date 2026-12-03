import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../theme"
import "../services"

// QuickLookModal — macOS-style Instant File Preview Window
// Triggered by Space on search results or desktop files.
// Supports images, source code / text, PDFs, audio/video metadata, and generic files.
PanelWindow {
    id: root

    required property ShellScreen targetScreen
    screen: targetScreen

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    visible: ShellState.quickLookOpen && ShellState.quickLookPath.length > 0

    WlrLayershell.namespace: "deloway:quicklook"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property string filePath: ShellState.quickLookPath
    readonly property string fileName: {
        if (!filePath) return "";
        const parts = filePath.split("/");
        return parts[parts.length - 1];
    }
    readonly property string fileExt: {
        if (!fileName || fileName.indexOf(".") < 0) return "";
        const parts = fileName.split(".");
        return parts[parts.length - 1].toLowerCase();
    }

    readonly property bool isImage: ["png", "jpg", "jpeg", "svg", "webp", "gif", "ico", "bmp"].includes(fileExt)
    readonly property bool isPdf: fileExt === "pdf"
    readonly property bool isText: ["txt", "md", "json", "qml", "py", "sh", "css", "conf", "js", "ts", "html", "xml", "log", "csv", "yml", "yaml", "desktop", "ini", "toml", "c", "cpp", "h", "rs", "go"].includes(fileExt)
    readonly property bool isAudioVideo: ["mp3", "wav", "ogg", "flac", "m4a", "mp4", "mkv", "webm", "avi", "mov"].includes(fileExt)

    property string textContent: ""
    property string fileInfoText: ""
    property string pdfPreviewPath: ""

    // Read file metadata and content
    Process {
        id: fileInfoProc
        property string raw: ""
        stdout: SplitParser {
            onRead: function(data) { fileInfoProc.raw += data; }
        }
        onExited: function(code) {
            if (code === 0 && fileInfoProc.raw) {
                root.fileInfoText = fileInfoProc.raw.trim();
            }
            fileInfoProc.raw = "";
        }
    }

    Process {
        id: textReaderProc
        property string raw: ""
        stdout: SplitParser {
            splitMarker: ""
            onRead: function(data) { textReaderProc.raw += data; }
        }
        onExited: function(code) {
            if (code === 0) {
                root.textContent = textReaderProc.raw;
            }
            textReaderProc.raw = "";
        }
    }

    Process {
        id: pdfGenProc
        onExited: function(code) {
            if (code === 0) {
                root.pdfPreviewPath = ConfigManager.runtimeDir + "/ql_pdf-1.png";
            }
        }
    }

    Process {
        id: openInAppProc
    }

    function openFile() {
        if (!root.filePath) return;
        openInAppProc.exec(["xdg-open", root.filePath]);
        ShellState.closeQuickLook();
    }

    Connections {
        target: ShellState
        function onQuickLookPathChanged() {
            root.textContent = "";
            root.fileInfoText = "";
            root.pdfPreviewPath = "";

            if (!ShellState.quickLookPath) return;

            // Fetch human readable size
            fileInfoProc.exec(["sh", "-c", 'ls -lh -- "$1" | awk \'{print $5}\'', "sh", ShellState.quickLookPath]);

            if (root.isText) {
                textReaderProc.exec(["head", "-c", "32768", ShellState.quickLookPath]);
            } else if (root.isPdf) {
                pdfGenProc.exec(["pdftoppm", "-png", "-f", "1", "-l", "1", "-scale-to", "900", ShellState.quickLookPath, ConfigManager.runtimeDir + "/ql_pdf"]);
            }
        }
    }

    // Backdrop dismissal
    MouseArea {
        anchors.fill: parent
        hoverEnabled: false
        onClicked: ShellState.closeQuickLook()
    }

    // Modal Card
    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(780, root.width - 64)
        height: Math.min(560, root.height - 96)
        radius: Theme.notchRadiusWindow
        color: Theme.capsuleFill
        border.color: Theme.capsuleBorder
        border.width: 1
        clip: true

        focus: true
        Keys.onSpacePressed: (e) => { e.accepted = true; ShellState.closeQuickLook(); }
        Keys.onEscapePressed: (e) => { e.accepted = true; ShellState.closeQuickLook(); }
        Keys.onReturnPressed: (e) => { e.accepted = true; root.openFile(); }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // ── Header Bar ───────────────────────────────────────────────
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                color: Theme.notchSurface
                border.color: Theme.notchBorderSubtle
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 12

                    SymbolicIcon {
                        iconSize: 22
                        source: root.isImage ? "image-x-generic"
                              : root.isPdf ? "application-pdf"
                              : root.isAudioVideo ? "applications-multimedia"
                              : root.isText ? "text-x-generic" : "document-open-symbolic"
                        iconColor: Theme.notchText
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            textFormat: Text.PlainText
                            text: root.fileName
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(14)
                            font.weight: Font.Bold
                            color: Theme.notchText
                            renderType: Theme.renderType
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                        }

                        Text {
                            text: (root.fileInfoText ? root.fileInfoText + " • " : "") + root.filePath
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: Font.Medium
                            color: Theme.notchTextTertiary
                            renderType: Text.NativeRendering
                            elide: Text.ElideMiddle
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                        }
                    }

                    // Open in App Button
                    Rectangle {
                        implicitHeight: 30
                        implicitWidth: openBtnText.implicitWidth + 24
                        radius: 15
                        color: openBtnMa.pressed ? Theme.notchSurfaceActive : (openBtnMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated)
                        border.color: openBtnMa.containsMouse ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                        border.width: 1

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 6

                            SymbolicIcon {
                                iconSize: 13
                                source: "document-open-symbolic"
                                iconColor: Theme.notchText
                            }

                            Text {
                                id: openBtnText
                                text: I18n.isRTL ? "فتح بالتطبيق" : "Open in App"
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(12)
                                font.weight: Font.DemiBold
                                color: Theme.notchText
                                renderType: Text.NativeRendering
                            }
                        }

                        MouseArea {
                            id: openBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.openFile()
                        }
                    }

                    // Close Button
                    Rectangle {
                        implicitWidth: 30
                        implicitHeight: 30
                        radius: 15
                        color: closeBtnMa.pressed ? Theme.notchSurfaceActive : (closeBtnMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                        border.color: closeBtnMa.containsMouse ? Theme.notchBorderHighlight : "transparent"
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: Font.Bold
                            color: Theme.notchText
                            renderType: Theme.renderType
                        }

                        MouseArea {
                            id: closeBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ShellState.closeQuickLook()
                        }
                    }
                }
            }

            // ── Content Preview Viewport ──────────────────────────────────
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                // Image Preview
                Item {
                    anchors.fill: parent
                    visible: root.isImage

                    Image {
                        id: imgPreview
                        anchors.fill: parent
                        anchors.margins: 16
                        source: root.isImage && root.filePath ? ConfigManager.fileUrl(root.filePath) : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        cache: false
                    }

                    // Resolution pill
                    Rectangle {
                        visible: imgPreview.status === Image.Ready && imgPreview.sourceSize.width > 0
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.margins: 16
                        implicitHeight: 24
                        implicitWidth: resText.implicitWidth + 16
                        radius: 12
                        color: Theme.notchSurfaceElevated
                        border.color: Theme.notchBorderSubtle
                        border.width: 1

                        Text {
                            id: resText
                            anchors.centerIn: parent
                            text: I18n.digits(imgPreview.sourceSize.width) + " × " + I18n.digits(imgPreview.sourceSize.height) + " px"
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            font.weight: Font.DemiBold
                            color: Theme.notchTextSecondary
                            renderType: Text.NativeRendering
                        }
                    }
                }

                // PDF Preview
                Item {
                    anchors.fill: parent
                    visible: root.isPdf

                    Image {
                        anchors.fill: parent
                        anchors.margins: 16
                        source: root.pdfPreviewPath ? ConfigManager.fileUrl(root.pdfPreviewPath) : ""
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                        cache: false
                    }
                }

                // Text / Source Code Preview
                Flickable {
                    id: textFlick
                    anchors.fill: parent
                    anchors.margins: 16
                    visible: root.isText
                    contentWidth: codeText.width
                    contentHeight: codeText.height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ScrollBar.vertical: ScrollBar {
                        width: 4
                        policy: ScrollBar.AsNeeded
                    }

                    TextEdit {
                        id: codeText
                        width: Math.max(textFlick.width, implicitWidth)
                        readOnly: true
                        selectByMouse: true
                        text: root.textContent || (I18n.isRTL ? "جاري قراءة الملف..." : "Reading file contents...")
                        font.family: "Monospace"
                        font.pixelSize: Theme.fontSize(12)
                        color: Theme.notchText
                        renderType: Theme.renderType
                        wrapMode: TextEdit.NoWrap
                    }
                }

                // Generic / Audio / Video preview
                ColumnLayout {
                    anchors.centerIn: parent
                    visible: !root.isImage && !root.isPdf && !root.isText
                    spacing: 12

                    SymbolicIcon {
                        Layout.alignment: Qt.AlignHCenter
                        iconSize: 64
                        source: root.isAudioVideo ? "applications-multimedia" : "document-open-symbolic"
                        iconColor: Theme.notchTextSecondary
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.alignment: Qt.AlignHCenter
                        text: root.fileName
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(16)
                        font.weight: Font.Bold
                        color: Theme.notchText
                        renderType: Theme.renderType
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.fileInfoText || (root.fileExt.toUpperCase() + " File")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(12)
                        color: Theme.notchTextTertiary
                        renderType: Theme.renderType
                    }
                }
            }
        }
    }
}

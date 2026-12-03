import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../theme"
import "../services"

// ScreenshotAnnotator — High-contrast Monochrome Markup Overlay
// Lets the user add arrows, boxes, and blur/redact regions to screenshots before saving.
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
    visible: ShellState.annotatorOpen && ShellState.annotatorImagePath.length > 0

    WlrLayershell.namespace: "deloway:annotator"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property string imagePath: ShellState.annotatorImagePath
    property string activeTool: "rect" // "rect" | "arrow" | "blur" | "pen"
    property var annotations: []

    property real startX: 0
    property real startY: 0
    property real currentX: 0
    property real currentY: 0
    property bool isDrawing: false
    property var currentPenPoints: []

    Process {
        id: saveProc
        onExited: function(code) {
            if (code === 0) {
                NotificationManager.postNotification(
                    I18n.isRTL ? "تم حفظ التعديلات" : "Annotation Saved",
                    I18n.isRTL ? "تم تحديث الصورة ونسخها إلى الحافظة" : "Updated image copied to clipboard",
                    root.imagePath,
                    "camera-photo-symbolic"
                );
                ShellState.closeAnnotator();
            }
        }
    }

    function applyAndSave(copyOnly) {
        if (!root.imagePath) return;
        if (root.annotations.length === 0) {
            if (copyOnly) {
                saveProc.exec(["sh", "-c", "wl-copy < '" + root.imagePath.replace(/'/g, "'\\''") + "'"]);
            }
            ShellState.closeAnnotator();
            return;
        }

        // Build ImageMagick command
        // Note: Coordinates in canvas must be scaled to source image natural size
        const scaleX = sourceImg.sourceSize.width / Math.max(1, sourceImg.paintedWidth);
        const scaleY = sourceImg.sourceSize.height / Math.max(1, sourceImg.paintedHeight);
        const offsetX = (sourceImg.width - sourceImg.paintedWidth) / 2;
        const offsetY = (sourceImg.height - sourceImg.paintedHeight) / 2;

        let script = "magick '" + root.imagePath.replace(/'/g, "'\\''") + "' ";

        for (let i = 0; i < root.annotations.length; i++) {
            const a = root.annotations[i];
            if (a.type === "rect") {
                const rx1 = Math.round((Math.min(a.x1, a.x2) - offsetX) * scaleX);
                const ry1 = Math.round((Math.min(a.y1, a.y2) - offsetY) * scaleY);
                const rx2 = Math.round((Math.max(a.x1, a.x2) - offsetX) * scaleX);
                const ry2 = Math.round((Math.max(a.y1, a.y2) - offsetY) * scaleY);
                script += "-stroke white -strokewidth 3 -fill none -draw \"rectangle " + rx1 + "," + ry1 + " " + rx2 + "," + ry2 + "\" ";
            } else if (a.type === "blur") {
                const bx = Math.round((Math.min(a.x1, a.x2) - offsetX) * scaleX);
                const by = Math.round((Math.min(a.y1, a.y2) - offsetY) * scaleY);
                const bw = Math.round(Math.abs(a.x2 - a.x1) * scaleX);
                const bh = Math.round(Math.abs(a.y2 - a.y1) * scaleY);
                if (bw > 2 && bh > 2) {
                    script += "-region " + bw + "x" + bh + "+" + bx + "+" + by + " -blur 0x14 +region ";
                }
            } else if (a.type === "arrow") {
                const ax1 = Math.round((a.x1 - offsetX) * scaleX);
                const ay1 = Math.round((a.y1 - offsetY) * scaleY);
                const ax2 = Math.round((a.x2 - offsetX) * scaleX);
                const ay2 = Math.round((a.y2 - offsetY) * scaleY);
                script += "-stroke white -strokewidth 3 -fill white -draw \"line " + ax1 + "," + ay1 + " " + ax2 + "," + ay2 + "\" ";
            }
        }

        const outTarget = copyOnly ? ConfigManager.runtimeDir + "/annotated_copy.png" : root.imagePath;
        script += "'" + outTarget.replace(/'/g, "'\\''") + "' && wl-copy < '" + outTarget.replace(/'/g, "'\\''") + "'";

        saveProc.exec(["sh", "-c", script]);
    }

    // Semi-transparent backdrop
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.75)

        MouseArea {
            anchors.fill: parent
            onClicked: ShellState.closeAnnotator()
        }
    }

    // Main Canvas & Image Area
    Item {
        id: imageContainer
        anchors.fill: parent
        anchors.margins: 40

        Image {
            id: sourceImg
            anchors.centerIn: parent
            width: Math.min(parent.width, implicitWidth > 0 ? implicitWidth : parent.width)
            height: Math.min(parent.height - 70, implicitHeight > 0 ? implicitHeight : parent.height - 70)
            source: root.imagePath ? ConfigManager.fileUrl(root.imagePath) : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: false
        }

        // Live Markup Canvas
        Canvas {
            id: overlayCanvas
            anchors.fill: sourceImg
            antialiasing: true

            onPaint: {
                const ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);

                // Render committed annotations
                for (let i = 0; i < root.annotations.length; i++) {
                    const a = root.annotations[i];
                    ctx.save();
                    if (a.type === "rect") {
                        ctx.strokeStyle = Theme.annotationInk;
                        ctx.lineWidth = 3;
                        ctx.strokeRect(Math.min(a.x1, a.x2), Math.min(a.y1, a.y2), Math.abs(a.x2 - a.x1), Math.abs(a.y2 - a.y1));
                    } else if (a.type === "blur") {
                        // In canvas preview, draw a translucent dark mosaic block
                        ctx.fillStyle = Qt.rgba(0, 0, 0, 0.65);
                        ctx.fillRect(Math.min(a.x1, a.x2), Math.min(a.y1, a.y2), Math.abs(a.x2 - a.x1), Math.abs(a.y2 - a.y1));
                        ctx.strokeStyle = Theme.annotationInk;
                        ctx.lineWidth = 1;
                        ctx.strokeRect(Math.min(a.x1, a.x2), Math.min(a.y1, a.y2), Math.abs(a.x2 - a.x1), Math.abs(a.y2 - a.y1));
                    } else if (a.type === "arrow") {
                        ctx.strokeStyle = Theme.annotationInk;
                        ctx.fillStyle = Theme.annotationInk;
                        ctx.lineWidth = 3;
                        ctx.beginPath();
                        ctx.moveTo(a.x1, a.y1);
                        ctx.lineTo(a.x2, a.y2);
                        ctx.stroke();

                        // Arrowhead
                        const angle = Math.atan2(a.y2 - a.y1, a.x2 - a.x1);
                        const headLen = 12;
                        ctx.beginPath();
                        ctx.moveTo(a.x2, a.y2);
                        ctx.lineTo(a.x2 - headLen * Math.cos(angle - Math.PI / 6), a.y2 - headLen * Math.sin(angle - Math.PI / 6));
                        ctx.lineTo(a.x2 - headLen * Math.cos(angle + Math.PI / 6), a.y2 - headLen * Math.sin(angle + Math.PI / 6));
                        ctx.closePath();
                        ctx.fill();
                    }
                    ctx.restore();
                }

                // Render active drawing shape
                if (root.isDrawing) {
                    ctx.save();
                    if (root.activeTool === "rect") {
                        ctx.strokeStyle = Theme.annotationInk;
                        ctx.lineWidth = 3;
                        ctx.strokeRect(Math.min(root.startX, root.currentX), Math.min(root.startY, root.currentY),
                                       Math.abs(root.currentX - root.startX), Math.abs(root.currentY - root.startY));
                    } else if (root.activeTool === "blur") {
                        ctx.fillStyle = Qt.rgba(0, 0, 0, 0.65);
                        ctx.fillRect(Math.min(root.startX, root.currentX), Math.min(root.startY, root.currentY),
                                     Math.abs(root.currentX - root.startX), Math.abs(root.currentY - root.startY));
                    } else if (root.activeTool === "arrow") {
                        ctx.strokeStyle = Theme.annotationInk;
                        ctx.lineWidth = 3;
                        ctx.beginPath();
                        ctx.moveTo(root.startX, root.startY);
                        ctx.lineTo(root.currentX, root.currentY);
                        ctx.stroke();
                    }
                    ctx.restore();
                }
            }
        }

        MouseArea {
            id: drawArea
            anchors.fill: overlayCanvas
            hoverEnabled: true
            cursorShape: Qt.CrossCursor

            onPressed: (mouse) => {
                root.startX = mouse.x;
                root.startY = mouse.y;
                root.currentX = mouse.x;
                root.currentY = mouse.y;
                root.isDrawing = true;
                overlayCanvas.requestPaint();
            }

            onPositionChanged: (mouse) => {
                if (root.isDrawing) {
                    root.currentX = mouse.x;
                    root.currentY = mouse.y;
                    overlayCanvas.requestPaint();
                }
            }

            onReleased: (mouse) => {
                if (root.isDrawing) {
                    const dx = Math.abs(mouse.x - root.startX);
                    const dy = Math.abs(mouse.y - root.startY);
                    if (dx > 4 || dy > 4) {
                        const list = root.annotations.slice();
                        list.push({
                            type: root.activeTool,
                            x1: root.startX,
                            y1: root.startY,
                            x2: mouse.x,
                            y2: mouse.y
                        });
                        root.annotations = list;
                    }
                    root.isDrawing = false;
                    overlayCanvas.requestPaint();
                }
            }
        }
    }

    // ── Floating Toolbar ─────────────────────────────────────────────────
    Rectangle {
        id: toolbar
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        anchors.horizontalCenter: parent.horizontalCenter
        implicitHeight: 52
        implicitWidth: toolbarRow.implicitWidth + 28
        radius: 26
        color: Theme.capsuleFill
        border.color: Theme.capsuleBorder
        border.width: 1

        RowLayout {
            id: toolbarRow
            anchors.centerIn: parent
            spacing: 8

            // Tool: Rectangle (Box)
            Rectangle {
                implicitWidth: 38
                implicitHeight: 38
                radius: 19
                color: root.activeTool === "rect" ? Theme.notchSurfaceActive : (t1Ma.containsMouse ? Theme.notchSurfaceHover : "transparent")
                border.color: root.activeTool === "rect" ? Theme.notchBorderHighlight : "transparent"
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: "□"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(16)
                    font.weight: Font.Bold
                    color: Theme.notchText
                    renderType: Theme.renderType
                }
                MouseArea {
                    id: t1Ma
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activeTool = "rect"
                }
            }

            // Tool: Arrow
            Rectangle {
                implicitWidth: 38
                implicitHeight: 38
                radius: 19
                color: root.activeTool === "arrow" ? Theme.notchSurfaceActive : (t2Ma.containsMouse ? Theme.notchSurfaceHover : "transparent")
                border.color: root.activeTool === "arrow" ? Theme.notchBorderHighlight : "transparent"
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: "↗"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(16)
                    font.weight: Font.Bold
                    color: Theme.notchText
                    renderType: Theme.renderType
                }
                MouseArea {
                    id: t2Ma
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activeTool = "arrow"
                }
            }

            // Tool: Blur / Redact
            Rectangle {
                implicitWidth: 38
                implicitHeight: 38
                radius: 19
                color: root.activeTool === "blur" ? Theme.notchSurfaceActive : (t3Ma.containsMouse ? Theme.notchSurfaceHover : "transparent")
                border.color: root.activeTool === "blur" ? Theme.notchBorderHighlight : "transparent"
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: "▦"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(16)
                    font.weight: Font.Bold
                    color: Theme.notchText
                    renderType: Theme.renderType
                }
                MouseArea {
                    id: t3Ma
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.activeTool = "blur"
                }
            }

            // Undo Button
            Rectangle {
                implicitWidth: 38
                implicitHeight: 38
                radius: 19
                color: undoMa.pressed ? Theme.notchSurfaceActive : (undoMa.containsMouse ? Theme.notchSurfaceHover : "transparent")
                border.color: undoMa.containsMouse ? Theme.notchBorderHighlight : "transparent"
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: "↺"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(16)
                    font.weight: Font.Bold
                    color: root.annotations.length > 0 ? Theme.notchText : Theme.notchTextTertiary
                    renderType: Theme.renderType
                }
                MouseArea {
                    id: undoMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.annotations.length > 0) {
                            const list = root.annotations.slice();
                            list.pop();
                            root.annotations = list;
                            overlayCanvas.requestPaint();
                        }
                    }
                }
            }

            // Separator
            Rectangle {
                implicitWidth: 1
                implicitHeight: 24
                color: Theme.notchBorderSubtle
            }

            // Copy Button
            Rectangle {
                implicitHeight: 34
                implicitWidth: copyText.implicitWidth + 24
                radius: 17
                color: copyMa.pressed ? Theme.notchSurfaceActive : (copyMa.containsMouse ? Theme.notchSurfaceHover : Theme.notchSurfaceElevated)
                border.color: copyMa.containsMouse ? Theme.notchBorderHighlight : Theme.notchBorderSubtle
                border.width: 1

                Text {
                    id: copyText
                    anchors.centerIn: parent
                    text: I18n.isRTL ? "نسخ" : "Copy"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    font.weight: Font.DemiBold
                    color: Theme.notchText
                    renderType: Theme.renderType
                }
                MouseArea {
                    id: copyMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.applyAndSave(true)
                }
            }

            // Save Button
            Rectangle {
                implicitHeight: 34
                implicitWidth: saveText.implicitWidth + 24
                radius: 17
                color: Theme.inverseSurface

                Text {
                    id: saveText
                    anchors.centerIn: parent
                    text: I18n.isRTL ? "حفظ" : "Save"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(12)
                    font.weight: Font.Bold
                    color: Theme.inverseText
                    renderType: Theme.renderType
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.applyAndSave(false)
                }
            }

            // Close Button
            Rectangle {
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: cancelMa.pressed ? Theme.notchSurfaceActive : (cancelMa.containsMouse ? Theme.notchSurfaceHover : "transparent")

                Text {
                    anchors.centerIn: parent
                    text: "✕"
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(13)
                    font.weight: Font.Bold
                    color: Theme.notchTextSecondary
                    renderType: Theme.renderType
                }
                MouseArea {
                    id: cancelMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ShellState.closeAnnotator()
                }
            }
        }
    }
}

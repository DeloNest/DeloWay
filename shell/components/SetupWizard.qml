import "../services"
import "../theme"
import "setupwizard"
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

// First-run setup, macOS Setup Assistant style: full screen over the blurred wallpaper,
// a large title and one decision per screen, soft slide/fade between screens.
//
//   step 0        Welcome
//   steps 1 … 7   the pages in setupwizard/ (pageIndex 0 … 6)
//   step 8        Done
PanelWindow {
    id: root

    required property ShellScreen targetScreen
    readonly property bool isActive: (!ConfigManager.setupCompleted || ShellState.setupWizardOpen)
    readonly property bool dismissible: ConfigManager.setupCompleted
    readonly property int pageCount: 7
    readonly property int totalSteps: pageCount + 2
    property int currentStep: 0
    readonly property int pageIndex: currentStep - 1        // what the page files compare against
    readonly property bool onWelcome: currentStep === 0
    readonly property bool onDone: currentStep === totalSteps - 1

    readonly property var titles: [
        ["اختر لغتك", "Choose your language"],
        ["اختر المظهر", "Choose your look"],
        ["سطح المكتب", "Your desktop"],
        ["الشريط والنوتش", "Dock and notch"],
        ["تطبيقاتك", "Your apps"],
        ["النوافذ", "Windows"],
        ["اختصارات تحتاجها", "Shortcuts worth knowing"]
    ]
    readonly property var subtitles: [
        ["يمكنك تغييرها لاحقاً من الإعدادات.", "You can change it later in Settings."],
        ["داكن لشاشات OLED، زجاجي شفاف، أو فاتح.", "Dark for OLED, translucent glass, or light."],
        ["مساحة نظيفة، أدوات، أو أيقونات كلاسيكية.", "A clean canvas, widgets, or classic icons."],
        ["الساعة، إخفاء الشريط، وإشعارات النوتش.", "Clock, dock hiding and notch notifications."],
        ["التطبيقات التي تفتح الروابط والملفات.", "The apps that open your links and files."],
        ["المسافات بين النوافذ واستدارة الحواف.", "Gaps between windows and corner rounding."],
        ["كل شيء بلمسة من لوحة المفاتيح.", "Everything one keystroke away."]
    ]
    function t(pair) { return pair ? pair[I18n.isRTL ? 0 : 1] : ""; }
    // Kept for older callers; the pages no longer show their own subtitle.
    function stepTitle(i) { return t(titles[i]); }
    function stepSubtitle(i) { return t(subtitles[i]); }

    function goToStep(step) {
        root.currentStep = Math.max(0, Math.min(root.totalSteps - 1, step));
    }
    function nextStep() {
        if (root.onDone) root.finishSetup();
        else root.goToStep(root.currentStep + 1);
    }
    function prevStep() {
        if (root.currentStep > 0) root.goToStep(root.currentStep - 1);
    }
    function finishSetup() {
        ConfigManager.completeSetup();
        ShellState.closeSetupWizard();
    }

    screen: targetScreen
    color: "transparent"
    WlrLayershell.namespace: "deloway:setup-wizard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.isActive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    visible: root.isActive || stage.opacity > 0.01
    anchors { top: true; bottom: true; left: true; right: true }

    onIsActiveChanged: if (isActive) intro.restart()

    Connections {
        target: ShellState
        function onSetupWizardStepRequested(step) { root.goToStep(step); }
    }

    Shortcut { sequence: "Escape"; enabled: root.isActive && root.dismissible; onActivated: ShellState.closeSetupWizard() }
    Shortcut { sequence: "Return"; enabled: root.isActive; onActivated: root.nextStep() }
    Shortcut {
        sequence: "Right"
        enabled: root.isActive
        onActivated: I18n.isRTL ? root.prevStep() : root.nextStep()
    }
    Shortcut {
        sequence: "Left"
        enabled: root.isActive
        onActivated: I18n.isRTL ? root.nextStep() : root.prevStep()
    }

    // ── Backdrop: the wallpaper, heavily blurred, under a soft scrim ──────────
    Item {
        id: stage
        anchors.fill: parent
        opacity: root.isActive ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

        Rectangle { anchors.fill: parent; color: Theme.colors.background }

        Image {
            id: wallpaper
            anchors.fill: parent
            source: ConfigManager.fileUrl(ConfigManager.wallpaper)
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: Math.round(width / 2)          // blurred anyway: decode small
            sourceSize.height: Math.round(height / 2)
            asynchronous: true
            visible: false
        }
        MultiEffect {
            anchors.fill: parent
            source: wallpaper
            blurEnabled: true
            blur: 1.0
            blurMax: 64
            saturation: -0.35
            visible: wallpaper.status === Image.Ready
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(Theme.colors.background, !Theme.isDark ? 0.55 : 0.62)
        }

        MouseArea {                                   // swallow clicks on the backdrop
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            onWheel: wheel => wheel.accepted = true
        }
    }

    // ── Foreground ───────────────────────────────────────────────────────────
    Item {
        id: fg
        anchors.fill: parent
        opacity: stage.opacity
        LayoutMirroring.enabled: I18n.isRTL
        LayoutMirroring.childrenInherit: true

        // Wordmark + close
        Text {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 36
            text: "DeloWay"
            font.family: Theme.typography.fontFamily
            font.pixelSize: Theme.fontSize(14)
            font.weight: Font.DemiBold
            font.letterSpacing: 0.5
            color: Theme.colors.textSecondary
            opacity: root.onWelcome ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 300 } }
        }
        Rectangle {
            visible: root.dismissible
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: 28
            width: 36; height: 36; radius: 18
            color: closeMa.containsMouse ? Theme.notchSurfaceHover : "transparent"
            SymbolicIcon {
                anchors.centerIn: parent
                iconSize: 14
                source: "window-close-symbolic"
                iconColor: Theme.colors.textSecondary
            }
            MouseArea {
                id: closeMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: ShellState.closeSetupWizard()
            }
        }

        // ── Welcome ──────────────────────────────────────────────────────────
        Column {
            id: welcome
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -40
            spacing: 22
            opacity: root.onWelcome ? 1 : 0
            visible: opacity > 0.01
            transform: Translate {
                y: root.onWelcome ? 0 : -24
                Behavior on y { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }
            }
            Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }

            // Monogram, drawn in on open
            Grid {
                id: mark
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 2
                spacing: 7
                Repeater {
                    id: markDots
                    model: 4
                    Rectangle {
                        property bool shown: false
                        width: 22; height: 22; radius: 6
                        color: Theme.colors.text
                        opacity: shown ? 1 : 0
                        scale: shown ? 1 : 0.6
                        Behavior on opacity { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
                        Behavior on scale { NumberAnimation { duration: 420; easing.type: Easing.OutBack } }
                    }
                }
            }

            Text {
                id: hello
                anchors.horizontalCenter: parent.horizontalCenter
                text: I18n.isRTL ? "مرحباً" : "Welcome"
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(76)
                font.weight: Font.Light
                color: Theme.colors.text
                renderType: Text.QtRendering           // smooth at display sizes
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: I18n.isRTL ? "لنجهّز DeloWay على طريقتك" : "Let's set up DeloWay your way"
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(17)
                color: Theme.colors.textSecondary
                renderType: Theme.renderType
            }
        }

        // ── Done ─────────────────────────────────────────────────────────────
        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -40
            spacing: 20
            opacity: root.onDone ? 1 : 0
            visible: opacity > 0.01
            scale: root.onDone ? 1 : 0.96
            Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 520; easing.type: Easing.OutBack } }

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 84; height: 84; radius: 42
                color: Theme.notchSurfaceElevated
                border.color: Theme.capsuleBorder
                Text {
                    anchors.centerIn: parent
                    text: "✓"
                    font.pixelSize: 40
                    color: Theme.colors.text
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: I18n.isRTL ? "كل شيء جاهز" : "You're all set"
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(44)
                font.weight: Font.Light
                color: Theme.colors.text
                renderType: Text.QtRendering
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: I18n.isRTL ? "كل ما اخترته موجود في الإعدادات متى ما أردت تغييره."
                                 : "Everything you chose lives in Settings whenever you want to change it."
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(15)
                color: Theme.colors.textSecondary
                renderType: Theme.renderType
            }
        }

        // ── Pages: large title, subtitle, content ────────────────────────────
        Item {
            id: pageFrame
            readonly property bool active: !root.onWelcome && !root.onDone
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Math.max(96, parent.height * 0.17)
            anchors.bottom: nav.top
            anchors.bottomMargin: 32
            width: Math.min(940, parent.width - 96)
            opacity: active ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }

            Column {
                id: heading
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width
                spacing: 10

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.stepTitle(Math.max(0, Math.min(root.pageCount - 1, root.pageIndex)))
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(38)
                    font.weight: Font.Normal
                    color: Theme.colors.text
                    renderType: Text.QtRendering
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.stepSubtitle(Math.max(0, Math.min(root.pageCount - 1, root.pageIndex)))
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(15)
                    color: Theme.colors.textSecondary
                    renderType: Theme.renderType
                }
            }

            Item {
                id: bodyContainer
                anchors.top: heading.bottom
                anchors.topMargin: 40
                anchors.left: parent.left
                anchors.right: parent.right
                // Content-sized, not screen-sized: cards built to fill the old box
                // would otherwise stretch into tall empty columns.
                height: Math.min(parent.height - heading.height - 40, root.pageIndex === 4 ? 470 : 340)   // the apps list is longer

                StepLanguage { wizard: root }
                StepTheme { wizard: root }
                StepDesktop { wizard: root }
                StepTopBar { wizard: root }
                StepApps { wizard: root }
                StepWindows { wizard: root }
                StepShortcuts { wizard: root }
            }
        }

        // ── Navigation: back link, continue pill ─────────────────────────────
        Item {
            id: nav
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: progress.top
            anchors.bottomMargin: 36
            height: 48

            Text {
                id: back
                anchors.left: parent.left
                anchors.leftMargin: 48
                anchors.verticalCenter: parent.verticalCenter
                visible: root.currentStep > 0
                text: (I18n.isRTL ? "→  " : "←  ") + I18n.tr("back_btn")
                font.family: Theme.typography.fontFamily
                font.pixelSize: Theme.fontSize(14)
                color: backMa.containsMouse ? Theme.colors.text : Theme.colors.textSecondary
                renderType: Theme.renderType
                Behavior on color { ColorAnimation { duration: 150 } }
                MouseArea {
                    id: backMa
                    anchors.fill: parent
                    anchors.margins: -10
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.prevStep()
                }
            }

            Rectangle {
                id: cta
                anchors.verticalCenter: parent.verticalCenter
                // Centred on the welcome / done screens, at the reading end otherwise.
                x: (root.onWelcome || root.onDone) ? (parent.width - width) / 2
                   : (I18n.isRTL ? 48 : parent.width - width - 48)
                Behavior on x { NumberAnimation { duration: 460; easing.type: Easing.OutCubic } }
                width: ctaRow.implicitWidth + 56
                height: 48
                radius: 24
                color: Theme.inverseSurface
                scale: ctaMa.pressed ? 0.97 : (ctaMa.containsMouse ? 1.02 : 1)
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

                Row {
                    id: ctaRow
                    anchors.centerIn: parent
                    spacing: 10
                    LayoutMirroring.enabled: false
                    layoutDirection: I18n.isRTL ? Qt.RightToLeft : Qt.LeftToRight
                    Text {
                        text: root.onWelcome ? (I18n.isRTL ? "ابدأ" : "Get started")
                            : root.onDone ? (I18n.isRTL ? "ابدأ استخدام DeloWay" : "Start using DeloWay")
                            : (I18n.isRTL ? "متابعة" : "Continue")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(15)
                        font.weight: Font.DemiBold
                        color: Theme.inverseText
                        renderType: Theme.renderType
                    }
                    Text {
                        visible: !root.onDone
                        text: I18n.isRTL ? "←" : "→"
                        font.pixelSize: Theme.fontSize(15)
                        color: Theme.inverseText
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                MouseArea {
                    id: ctaMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.nextStep()
                }
            }
        }

        // ── Progress: a hairline along the bottom edge ───────────────────────
        Item {
            id: progress
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 3
            Rectangle { anchors.fill: parent; color: Theme.hairline }
            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * (root.currentStep / (root.totalSteps - 1))
                color: Theme.colors.text
                opacity: 0.7
                Behavior on width { NumberAnimation { duration: 520; easing.type: Easing.OutCubic } }
            }
        }
    }

    // Welcome entrance: the four squares pop in one after another.
    function showDot(i, on) { const d = markDots.itemAt(i); if (d) d.shown = on; }
    SequentialAnimation {
        id: intro
        running: root.isActive && root.onWelcome
        ScriptAction { script: [0, 1, 2, 3].forEach(i => root.showDot(i, false)) }
        PauseAnimation { duration: 220 }
        ScriptAction { script: root.showDot(0, true) }
        PauseAnimation { duration: 90 }
        ScriptAction { script: root.showDot(1, true) }
        PauseAnimation { duration: 90 }
        ScriptAction { script: root.showDot(3, true) }
        PauseAnimation { duration: 90 }
        ScriptAction { script: root.showDot(2, true) }
    }
}

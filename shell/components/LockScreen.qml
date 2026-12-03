import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Hyprland
import "../theme"
import "../services"

WlSessionLock {
    id: root

    // Display name only. PamContext.user is left at its default (the real uid) unless
    // $USER is set: a made-up fallback name would make getpwnam fail and hang PAM.
    readonly property string envUser: Quickshell.env("USER") || ""
    property string currentUser: envUser || "DeloOS"

    // PAM service: DeloWay's own file (installed by install.sh), else hyprlock's, else
    // the system 'login' stack. Picked once at startup; never a file that is missing.
    property string pamService: "login"
    // Held in a property: a bare child of WlSessionLock lands on its default property
    // (`surface`), where the explicit `surface:` below replaced it and the probe never ran.
    property Process pamServiceProbe: Process {
        running: true
        command: ["sh", "-c", "for s in deloway hyprlock; do [ -f /etc/pam.d/$s ] && { echo $s; exit 0; }; done; echo login"]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = this.text.trim();
                if (s) root.pamService = s;
            }
        }
    }
    property var now: new Date()

    // ── Keyboard state ──────────────────────────────────────────────────────
    // Typing the password in the wrong layout (or with Caps Lock) burns faillock attempts
    // and ends in a 10-minute lockout. So: switch to the first Latin layout on lock,
    // show the active layout and Caps Lock, and switch back on unlock.
    property var layoutCodes: []          // e.g. ["us", "ara"] from the main keyboard
    property int layoutIndex: 0
    property bool capsLock: false
    readonly property string layoutCode: layoutCodes[layoutIndex] || ""
    readonly property bool layoutIsLatin: !root.isNonLatin(root.layoutCode)
    property int layoutIndexBeforeLock: -1
    property bool pendingLatinSwitch: false

    function isNonLatin(code) {
        return ["ara", "ir", "af", "pk", "il", "ru", "ua", "by", "bg", "mk", "rs",
                "gr", "th", "ge", "am", "kz", "kg", "mn", "in", "bd", "np", "lk"].indexOf(code) >= 0;
    }

    function applyKeyboardState(raw) {
        let kbs = [];
        try { kbs = JSON.parse(raw).keyboards || []; } catch (e) { return; }
        const kb = kbs.find(k => k.main) || kbs[0];
        if (!kb) return;
        root.layoutCodes = String(kb.layout || "").split(",").map(c => c.trim());
        root.layoutIndex = kb.active_layout_index || 0;
        root.capsLock = !!kb.capsLock;
        if (root.pendingLatinSwitch) {
            root.pendingLatinSwitch = false;
            const latin = root.layoutCodes.findIndex(c => c && !root.isNonLatin(c));
            if (latin >= 0 && latin !== root.layoutIndex) {
                root.layoutIndexBeforeLock = root.layoutIndex;
                Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", String(latin)]);
                root.layoutIndex = latin;
            }
        }
    }

    // Driven from lockSession() and the PAM success path, the only ways in and out:
    // setting `locked` from QML does not reliably emit lockStateChanged (Quickshell 0.3.1).
    property bool keyboardWatch: false

    function beginKeyboardWatch() {
        root.pendingLatinSwitch = true;
        root.layoutIndexBeforeLock = -1;
        root.keyboardWatch = true;
    }

    function endKeyboardWatch() {
        root.keyboardWatch = false;
        root.pendingLatinSwitch = false;
        if (root.layoutIndexBeforeLock >= 0) {
            Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", String(root.layoutIndexBeforeLock)]);
            root.layoutIndexBeforeLock = -1;
        }
    }

    property Process keyboardProbe: Process {
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: root.applyKeyboardState(this.text)
        }
    }
    // Hyprland sends no event for Caps Lock, so poll, but only while locked.
    property Timer keyboardPoll: Timer {
        interval: 400
        repeat: true
        running: root.keyboardWatch
        triggeredOnStart: true
        onTriggered: if (!root.keyboardProbe.running) root.keyboardProbe.running = true
    }
    // Alt+Shift: update the badge at once instead of on the next poll.
    property Connections layoutEvents: Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (root.keyboardWatch && event && event.name === "activelayout" && !root.keyboardProbe.running)
                root.keyboardProbe.running = true;
        }
    }

    surface: Component {
        WlSessionLockSurface {
            id: surface
            color: Theme.colors.background

            // Fullscreen Alpine Backdrop
            Image {
                anchors.fill: parent
                source: ConfigManager.fileUrl(ConfigManager.wallpaper)
                fillMode: Image.PreserveAspectCrop
                // Same decode size as the desktop Background, off the GUI thread.
                sourceSize.width: Math.round(width * Screen.devicePixelRatio)
                sourceSize.height: Math.round(height * Screen.devicePixelRatio)
                asynchronous: true

                Rectangle {
                    anchors.fill: parent
                    color: Qt.alpha(Theme.colors.background, 0.88) // Mica dark overlay for lockscreen focus
                }
            }

            // Lock Screen Center Panel
            Item {
                id: centerCard
                anchors.centerIn: parent
                width: 360
                height: 520

                LayoutMirroring.enabled: I18n.isRTL
                LayoutMirroring.childrenInherit: true

                property real shakeOffset: 0
                transform: Translate { x: centerCard.shakeOffset }

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: centerCard; property: "shakeOffset"; from: 0; to: -12; duration: 50 }
                    NumberAnimation { target: centerCard; property: "shakeOffset"; from: -12; to: 12; duration: 50 }
                    NumberAnimation { target: centerCard; property: "shakeOffset"; from: 12; to: -8; duration: 50 }
                    NumberAnimation { target: centerCard; property: "shakeOffset"; from: -8; to: 8; duration: 50 }
                    NumberAnimation { target: centerCard; property: "shakeOffset"; from: 8; to: 0; duration: 50 }
                }

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 16


                    // 1. CLOCK & DATE
                    ColumnLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 4

                        Text {
                            id: lockClock
                            Layout.alignment: Qt.AlignHCenter
                            text: I18n.clockText(root.now, false)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(68)
                            font.weight: Font.Light
                            color: Theme.colors.text
                        }

                        Text {
                            id: lockDate
                            Layout.alignment: Qt.AlignHCenter
                            text: I18n.fullDateText(root.now)
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.typography.fontSizeRegular
                            color: Theme.colors.textSecondary
                        }
                    }

                    Item { Layout.preferredHeight: 20 }

                    // 2. USER AVATAR & NAME
                    ColumnLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 72
                            height: 72
                            radius: 36
                            color: Theme.colors.surfaceVariant
                            border.color: Theme.colors.borderSubtle
                            border.width: 1

                            // Your picture (~/.face, as other greeters use) or your initial.
                            // The generic avatar icon is missing from the icon theme and drew
                            // an unrelated glyph.
                            Rectangle {
                                id: avatarDisc
                                anchors.centerIn: parent
                                width: 64
                                height: 64
                                radius: 32
                                color: Theme.colors.surfaceElevated
                                border.color: Theme.colors.borderSubtle
                                border.width: 1
                                Image {
                                    id: faceImage
                                    anchors.fill: parent
                                    anchors.margins: 1
                                    source: "file://" + (Quickshell.env("HOME") || "") + "/.face"
                                    sourceSize.width: 128
                                    sourceSize.height: 128
                                    fillMode: Image.PreserveAspectCrop
                                    visible: false
                                    asynchronous: true
                                }
                                Rectangle {
                                    id: faceMask
                                    anchors.fill: faceImage
                                    radius: width / 2
                                    visible: false
                                }
                                // Drawn only while the lock screen shows and a picture exists.
                                OpacityMask {
                                    anchors.fill: faceImage
                                    source: faceImage
                                    maskSource: faceMask
                                    visible: faceImage.status === Image.Ready
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: faceImage.status !== Image.Ready
                                    text: (root.currentUser.charAt(0) || "?").toUpperCase()
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: 28
                                    font.weight: Font.DemiBold
                                    color: Theme.colors.text
                                    renderType: Theme.renderType
                                }
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.currentUser
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.typography.fontSizeLarge
                            font.weight: Font.DemiBold
                            color: Theme.colors.text
                        }
                    }

                    Item { Layout.preferredHeight: 10 }

                    // 3. PASSWORD INPUT CARD
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 280
                        Layout.preferredHeight: 44
                        radius: Theme.radiusMedium
                        color: Theme.colors.surface
                        border.color: pwdInput.activeFocus ? Theme.focusRing : Theme.hairline
                        border.width: 1

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 8
                            spacing: 8

                            TextInput {
                                selectionColor: Theme.textSelection      // monochrome, not the palette's blue
                                selectedTextColor: color
                                id: pwdInput
                                Layout.fillWidth: true
                                font.family: Theme.typography.fontFamily
                                font.hintingPreference: Theme.hintingPreference
                                font.pixelSize: Theme.typography.scaleBody.size
                                renderType: Theme.renderType
                                color: Theme.colors.text
                                echoMode: TextInput.Password
                                verticalAlignment: TextInput.AlignVCenter
                                horizontalAlignment: TextInput.AlignLeft   // mirrored in Arabic
                                readOnly: pam.active
                                selectByMouse: true
                                focus: true

                                readonly property bool hasArabic: /[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]/.test(text)
                                property bool arabicConfirmed: false
                                onTextChanged: {
                                    arabicConfirmed = false;
                                    if (errorMsg.text === I18n.tr("lock_confirm_arabic")) errorMsg.text = "";
                                }

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    horizontalAlignment: Text.AlignLeft
                                    text: I18n.tr("lock_placeholder")
                                    font.family: Theme.typography.fontFamily
                                    font.hintingPreference: Theme.hintingPreference
                                    font.pixelSize: Theme.typography.scaleBody.size
                                    renderType: Theme.renderType
                                    color: Theme.colors.textTertiary
                                    // Shown until you type (the field always has focus here,
                                    // so hiding it on focus meant it never showed).
                                    visible: !pwdInput.text
                                }

                                Keys.onReturnPressed: {
                                    tryUnlock();
                                }
                            }

                            // Submit Button (Arrow)
                            DeloButton {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                variant: "ghost"
                                // Points toward the reading end (the button sits there).
                                iconSource: I18n.isRTL ? "go-previous-symbolic" : "go-next-symbolic"
                                Accessible.name: I18n.tr("lock_unlock")
                                onClicked: tryUnlock()
                            }
                        }
                    }

                    // 4. KEYBOARD HINTS — active layout (click to switch), Caps Lock, Arabic letters
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8

                        Rectangle {
                            id: layoutChip
                            height: 28
                            width: layoutRow.implicitWidth + 20
                            radius: height / 2
                            color: layoutMa.containsMouse ? Theme.colors.surfaceElevated : Theme.colors.surface
                            border.color: Theme.hairline
                            border.width: 1

                            Row {
                                id: layoutRow
                                anchors.centerIn: parent
                                spacing: 6
                                SymbolicIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    iconSize: 14
                                    source: "input-keyboard-symbolic"
                                    iconColor: Theme.colors.textSecondary
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.layoutCode === "ara" ? "ع"
                                        : root.layoutCode.slice(0, 2).toUpperCase()
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(12)
                                    font.weight: Font.DemiBold
                                    color: Theme.colors.text
                                    renderType: Theme.renderType
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: root.layoutCode === "ara" ? I18n.tr("lock_layout_ar")
                                        : root.layoutIsLatin && root.layoutCode.startsWith("us") ? I18n.tr("lock_layout_en")
                                        : root.layoutCode
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(12)
                                    color: Theme.colors.textSecondary
                                    renderType: Theme.renderType
                                }
                            }

                            MouseArea {
                                id: layoutMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                enabled: root.layoutCodes.length > 1
                                Accessible.name: I18n.tr("lock_switch_layout")
                                onClicked: {
                                    Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]);
                                    pwdInput.forceActiveFocus();
                                }
                            }
                        }

                        Repeater {
                            model: [
                                { show: root.capsLock, text: I18n.tr("lock_caps_on") },
                                { show: pwdInput.hasArabic, text: I18n.tr("lock_typing_arabic") }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                visible: modelData.show
                                height: 28
                                width: warnRow.implicitWidth + 20
                                radius: height / 2
                                color: Theme.colors.surface
                                border.color: Theme.hairline
                                border.width: 1
                                Row {
                                    id: warnRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Rectangle {
                                        width: 6; height: 6; radius: 3
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: Theme.warning
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.text
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(12)
                                        color: Theme.colors.text
                                        renderType: Theme.renderType
                                    }
                                }
                            }
                        }
                    }

                    // 5. ERROR MESSAGE / STATUS — neutral text; the 6px dot marks real errors
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8
                        visible: errorMsg.text.length > 0
                        Rectangle {
                            width: 6; height: 6; radius: 3
                            anchors.verticalCenter: parent.verticalCenter
                            color: errorMsg.text === I18n.tr("lock_confirm_arabic") ? Theme.warning : Theme.danger
                            visible: errorMsg.text !== I18n.tr("lock_verifying")
                        }
                        Text {
                            id: errorMsg
                            text: ""
                            width: Math.min(implicitWidth, 300)
                            wrapMode: Text.WordWrap
                            lineHeight: Theme.multilineHeight
                            horizontalAlignment: Text.AlignHCenter
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(12)
                            color: Theme.colors.textSecondary
                            renderType: Theme.renderType
                        }
                    }
                }
            }

            // Clock update timer (only while locked)
            Timer {
                interval: 1000
                running: root.locked
                repeat: true
                triggeredOnStart: true
                onTriggered: root.now = new Date()
            }

            // PAM Context
            PamContext {
                id: pam
                config: root.pamService
                Component.onCompleted: if (root.envUser) pam.user = root.envUser

                onCompleted: result => {
                    if (result === PamResult.Success) {
                        errorMsg.text = "";
                        pwdInput.text = "";
                        root.locked = false;
                        root.endKeyboardWatch();
                        return;
                    }
                    // PAM's own text wins when it explains why (e.g. faillock:
                    // "account locked … minutes left"); otherwise a clear local message.
                    const pamText = (pam.messageIsError && pam.message) ? pam.message : "";
                    errorMsg.text = pamText || (result === PamResult.MaxTries ? I18n.tr("lock_max_tries")
                                              : result === PamResult.Error ? I18n.tr("lock_error")
                                              : I18n.tr("lock_wrong"));
                    shakeAnim.restart();
                    pwdInput.text = "";
                    pwdInput.forceActiveFocus();
                }

                onResponseRequiredChanged: {
                    if (responseRequired) {
                        pam.respond(pwdInput.text);
                    }
                }
            }

            function tryUnlock() {
                if (pam.active) return;                 // one conversation at a time
                // Arabic letters in the password are almost always the wrong layout. Ask once
                // before spending one of the few attempts faillock allows.
                if (pwdInput.hasArabic && !pwdInput.arabicConfirmed) {
                    pwdInput.arabicConfirmed = true;
                    errorMsg.text = I18n.tr("lock_confirm_arabic");
                    shakeAnim.restart();
                    return;
                }
                errorMsg.text = I18n.tr("lock_verifying");
                // start() returns false when the conversation cannot begin (missing PAM
                // file, unknown user): no signal follows, so report it here instead of
                // leaving "Verifying…" forever. Empty passwords are allowed (nullok).
                if (!pam.start()) {
                    errorMsg.text = I18n.tr("lock_unavailable");
                    shakeAnim.restart();
                }
            }

            Component.onCompleted: {
                pwdInput.forceActiveFocus();
            }
        }
    }

    // No unlockSession(): the only way out is a successful PAM conversation above.
    function lockSession() {
        root.locked = true;
        root.beginKeyboardWatch();
    }
}

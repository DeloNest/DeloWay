// DeloWay login screen for SDDM (Qt 6 greeter, Theme-API 2.0).
//
// Same look and the same keyboard safety as the shell's LockScreen: monochrome, Cairo,
// Arabic-first, a layout badge, Caps Lock and Arabic-letter warnings, and a second Enter
// before a password with Arabic letters is sent (faillock allows only a few attempts).
//
// Settings come from theme.conf (written by scripts/install-sddm-theme.sh), because the
// greeter runs as the sddm user and cannot read ~/.config/deloway.
import QtQuick

Rectangle {
    id: root

    readonly property bool dark: (config.mode || "dark") !== "light"
    readonly property bool rtl: (config.language || "ar") === "ar"
    readonly property bool clock24: config.clock24 === "true"
    readonly property string fontFamily: config.font || "Cairo"

    // Monochrome palette (Theme.qml's deloos-dark / deloos-light values).
    // Colours of the active DeloWay theme (any of the nine), baked into theme.conf by
    // scripts/install-sddm-theme.sh from shell/theme; the built-in values are the fallback.
    function cfgColor(key, fallback) { return (config[key] && String(config[key]).length > 0) ? config[key] : fallback; }
    readonly property color cInk: cfgColor("ink", dark ? "#ffffff" : "#000000")
    readonly property color cBackground: cfgColor("backgroundColor", dark ? "#000000" : "#f5f5f5")
    readonly property color cSurface: Qt.alpha(cInk, dark ? 0.06 : 0.05)
    readonly property color cSurfaceHover: Qt.alpha(cInk, dark ? 0.12 : 0.09)
    readonly property color cHairline: Qt.alpha(cInk, 0.12)
    readonly property color cBorderFocus: cfgColor("focus", dark ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.45))
    readonly property color cText: cfgColor("text", dark ? "#ffffff" : "#0f172a")
    readonly property color cText2: cfgColor("text2", dark ? "#a3a3a3" : "#64748b")
    readonly property color cText3: cfgColor("text3", dark ? "#5c5c5c" : "#94a3b8")
    readonly property color cDanger: "#ef4444"
    readonly property color cWarning: "#f59e0b"

    readonly property var strings: ({
        placeholder: ["أدخل كلمة المرور", "Enter password"],
        verifying: ["جارٍ التحقق…", "Verifying…"],
        wrong: ["كلمة المرور غير صحيحة", "Incorrect password"],
        caps: ["زر Caps Lock مفعّل", "Caps Lock is on"],
        arabic: ["أنت تكتب بحروف عربية", "You are typing Arabic letters"],
        confirmArabic: ["كلمة المرور فيها حروف عربية. اضغط Enter مرة ثانية إذا كان هذا مقصوداً.",
                        "The password has Arabic letters. Press Enter again if that is intended."],
        session: ["الجلسة", "Session"],
        suspend: ["سكون", "Sleep"],
        reboot: ["إعادة التشغيل", "Restart"],
        poweroff: ["إيقاف التشغيل", "Shut down"],
        en: ["الإنجليزية", "English"],
        ar: ["العربية", "Arabic"]
    })
    function tr(key) { return (strings[key] || ["", ""])[rtl ? 0 : 1]; }

    readonly property var arDays: ["الأحد", "الاثنين", "الثلاثاء", "الأربعاء", "الخميس", "الجمعة", "السبت"]
    readonly property var arMonths: ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"]
    readonly property var enDays: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var enMonths: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

    property date now: new Date()
    property int userIndex: userModel.lastIndex >= 0 ? userModel.lastIndex : 0
    property int sessionIndex: {
        // Prefer the DeloWay session the first time, then whatever was used last.
        if (sessionModel.lastIndex >= 0) return sessionModel.lastIndex;
        for (let i = 0; i < sessionModel.rowCount(); i++)
            if (String(sessionModel.data(sessionModel.index(i, 0), Qt.UserRole + 4)).toLowerCase().indexOf("deloway") >= 0) return i;
        return 0;
    }
    property bool busy: false
    property bool arabicConfirmed: false

    color: cBackground
    LayoutMirroring.enabled: rtl
    LayoutMirroring.childrenInherit: true

    function clockText(d) {
        let h = d.getHours();
        const m = String(d.getMinutes()).padStart(2, "0");
        if (clock24) return String(h).padStart(2, "0") + ":" + m;
        const pm = h >= 12;
        h = h % 12 || 12;
        return h + ":" + m + " " + (rtl ? (pm ? "م" : "ص") : (pm ? "PM" : "AM"));
    }
    function dateText(d) {
        return rtl ? arDays[d.getDay()] + "، " + d.getDate() + " " + arMonths[d.getMonth()] + " " + d.getFullYear()
                   : enDays[d.getDay()] + ", " + enMonths[d.getMonth()] + " " + d.getDate() + ", " + d.getFullYear();
    }

    readonly property string userName: userList.currentItem ? userList.currentItem.userName : userModel.lastUser
    readonly property bool hasArabic: /[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]/.test(password.text)

    function tryLogin() {
        if (busy) return;
        if (hasArabic && !arabicConfirmed) {
            arabicConfirmed = true;
            message.text = tr("confirmArabic");
            message.warning = true;
            shake.restart();
            return;
        }
        busy = true;
        message.text = tr("verifying");
        message.warning = false;
        sddm.login(userName, password.text, sessionIndex);
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false;
            message.text = root.tr("wrong");
            message.warning = false;
            password.text = "";
            password.forceActiveFocus();
            shake.restart();
        }
        function onLoginSucceeded() { message.text = ""; }
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: root.now = new Date()
    }

    // ── Background ────────────────────────────────────────────────────
    Image {
        anchors.fill: parent
        source: config.background || ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: status === Image.Ready
    }
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(root.cBackground, 0.88)
    }

    // ── Centre card ───────────────────────────────────────────────────
    Column {
        id: card
        anchors.centerIn: parent
        spacing: 16
        width: 360

        property real shakeOffset: 0
        transform: Translate { x: card.shakeOffset }
        SequentialAnimation {
            id: shake
            NumberAnimation { target: card; property: "shakeOffset"; to: -12; duration: 50 }
            NumberAnimation { target: card; property: "shakeOffset"; to: 12; duration: 50 }
            NumberAnimation { target: card; property: "shakeOffset"; to: -8; duration: 50 }
            NumberAnimation { target: card; property: "shakeOffset"; to: 8; duration: 50 }
            NumberAnimation { target: card; property: "shakeOffset"; to: 0; duration: 50 }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.clockText(root.now)
            font.family: root.fontFamily
            font.pixelSize: 68
            font.weight: Font.Light
            color: root.cText
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.dateText(root.now)
            font.family: root.fontFamily
            font.pixelSize: 15
            color: root.cText2
        }

        Item { width: 1; height: 20 }

        // Users: one avatar per account; click to pick (most machines have one).
        ListView {
            id: userList
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(count, 4) * 96
            height: 112
            orientation: ListView.Horizontal
            interactive: false
            model: userModel
            currentIndex: root.userIndex
            delegate: Item {
                required property int index
                required property string name
                required property string realName
                required property string icon
                readonly property string userName: name
                width: 96
                height: 112
                opacity: ListView.isCurrentItem ? 1 : 0.45

                Rectangle {
                    id: avatar
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 72; height: 72; radius: 36
                    color: root.cSurface
                    border.color: root.cHairline
                    clip: true
                    Image {
                        id: face
                        anchors.fill: parent
                        anchors.margins: 1
                        source: icon
                        fillMode: Image.PreserveAspectCrop
                        visible: status === Image.Ready
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !face.visible
                        text: (realName || name).charAt(0).toUpperCase()
                        font.family: root.fontFamily
                        font.pixelSize: 30
                        color: root.cText
                    }
                }
                Text {
                    anchors.top: avatar.bottom
                    anchors.topMargin: 8
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: realName || name
                    font.family: root.fontFamily
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    color: root.cText
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { root.userIndex = index; password.forceActiveFocus(); }
                }
            }
        }

        // Password
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 280
            height: 44
            radius: 12
            color: root.cSurface
            border.color: password.activeFocus ? root.cBorderFocus : root.cHairline

            TextInput {
                id: password
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 40
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignLeft
                echoMode: TextInput.Password
                passwordCharacter: "•"
                font.family: root.fontFamily
                font.pixelSize: 15
                color: root.cText
                selectionColor: root.cHairline
                readOnly: root.busy
                focus: true
                clip: true
                onTextChanged: {
                    root.arabicConfirmed = false;
                    if (message.text === root.tr("confirmArabic")) message.text = "";
                }
                Keys.onReturnPressed: root.tryLogin()
                Keys.onEnterPressed: root.tryLogin()

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignLeft
                    text: root.tr("placeholder")
                    font: password.font
                    color: root.cText3
                    visible: !password.text
                }
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: "›"                 // bidi-mirrored to ‹ in Arabic
                font.pixelSize: 24
                color: arrowMa.containsMouse ? root.cText : root.cText2
                MouseArea {
                    id: arrowMa
                    anchors.fill: parent
                    anchors.margins: -8
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.tryLogin()
                }
            }
        }

        // Keyboard hints: layout (click to cycle), Caps Lock, Arabic letters
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8

            Chip {
                readonly property var layout: keyboard.layouts[keyboard.currentLayout]
                readonly property string code: layout ? String(layout.shortName) : ""
                visible: keyboard.layouts.length > 0
                label: (code === "ara" || code === "ar" ? "ع  " + root.tr("ar")
                        : code.slice(0, 2).toUpperCase() + "  " + (code.startsWith("us") ? root.tr("en") : (layout ? layout.longName : "")))
                clickable: keyboard.layouts.length > 1
                onClicked: {
                    keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length;
                    password.forceActiveFocus();
                }
            }
            Chip { visible: keyboard.capsLock; dot: true; label: root.tr("caps") }
            Chip { visible: root.hasArabic; dot: true; label: root.tr("arabic") }
        }

        Text {
            id: message
            property bool warning: false
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, 320)
            wrapMode: Text.WordWrap
            lineHeight: 0.8                 // Cairo spaces lines at 1.87× (see Theme.multilineHeight)
            horizontalAlignment: Text.AlignHCenter
            text: ""
            font.family: root.fontFamily
            font.pixelSize: 13
            color: root.cText2
            visible: text.length > 0

            Rectangle {
                width: 6; height: 6; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.left
                anchors.rightMargin: 8
                color: message.warning ? root.cWarning : root.cDanger
                visible: message.text !== root.tr("verifying")
            }
        }
    }

    // ── Bottom bar: session and power ─────────────────────────────────
    Row {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 28
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 10

        Chip {
            id: sessionChip
            readonly property string sessionName: {
                const idx = sessionModel.index(root.sessionIndex, 0);
                return String(sessionModel.data(idx, Qt.UserRole + 4) || "");   // NameRole
            }
            label: root.tr("session") + ":  " + sessionName
            clickable: sessionModel.rowCount() > 1
            onClicked: root.sessionIndex = (root.sessionIndex + 1) % sessionModel.rowCount()
        }
        Chip { visible: sddm.canSuspend; label: root.tr("suspend"); clickable: true; onClicked: sddm.suspend() }
        Chip { visible: sddm.canReboot; label: root.tr("reboot"); clickable: true; onClicked: sddm.reboot() }
        Chip { visible: sddm.canPowerOff; label: root.tr("poweroff"); clickable: true; onClicked: sddm.powerOff() }
    }

    component Chip: Rectangle {
        id: chip
        property string label: ""
        property bool dot: false
        property bool clickable: false
        signal clicked()
        height: 30
        width: chipRow.implicitWidth + 22
        radius: 15
        color: chipMa.containsMouse && clickable ? root.cSurfaceHover : root.cSurface
        border.color: root.cHairline
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 6
            Rectangle {
                visible: chip.dot
                width: 6; height: 6; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                color: root.cWarning
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                font.family: root.fontFamily
                font.pixelSize: 12
                color: root.cText
            }
        }
        MouseArea {
            id: chipMa
            anchors.fill: parent
            hoverEnabled: true
            enabled: chip.clickable
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    Component.onCompleted: password.forceActiveFocus()
}

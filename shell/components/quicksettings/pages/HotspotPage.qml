import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import "../../../theme"
import "../../../services"
import "../.."
import ".."
import "../../timecapsule"

ColumnLayout {
    id: root

    property bool hotspotAvailable: false
    property bool hotspotEnabled: false
    property string hotspotSsid: ""
    property string hotspotPassword: ""
    property string hotspotIp: ""
    property string hotspotDevice: ""
    property string hotspotError: ""
    property string hotspotSaveSuccess: ""
    property var hotspotClients: []
    property bool actionRunning: false
    property bool configureRunning: false

    signal backClicked()
    signal refreshClicked()
    signal toggleClicked()
    signal saveClicked(string ssid, string password)

    spacing: 10
    LayoutMirroring.enabled: I18n.isRTL
    LayoutMirroring.childrenInherit: true

    function t(ar, en) { return I18n.isRTL ? ar : en; }

    property bool showPassword: false
    property string copiedField: ""

    Timer {
        id: copyTimer
        interval: 1800
        onTriggered: root.copiedField = ""
    }

    function copyToClipboard(field, text) {
        if (!text) return;
        Quickshell.execDetached(["wl-copy", "--", String(text)]);
        root.copiedField = field;
        copyTimer.restart();
    }

    // Keep inputs synchronized when properties update from backend and input is not being edited
    Connections {
        target: root
        function onHotspotSsidChanged() {
            if (!ssidInput.activeFocus) {
                ssidInput.text = root.hotspotSsid;
            }
        }
        function onHotspotPasswordChanged() {
            if (!pwdInput.activeFocus) {
                pwdInput.text = root.hotspotPassword;
            }
        }
    }

    // Header: Back button + Title & Subtitle + Refresh + Quick Toggle Switch
    QSPageHeader {
        title: root.t("نقطة الاتصال", "Personal Hotspot")
        subtitle: {
            if (!root.hotspotAvailable) return NetworkService.hotspotProblem || root.t("غير متوفرة", "Unavailable");
            if (root.actionRunning) return root.hotspotEnabled ? root.t("جاري الإيقاف...", "Stopping...") : root.t("جاري التشغيل...", "Starting...");
            if (root.hotspotEnabled) return root.t("نشطة وتبث الآن", "Active & Broadcasting");
            return root.t("متوقفة", "Off");
        }
        hasAction: true
        actionIcon: "view-refresh-symbolic"
        actionBusy: root.actionRunning || root.configureRunning || NetworkService.isScanning
        hasSwitch: root.hotspotAvailable
        switchOn: root.hotspotEnabled
        onBackClicked: root.backClicked()
        onActionClicked: root.refreshClicked()
        onSwitchToggled: root.toggleClicked()
    }

    // Scrollable Page Content
    Flickable {
        id: scrollArea
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredHeight: contentHeight   // natural page height (capsule caps it)
        clip: true
        contentHeight: contentCol.implicitHeight
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: scrollArea.contentHeight > scrollArea.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
        }

        ColumnLayout {
            id: contentCol
            width: scrollArea.width
            spacing: 10

            // Dedicated Error Alert Banner (visible when hotspotError is set)
            Rectangle {
                visible: root.hotspotError.length > 0
                Layout.fillWidth: true
                implicitHeight: errCol.implicitHeight + 16
                radius: Theme.notchRadiusCard
                color: Theme.notchSurfaceElevated
                border.color: Theme.danger
                border.width: 1

                RowLayout {
                    id: errCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    StatusDot {
                        color: Theme.danger
                        level: 2
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 2
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: root.t("تعذر تشغيل نقطة الاتصال", "Hotspot Error")
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            font.weight: Font.DemiBold
                            color: Theme.notchText
                            horizontalAlignment: Text.AlignLeft
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.hotspotError
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(9)
                            color: Theme.notchTextSecondary
                            wrapMode: Text.WordWrap
                            lineHeight: Theme.multilineHeight
                            horizontalAlignment: Text.AlignLeft
                        }
                    }

                    Rectangle {
                        implicitWidth: retryTxt.implicitWidth + 14
                        implicitHeight: 22
                        radius: 11
                        color: retryMa.containsMouse ? Theme.notchSurfaceHover : Theme.capsuleBackground
                        border.color: Theme.notchBorder
                        border.width: 1
                        Layout.alignment: Qt.AlignVCenter

                        Text {
                            id: retryTxt
                            anchors.centerIn: parent
                            text: root.t("إعادة المحاولة", "Retry")
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(9)
                            font.weight: Font.Medium
                            color: Theme.notchText
                        }

                        MouseArea {
                            id: retryMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true
                            onClicked: root.toggleClicked()
                        }
                    }
                }
            }

            // Master Status Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: masterCol.implicitHeight + 18
                radius: Theme.notchRadiusCard
                color: Theme.notchSurfaceElevated
                border.color: root.hotspotEnabled ? Theme.inverseSurface : Theme.notchBorder
                border.width: 1

                ColumnLayout {
                    id: masterCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            width: 34
                            height: 34
                            radius: 17
                            color: root.hotspotEnabled ? Theme.inverseSurface : Theme.capsuleBackground
                            border.color: Theme.notchBorder
                            border.width: 1

                            SymbolicIcon {
                                anchors.centerIn: parent
                                source: "network-wireless-hotspot-symbolic"
                                iconSize: Theme.iconMd
                                iconColor: root.hotspotEnabled ? Theme.inverseText : Theme.notchTextSecondary
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            RowLayout {
                                spacing: 6
                                Text {
                                    text: root.t("نقطة الاتصال الشخصية", "Personal Hotspot")
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(11)
                                    font.weight: Font.DemiBold
                                    color: Theme.notchText
                                    horizontalAlignment: Text.AlignLeft
                                }
                                StatusDot {
                                    visible: root.hotspotEnabled
                                    color: Theme.colors.success
                                    level: 0
                                    Layout.alignment: Qt.AlignVCenter
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                text: {
                                    if (!root.hotspotAvailable) return NetworkService.hotspotProblem || root.t("غير متوفرة", "Unavailable");
                                    if (root.actionRunning) return root.hotspotEnabled ? root.t("جاري إيقاف التشغيل...", "Turning off...") : root.t("جاري بدء البث...", "Starting...");
                                    if (root.hotspotEnabled) return root.t("تبث الآن: ", "Broadcasting: ") + I18n.isolate(root.hotspotSsid || "Hotspot");
                                    return root.t("معطلة • اضغط لتشغيل البث", "Disabled • Click to start sharing");
                                }
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(10)
                                color: root.hotspotEnabled ? Theme.notchText : Theme.notchTextSecondary
                                elide: Text.ElideRight
                            }
                        }

                        MonoSwitch {
                            checked: root.hotspotEnabled
                            opacity: root.hotspotAvailable && !root.actionRunning ? 1.0 : 0.5
                            enabled: root.hotspotAvailable && !root.actionRunning
                            onToggled: root.toggleClicked()
                        }
                    }

                    // Live Broadcast Meta (visible when hotspot is active)
                    Rectangle {
                        visible: root.hotspotEnabled
                        Layout.fillWidth: true
                        height: 1
                        color: Theme.notchBorderSubtle
                    }

                    RowLayout {
                        visible: root.hotspotEnabled
                        Layout.fillWidth: true
                        spacing: 6

                        // IP Address badge with quick copy
                        Rectangle {
                            implicitWidth: ipContent.implicitWidth + 14
                            implicitHeight: 22
                            radius: 11
                            color: ipMa.containsMouse ? Theme.notchSurfaceHover : Theme.capsuleBackground
                            border.color: Theme.notchBorder
                            border.width: 1

                            RowLayout {
                                id: ipContent
                                anchors.centerIn: parent
                                spacing: 4

                                Text {
                                    text: root.copiedField === "ip" ? root.t("تم النسخ!", "Copied!") : I18n.ltr("IP: " + (root.hotspotIp || "10.42.0.1"))
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(9)
                                    font.weight: Font.Medium
                                    color: root.copiedField === "ip" ? Theme.notchText : Theme.notchTextSecondary
                                }

                                SymbolicIcon {
                                    source: root.copiedField === "ip" ? "object-select-symbolic" : "edit-copy-symbolic"
                                    iconSize: 10
                                    iconColor: root.copiedField === "ip" ? Theme.notchText : Theme.notchTextTertiary
                                }
                            }

                            MouseArea {
                                id: ipMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.copyToClipboard("ip", root.hotspotIp || "10.42.0.1")
                            }
                        }

                        // Wi-Fi Interface badge
                        Rectangle {
                            visible: (root.hotspotDevice || "").length > 0
                            implicitWidth: devTxt.implicitWidth + 12
                            implicitHeight: 22
                            radius: 11
                            color: Theme.capsuleBackground
                            border.color: Theme.notchBorder
                            border.width: 1

                            Text {
                                id: devTxt
                                anchors.centerIn: parent
                                text: I18n.ltr(root.hotspotDevice)
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(9)
                                color: Theme.notchTextTertiary
                            }
                        }

                        Item { Layout.fillWidth: true }

                        // Connected clients count badge
                        Text {
                            text: I18n.isolate(String(root.hotspotClients ? root.hotspotClients.length : 0)) + (I18n.isRTL ? " متصل" : " connected")
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(9)
                            font.weight: Font.Medium
                            color: Theme.notchTextSecondary
                        }
                    }
                }
            }

            // Network Credentials Card (SSID, Password, Copy Buttons, Save)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: configCol.implicitHeight + 20
                radius: Theme.notchRadiusCard
                color: Theme.notchSurfaceElevated
                border.color: Theme.notchBorder
                border.width: 1

                ColumnLayout {
                    id: configCol
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 8

                    // Section Title
                    Text {
                        text: root.t("بيانات الشبكة والاتصال", "Network Credentials")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(10)
                        font.weight: Font.DemiBold
                        color: Theme.notchTextSecondary
                        horizontalAlignment: Text.AlignLeft
                    }

                    // SSID Input Row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            id: ssidLbl
                            text: root.t("الاسم:", "SSID:")
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            font.weight: Font.Medium
                            color: Theme.notchTextSecondary
                            Layout.preferredWidth: Math.max(38, ssidLbl.implicitWidth, passLbl.implicitWidth)
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Math.max(28, Math.round(28 * Math.max(1.0, Theme.fontScale)))
                            radius: height / 2
                            color: Theme.capsuleBackground
                            border.color: ssidInput.activeFocus ? Theme.notchBorderHighlight : Theme.notchBorder
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 4
                                spacing: 4

                                TextInput {
                                    id: ssidInput
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    horizontalAlignment: TextInput.AlignLeft
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(11)
                                    color: Theme.notchText
                                    text: root.hotspotSsid
                                    selectByMouse: true
                                    selectionColor: Theme.textSelection
                                    selectedTextColor: color
                                    clip: true
                                }

                                // Copy SSID button
                                Rectangle {
                                    id: copySsidBtn
                                    implicitWidth: copySsidContent.implicitWidth + 10
                                    implicitHeight: 20
                                    radius: 10
                                    color: copySsidMa.containsMouse ? Theme.notchSurfaceHover : "transparent"

                                    RowLayout {
                                        id: copySsidContent
                                        anchors.centerIn: parent
                                        spacing: 2

                                        SymbolicIcon {
                                            source: root.copiedField === "ssid" ? "object-select-symbolic" : "edit-copy-symbolic"
                                            iconSize: Theme.iconSm
                                            iconColor: root.copiedField === "ssid" ? Theme.notchText : (copySsidMa.containsMouse ? Theme.notchText : Theme.notchTextTertiary)
                                        }

                                        Text {
                                            visible: root.copiedField === "ssid"
                                            text: root.t("تم", "Copied")
                                            font.family: Theme.typography.fontFamily
                                            font.pixelSize: Theme.fontSize(9)
                                            font.weight: Font.Medium
                                            color: Theme.notchText
                                        }
                                    }

                                    MouseArea {
                                        id: copySsidMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.copyToClipboard("ssid", ssidInput.text.trim())
                                    }
                                }
                            }
                        }
                    }

                    // Password Input Row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            id: passLbl
                            text: root.t("السر:", "Pass:")
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            font.weight: Font.Medium
                            color: Theme.notchTextSecondary
                            Layout.preferredWidth: Math.max(38, ssidLbl.implicitWidth, passLbl.implicitWidth)
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Math.max(28, Math.round(28 * Math.max(1.0, Theme.fontScale)))
                            radius: height / 2
                            color: Theme.capsuleBackground
                            border.color: pwdInput.activeFocus ? Theme.notchBorderHighlight : Theme.notchBorder
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 4
                                spacing: 4

                                TextInput {
                                    id: pwdInput
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    horizontalAlignment: TextInput.AlignLeft
                                    font.family: Theme.typography.fontFamily
                                    font.pixelSize: Theme.fontSize(11)
                                    color: Theme.notchText
                                    text: root.hotspotPassword
                                    echoMode: root.showPassword ? TextInput.Normal : TextInput.Password
                                    selectByMouse: true
                                    selectionColor: Theme.textSelection
                                    selectedTextColor: color
                                    clip: true
                                }

                                // Show/Hide toggle button
                                Rectangle {
                                    id: eyeBtn
                                    implicitWidth: eyeContent.implicitWidth + 10
                                    implicitHeight: 20
                                    radius: 10
                                    color: eyeMa.containsMouse ? Theme.notchSurfaceHover : "transparent"

                                    RowLayout {
                                        id: eyeContent
                                        anchors.centerIn: parent
                                        spacing: 2

                                        SymbolicIcon {
                                            source: root.showPassword ? "view-conceal-symbolic" : "view-reveal-symbolic"
                                            iconSize: Theme.iconSm
                                            iconColor: eyeMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                                        }

                                        Text {
                                            text: root.showPassword ? root.t("إخفاء", "Hide") : root.t("إظهار", "Show")
                                            font.family: Theme.typography.fontFamily
                                            font.pixelSize: Theme.fontSize(9)
                                            font.weight: Font.Medium
                                            color: eyeMa.containsMouse ? Theme.notchText : Theme.notchTextSecondary
                                        }
                                    }

                                    MouseArea {
                                        id: eyeMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.showPassword = !root.showPassword
                                    }
                                }

                                // Copy Password button
                                Rectangle {
                                    id: copyPwdBtn
                                    implicitWidth: copyPwdContent.implicitWidth + 10
                                    implicitHeight: 20
                                    radius: 10
                                    color: copyPwdMa.containsMouse ? Theme.notchSurfaceHover : "transparent"

                                    RowLayout {
                                        id: copyPwdContent
                                        anchors.centerIn: parent
                                        spacing: 2

                                        SymbolicIcon {
                                            source: root.copiedField === "pwd" ? "object-select-symbolic" : "edit-copy-symbolic"
                                            iconSize: Theme.iconSm
                                            iconColor: root.copiedField === "pwd" ? Theme.notchText : (copyPwdMa.containsMouse ? Theme.notchText : Theme.notchTextTertiary)
                                        }

                                        Text {
                                            visible: root.copiedField === "pwd"
                                            text: root.t("تم", "Copied")
                                            font.family: Theme.typography.fontFamily
                                            font.pixelSize: Theme.fontSize(9)
                                            font.weight: Font.Medium
                                            color: Theme.notchText
                                        }
                                    }

                                    MouseArea {
                                        id: copyPwdMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.copyToClipboard("pwd", pwdInput.text)
                                    }
                                }
                            }
                        }
                    }

                    // Save / Feedback Row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Status dot for validation / success
                        StatusDot {
                            readonly property bool isWarning: pwdInput.text.length < 8 && pwdInput.text.length > 0
                            readonly property bool isSuccess: root.hotspotSaveSuccess.length > 0
                            visible: isWarning || isSuccess
                            level: isWarning ? 1 : 0
                            color: isWarning ? Theme.colors.warning : Theme.colors.success
                            Layout.alignment: Qt.AlignVCenter
                        }

                        Text {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            text: {
                                if (root.hotspotSaveSuccess.length > 0) return root.hotspotSaveSuccess;
                                if (pwdInput.text.length < 8) return root.t("كلمة المرور 8 خانات كحد أدنى", "Password must be >= 8 chars");
                                if (saveBtn.canSave) return root.t("اضغط حفظ لتطبيق التغييرات", "Click save to apply changes");
                                return "";
                            }
                            font.family: Theme.typography.fontFamily
                            font.pixelSize: Theme.fontSize(10)
                            color: Theme.notchTextSecondary
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            id: saveBtn
                            readonly property bool canSave: ssidInput.text.trim().length > 0 && pwdInput.text.length >= 8 && (ssidInput.text.trim() !== root.hotspotSsid || pwdInput.text !== root.hotspotPassword)
                            implicitWidth: Math.max(68, saveBtnText.implicitWidth + 20)
                            implicitHeight: Math.max(24, saveBtnText.implicitHeight + 6)
                            radius: height / 2
                            color: canSave ? (saveBtnMa.containsMouse ? Theme.notchSurfaceHover : Theme.inverseSurface) : Theme.capsuleBackground
                            border.color: canSave ? Theme.inverseSurface : Theme.notchBorder
                            border.width: 1
                            opacity: canSave && !root.configureRunning ? 1.0 : 0.4

                            Text {
                                id: saveBtnText
                                anchors.centerIn: parent
                                text: root.configureRunning ? "..." : root.t("حفظ", "Save")
                                font.family: Theme.typography.fontFamily
                                font.pixelSize: Theme.fontSize(10)
                                font.weight: Font.DemiBold
                                color: saveBtn.canSave ? Theme.inverseText : Theme.notchTextTertiary
                            }

                            MouseArea {
                                id: saveBtnMa
                                anchors.fill: parent
                                enabled: saveBtn.canSave && !root.configureRunning
                                cursorShape: saveBtn.canSave ? Qt.PointingHandCursor : Qt.ArrowCursor
                                hoverEnabled: true
                                onClicked: root.saveClicked(ssidInput.text.trim(), pwdInput.text)
                            }
                        }
                    }
                }
            }

            // Connected Devices Section Title Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Layout.topMargin: 2

                Text {
                    text: root.t("الأجهزة المتصلة", "Connected Devices")
                    font.family: Theme.typography.fontFamily
                    font.pixelSize: Theme.fontSize(10)
                    font.weight: Font.DemiBold
                    color: Theme.notchTextSecondary
                }

                Rectangle {
                    implicitWidth: countTxt.implicitWidth + 10
                    implicitHeight: 16
                    radius: 8
                    color: (root.hotspotClients && root.hotspotClients.length > 0) ? Theme.notchSurfaceActive : Theme.capsuleBackground
                    border.color: Theme.notchBorder
                    border.width: 1

                    Text {
                        id: countTxt
                        anchors.centerIn: parent
                        text: I18n.isolate(String(root.hotspotClients ? root.hotspotClients.length : 0))
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(9)
                        font.weight: Font.DemiBold
                        color: (root.hotspotClients && root.hotspotClients.length > 0) ? Theme.notchText : Theme.notchTextTertiary
                    }
                }

                Item { Layout.fillWidth: true }
            }

            // Devices Box
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: (root.hotspotClients && root.hotspotClients.length > 0)
                                ? Math.max(48, clientsCol.implicitHeight + 12)
                                : 74
                radius: Theme.notchRadiusCard
                color: Theme.notchSurfaceElevated
                border.color: Theme.notchBorder
                border.width: 1
                clip: true

                // Client List (when devices are connected)
                ColumnLayout {
                    id: clientsCol
                    visible: root.hotspotClients && root.hotspotClients.length > 0
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 4

                    Repeater {
                        model: root.hotspotClients || []

                        delegate: Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Math.max(34, clientItemRow.implicitHeight + 10)
                            radius: 8
                            color: clientItemMa.containsMouse ? Theme.notchSurfaceHover : "transparent"

                            RowLayout {
                                id: clientItemRow
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                SymbolicIcon {
                                    source: (modelData.hostname && (modelData.hostname.includes("android") || modelData.hostname.includes("iphone") || modelData.hostname.includes("phone"))) ? "phone-symbolic" : "computer-symbolic"
                                    iconSize: Theme.iconMd
                                    iconColor: Theme.notchTextSecondary
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        text: modelData.hostname || modelData.ip || modelData.mac
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(11)
                                        font.weight: Font.DemiBold
                                        color: Theme.notchText
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignLeft
                                    }

                                    Text {
                                        text: I18n.ltr((modelData.ip ? modelData.ip + "  •  " : "") + (modelData.mac || ""))
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(9)
                                        color: Theme.notchTextTertiary
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignLeft
                                    }
                                }

                                // Signal strength pill (if signal is present)
                                Rectangle {
                                    visible: (modelData.signal || "").length > 0
                                    implicitWidth: signalTxt.implicitWidth + 8
                                    implicitHeight: 18
                                    radius: 9
                                    color: Theme.capsuleBackground
                                    border.color: Theme.notchBorder
                                    border.width: 1

                                    Text {
                                        id: signalTxt
                                        anchors.centerIn: parent
                                        text: I18n.ltr(modelData.signal ? (modelData.signal + (modelData.signal.includes("dBm") ? "" : " dBm")) : "")
                                        font.family: Theme.typography.fontFamily
                                        font.pixelSize: Theme.fontSize(8)
                                        color: Theme.notchTextSecondary
                                    }
                                }

                                // Quick copy client IP
                                Rectangle {
                                    visible: (modelData.ip || "").length > 0
                                    width: 22
                                    height: 22
                                    radius: 11
                                    color: copyClientMa.containsMouse ? Theme.notchSurfaceHover : "transparent"

                                    SymbolicIcon {
                                        anchors.centerIn: parent
                                        source: root.copiedField === ("client_" + modelData.ip) ? "object-select-symbolic" : "edit-copy-symbolic"
                                        iconSize: Theme.iconSm
                                        iconColor: root.copiedField === ("client_" + modelData.ip) ? Theme.notchText : Theme.notchTextTertiary
                                    }

                                    MouseArea {
                                        id: copyClientMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.copyToClipboard("client_" + modelData.ip, modelData.ip)
                                    }
                                }
                            }

                            MouseArea {
                                id: clientItemMa
                                anchors.fill: parent
                                hoverEnabled: true
                            }
                        }
                    }
                }

                // Empty State (when 0 devices connected)
                ColumnLayout {
                    visible: !root.hotspotClients || root.hotspotClients.length === 0
                    anchors.centerIn: parent
                    spacing: 4

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.hotspotEnabled
                              ? root.t("في انتظار اتصال الأجهزة...", "Waiting for devices to connect...")
                              : root.t("نقطة الاتصال متوقفة", "Hotspot is turned off")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(10)
                        font.weight: Font.Medium
                        color: Theme.notchTextSecondary
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.hotspotEnabled
                              ? root.t("اتصل بشبكة \"" + root.hotspotSsid + "\" بكلمة المرور أعلاه", "Connect to \"" + root.hotspotSsid + "\" using password above")
                              : root.t("قم بتشغيل نقطة الاتصال للسماح للأجهزة بالاتصال", "Turn on hotspot to allow devices to connect")
                        font.family: Theme.typography.fontFamily
                        font.pixelSize: Theme.fontSize(9)
                        color: Theme.notchTextTertiary
                    }
                }
            }
        }
    }
}

import QtQuick
import "../data" as Dat

// Phase 5I (Keyboard-First P3R Kinetic Edition): Fuuka's Wireless, Bluetooth & Cloudflare WARP Terminal
// - 100% keyboard navigable: Left/Right/Tab switches between Wi-Fi List (left) & Controls/Actions (right),
//   Up/Down (or W/S) moves focus, Enter/Space activates, R rescans, Esc closes!
// - Native WinRT hardware Wi-Fi ON/OFF & Bluetooth ON/OFF + Cloudflare WARP ON/OFF P3R pill switches!
Window {
    id: win

    title: "P3R Kotone — Network & Wireless"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.networkPanelOpen
    property bool allowAutoClose: false

    // Keyboard navigation state:
    // focusPane: 0 = Left Wi-Fi list, 1 = Right Controls & Actions
    // rightIdx: 0=Wi-Fi Radio, 1=Bluetooth Radio, 2=Cloudflare WARP, 3=Reveal PW, 4=Connect/Disconnect, 5=Forget, 6=BT Settings, 7=Win Wi-Fi Settings
    property int focusPane: 0
    property int selectedIdx: 0
    property int rightIdx: 0
    property bool showPassword: false
    property bool enteringPassword: false

    readonly property var netList: NetworkBackend.networks
    readonly property var curNet: (netList && netList.length > selectedIdx) ? netList[selectedIdx] : null
    readonly property var details: NetworkBackend.selectedDetails
    readonly property bool hasSavedPw: Boolean(details.password && details.password !== "")
    readonly property bool canForget: Boolean(curNet && (curNet.saved || curNet.connected))

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color bgDark: isDh ? "#E6061C14" : "#E6200617"
    readonly property color leftPlane: isDh ? "#FA0A2B1F" : "#FA2B0519"
    readonly property color accentPink: isDh ? "#10B981" : "#E5467D"
    readonly property color activeCyan: isDh ? "#4ADE80" : "#5CF2FF"
    readonly property color inkBlack: "#12040B"
    readonly property color labelCream: isDh ? "#D1FAE5" : "#FCE9A8"
    readonly property color warpOrange: "#F38020"

    function nextRightIdx(cur, delta) {
        var idx = cur;
        for (var tries = 0; tries < 8; tries++) {
            idx = (idx + delta + 8) % 8;
            if (idx === 2 && !NetworkBackend.warpAvailable) continue;
            if (idx === 3 && !win.hasSavedPw) continue;
            if (idx === 4 && !win.curNet) continue;
            if (idx === 5 && !win.canForget) continue;
            return idx;
        }
        return 0;
    }

    function activateRightAction() {
        if (rightIdx === 0) {
            Sfx.play("toggle");
            NetworkBackend.toggleWifiRadio();
        } else if (rightIdx === 1) {
            Sfx.play("toggle");
            NetworkBackend.toggleBluetoothRadio();
        } else if (rightIdx === 2) {
            Sfx.play("toggle");
            NetworkBackend.toggleWarp();
        } else if (rightIdx === 3 && win.hasSavedPw) {
            Sfx.play("toggle");
            win.showPassword = !win.showPassword;
        } else if (rightIdx === 4 && win.curNet) {
            if (win.curNet.connected) {
                Sfx.play("cancel");
                NetworkBackend.disconnectWifi();
            } else if (win.curNet.saved || !win.curNet.secured) {
                Sfx.play("confirm_1");
                NetworkBackend.connectWifi(win.curNet.ssid, "");
            } else {
                Sfx.play("toggle");
                win.enteringPassword = true;
                pwInput.forceActiveFocus();
            }
        } else if (rightIdx === 5 && win.canForget) {
            Sfx.play("error");
            NetworkBackend.forgetWifi(win.curNet.ssid);
        } else if (rightIdx === 6) {
            Sfx.play("confirm_1");
            Shell.closeNetworkPanel();
            Shell.closeDialogueHub();
            NetworkBackend.openWindowsSettings("ms-settings:bluetooth");
        } else if (rightIdx === 7) {
            Sfx.play("confirm_1");
            Shell.closeNetworkPanel();
            Shell.closeDialogueHub();
            NetworkBackend.openWindowsSettings("ms-settings:network-wifi");
        }
    }

    onSelectedIdxChanged: {
        showPassword = false;
        enteringPassword = false;
        pwInput.text = "";
        if (win.visible && win.isOpen && curNet) {
            Sfx.play("cursor_menu");
            NetworkBackend.requestDetails(curNet.ssid);
        }
    }

    onRightIdxChanged: {
        if (win.visible && win.isOpen && win.focusPane === 1) {
            Sfx.play("cursor_menu");
        }
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x;
        win.y = geo.y;
        win.width = geo.width;
        win.height = geo.height;

        allowAutoClose = false;
        focusPane = 0;
        selectedIdx = 0;
        rightIdx = 0;
        showPassword = false;
        enteringPassword = false;
        pwInput.text = "";

        panelWrap.slideX = -52;
        panelWrap.opacity = 0.0;

        win.show();
        win.raise();
        Sfx.play("config_open");
        NetworkBackend.requestScan();
        openAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
    }

    onIsOpenChanged: {
        if (isOpen) openNow();
        else {
            allowAutoClose = false;
            closeAnim.restart();
        }
    }

    onActiveChanged: {
        if (!active && isOpen && allowAutoClose) {
            Shell.closeNetworkPanel();
        }
    }

    Timer {
        id: focusTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (win.isOpen) {
                WindowHelper.activateOverlay(win);
                keyScope.forceActiveFocus();
            }
        }
    }

    Timer {
        id: graceTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (win.isOpen) win.allowAutoClose = true;
        }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: panelWrap; property: "slideX"; to: 0; duration: 220; easing.type: Easing.OutExpo }
        NumberAnimation { target: panelWrap; property: "opacity"; to: 1.0; duration: 150; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: panelWrap; property: "slideX"; to: -40; duration: 135; easing.type: Easing.InCubic }
            NumberAnimation { target: panelWrap; property: "opacity"; to: 0.0; duration: 110 }
        }
        ScriptAction {
            script: {
                if (!win.isOpen) {
                    win.hide();
                    win.closedCompletely();
                }
            }
        }
    }

    Item {
        id: panelWrap
        anchors.fill: parent
        opacity: 0.0
        property real slideX: -52
        transform: Translate { x: panelWrap.slideX }

        Rectangle {
            anchors.fill: parent
            color: win.bgDark
        }

        // Dramatic P3R 2-Polarity Diagonal Split (Left Deep Plum vs Right Pure White Canvas)
        Canvas {
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                var bodyH = height - 102;

                ctx.fillStyle = win.leftPlane;
                ctx.beginPath();
                ctx.moveTo(0, 0);
                ctx.lineTo(width * 0.54, 0);
                ctx.lineTo(width * 0.46, bodyH);
                ctx.lineTo(0, bodyH);
                ctx.closePath();
                ctx.fill();

                ctx.fillStyle = win.accentPink;
                ctx.beginPath();
                ctx.moveTo(width * 0.54, 0);
                ctx.lineTo(width * 0.548, 0);
                ctx.lineTo(width * 0.468, bodyH);
                ctx.lineTo(width * 0.46, bodyH);
                ctx.closePath();
                ctx.fill();

                ctx.fillStyle = "#FFFFFF";
                ctx.beginPath();
                ctx.moveTo(width * 0.548, 0);
                ctx.lineTo(width, 0);
                ctx.lineTo(width, bodyH);
                ctx.lineTo(width * 0.468, bodyH);
                ctx.closePath();
                ctx.fill();
            }
        }

        // ── LEFT PANE (focusPane === 0): Available Wi-Fi Networks + Wired LAN & Fuuka Navigator ──
        Item {
            x: 0
            y: 26
            width: Math.round(win.width * 0.48)
            height: win.height - 138

            // Subtle oversized P3R diagonal background watermark so sparse Wi-Fi lists never feel empty
            Text {
                x: -14
                y: parent.height - 320
                text: "LINK"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 196
                font.weight: Font.Black
                font.italic: true
                color: win.accentPink
                opacity: 0.08
                z: 0
            }

            Row {
                x: 40
                y: 8
                spacing: 16

                Text {
                    text: "WI-FI SCAN"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 28
                    font.weight: Font.Black
                    font.italic: true
                    font.letterSpacing: 1.5
                    color: "#FFFFFF"
                    anchors.verticalCenter: parent.verticalCenter
                }

                NetBlade {
                    width: 118; height: 32
                    label: "RESCAN"
                    glyph: "\ue72c"
                    darkSurface: true
                    danger: false
                    focused: false
                    onTriggered: {
                        Sfx.play("toggle");
                        NetworkBackend.requestScan();
                    }
                }
            }

            Text {
                x: 42
                y: 48
                text: !NetworkBackend.wifiOn
                    ? "Wi-Fi radio is OFF"
                    : (NetworkBackend.statusMsg !== ""
                        ? NetworkBackend.statusMsg
                        : (NetworkBackend.connectedSsid !== "" ? ("Connected: " + NetworkBackend.connectedSsid) : "Not connected"))
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 18
                renderType: Text.NativeRendering
                color: win.labelCream
            }

            Flickable {
                id: netFlick
                x: 0
                y: 88
                width: parent.width
                height: Math.max(180, parent.height - 326)
                contentWidth: width
                contentHeight: netCol.implicitHeight + 16
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                // 2-Layer Moving Selection Bar: Fast White Front Bar + Lagging Electric-Cyan Trail Bar!
                Item {
                    id: netBarTrack
                    visible: win.netList.length > 0 && NetworkBackend.wifiOn
                    x: 0; y: 0
                    width: Math.round(win.width * 0.445)
                    height: netCol.implicitHeight + 16
                    opacity: win.focusPane === 0 ? 1.0 : 0.72
                    z: 0

                    readonly property real targetY: win.selectedIdx * 54 + 2
                    property real frontY: targetY
                    Behavior on frontY { NumberAnimation { duration: Dat.Motion.ms(95); easing.type: Easing.OutQuint } }
                    property real lagY: targetY
                    Behavior on lagY { NumberAnimation { duration: Dat.Motion.ms(225); easing.type: Easing.OutCubic } }

                    Rectangle {
                        readonly property real topE: Math.min(netBarTrack.frontY, netBarTrack.lagY) - 5
                        readonly property real botE: Math.max(netBarTrack.frontY + 50, netBarTrack.lagY + 50)
                        x: 0
                        y: Math.round(topE)
                        width: parent.width
                        height: Math.max(50, Math.round(botE - topE))
                        color: win.focusPane === 0 ? win.activeCyan : win.accentPink
                    }

                    Rectangle {
                        x: 0
                        y: Math.round(netBarTrack.frontY)
                        width: parent.width
                        height: 50
                        color: "#FFFFFF"
                    }
                }

                Column {
                    id: netCol
                    width: parent.width
                    spacing: 4
                    z: 1
                    visible: NetworkBackend.wifiOn

                    Repeater {
                        model: win.netList
                        delegate: Item {
                            id: netRow
                            required property var modelData
                            required property int index
                            width: netCol.width
                            height: 50
                            property bool isSel: win.selectedIdx === index

                            Row {
                                x: 38
                                width: Math.round(win.width * 0.395)
                                height: parent.height
                                spacing: 12

                                Text {
                                    text: "\ue701"
                                    font.family: Dat.Colors.fontIcons
                                    font.pixelSize: 18
                                    color: netRow.isSel ? win.accentPink : win.activeCyan
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    width: parent.width - 148
                                    text: netRow.modelData.ssid
                                    font.family: Dat.Colors.fontDialogue
                                    font.pixelSize: 21
                                    font.weight: netRow.isSel ? Font.DemiBold : Font.Normal
                                    renderType: Text.NativeRendering
                                    elide: Text.ElideRight
                                    color: netRow.isSel ? win.inkBlack : "#FFFFFF"
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    width: 112
                                    horizontalAlignment: Text.AlignRight
                                    text: netRow.modelData.connected
                                        ? "ACTIVE"
                                        : (netRow.modelData.signal + "%" + (netRow.modelData.saved ? " · SAVED" : ""))
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 12
                                    font.weight: Font.Black
                                    font.italic: true
                                    color: netRow.modelData.connected
                                        ? win.accentPink
                                        : (netRow.isSel ? win.inkBlack : win.labelCream)
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: {
                                    win.focusPane = 0;
                                    win.selectedIdx = netRow.index;
                                }
                                onClicked: {
                                    win.focusPane = 1;
                                    win.selectedIdx = netRow.index;
                                    win.rightIdx = 4;
                                    NetworkBackend.requestDetails(netRow.modelData.ssid);
                                }
                            }
                        }
                    }
                }
            }

            // ── BOTTOM-LEFT: Wired LAN / Ethernet Telemetry + Fuuka Navigator Readout ──
            Item {
                id: leftBottomDock
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.bottomMargin: -8
                height: 226
                z: 3

                // Wired LAN / Ethernet P3R Strip
                Item {
                    x: 36
                    y: 4
                    width: Math.round(win.width * 0.395)
                    height: 54

                    // Hard skewed shadow
                    Rectangle {
                        x: -5; y: 5
                        width: parent.width; height: parent.height
                        color: NetworkBackend.lanConnected ? win.activeCyan : win.accentPink
                        opacity: NetworkBackend.lanConnected ? 0.95 : 0.45
                        transform: Matrix4x4 {
                            matrix: Qt.matrix4x4(1, -0.14, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                        }
                    }

                    // Matte dark/white sharp parallelogram
                    Rectangle {
                        anchors.fill: parent
                        color: NetworkBackend.lanConnected ? "#FFFFFF" : "#18040E"
                        border.color: NetworkBackend.lanConnected ? win.activeCyan : win.accentPink
                        border.width: NetworkBackend.lanConnected ? 2 : 1
                        transform: Matrix4x4 {
                            matrix: Qt.matrix4x4(1, -0.14, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                        }
                    }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 18
                        spacing: 12

                        Text {
                            text: "\ue839"
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 20
                            color: NetworkBackend.lanConnected ? win.accentPink : win.activeCyan
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                text: "WIRED LAN · " + NetworkBackend.lanName.toUpperCase()
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 11
                                font.weight: Font.Black
                                font.italic: true
                                font.letterSpacing: 1.0
                                color: NetworkBackend.lanConnected ? win.accentPink : win.labelCream
                            }

                            Text {
                                text: NetworkBackend.lanSummary
                                font.family: Dat.Colors.fontDialogue
                                font.pixelSize: 17
                                font.weight: Font.DemiBold
                                renderType: Text.NativeRendering
                                color: NetworkBackend.lanConnected ? win.inkBlack : "#FFFFFF"
                            }
                        }
                    }
                }

                // Fuuka SEES Navigator Portrait peeking from bottom-left + live tactical status
                Item {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 162
                    clip: true

                    Image {
                        x: 12
                        y: 4
                        width: 178
                        height: 178
                        source: Qt.resolvedUrl("../../assets/dialogue/" + (win.isDh ? "fuuka_e1_dh.png" : "fuuka_e1_pink.png"))
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        mipmap: true
                    }

                    // Skewed Fuuka Comms Readout beside her bustup
                    Column {
                        x: 184
                        y: 36
                        width: Math.round(win.width * 0.28)
                        spacing: 8

                        Item {
                            width: 178; height: 24
                            Rectangle {
                                anchors.fill: parent
                                color: win.accentPink
                                transform: Matrix4x4 {
                                    matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                text: "FUUKA · NAVIGATOR"
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 11
                                font.weight: Font.Black
                                font.italic: true
                                font.letterSpacing: 1.2
                                color: "#FFFFFF"
                            }
                        }

                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: NetworkBackend.lanConnected
                                ? "Wired Ethernet link is live! Signal interference is zero."
                                : (NetworkBackend.warpConnected
                                    ? "Cloudflare WARP tunnel is active and encrypted."
                                    : (!NetworkBackend.wifiOn
                                        ? "Wi-Fi radio is powered off. Flip it back on anytime!"
                                        : (NetworkBackend.connectedSsid !== ""
                                            ? ("Signal's holding steady on " + NetworkBackend.connectedSsid + " (" + NetworkBackend.signalPct + "%).")
                                            : "No active wireless link detected. Pick a network to connect!")))
                            font.family: Dat.Colors.fontDialogue
                            font.pixelSize: 18
                            renderType: Text.NativeRendering
                            color: "#FFFFFF"
                        }
                    }
                }
            }
        }

        // ── RIGHT PANE (focusPane === 1): Hardware Radio Toggles + Details + Actions ──
        Column {
            x: Math.round(win.width * 0.548)
            y: 26
            width: Math.round(win.width * 0.41)
            spacing: 14

            // A) 3 Hardware & Tunnel ON/OFF P3R Switch Bars (Wi-Fi, Bluetooth, Cloudflare WARP)
            Column {
                width: parent.width
                spacing: 8

                RadioToggleBar {
                    width: parent.width
                    title: "WI-FI RADIO"
                    sub: NetworkBackend.wifiOn ? "Enabled" : "Disabled"
                    glyph: "\ue701"
                    isOn: NetworkBackend.wifiOn
                    accentCol: win.accentPink
                    focused: win.focusPane === 1 && win.rightIdx === 0
                    onHovered: { win.focusPane = 1; win.rightIdx = 0; }
                    onToggled: {
                        Sfx.play("toggle");
                        NetworkBackend.toggleWifiRadio();
                    }
                }

                RadioToggleBar {
                    width: parent.width
                    title: "BLUETOOTH"
                    sub: NetworkBackend.bluetoothOn ? "Enabled" : "Disabled"
                    glyph: "\ue702"
                    isOn: NetworkBackend.bluetoothOn
                    accentCol: "#38BDF8"
                    focused: win.focusPane === 1 && win.rightIdx === 1
                    onHovered: { win.focusPane = 1; win.rightIdx = 1; }
                    onToggled: {
                        Sfx.play("toggle");
                        NetworkBackend.toggleBluetoothRadio();
                    }
                }

                RadioToggleBar {
                    visible: NetworkBackend.warpAvailable
                    width: parent.width
                    title: "CLOUDFLARE WARP"
                    sub: NetworkBackend.warpStatus
                    glyph: "\ue705"
                    isOn: NetworkBackend.warpConnected
                    accentCol: win.warpOrange
                    focused: win.focusPane === 1 && win.rightIdx === 2
                    onHovered: { win.focusPane = 1; win.rightIdx = 2; }
                    onToggled: {
                        Sfx.play("toggle");
                        NetworkBackend.toggleWarp();
                    }
                }
            }

            // B) Selected Wi-Fi Details Inspector
            Column {
                width: parent.width
                spacing: 8
                visible: win.curNet !== null && NetworkBackend.wifiOn

                Rectangle {
                    width: parent.width
                    height: 34
                    color: win.inkBlack
                    transform: Matrix4x4 {
                        matrix: Qt.matrix4x4(1, -0.10, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                    }

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: win.curNet ? win.curNet.ssid : ""
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 16
                        font.weight: Font.Black
                        font.italic: true
                        color: "#FFFFFF"
                    }
                }

                DetailRow { width: parent.width; k: "SIGNAL";   v: ((win.details.signal || (win.curNet ? win.curNet.signal : 0)) + "%") }
                DetailRow { width: parent.width; k: "IP ADDR";  v: win.details.ip || "—" }
                DetailRow { width: parent.width; k: "RADIO";    v: win.details.radio || "—" }
                DetailRow { width: parent.width; k: "SECURITY"; v: win.details.auth || (win.curNet ? win.curNet.auth : "—") }

                // Saved Password Row with Keyboard-Focusable Reveal Toggle (rightIdx === 3)
                Item {
                    width: parent.width
                    height: 30
                    visible: win.hasSavedPw

                    Text {
                        x: 0; width: 108; anchors.verticalCenter: parent.verticalCenter
                        text: "PASSWORD"
                        font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Black; font.letterSpacing: 1.0
                        color: win.accentPink
                    }

                    Text {
                        x: 114; width: parent.width - 204; anchors.verticalCenter: parent.verticalCenter
                        text: win.showPassword ? (win.details.password || "") : "••••••••••••"
                        font.family: Dat.Colors.fontDialogue; font.pixelSize: 18; font.weight: Font.DemiBold
                        renderType: Text.NativeRendering
                        elide: Text.ElideRight
                        color: win.inkBlack
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 82; height: 26
                        color: (win.focusPane === 1 && win.rightIdx === 3) || revMa.containsMouse ? win.accentPink : win.inkBlack
                        border.color: (win.focusPane === 1 && win.rightIdx === 3) ? win.activeCyan : "transparent"
                        border.width: 2
                        transform: Matrix4x4 {
                            matrix: Qt.matrix4x4(1, -0.18, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                        }
                        Text {
                            anchors.centerIn: parent
                            text: win.showPassword ? "HIDE" : "REVEAL"
                            font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; font.italic: true
                            color: "#FFFFFF"
                        }
                        MouseArea {
                            id: revMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: { win.focusPane = 1; win.rightIdx = 3; }
                            onClicked: {
                                Sfx.play("toggle");
                                win.showPassword = !win.showPassword;
                            }
                        }
                    }
                }

                // Inline Password Input Box (unsaved secured Wi-Fi)
                Rectangle {
                    visible: win.enteringPassword
                    width: parent.width
                    height: 38
                    color: "#1412040B"
                    border.color: win.accentPink
                    border.width: 2

                    TextInput {
                        id: pwInput
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 96
                        verticalAlignment: Text.AlignVCenter
                        echoMode: TextInput.Password
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 17
                        color: win.inkBlack
                        selectionColor: win.accentPink

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Enter Wi-Fi password..."
                            font: pwInput.font
                            color: "#8812040B"
                            visible: pwInput.text === ""
                        }

                        Keys.onReturnPressed: {
                            if (win.curNet && pwInput.text.length >= 8) {
                                Sfx.play("confirm_1");
                                win.enteringPassword = false;
                                NetworkBackend.connectWifi(win.curNet.ssid, pwInput.text);
                                pwInput.text = "";
                                keyScope.forceActiveFocus();
                            } else {
                                Sfx.play("error");
                            }
                        }
                        Keys.onEscapePressed: {
                            Sfx.play("cancel");
                            win.enteringPassword = false;
                            pwInput.text = "";
                            keyScope.forceActiveFocus();
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 88
                        color: joinMa.containsMouse ? win.accentPink : win.inkBlack

                        Text {
                            anchors.centerIn: parent
                            text: "JOIN"
                            font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Black; font.italic: true
                            color: "#FFFFFF"
                        }
                        MouseArea {
                            id: joinMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (win.curNet && pwInput.text.length >= 8) {
                                    Sfx.play("confirm_1");
                                    win.enteringPassword = false;
                                    NetworkBackend.connectWifi(win.curNet.ssid, pwInput.text);
                                    pwInput.text = "";
                                    keyScope.forceActiveFocus();
                                } else {
                                    Sfx.play("error");
                                }
                            }
                        }
                    }
                }

                // Action Blades: CONNECT / DISCONNECT (rightIdx === 4) + FORGET (rightIdx === 5)
                Row {
                    width: parent.width
                    spacing: 14

                    NetBlade {
                        width: (parent.width - 14) * 0.54
                        height: 38
                        label: (win.curNet && win.curNet.connected) ? "DISCONNECT" : "CONNECT"
                        glyph: "\ue701"
                        darkSurface: false
                        danger: Boolean(win.curNet && win.curNet.connected)
                        focused: win.focusPane === 1 && win.rightIdx === 4
                        onHovered: { win.focusPane = 1; win.rightIdx = 4; }
                        onTriggered: { win.rightIdx = 4; win.activateRightAction(); }
                    }

                    NetBlade {
                        visible: win.canForget
                        width: (parent.width - 14) * 0.46
                        height: 38
                        label: "FORGET"
                        glyph: "\ue74d"
                        darkSurface: false
                        danger: true
                        focused: win.focusPane === 1 && win.rightIdx === 5
                        onHovered: { win.focusPane = 1; win.rightIdx = 5; }
                        onTriggered: { win.rightIdx = 5; win.activateRightAction(); }
                    }
                }
            }
        }

        // Pure-White Bottom Footer Band + Keyboard-Focusable Settings Blades (rightIdx 6 & 7)
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 102
            color: "#FFFFFF"
            clip: true

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 2
                color: win.inkBlack
            }

            Text {
                x: -10
                y: -24
                text: "NETWORK"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 122
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: -4
                color: "#DBD8DF"
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 36
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14

                NetBlade {
                    width: 162; height: 38
                    label: "BT SETTINGS"
                    glyph: "\ue702"
                    darkSurface: false
                    danger: false
                    focused: win.focusPane === 1 && win.rightIdx === 6
                    onHovered: { win.focusPane = 1; win.rightIdx = 6; }
                    onTriggered: { win.rightIdx = 6; win.activateRightAction(); }
                }

                NetBlade {
                    width: 174; height: 38
                    label: "WIN SETTINGS"
                    glyph: "\ue713"
                    darkSurface: false
                    danger: false
                    focused: win.focusPane === 1 && win.rightIdx === 7
                    onHovered: { win.focusPane = 1; win.rightIdx = 7; }
                    onTriggered: { win.rightIdx = 7; win.activateRightAction(); }
                }
            }
        }
    }

    component RadioToggleBar: Item {
        id: rtb
        required property string title
        required property string sub
        required property string glyph
        required property bool isOn
        required property color accentCol
        required property bool focused
        signal toggled()
        signal hovered()

        height: 48

        Rectangle {
            x: -5; y: 4
            width: parent.width; height: parent.height
            color: rtb.focused ? win.activeCyan : (rtb.isOn ? rtb.accentCol : win.inkBlack)
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.10, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
        }

        Rectangle {
            anchors.fill: parent
            color: win.inkBlack
            border.color: rtb.focused ? win.activeCyan : "transparent"
            border.width: rtb.focused ? 2 : 0
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.10, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 12

            Text {
                text: rtb.glyph
                font.family: Dat.Colors.fontIcons
                font.pixelSize: 16
                color: rtb.accentCol
                anchors.verticalCenter: parent.verticalCenter
            }

            Column {
                width: parent.width - 170
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                Text {
                    text: rtb.title
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 14
                    font.weight: Font.Black
                    font.italic: true
                    font.letterSpacing: 0.9
                    color: "#FFFFFF"
                }

                Text {
                    text: rtb.sub
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 14
                    renderType: Text.NativeRendering
                    color: rtb.isOn ? "#4ADE80" : "#B8A6B0"
                }
            }

            Rectangle {
                width: 122; height: 30; radius: 15
                color: "#291220"
                anchors.verticalCenter: parent.verticalCenter
                antialiasing: true

                Rectangle {
                    x: rtb.isOn ? 2 : (parent.width * 0.5)
                    y: 2
                    width: parent.width * 0.5 - 2
                    height: parent.height - 4
                    radius: 13
                    color: rtb.isOn ? rtb.accentCol : "#FFFFFF"
                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutExpo } }
                }

                Text {
                    x: 0; width: parent.width * 0.5; height: parent.height
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: "ON"
                    font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Black; font.italic: true
                    color: rtb.isOn ? "#FFFFFF" : "#9E8490"
                }
                Text {
                    x: parent.width * 0.5; width: parent.width * 0.5; height: parent.height
                    horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                    text: "OFF"
                    font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Black; font.italic: true
                    color: !rtb.isOn ? win.inkBlack : "#9E8490"
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: rtb.hovered()
            onClicked: rtb.toggled()
        }
    }

    component DetailRow: Item {
        required property string k
        required property string v
        height: 26

        Text {
            x: 0; width: 108; anchors.verticalCenter: parent.verticalCenter
            text: parent.k
            font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Black; font.letterSpacing: 1.0
            color: win.accentPink
        }
        Text {
            x: 114; width: parent.width - 114; anchors.verticalCenter: parent.verticalCenter
            text: parent.v
            font.family: Dat.Colors.fontDialogue; font.pixelSize: 17; font.weight: Font.DemiBold
            renderType: Text.NativeRendering
            elide: Text.ElideRight
            color: win.inkBlack
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: "#1812040B"
        }
    }

    component NetBlade: Item {
        id: nb
        required property string label
        required property string glyph
        required property bool darkSurface
        required property bool danger
        required property bool focused
        signal triggered()
        signal hovered()

        property real hoverShift: (nbMa.containsMouse || nb.focused) ? 5 : 0
        Behavior on hoverShift { NumberAnimation { duration: 120; easing.type: Easing.OutExpo } }

        Item {
            x: nb.hoverShift
            width: parent.width
            height: parent.height

            Rectangle {
                x: -4; y: 4
                width: parent.width; height: parent.height - 2
                color: nb.focused ? win.activeCyan : (nb.danger ? "#FF6B8B" : win.accentPink)
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                }
            }

            Rectangle {
                width: parent.width; height: parent.height - 2
                color: (nbMa.containsMouse || nb.focused)
                    ? (nb.danger ? "#E11D48" : win.accentPink)
                    : (nb.danger ? "#9F1239" : (nb.darkSurface ? "#FFFFFF" : win.inkBlack))
                border.color: nb.focused ? win.activeCyan : "transparent"
                border.width: nb.focused ? 2 : 0
                Behavior on color { ColorAnimation { duration: 90 } }
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                }
            }

            Row {
                anchors.centerIn: parent
                spacing: 8

                Text {
                    text: nb.glyph
                    font.family: Dat.Colors.fontIcons
                    font.pixelSize: 13
                    color: (nb.darkSurface && !nbMa.containsMouse && !nb.focused) ? win.inkBlack : "#FFFFFF"
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: nb.label
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 12
                    font.weight: Font.Black
                    font.italic: true
                    font.letterSpacing: 1.0
                    color: (nb.darkSurface && !nbMa.containsMouse && !nb.focused) ? win.inkBlack : "#FFFFFF"
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: nbMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: nb.hovered()
                onClicked: nb.triggered()
            }
        }
    }

    // 100% Pure Keyboard Navigation (Left/Right/Tab switch panes, Up/Down move, Enter/Space activate, R rescan, Esc close)
    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        z: 30

        Keys.onPressed: event => {
            if (pwInput.activeFocus) return;
            var n = win.netList.length;

            if (event.key === Qt.Key_Escape) {
                Sfx.play("cancel");
                Shell.closeNetworkPanel();
                event.accepted = true;
            } else if (event.key === Qt.Key_R) {
                Sfx.play("toggle");
                NetworkBackend.requestScan();
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right || event.key === Qt.Key_D) {
                if (win.focusPane === 0) {
                    win.focusPane = 1;
                    Sfx.play("cursor_menu");
                } else if (win.rightIdx <= 2) {
                    // Right arrow directly flips active radio toggle!
                    win.activateRightAction();
                } else {
                    win.focusPane = 0;
                    Sfx.play("cursor_menu");
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
                if (win.focusPane === 1) {
                    if (win.rightIdx <= 2) {
                        win.activateRightAction();
                    } else {
                        win.focusPane = 0;
                        Sfx.play("cursor_menu");
                    }
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                if (win.focusPane === 0) {
                    if (n > 0) win.selectedIdx = (win.selectedIdx + 1) % n;
                } else {
                    win.rightIdx = win.nextRightIdx(win.rightIdx, 1);
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
                if (win.focusPane === 0) {
                    if (n > 0) win.selectedIdx = (win.selectedIdx - 1 + n) % n;
                } else {
                    win.rightIdx = win.nextRightIdx(win.rightIdx, -1);
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                if (win.focusPane === 0) {
                    // Jump straight to Connect/Disconnect blade for the selected network!
                    win.focusPane = 1;
                    win.rightIdx = win.curNet ? 4 : 0;
                    Sfx.play("cursor_menu");
                } else {
                    win.activateRightAction();
                }
                event.accepted = true;
            }
        }
    }
}

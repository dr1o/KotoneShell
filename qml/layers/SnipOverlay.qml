import QtQuick
import QtQuick.Shapes
import "../data" as Dat
import "../widgets" as Wid

// Native P3R Kotone Snip Overlay + Fuuka Oracle Scan HUD (Tier 2 On-Demand, 0 MB idle RAM)
// - Freezes the active screen in <15ms with zero disk I/O
// - Drag to select a razor-sharp Kotone Pink / Dark Hour Emerald frame with live W x H badge
// - Release mouse -> instant copy to clipboard + auto-save PNG to Pictures\Screenshots!
// - Press F / Enter for instant Full-Screen snip, O to arm Fuuka Oracle Scan, Esc / Right-Click to cancel.
Window {
    id: win

    title: "P3R Kotone — Snip"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.snipOpen
    property bool dragging: false
    property real startX: 0
    property real startY: 0
    property real curX: 0
    property real curY: 0
    property real mouseXPos: -1
    property real mouseYPos: -1

    // Fuuka Oracle Scan state
    property bool oracleArmed: false
    property bool oracleOpen: false
    property bool hasRegionSelection: false
    property bool hasScannedThisSession: false
    property string capturedB64: ""
    property int focusedModeIdx: 0
    property int activeModeIdx: -1
    property bool copiedFeedback: false
    property int busyElapsedDs: 0
    readonly property string elapsedLabel: (busyElapsedDs / 10.0).toFixed(1) + "s"
    readonly property string animDots: [".", "..", "..."][Math.floor(busyElapsedDs / 4) % 3]
    readonly property bool isLocalLoadingModel: !isCloudProvider && FuukaBrain.busy && !FuukaBrain.serverRunning
    readonly property string busyPhaseShort: isLocalLoadingModel
        ? ("LOADING QWEN " + elapsedLabel)
        : ((isCloudProvider ? "NANOGPT " : "QWEN ") + "GENERATING " + elapsedLabel)

    readonly property var oracleModes: [
        { key: "1", id: "decode",    label: "DECODE ERROR" },
        { key: "2", id: "ocr",       label: "OCR TEXT" },
        { key: "3", id: "translate", label: "TRANSLATE" },
        { key: "4", id: "summarize", label: "SUMMARIZE" }
    ]

    readonly property real selX: Math.min(startX, curX)
    readonly property real selY: Math.min(startY, curY)
    readonly property real selW: Math.abs(curX - startX)
    readonly property real selH: Math.abs(curY - startY)

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color accentPink: isDh ? "#10B981" : "#FF4D88"
    readonly property color activeCyan: isDh ? "#4ADE80" : "#5CF2FF"
    readonly property color inkBlack: "#11040B"
    readonly property color guideColor: oracleArmed ? activeCyan : accentPink
    readonly property color cornerColor: oracleArmed ? accentPink : activeCyan
    readonly property bool isCloudProvider: FuukaBrain.provider === "nanogpt"
    readonly property string providerLabel: isCloudProvider ? "CLOUD: NANOGPT" : "LOCAL: QWEN 3.5"

    signal closedCompletely()

    function resetOracleState() {
        oracleArmed = false;
        oracleOpen = false;
        hasRegionSelection = false;
        hasScannedThisSession = false;
        capturedB64 = "";
        focusedModeIdx = 0;
        activeModeIdx = -1;
        copiedFeedback = false;
        busyElapsedDs = 0;
        copiedTimer.stop();
        busyClockTimer.stop();
    }

    function openNow() {
        win.x = SnipBackend.screenX;
        win.y = SnipBackend.screenY;
        win.width = SnipBackend.screenW;
        win.height = SnipBackend.screenH;

        dragging = false;
        startX = 0; startY = 0; curX = 0; curY = 0;
        shutterFlash.opacity = 0.0;
        resetOracleState();
        maskCanvas.requestPaint();

        win.show();
        win.raise();
        WindowHelper.activateOverlay(win);
        keyScope.forceActiveFocus();
        focusTimer.restart();
        focusRetryTimer.restart();
    }

    function finishAndClose() {
        win.hide();
        Shell.closeSnip();
        win.closedCompletely();
    }

    function cancelAndClose() {
        Sfx.play("cancel");
        FuukaBrain.cancel();
        resetOracleState();
        SnipBackend.releaseBuffer();
        win.finishAndClose();
    }

    function toggleOracleProvider() {
        FuukaBrain.toggleProvider();
        Sfx.play("cursor_menu");
    }

    function triggerOracleMode(idx) {
        if (idx < 0 || idx >= oracleModes.length) return;
        if (win.capturedB64 === "") return;
        focusedModeIdx = idx;
        activeModeIdx = idx;
        hasScannedThisSession = true;
        copiedFeedback = false;
        busyElapsedDs = 0;
        copiedTimer.stop();
        busyClockTimer.restart();
        Sfx.play("confirm_2");
        FuukaBrain.scanImage(win.capturedB64, oracleModes[idx].id);
        keyScope.forceActiveFocus();
        focusTimer.restart();
    }

    function startFullScreenOracleScan(idx) {
        var b64 = SnipBackend.captureFullScreenBase64();
        if (!b64 || b64 === "") return;
        capturedB64 = b64;
        hasRegionSelection = false;
        dragging = false;
        oracleOpen = true;
        triggerOracleMode(idx);
    }

    function resnipForOracle() {
        FuukaBrain.cancel();
        oracleOpen = false;
        oracleArmed = true;
        hasRegionSelection = false;
        hasScannedThisSession = false;
        capturedB64 = "";
        activeModeIdx = -1;
        focusedModeIdx = 0;
        copiedFeedback = false;
        copiedTimer.stop();
        dragging = false;
        startX = 0; startY = 0; curX = 0; curY = 0;
        maskCanvas.requestPaint();
        Sfx.play("cursor_menu");
        keyScope.forceActiveFocus();
    }

    function copyOracleResult() {
        if (!hasScannedThisSession || FuukaBrain.lastResult === "") return;
        FuukaBrain.copyLastResult();
        Sfx.play("confirm_1");
        copiedFeedback = true;
        copiedTimer.restart();
    }

    function handleKey(event) {
        if (event.key === Qt.Key_Escape) {
            win.cancelAndClose();
            event.accepted = true;
            return;
        }

        // Oracle HUD open: full keyboard navigation
        if (win.oracleOpen) {
            if (event.key === Qt.Key_1) {
                win.triggerOracleMode(0);
                event.accepted = true;
            } else if (event.key === Qt.Key_2) {
                win.triggerOracleMode(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_3) {
                win.triggerOracleMode(2);
                event.accepted = true;
            } else if (event.key === Qt.Key_4) {
                win.triggerOracleMode(3);
                event.accepted = true;
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
                win.focusedModeIdx = (win.focusedModeIdx + 3) % 4;
                Sfx.play("cursor_menu");
                event.accepted = true;
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_D) {
                win.focusedModeIdx = (win.focusedModeIdx + 1) % 4;
                Sfx.play("cursor_menu");
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                win.triggerOracleMode(win.focusedModeIdx);
                event.accepted = true;
            } else if (event.key === Qt.Key_G) {
                win.toggleOracleProvider();
                event.accepted = true;
            } else if (event.key === Qt.Key_C && !(event.modifiers & Qt.ControlModifier)) {
                win.copyOracleResult();
                event.accepted = true;
            } else if (event.key === Qt.Key_R) {
                win.resnipForOracle();
                event.accepted = true;
            }
            return;
        }

        // Pre-HUD keys (Normal Snip or Oracle Armed)
        if (event.key === Qt.Key_O && !win.dragging) {
            win.oracleArmed = !win.oracleArmed;
            Sfx.play("confirm_1");
            event.accepted = true;
            return;
        }

        if (win.oracleArmed) {
            if (event.key === Qt.Key_G) {
                win.toggleOracleProvider();
                event.accepted = true;
            } else if (!win.dragging && event.key === Qt.Key_1) {
                win.startFullScreenOracleScan(0);
                event.accepted = true;
            } else if (!win.dragging && event.key === Qt.Key_2) {
                win.startFullScreenOracleScan(1);
                event.accepted = true;
            } else if (!win.dragging && event.key === Qt.Key_3) {
                win.startFullScreenOracleScan(2);
                event.accepted = true;
            } else if (!win.dragging && event.key === Qt.Key_4) {
                win.startFullScreenOracleScan(3);
                event.accepted = true;
            }
            return;
        }

        // Normal Snip instant full-screen
        if (event.key === Qt.Key_F || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            Sfx.play("confirm_2");
            commitFlashAnim.fullScreen = true;
            commitFlashAnim.restart();
            event.accepted = true;
        }
    }

    Timer {
        id: copiedTimer
        interval: 1500
        repeat: false
        onTriggered: win.copiedFeedback = false
    }

    Timer {
        id: busyClockTimer
        interval: 100
        repeat: true
        running: win.visible && win.oracleOpen && FuukaBrain.busy
        onTriggered: win.busyElapsedDs += 1
    }

    Timer {
        id: focusTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (win.visible && win.isOpen) {
                WindowHelper.activateOverlay(win);
                keyScope.forceActiveFocus();
            }
        }
    }

    Timer {
        id: focusRetryTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (win.visible && win.isOpen && !win.active) {
                WindowHelper.activateOverlay(win);
                keyScope.forceActiveFocus();
            }
        }
    }

    // Window-scoped Escape shortcut so Esc ALWAYS cancels/closes even before or after focus changes!
    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: win.visible
        onActivated: win.cancelAndClose()
    }

    Connections {
        target: FuukaBrain
        function onScanFinished(result) {
            if (win.oracleOpen) {
                resultFlick.contentY = 0;
                Sfx.play("confirm_1");
            }
        }
        function onScanFailed(error) {
            if (win.oracleOpen) {
                Sfx.play("cancel");
            }
        }
    }

    onIsOpenChanged: {
        if (isOpen) openNow();
        else if (win.visible) {
            FuukaBrain.cancel();
            resetOracleState();
            SnipBackend.releaseBuffer();
            win.hide();
            win.closedCompletely();
        }
    }

    // 1. Frozen Screen Snapshot
    Image {
        anchors.fill: parent
        source: SnipBackend.captureSeq > 0 ? ("image://snip/frame?" + SnipBackend.captureSeq) : ""
        cache: false
        smooth: false
        fillMode: Image.Stretch
    }

    // 2. Dimmed Mask Around Selection (selected region shines at 100% brightness!)
    Canvas {
        id: maskCanvas
        anchors.fill: parent
        property real rx: win.selX
        property real ry: win.selY
        property real rw: win.selW
        property real rh: win.selH
        property bool showSelection: win.dragging || (win.oracleOpen && win.hasRegionSelection)
        onRxChanged: requestPaint()
        onRyChanged: requestPaint()
        onRwChanged: requestPaint()
        onRhChanged: requestPaint()
        onShowSelectionChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.fillStyle = "rgba(17, 4, 11, 0.46)";
            ctx.fillRect(0, 0, width, height);
            if (showSelection && rw > 2 && rh > 2) {
                ctx.clearRect(rx, ry, rw, rh);
            }
        }
    }

    // 3. Razor Crosshair Guides (before dragging, hidden when Oracle HUD is open)
    Rectangle {
        visible: !win.dragging && !win.oracleOpen && win.mouseXPos >= 0
        x: win.mouseXPos
        y: 0
        width: 1
        height: parent.height
        color: win.guideColor
        opacity: 0.7
    }
    Rectangle {
        visible: !win.dragging && !win.oracleOpen && win.mouseYPos >= 0
        x: 0
        y: win.mouseYPos
        width: parent.width
        height: 1
        color: win.guideColor
        opacity: 0.7
    }

    // 4. Sharp Zero-Radius P3R Selection Frame + Corner L-Brackets + Live W x H Badge
    Item {
        visible: (win.dragging || (win.oracleOpen && win.hasRegionSelection)) && win.selW > 2 && win.selH > 2
        x: win.selX
        y: win.selY
        width: win.selW
        height: win.selH

        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.color: win.guideColor
            border.width: 2
        }

        // 4 High-Contrast Corner Accents
        Rectangle { x: -2; y: -2; width: 14; height: 3; color: win.cornerColor }
        Rectangle { x: -2; y: -2; width: 3; height: 14; color: win.cornerColor }
        Rectangle { x: parent.width - 12; y: -2; width: 14; height: 3; color: win.cornerColor }
        Rectangle { x: parent.width - 1; y: -2; width: 3; height: 14; color: win.cornerColor }
        Rectangle { x: -2; y: parent.height - 1; width: 14; height: 3; color: win.cornerColor }
        Rectangle { x: -2; y: parent.height - 12; width: 3; height: 14; color: win.cornerColor }
        Rectangle { x: parent.width - 12; y: parent.height - 1; width: 14; height: 3; color: win.cornerColor }
        Rectangle { x: parent.width - 1; y: parent.height - 12; width: 3; height: 14; color: win.cornerColor }

        // Live Skewed W x H Pixel Dimension Badge
        Item {
            x: 0
            y: win.selY > 34 ? -30 : (parent.height + 6)
            width: Math.max(96, dimTxt.implicitWidth + 24)
            height: 24

            Rectangle {
                anchors.fill: parent
                color: win.inkBlack
                border.color: win.guideColor
                border.width: 1.5
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }

            Text {
                id: dimTxt
                anchors.centerIn: parent
                text: Math.round(win.selW) + " × " + Math.round(win.selH)
                font.family: Dat.Colors.fontUI
                font.pixelSize: 12
                font.weight: Font.Black
                font.italic: true
                color: "#FFFFFF"
            }
        }
    }

    // 5. Sleek Skewed Top-Center Prompt Pill
    Item {
        visible: !win.dragging && !win.oracleOpen
        anchors.horizontalCenter: parent.horizontalCenter
        y: 18
        width: Math.max(460, promptRow.implicitWidth + 46)
        height: 36

        Rectangle {
            x: -4; y: 4
            width: parent.width; height: parent.height
            color: win.guideColor
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }
        Rectangle {
            anchors.fill: parent
            color: win.inkBlack
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }
        Row {
            id: promptRow
            anchors.centerIn: parent
            spacing: 12

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: win.oracleArmed
                      ? "ORACLE SCAN ARMED · DRAG REGION OR [1-4] FULL SCREEN · [G] PROVIDER · [O] NORMAL · [ESC] CANCEL"
                      : "DRAG TO SNIP   ·   [F] FULL SCREEN   ·   [O] ORACLE   ·   [ESC] CANCEL"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 12
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: 0.7
                color: "#FFFFFF"
            }

            // Compact Provider Badge (shown when Oracle Mode is armed)
            Item {
                visible: win.oracleArmed
                anchors.verticalCenter: parent.verticalCenter
                width: armedProviderTxt.implicitWidth + 18
                height: 22

                Rectangle {
                    anchors.fill: parent
                    color: win.isCloudProvider ? win.accentPink : win.activeCyan
                    transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.18, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                }
                Text {
                    id: armedProviderTxt
                    anchors.centerIn: parent
                    text: win.providerLabel
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 10
                    font.weight: Font.Black
                    font.italic: true
                    font.letterSpacing: 0.6
                    color: win.inkBlack
                }
            }
        }
    }

    // Brief P3R Shutter Flash
    Rectangle {
        id: shutterFlash
        anchors.fill: parent
        color: "#FFFFFF"
        opacity: 0.0
    }

    SequentialAnimation {
        id: commitFlashAnim
        property bool fullScreen: false
        NumberAnimation { target: shutterFlash; property: "opacity"; from: 0.35; to: 0.0; duration: 110; easing.type: Easing.OutQuad }
        ScriptAction {
            script: {
                if (commitFlashAnim.fullScreen) {
                    SnipBackend.commitFullScreen();
                } else {
                    SnipBackend.commitRegion(Math.round(win.selX), Math.round(win.selY), Math.round(win.selW), Math.round(win.selH));
                }
                win.finishAndClose();
            }
        }
    }

    // 6. Snip Drag MouseArea (active only when Oracle HUD is closed)
    MouseArea {
        anchors.fill: parent
        enabled: !win.oracleOpen
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.CrossCursor

        onPositionChanged: mouse => {
            win.mouseXPos = mouse.x;
            win.mouseYPos = mouse.y;
            if (win.dragging) {
                win.curX = mouse.x;
                win.curY = mouse.y;
            }
        }

        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                win.cancelAndClose();
                return;
            }
            win.dragging = true;
            win.startX = mouse.x;
            win.startY = mouse.y;
            win.curX = mouse.x;
            win.curY = mouse.y;
        }

        onReleased: mouse => {
            if (!win.dragging || mouse.button !== Qt.LeftButton) return;
            win.curX = mouse.x;
            win.curY = mouse.y;
            if (win.selW >= 6 && win.selH >= 6) {
                if (win.oracleArmed) {
                    var b64 = SnipBackend.captureRegionBase64(
                        Math.round(win.selX),
                        Math.round(win.selY),
                        Math.round(win.selW),
                        Math.round(win.selH)
                    );
                    win.dragging = false;
                    if (b64 && b64 !== "") {
                        win.capturedB64 = b64;
                        win.hasRegionSelection = true;
                        win.hasScannedThisSession = false;
                        win.activeModeIdx = -1;
                        win.focusedModeIdx = 0;
                        win.oracleOpen = true;
                        Sfx.play("confirm_1");
                        keyScope.forceActiveFocus();
                    }
                } else {
                    Sfx.play("confirm_2");
                    commitFlashAnim.fullScreen = false;
                    commitFlashAnim.restart();
                }
            } else {
                win.dragging = false;
            }
        }
    }

    // 7. Fuuka's Oracle Scan HUD Backdrop (right-click outside HUD closes cleanly)
    MouseArea {
        anchors.fill: parent
        visible: win.oracleOpen
        enabled: win.oracleOpen
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.ArrowCursor

        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                win.cancelAndClose();
            } else {
                keyScope.forceActiveFocus();
            }
        }
    }

    // 8. Fuuka's Oracle Scan HUD Panel
    Item {
        id: oracleHud
        visible: win.oracleOpen
        anchors.centerIn: parent
        width: Math.min(720, Math.max(520, parent.width - 64))
        height: Math.min(480, Math.max(360, parent.height - 64))

        // Offset P3R Accent Backing Slabs (zero-radius sharp geometric stack)
        Rectangle {
            x: -8; y: 8
            width: parent.width
            height: parent.height
            color: win.activeCyan
        }
        Rectangle {
            x: 6; y: -6
            width: parent.width
            height: parent.height
            color: win.accentPink
            opacity: 0.85
        }

        // Main Opaque Matte Ink-Black Body
        Rectangle {
            id: hudSurface
            anchors.fill: parent
            color: win.inkBlack
            border.color: win.activeCyan
            border.width: 2

            // Swallow clicks inside the HUD so backdrop MouseArea doesn't close it
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: keyScope.forceActiveFocus()
            }

            // Subtle top-right P3R diagonal accent bar
            Rectangle {
                anchors.top: parent.top
                anchors.right: parent.right
                width: 140
                height: 4
                color: win.accentPink
            }

            Column {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                // --- HEADER BAR ---
                Item {
                    width: parent.width
                    height: 36

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        // Skewed Fuuka Oracle Title Ribbon
                        Item {
                            width: titleTxt.implicitWidth + 28
                            height: 32
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                x: -3; y: 3
                                width: parent.width; height: parent.height
                                color: win.accentPink
                                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                            }
                            Rectangle {
                                anchors.fill: parent
                                color: win.activeCyan
                                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                            }
                            Text {
                                id: titleTxt
                                anchors.centerIn: parent
                                text: "FUUKA // ORACLE SCAN"
                                font.family: Dat.Colors.fontDisplay
                                font.pixelSize: 14
                                font.weight: Font.Black
                                font.italic: true
                                font.letterSpacing: 1.0
                                color: win.inkBlack
                            }
                        }

                        // Capture scope tag (REGION vs FULL SCREEN)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: win.hasRegionSelection
                                  ? ("REGION " + Math.round(win.selW) + "×" + Math.round(win.selH))
                                  : "FULL SCREEN"
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            font.italic: true
                            font.letterSpacing: 0.8
                            color: Dat.Colors.inkMuted
                        }

                        // Live Pulsing Header Status Pill while Qwen / NanoGPT is actively working!
                        Item {
                            visible: FuukaBrain.busy
                            anchors.verticalCenter: parent.verticalCenter
                            width: headerBusyRow.implicitWidth + 22
                            height: 24

                            Rectangle {
                                anchors.fill: parent
                                color: win.isLocalLoadingModel ? win.accentPink : win.activeCyan
                                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.18, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                                SequentialAnimation on opacity {
                                    running: FuukaBrain.busy && win.oracleOpen
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 0.72; duration: 520; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1.00; duration: 520; easing.type: Easing.InOutSine }
                                }
                            }

                            Row {
                                id: headerBusyRow
                                anchors.centerIn: parent
                                spacing: 6

                                Rectangle {
                                    width: 7; height: 7; radius: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: win.inkBlack
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: win.busyPhaseShort
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 10
                                    font.weight: Font.Black
                                    font.italic: true
                                    font.letterSpacing: 0.7
                                    color: win.inkBlack
                                }
                            }
                        }
                    }

                    // Clickable / [G] Toggleable Provider Pill
                    Item {
                        id: providerPill
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: providerRow.implicitWidth + 26
                        height: 30

                        Rectangle {
                            x: -3; y: 3
                            width: parent.width; height: parent.height
                            color: win.isCloudProvider ? win.accentPink : win.activeCyan
                            opacity: providerMa.containsMouse ? 1.0 : 0.75
                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.18, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        }
                        Rectangle {
                            anchors.fill: parent
                            color: providerMa.containsMouse ? "#210B16" : "#160710"
                            border.color: win.isCloudProvider ? win.accentPink : win.activeCyan
                            border.width: 1.5
                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.18, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        }

                        Row {
                            id: providerRow
                            anchors.centerIn: parent
                            spacing: 7

                            Rectangle {
                                width: 7; height: 7
                                anchors.verticalCenter: parent.verticalCenter
                                color: win.isCloudProvider ? win.accentPink : win.activeCyan
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "[G] " + win.providerLabel
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 11
                                font.weight: Font.Black
                                font.italic: true
                                font.letterSpacing: 0.6
                                color: "#FFFFFF"
                            }
                        }

                        MouseArea {
                            id: providerMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.toggleOracleProvider()
                        }
                    }
                }

                // --- 4 MODE TABS ---
                Row {
                    id: modeTabRow
                    width: parent.width
                    height: 36
                    spacing: 10

                    Repeater {
                        model: win.oracleModes

                        Item {
                            id: tabItem
                            required property var modelData
                            required property int index

                            readonly property bool isActive: win.activeModeIdx === index
                            readonly property bool isFocused: win.focusedModeIdx === index
                            readonly property bool isHovered: tabMa.containsMouse

                            width: (modeTabRow.width - modeTabRow.spacing * 3) / 4
                            height: 36

                            Rectangle {
                                x: -2; y: 3
                                width: parent.width; height: parent.height
                                visible: tabItem.isActive || tabItem.isFocused
                                color: tabItem.isActive ? win.accentPink : win.activeCyan
                                opacity: tabItem.isActive ? 1.0 : 0.65
                                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                            }

                            Rectangle {
                                anchors.fill: parent
                                color: tabItem.isActive
                                       ? win.activeCyan
                                       : (tabItem.isHovered || tabItem.isFocused ? "#240B18" : "#180610")
                                border.color: tabItem.isActive
                                              ? win.activeCyan
                                              : (tabItem.isFocused ? win.activeCyan : (tabItem.isHovered ? win.accentPink : "#442235"))
                                border.width: (tabItem.isActive || tabItem.isFocused) ? 2 : 1
                                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "[" + tabItem.modelData.key + "] " + tabItem.modelData.label
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 11
                                font.weight: Font.Black
                                font.italic: true
                                font.letterSpacing: 0.6
                                color: tabItem.isActive ? win.inkBlack : "#FFFFFF"
                            }

                            MouseArea {
                                id: tabMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.triggerOracleMode(tabItem.index)
                            }
                        }
                    }
                }

                // --- BODY CONTENT AREA ---
                Rectangle {
                    id: bodyBox
                    width: parent.width
                    height: parent.height - 36 - 36 - 36 - (14 * 3)
                    color: "#090206"
                    border.color: FuukaBrain.busy
                                  ? win.activeCyan
                                  : (win.hasScannedThisSession && FuukaBrain.lastError !== ""
                                     ? win.accentPink
                                     : "#3A1C2C")
                    border.width: 1.5
                    clip: true

                    // State A: Clear P3R Fuuka Oracle Generating / Model-Boot State!
                    Item {
                        anchors.fill: parent
                        anchors.margins: 22
                        visible: FuukaBrain.busy

                        Row {
                            anchors.centerIn: parent
                            width: Math.min(parent.width, 600)
                            spacing: 24

                            // Left: Fuuka SEES Bustup + Spinning P3R Oracle Radar Ring
                            Item {
                                id: fuukaRadar
                                width: 138
                                height: 138
                                anchors.verticalCenter: parent.verticalCenter

                                // Pulsing outer scan ring
                                Rectangle {
                                    id: pulseRing
                                    anchors.centerIn: parent
                                    width: 134; height: 134; radius: 67
                                    color: "transparent"
                                    border.color: win.isLocalLoadingModel ? win.accentPink : win.activeCyan
                                    border.width: 2
                                    property real pulseT: 0.0
                                    opacity: 0.85 * (1.0 - pulseRing.pulseT)
                                    transform: Scale {
                                        origin.x: 67; origin.y: 67
                                        xScale: 0.92 + pulseRing.pulseT * 0.34
                                        yScale: 0.92 + pulseRing.pulseT * 0.34
                                    }
                                    NumberAnimation on pulseT {
                                        running: FuukaBrain.busy && win.oracleOpen
                                        from: 0.0; to: 1.0
                                        duration: 1200
                                        loops: Animation.Infinite
                                        easing.type: Easing.OutCubic
                                    }
                                }

                                // Rotating dual-arc P3R scanner ring
                                Shape {
                                    anchors.fill: parent
                                    antialiasing: true
                                    vendorExtensionsEnabled: false
                                    property real spinDeg: 0
                                    rotation: spinDeg
                                    transformOrigin: Item.Center

                                    NumberAnimation on spinDeg {
                                        running: FuukaBrain.busy && win.oracleOpen
                                        from: 0; to: 360
                                        duration: 2400
                                        loops: Animation.Infinite
                                    }

                                    ShapePath {
                                        strokeWidth: 4
                                        strokeColor: win.activeCyan
                                        fillColor: "transparent"
                                        capStyle: ShapePath.FlatCap
                                        PathAngleArc { centerX: 69; centerY: 69; radiusX: 60; radiusY: 60; startAngle: 0; sweepAngle: 115 }
                                    }
                                    ShapePath {
                                        strokeWidth: 4
                                        strokeColor: win.accentPink
                                        fillColor: "transparent"
                                        capStyle: ShapePath.FlatCap
                                        PathAngleArc { centerX: 69; centerY: 69; radiusX: 60; radiusY: 60; startAngle: 180; sweepAngle: 115 }
                                    }
                                }

                                // Fuuka Portrait inside the scan ring
                                Image {
                                    anchors.centerIn: parent
                                    width: 108; height: 108
                                    source: AssetsBaseUrl + "dialogue/fuuka_e1_" + Dat.Colors.themeSuffix + ".png"
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true; mipmap: true; cache: true
                                }
                            }

                            // Right: Clear 2-Step Phase Readout + Live Stopwatch + Dual-Layer Kinetic Scan Bar
                            Column {
                                width: parent.width - 162
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 11

                                // Headline + Live Stopwatch
                                Row {
                                    width: parent.width
                                    spacing: 10

                                    Text {
                                        text: win.isLocalLoadingModel
                                            ? ("LOADING QWEN 3.5 4B" + win.animDots)
                                            : ((win.isCloudProvider ? "NANOGPT GENERATING" : "QWEN 3.5 GENERATING") + win.animDots)
                                        font.family: Dat.Colors.fontDisplay
                                        font.pixelSize: 17
                                        font.weight: Font.Black
                                        font.italic: true
                                        font.letterSpacing: 0.8
                                        color: "#FFFFFF"
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Text {
                                        text: win.elapsedLabel
                                        font.family: Dat.Colors.fontUI
                                        font.pixelSize: 15
                                        font.weight: Font.Black
                                        font.italic: true
                                        color: win.activeCyan
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                // 2-Stage Pipeline Stepper (shows clearly: Model Load -> Generating!)
                                Row {
                                    spacing: 10
                                    visible: !win.isCloudProvider

                                    // Step 01: Local Model Server
                                    Rectangle {
                                        width: step1Txt.implicitWidth + 18
                                        height: 22
                                        color: FuukaBrain.serverRunning ? "#16382C" : "#3A1024"
                                        border.color: FuukaBrain.serverRunning ? win.activeCyan : win.accentPink
                                        border.width: 1.5
                                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                                        Text {
                                            id: step1Txt
                                            anchors.centerIn: parent
                                            text: FuukaBrain.serverRunning ? "✓ 01 MODEL READY" : "● 01 LOADING MODEL"
                                            font.family: Dat.Colors.fontUI
                                            font.pixelSize: 10
                                            font.weight: Font.Black
                                            font.italic: true
                                            color: FuukaBrain.serverRunning ? win.activeCyan : "#FFFFFF"
                                        }
                                    }

                                    // Step 02: Vision + Token Generation
                                    Rectangle {
                                        width: step2Txt.implicitWidth + 18
                                        height: 22
                                        color: FuukaBrain.serverRunning ? "#122E38" : "#1A0A14"
                                        border.color: FuukaBrain.serverRunning ? win.activeCyan : "#442235"
                                        border.width: 1.5
                                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                                        Text {
                                            id: step2Txt
                                            anchors.centerIn: parent
                                            text: FuukaBrain.serverRunning ? "● 02 GENERATING" : "○ 02 GENERATE"
                                            font.family: Dat.Colors.fontUI
                                            font.pixelSize: 10
                                            font.weight: Font.Black
                                            font.italic: true
                                            color: FuukaBrain.serverRunning ? "#FFFFFF" : Dat.Colors.inkMuted
                                        }
                                    }
                                }

                                // Dual-Layer Kinetic P3R Scan Bar (Fast Cyan Sweep + Lagging Pink Trail!)
                                Item {
                                    id: scanTrack
                                    width: parent.width
                                    height: 12
                                    clip: true

                                    Rectangle {
                                        anchors.fill: parent
                                        color: "#1F0A15"
                                        border.color: "#4A2038"
                                        border.width: 1
                                    }

                                    property real sweepPos: 0.0
                                    property real lagPos: sweepPos
                                    Behavior on lagPos {
                                        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                                    }

                                    SequentialAnimation on sweepPos {
                                        running: FuukaBrain.busy && win.oracleOpen
                                        loops: Animation.Infinite
                                        NumberAnimation { from: 0.0; to: 1.0; duration: 760; easing.type: Easing.InOutCubic }
                                        NumberAnimation { from: 1.0; to: 0.0; duration: 760; easing.type: Easing.InOutCubic }
                                    }

                                    // Lagging Pink Trail
                                    Rectangle {
                                        y: 1; height: parent.height - 2
                                        readonly property real leadX: scanTrack.sweepPos * (scanTrack.width - 110)
                                        readonly property real trailX: scanTrack.lagPos * (scanTrack.width - 110)
                                        x: Math.min(leadX, trailX)
                                        width: Math.abs(leadX - trailX) + 110
                                        color: win.accentPink
                                    }

                                    // Fast Front Cyan Bar
                                    Rectangle {
                                        y: 1; height: parent.height - 2
                                        x: scanTrack.sweepPos * (scanTrack.width - 110)
                                        width: 110
                                        color: win.activeCyan
                                    }
                                }

                                // Live Status Detail + Cancel Prompt
                                Text {
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    text: (FuukaBrain.statusText !== "" ? FuukaBrain.statusText : "Analyzing visual signal...")
                                          + "   ·   "
                                          + (win.activeModeIdx >= 0 ? win.oracleModes[win.activeModeIdx].label : "ORACLE SCAN")
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    font.italic: true
                                    color: "#E8DCE4"
                                }

                                Text {
                                    text: "Press [ESC] or Right-Click anytime to cancel"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 11
                                    color: Dat.Colors.inkMuted
                                }
                            }
                        }
                    }

                    // State B: Error Alert
                    Item {
                        anchors.fill: parent
                        anchors.margins: 18
                        visible: !FuukaBrain.busy && win.hasScannedThisSession && FuukaBrain.lastError !== ""

                        Column {
                            anchors.centerIn: parent
                            width: parent.width
                            spacing: 10

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: "ORACLE SIGNAL INTERRUPTED"
                                font.family: Dat.Colors.fontDisplay
                                font.pixelSize: 13
                                font.weight: Font.Black
                                font.italic: true
                                font.letterSpacing: 1.2
                                color: win.accentPink
                            }

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                text: FuukaBrain.lastError
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: "#FFD0DF"
                            }
                        }
                    }

                    // State C: Scrollable Selectable Result
                    Flickable {
                        id: resultFlick
                        anchors.fill: parent
                        anchors.margins: 14
                        anchors.rightMargin: 18
                        visible: !FuukaBrain.busy && win.hasScannedThisSession && FuukaBrain.lastError === "" && FuukaBrain.lastResult !== ""
                        clip: true
                        contentWidth: width
                        contentHeight: resultEdit.implicitHeight + 12
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.VerticalFlick

                        TextEdit {
                            id: resultEdit
                            width: resultFlick.width
                            text: FuukaBrain.lastResult
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.Wrap
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 14
                            color: "#FFFFFF"
                            selectionColor: win.accentPink
                            selectedTextColor: "#FFFFFF"

                            Keys.onPressed: event => {
                                // Allow standard Ctrl+C for partial mouse-selected text
                                if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_C && selectedText.length > 0) {
                                    copy();
                                    Sfx.play("confirm_1");
                                    win.copiedFeedback = true;
                                    copiedTimer.restart();
                                    event.accepted = true;
                                    return;
                                }
                                win.handleKey(event);
                            }
                        }
                    }

                    // Slim Custom Scrollbar Indicator for Result
                    Rectangle {
                        visible: resultFlick.visible && resultFlick.contentHeight > resultFlick.height
                        anchors.right: parent.right
                        anchors.rightMargin: 5
                        width: 4
                        y: 10 + (resultFlick.visibleArea.yPosition * (parent.height - 20))
                        height: Math.max(24, resultFlick.visibleArea.heightRatio * (parent.height - 20))
                        color: win.activeCyan
                        opacity: 0.75
                    }

                    // State D: Initial Prompt (after dragging region, before mode chosen)
                    Item {
                        anchors.fill: parent
                        anchors.margins: 24
                        visible: !FuukaBrain.busy && (!win.hasScannedThisSession || (FuukaBrain.lastError === "" && FuukaBrain.lastResult === ""))

                        Column {
                            anchors.centerIn: parent
                            width: parent.width
                            spacing: 10

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                text: "Select an Oracle Scan mode [1-4] to analyze the captured region."
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 15
                                font.weight: Font.Bold
                                font.italic: true
                                color: "#FFFFFF"
                            }

                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: "Press 1–4 or use Left/Right + Enter  ·  [G] toggles Local / Cloud"
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 12
                                color: Dat.Colors.inkMuted
                            }
                        }
                    }
                }

                // --- BOTTOM GUIDE BAR ---
                Item {
                    width: parent.width
                    height: 36

                    Rectangle {
                        anchors.top: parent.top
                        width: parent.width
                        height: 1
                        color: "#331826"
                    }

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 3
                        spacing: 16

                        // [1-4] Scan Mode
                        Row {
                            spacing: 6
                            anchors.verticalCenter: parent.verticalCenter
                            Wid.P3RKeycap { keyText: "1-4"; capSize: 22; anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Scan Mode"
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: "#E6DCE2"
                            }
                        }

                        // [G] Switch Local/Cloud
                        Item {
                            width: guideProviderRow.implicitWidth
                            height: 24
                            anchors.verticalCenter: parent.verticalCenter

                            Row {
                                id: guideProviderRow
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Wid.P3RKeycap { keyText: "G"; capSize: 22; anchors.verticalCenter: parent.verticalCenter }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Switch Local/Cloud"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    color: "#E6DCE2"
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.toggleOracleProvider()
                            }
                        }

                        // [C] Copy Result / COPIED!
                        Item {
                            width: guideCopyRow.implicitWidth
                            height: 24
                            anchors.verticalCenter: parent.verticalCenter

                            Row {
                                id: guideCopyRow
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Wid.P3RKeycap {
                                    keyText: "C"
                                    capSize: 22
                                    inverted: win.copiedFeedback
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: win.copiedFeedback ? "COPIED!" : "Copy Result"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 11
                                    font.weight: win.copiedFeedback ? Font.Black : Font.Bold
                                    color: win.copiedFeedback
                                           ? win.activeCyan
                                           : (win.hasScannedThisSession && FuukaBrain.lastResult !== "" ? "#E6DCE2" : Dat.Colors.inkMuted)
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.copyOracleResult()
                            }
                        }

                        // [R] Re-snip
                        Item {
                            width: guideResnipRow.implicitWidth
                            height: 24
                            anchors.verticalCenter: parent.verticalCenter

                            Row {
                                id: guideResnipRow
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                Wid.P3RKeycap { keyText: "R"; capSize: 22; anchors.verticalCenter: parent.verticalCenter }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "Re-snip"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    color: "#E6DCE2"
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: win.resnipForOracle()
                            }
                        }
                    }

                    // [Esc] Close (pinned right)
                    Item {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 3
                        width: guideCloseRow.implicitWidth
                        height: 24

                        Row {
                            id: guideCloseRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Wid.P3RKeycap { keyText: "ESC"; capSize: 22; anchors.verticalCenter: parent.verticalCenter }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Close"
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: "#E6DCE2"
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.cancelAndClose()
                        }
                    }
                }
            }
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => win.handleKey(event)
    }
}

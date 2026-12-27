import QtQuick
import "../data" as Dat

// Native P3R Kotone Snip Overlay (Tier 2 On-Demand, 0 MB idle RAM)
// - Freezes the active screen in <15ms with zero disk I/O
// - Drag to select a razor-sharp Kotone Pink / Dark Hour Emerald frame with live W x H badge
// - Release mouse -> instant copy to clipboard + auto-save PNG to Pictures\Screenshots!
// - Press F / Enter for instant Full-Screen snip, Esc / Right-Click to cancel.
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

    readonly property real selX: Math.min(startX, curX)
    readonly property real selY: Math.min(startY, curY)
    readonly property real selW: Math.abs(curX - startX)
    readonly property real selH: Math.abs(curY - startY)

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color accentPink: isDh ? "#10B981" : "#FF4D88"
    readonly property color activeCyan: isDh ? "#4ADE80" : "#5CF2FF"
    readonly property color inkBlack: "#11040B"

    signal closedCompletely()

    function openNow() {
        win.x = SnipBackend.screenX;
        win.y = SnipBackend.screenY;
        win.width = SnipBackend.screenW;
        win.height = SnipBackend.screenH;

        dragging = false;
        startX = 0; startY = 0; curX = 0; curY = 0;
        shutterFlash.opacity = 0.0;

        win.show();
        win.raise();
        WindowHelper.activateOverlay(win);
        keyScope.forceActiveFocus();
    }

    function finishAndClose() {
        win.hide();
        Shell.closeSnip();
        win.closedCompletely();
    }

    onIsOpenChanged: {
        if (isOpen) openNow();
        else if (win.visible) {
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
        property bool activeDrag: win.dragging
        onRxChanged: requestPaint()
        onRyChanged: requestPaint()
        onRwChanged: requestPaint()
        onRhChanged: requestPaint()
        onActiveDragChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            ctx.fillStyle = "rgba(17, 4, 11, 0.46)";
            ctx.fillRect(0, 0, width, height);
            if (activeDrag && rw > 2 && rh > 2) {
                ctx.clearRect(rx, ry, rw, rh);
            }
        }
    }

    // 3. Razor Crosshair Guides (before dragging)
    Rectangle {
        visible: !win.dragging && win.mouseXPos >= 0
        x: win.mouseXPos
        y: 0
        width: 1
        height: parent.height
        color: win.accentPink
        opacity: 0.65
    }
    Rectangle {
        visible: !win.dragging && win.mouseYPos >= 0
        x: 0
        y: win.mouseYPos
        width: parent.width
        height: 1
        color: win.accentPink
        opacity: 0.65
    }

    // 4. Sharp Zero-Radius P3R Selection Frame + Electric Cyan Corner L-Brackets + Live W x H Badge
    Item {
        visible: win.dragging && win.selW > 2 && win.selH > 2
        x: win.selX
        y: win.selY
        width: win.selW
        height: win.selH

        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.color: win.accentPink
            border.width: 2
        }

        // 4 Electric Cyan Corner Accents
        Rectangle { x: -2; y: -2; width: 14; height: 3; color: win.activeCyan }
        Rectangle { x: -2; y: -2; width: 3; height: 14; color: win.activeCyan }
        Rectangle { x: parent.width - 12; y: -2; width: 14; height: 3; color: win.activeCyan }
        Rectangle { x: parent.width - 1; y: -2; width: 3; height: 14; color: win.activeCyan }
        Rectangle { x: -2; y: parent.height - 1; width: 14; height: 3; color: win.activeCyan }
        Rectangle { x: -2; y: parent.height - 12; width: 3; height: 14; color: win.activeCyan }
        Rectangle { x: parent.width - 12; y: parent.height - 1; width: 14; height: 3; color: win.activeCyan }
        Rectangle { x: parent.width - 1; y: parent.height - 12; width: 3; height: 14; color: win.activeCyan }

        // Live Skewed W x H Pixel Dimension Badge
        Item {
            x: 0
            y: win.selY > 34 ? -30 : (parent.height + 6)
            width: Math.max(96, dimTxt.implicitWidth + 24)
            height: 24

            Rectangle {
                anchors.fill: parent
                color: win.inkBlack
                border.color: win.accentPink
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
        visible: !win.dragging
        anchors.horizontalCenter: parent.horizontalCenter
        y: 18
        width: 420
        height: 36

        Rectangle {
            x: -4; y: 4
            width: parent.width; height: parent.height
            color: win.accentPink
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }
        Rectangle {
            anchors.fill: parent
            color: win.inkBlack
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }
        Text {
            anchors.centerIn: parent
            text: "DRAG TO SNIP   ·   [F] FULL SCREEN   ·   [ESC] CANCEL"
            font.family: Dat.Colors.fontUI
            font.pixelSize: 12
            font.weight: Font.Black
            font.italic: true
            font.letterSpacing: 0.8
            color: "#FFFFFF"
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

    MouseArea {
        anchors.fill: parent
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
                Sfx.play("cancel");
                SnipBackend.releaseBuffer();
                win.finishAndClose();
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
                Sfx.play("confirm_2");
                commitFlashAnim.fullScreen = false;
                commitFlashAnim.restart();
            } else {
                win.dragging = false;
            }
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                Sfx.play("cancel");
                SnipBackend.releaseBuffer();
                win.finishAndClose();
                event.accepted = true;
            } else if (event.key === Qt.Key_F || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                Sfx.play("confirm_2");
                commitFlashAnim.fullScreen = true;
                commitFlashAnim.restart();
                event.accepted = true;
            }
        }
    }
}

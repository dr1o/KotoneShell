import QtQuick
import "../data" as Dat

// Phase 5G (P3R Kinetic Edition): FeMC Shop-Style Alt+Tab + Sliding Hidden Tray Icons Mode!
// - Toggle between WINDOWS (FeMC Rose-Magenta) and TRAY APPS (Deep Electric Violet-Indigo)
//   with Q / E or the top-left angled mode switcher — lists whip out to the left & whip back in!
// - Sharp zero-radius skewed P3R parallelogram Taskbar Action blades on the white bottom-left panel!
Window {
    id: win

    title: "P3R Kotone — Alt+Tab"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.altTabOpen
    property bool allowAutoClose: false
    property bool trayMode: false
    property int trayIdx: 0

    readonly property var activeList: trayMode ? ActiveWindows.trayApps : ActiveWindows.windows
    readonly property int curIdx: trayMode
        ? Math.max(0, Math.min(trayIdx, Math.max(0, activeList.length - 1)))
        : Math.max(0, Math.min(Shell.altTabIndex, Math.max(0, activeList.length - 1)))
    readonly property var curWin: (activeList && activeList.length > curIdx) ? activeList[curIdx] : null

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property string themeSuffix: isDh ? "dh" : "pink"

    // Color theme flips cleanly when switching into Hidden Tray Icons mode!
    readonly property color panelTop: trayMode
        ? (isDh ? "#EA0E7490" : "#EA5B21B6")
        : (isDh ? "#EA10A368" : "#EAEE2A6E")
    readonly property color panelBot: trayMode
        ? (isDh ? "#EC083344" : "#EC2E1065")
        : (isDh ? "#EC086B43" : "#ECD4145A")
    readonly property color accentInk: trayMode
        ? (isDh ? "#0891B2" : "#6D28D9")
        : (isDh ? "#0B7A4D" : "#E05288")
    readonly property color inkBlack: "#12040B"
    readonly property color walletBg: trayMode
        ? (isDh ? "#DC083344" : "#DC2E1065")
        : (isDh ? "#DC0A4D32" : "#DC7A0C2D")
    readonly property color walletAccent: trayMode
        ? (isDh ? "#22D3EE" : "#A78BFA")
        : (isDh ? "#34D399" : "#FF5A9A")

    onTrayModeChanged: leftShopCanvas.requestPaint()
    onIsDhChanged: leftShopCanvas.requestPaint()

    function switchMode(toTray) {
        if (win.trayMode === toTray) return;
        Sfx.play("cursor_shop");
        modeSwapSeq.targetTrayMode = toTray;
        modeSwapSeq.restart();
    }

    function setSelection(idx) {
        if (win.trayMode) {
            win.trayIdx = idx;
        } else {
            Shell.setAltTabIndex(idx);
        }
    }

    function commitSelection() {
        if (!win.curWin) {
            Sfx.play("cancel");
            Shell.closeAltTab();
            return;
        }
        Sfx.play("confirm_2");
        if (win.trayMode) {
            var exe = win.curWin.exePath;
            Shell.closeAltTab();
            ActiveWindows.launchNewInstance(exe);
        } else {
            var hwnd = win.curWin.hwnd;
            Shell.closeAltTab();
            ActiveWindows.switchWithWipe(hwnd);
        }
    }

    onCurIdxChanged: {
        if (win.visible && win.isOpen) {
            Sfx.play("cursor_shop");
            ensureListVisible();
        }
    }

    function ensureListVisible() {
        if (!listFlick) return;
        var rowTop = win.curIdx * 48;
        var rowBot = rowTop + 48;
        if (rowTop < listFlick.contentY) {
            listFlick.contentY = Math.max(0, rowTop - 6);
        } else if (rowBot > listFlick.contentY + listFlick.height) {
            listFlick.contentY = Math.min(Math.max(0, listFlick.contentHeight - listFlick.height), rowBot - listFlick.height + 12);
        }
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x;
        win.y = geo.y;
        win.width = geo.width;
        win.height = geo.height;

        allowAutoClose = false;
        bottomArmed = false;
        trayMode = false;
        trayIdx = 0;
        win.modeWhip = 0;
        if (listFlick) listFlick.contentY = 0;

        if (Shell.altTabFromBottom) {
            rootWrap.slideX = 0;
            rootWrap.slideY = 84;
        } else {
            rootWrap.slideX = -56;
            rootWrap.slideY = 0;
        }
        rootWrap.opacity = 0.0;

        closeAnim.stop();
        win.show();
        win.raise();
        Sfx.play("alttab_open");
        openAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
    }

    onIsOpenChanged: {
        if (isOpen) openNow();
        else {
            allowAutoClose = false;
            openAnim.stop();
            closeAnim.restart();
        }
    }

    onActiveChanged: {
        if (!active && isOpen && allowAutoClose) {
            Shell.closeAltTab();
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

    // Synchronous mode-switch whip (0 = resting, 1 = fully whipped out)
    property real modeWhip: 0.0

    // Whip list + bottom-left + top-right + bottom-right out in exact lockstep -> swap mode & color -> whip in!
    SequentialAnimation {
        id: modeSwapSeq
        property bool targetTrayMode: false
        NumberAnimation { target: win; property: "modeWhip"; to: 1.0; duration: 145; easing.type: Easing.InCubic }
        ScriptAction {
            script: {
                win.trayMode = modeSwapSeq.targetTrayMode;
                if (win.trayMode) {
                    win.trayIdx = 0;
                    ActiveWindows.refreshTrayApps();
                } else {
                    ActiveWindows.refresh();
                }
            }
        }
        NumberAnimation { target: win; property: "modeWhip"; from: 1.0; to: 0.0; duration: 205; easing.type: Easing.OutExpo }
    }

    property bool bottomArmed: false

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: rootWrap; property: "slideX"; to: 0; duration: 165; easing.type: Easing.OutExpo }
        NumberAnimation { target: rootWrap; property: "slideY"; to: 0; duration: 185; easing.type: Easing.OutExpo }
        NumberAnimation { target: rootWrap; property: "opacity"; to: 1.0; duration: 115; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: rootWrap; property: "slideX"; to: Shell.altTabFromBottom ? 0 : -40; duration: 115; easing.type: Easing.InCubic }
            NumberAnimation { target: rootWrap; property: "slideY"; to: Shell.altTabFromBottom ? 64 : 0; duration: 125; easing.type: Easing.InCubic }
            NumberAnimation { target: rootWrap; property: "opacity"; to: 0.0; duration: 100 }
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
        id: rootWrap
        anchors.fill: parent
        opacity: 0.0
        property real slideX: -56
        property real slideY: 0
        transform: Translate { x: rootWrap.slideX; y: rootWrap.slideY }

        // 1. Left Diagonal Shop Layout (Top Translucent Rose/Violet + Bottom Pure White Actions Deck)
        Canvas {
            id: leftShopCanvas
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);

                var splitY = Math.round(height * 0.52);
                var topRightX = Math.round(width * 0.49);
                var midRightX = Math.round(width * 0.515);
                var botRightX = Math.round(width * 0.545);

                var grad = ctx.createLinearGradient(0, 0, 0, splitY);
                grad.addColorStop(0.0, win.panelTop);
                grad.addColorStop(1.0, win.panelBot);
                ctx.fillStyle = grad;
                ctx.beginPath();
                ctx.moveTo(0, 0);
                ctx.lineTo(topRightX, 0);
                ctx.lineTo(midRightX, splitY);
                ctx.lineTo(0, splitY);
                ctx.closePath();
                ctx.fill();

                ctx.fillStyle = "#FFFFFF";
                ctx.beginPath();
                ctx.moveTo(0, splitY);
                ctx.lineTo(midRightX, splitY);
                ctx.lineTo(botRightX, height);
                ctx.lineTo(0, height);
                ctx.closePath();
                ctx.fill();
            }
        }

        // 2. Top-Left Skewed P3R Mode Tabs: [Q] WINDOWS / [E] HIDDEN ICONS
        Row {
            x: 24
            y: 14
            spacing: 10
            z: 5

            ModeTab {
                keyTag: "Q"
                label: "WINDOWS"
                active: !win.trayMode
                onClicked: win.switchMode(false)
            }

            ModeTab {
                keyTag: "E"
                label: "HIDDEN ICONS"
                active: win.trayMode
                onClicked: win.switchMode(true)
            }
        }

        // 3. Sliding Scrollable List Area (whips out left & whips back in on mode switch!)
        Item {
            id: listArea
            x: 0
            y: 56
            width: Math.round(win.width * 0.48)
            height: Math.round(win.height * 0.52) - 64
            clip: true

            Flickable {
                id: listFlick
                anchors.fill: parent
                contentWidth: width
                contentHeight: winCol.implicitHeight + 12
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                opacity: 1.0 - win.modeWhip * 0.35
                transform: Translate { x: -560 * win.modeWhip }
                Behavior on contentY { NumberAnimation { duration: 120; easing.type: Easing.OutExpo } }

                WheelHandler {
                    onWheel: event => {
                        var maxY = Math.max(0, listFlick.contentHeight - listFlick.height);
                        listFlick.contentY = Math.max(0, Math.min(maxY, listFlick.contentY - event.angleDelta.y * 0.65));
                    }
                }

                // Smoothly Gliding Pure-White Active Row Bar
                Rectangle {
                    id: activeBar
                    visible: win.activeList.length > 0
                    x: 0
                    y: win.curIdx * 48 + 2
                    width: Math.round(win.width * 0.465)
                    height: 44
                    color: "#FFFFFF"
                    Behavior on y { NumberAnimation { duration: 120; easing.type: Easing.OutExpo } }
                }

                Column {
                    id: winCol
                    width: parent.width
                    spacing: 0

                    Repeater {
                        model: win.activeList
                        delegate: Item {
                            id: rowEl
                            required property var modelData
                            required property int index

                            width: winCol.width
                            height: 48
                            property bool isSel: win.curIdx === index

                            // Angled dark-plum app-icon badge
                            Item {
                                x: 36
                                y: 8
                                width: 58
                                height: 32

                                Rectangle {
                                    anchors.fill: parent
                                    color: rowEl.isSel ? win.inkBlack : "#AA240615"
                                    border.color: rowEl.isSel ? win.walletAccent : "#55FFFFFF"
                                    border.width: 1
                                    antialiasing: true
                                    transform: Matrix4x4 {
                                        matrix: Qt.matrix4x4(1, -0.28, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                                    }
                                }

                                Image {
                                    anchors.centerIn: parent
                                    width: 20
                                    height: 20
                                    source: rowEl.modelData.icon || ""
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    mipmap: true
                                    visible: source !== ""
                                }
                            }

                            // Window / Tray App Title in official ATLUS Amrys font!
                            Text {
                                x: 112
                                width: parent.width - (rowEl.isSel || rowMa.containsMouse || rowCloseMa.containsMouse ? 220 : 188)
                                anchors.verticalCenter: parent.verticalCenter
                                text: rowEl.modelData.title
                                font.family: Dat.Colors.fontDialogue
                                font.pixelSize: 22
                                font.weight: rowEl.isSel ? Font.DemiBold : Font.Normal
                                renderType: Text.NativeRendering
                                elide: Text.ElideRight
                                color: rowEl.isSel ? win.inkBlack : "#FFFFFF"
                            }

                            // Sharp Zero-Radius Skewed Hover X Close Button
                            Rectangle {
                                visible: rowEl.isSel || rowMa.containsMouse || rowCloseMa.containsMouse
                                anchors.right: rowIdxTxt.left
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: 28
                                height: 24
                                z: 5
                                color: rowCloseMa.containsMouse ? "#E11D48" : (rowEl.isSel ? win.inkBlack : "#AA000000")
                                transform: Matrix4x4 {
                                    matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: "\ue8bb"
                                    font.family: Dat.Colors.fontIcons
                                    font.pixelSize: 10
                                    color: "#FFFFFF"
                                }

                                MouseArea {
                                    id: rowCloseMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: win.setSelection(rowEl.index)
                                    onClicked: mouse => {
                                        mouse.accepted = true;
                                        if (win.trayMode || (mouse.modifiers & Qt.ShiftModifier)) {
                                            Sfx.play("error");
                                            ActiveWindows.endTask(rowEl.modelData.pid);
                                            if (win.trayMode) ActiveWindows.refreshTrayApps();
                                        } else {
                                            Sfx.play("cancel");
                                            ActiveWindows.closeWindow(rowEl.modelData.hwnd);
                                        }
                                    }
                                }
                            }

                            // Right-aligned index number
                            Text {
                                id: rowIdxTxt
                                anchors.right: parent.right
                                anchors.rightMargin: 28
                                anchors.verticalCenter: parent.verticalCenter
                                text: (rowEl.index + 1).toString().padStart(2, "0")
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 21
                                font.weight: Font.Bold
                                color: rowEl.isSel ? win.inkBlack : "#FFFFFF"
                            }

                            MouseArea {
                                id: rowMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.setSelection(rowEl.index)
                                onClicked: {
                                    win.setSelection(rowEl.index);
                                    win.commitSelection();
                                }
                            }
                        }
                    }
                }
            }
        }

        // 4. Bottom-Left Pure White P3R Kinetic Action Blades (ZERO generic rounded gray buttons!)
        Item {
            x: 0
            y: Math.round(win.height * 0.52)
            width: Math.round(win.width * 0.52)
            height: win.height - y

            Column {
                x: Math.round(win.width * 0.045)
                y: 20
                width: Math.round(win.width * 0.42)
                spacing: 12

                // Selected App Header with sharp P3R underline slash
                Column {
                    width: parent.width
                    spacing: 4

                    Row {
                        width: parent.width
                        spacing: 10

                        Image {
                            width: 22; height: 22
                            source: (win.curWin && win.curWin.icon) ? win.curWin.icon : ""
                            visible: source !== ""
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            width: parent.width - 36
                            text: win.curWin ? win.curWin.title : (win.trayMode ? "No background tray apps" : "No open windows")
                            font.family: Dat.Colors.fontDialogue
                            font.pixelSize: 21
                            font.weight: Font.DemiBold
                            renderType: Text.NativeRendering
                            elide: Text.ElideRight
                            color: win.accentInk
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Rectangle {
                        width: parent.width * 0.85
                        height: 2
                        color: win.accentInk
                    }
                }

                // Skewed Sharp P3R Parallelogram Action Blades (2 columns x 3 rows)
                Grid {
                    width: parent.width
                    columns: 2
                    rowSpacing: 10
                    columnSpacing: 14
                    visible: win.curWin !== null
                    opacity: 1.0 - win.modeWhip
                    transform: Translate { x: -140 * win.modeWhip }

                    P3RBladeBtn {
                        width: (parent.width - 14) * 0.5
                        label: win.trayMode ? "OPEN APP" : "NEW WINDOW"
                        glyph: "\ue8a7"
                        danger: false
                        onTriggered: {
                            Sfx.play("confirm_1");
                            var exe = win.curWin.exePath;
                            Shell.closeAltTab();
                            ActiveWindows.launchNewInstance(exe);
                        }
                    }

                    P3RBladeBtn {
                        width: (parent.width - 14) * 0.5
                        label: win.trayMode ? "WINDOWS TRAY ^" : ((win.curWin && win.curWin.maximized) ? "RESTORE SIZE" : "MAXIMIZE")
                        glyph: win.trayMode ? "\ue70e" : "\ue922"
                        danger: false
                        onTriggered: {
                            Sfx.play("confirm_1");
                            if (win.trayMode) {
                                Shell.closeAltTab();
                                ActiveWindows.openHiddenTrayIcons();
                            } else {
                                var h = win.curWin.hwnd;
                                Shell.closeAltTab();
                                ActiveWindows.toggleMaximizeWindow(h);
                            }
                        }
                    }

                    P3RBladeBtn {
                        width: (parent.width - 14) * 0.5
                        label: win.trayMode ? "RESCAN TRAY" : "MINIMIZE"
                        glyph: win.trayMode ? "\ue72c" : "\ue921"
                        danger: false
                        onTriggered: {
                            Sfx.play("toggle");
                            if (win.trayMode) {
                                ActiveWindows.refreshTrayApps();
                            } else {
                                var h = win.curWin.hwnd;
                                Shell.closeAltTab();
                                ActiveWindows.minimizeWindow(h);
                            }
                        }
                    }

                    P3RBladeBtn {
                        width: (parent.width - 14) * 0.5
                        label: "FILE LOCATION"
                        glyph: "\ue8b7"
                        danger: false
                        onTriggered: {
                            Sfx.play("confirm_1");
                            var exe = win.curWin.exePath;
                            Shell.closeAltTab();
                            ActiveWindows.openFileLocation(exe);
                        }
                    }

                    P3RBladeBtn {
                        width: (parent.width - 14) * 0.5
                        label: win.trayMode ? "BACK TO WINDOWS" : "CLOSE WINDOW"
                        glyph: win.trayMode ? "\ue72b" : "\ue8bb"
                        danger: false
                        onTriggered: {
                            if (win.trayMode) {
                                win.switchMode(false);
                            } else {
                                Sfx.play("cancel");
                                ActiveWindows.closeWindow(win.curWin.hwnd);
                            }
                        }
                    }

                    P3RBladeBtn {
                        width: (parent.width - 14) * 0.5
                        label: "END TASK"
                        glyph: "\ue711"
                        danger: true
                        onTriggered: {
                            Sfx.play("error");
                            ActiveWindows.endTask(win.curWin.pid);
                            if (win.trayMode) ActiveWindows.refreshTrayApps();
                        }
                    }
                }
            }

            // Bottom-left "Open" Counter + Skewed Native Tray Switcher (synced with modeWhip)
            Row {
                x: 0
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 20
                spacing: 22
                opacity: 1.0 - win.modeWhip
                transform: Translate { x: -210 * win.modeWhip }

                Column {
                    spacing: 0

                    Text {
                        x: 68
                        text: win.trayMode ? "Tray" : "Open"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        color: win.inkBlack
                    }

                    Rectangle {
                        width: 142
                        height: 2
                        color: win.inkBlack
                    }

                    Text {
                        x: 34
                        text: win.activeList.length.toString().padStart(2, "0")
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 66
                        font.weight: Font.Black
                        color: "#D6D3D8"
                    }
                }

                // Sharp Skewed P3R Hidden Icons Mode Flipper
                P3RBladeBtn {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 16
                    width: 196
                    label: win.trayMode ? "OPEN WINDOWS" : "HIDDEN ICONS"
                    glyph: win.trayMode ? "\ue737" : "\ue70e"
                    danger: false
                    onTriggered: win.switchMode(!win.trayMode)
                }
            }
        }

        // 5. Top-Right Slanted Status Card (synced with modeWhip)
        Item {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 12
            anchors.rightMargin: 14
            width: 224
            height: 76
            opacity: 1.0 - win.modeWhip
            transform: Translate { x: 160 * win.modeWhip }

            Rectangle {
                x: 0; y: 6
                width: parent.width
                height: parent.height - 6
                color: win.walletAccent
                opacity: 0.90
                transform: Rotation { angle: 3.5 }
            }

            Rectangle {
                anchors.fill: parent
                color: win.walletBg
                border.color: "#44FFFFFF"
                border.width: 1

                Row {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 8

                    Text {
                        text: win.trayMode ? "TRAY" : "TAB"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 15
                        font.weight: Font.Black
                        font.italic: true
                        color: win.walletAccent
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        width: parent.width - 56
                        horizontalAlignment: Text.AlignRight
                        text: (win.curIdx + 1) + " / " + Math.max(1, win.activeList.length)
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 26
                        font.weight: Font.Bold
                        color: "#FFFFFF"
                    }
                }

                Rectangle {
                    x: 12
                    y: 48
                    width: parent.width - 24
                    height: 1
                    color: "#66FFFFFF"
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 6
                    text: win.curWin ? (win.curWin.appName || "") : ""
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 12
                    font.italic: true
                    color: "#F0E0E8"
                }
            }
        }

        // 6. Bottom-Right Pure-White Diagonal Band + Massive Black "WINDOWS" / "TRAY APPS" + Kotone!
        Canvas {
            anchors.fill: parent
            z: 1
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.fillStyle = "#FFFFFF";
                ctx.beginPath();
                ctx.moveTo(width * 0.51, height * 0.84);
                ctx.lineTo(width, height * 0.78);
                ctx.lineTo(width, height);
                ctx.lineTo(width * 0.52, height);
                ctx.closePath();
                ctx.fill();
            }
        }

        Item {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: Math.round(win.width * 0.54)
            height: 220
            z: 2
            clip: false
            opacity: 1.0 - win.modeWhip
            transform: Translate { x: 240 * win.modeWhip }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: -10
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 52
                text: win.trayMode ? "TRAY" : "WINDOWS"
                font.family: Dat.Colors.fontUI
                font.pixelSize: Math.min(176, Math.round(win.width * 0.118))
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: -6
                color: win.inkBlack
            }

            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 24
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 54
                width: 174
                height: 28
                color: win.inkBlack

                Text {
                    anchors.centerIn: parent
                    text: win.trayMode ? "Hidden Tray" : "Active Windows"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 17
                    font.weight: Font.Bold
                    color: "#FFFFFF"
                }
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 24
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 16
                text: win.trayMode ? "Which background app?" : "Which window do you want?"
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 22
                font.italic: true
                renderType: Text.NativeRendering
                color: win.accentInk
            }
        }

        // Official Kotone Summer-Shirt Shop Silhouette (PLG_UI_SimpleShop_02)
        Image {
            id: walkingKotone
            z: 4
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            x: Math.round(win.width * 0.57)
            height: Math.min(540, Math.round(win.height * 0.66))
            width: Math.round(height * (303.0 / 560.0))
            source: AssetsBaseUrl + "shop/kotone_walk_02_" + win.themeSuffix + ".png"
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            cache: true
        }

        // Keyboard Controller (Arrows/Tab pick, Q/E switch Windows<->Tray, Enter commit, Esc cancel)
        // Bottom-edge dismiss strip: once cursor moves up off the bottom edge, bumping bottom again closes it!
    MouseArea {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 6
        z: 50
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: {
            if (win.isOpen && win.bottomArmed) {
                Sfx.play("cancel");
                Shell.closeAltTab();
            }
        }
        onExited: {
            if (win.isOpen && win.allowAutoClose) {
                win.bottomArmed = true;
            }
        }
    }

    Timer {
        id: bottomArmFallback
        interval: 550
        running: win.isOpen
        repeat: false
        onTriggered: {
            if (win.isOpen && !bottomCloseProbe.containsMouse) {
                win.bottomArmed = true;
            }
        }
    }

    // Invisible probe to check if cursor has already left bottom edge by 550ms
    MouseArea {
        id: bottomCloseProbe
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 10
        z: 49
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onExited: if (win.isOpen) win.bottomArmed = true
    }

    FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: true
            z: 30

            Keys.onPressed: event => {
                var n = win.activeList.length;
                if (event.key === Qt.Key_Escape) {
                    Sfx.play("cancel");
                    Shell.closeAltTab();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Q) {
                    win.switchMode(false);
                    event.accepted = true;
                } else if (event.key === Qt.Key_E) {
                    win.switchMode(true);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S || (event.key === Qt.Key_Tab && !(event.modifiers & Qt.ShiftModifier))) {
                    if (n > 0) win.setSelection((win.curIdx + 1) % n);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W || event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                    if (n > 0) win.setSelection((win.curIdx - 1 + n) % n);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    win.commitSelection();
                    event.accepted = true;
                }
            }
        }
    }

    // Sharp Zero-Radius Skewed P3R Mode Tab ([Q] WINDOWS / [E] HIDDEN ICONS)
    component ModeTab: Item {
        id: mt
        required property string keyTag
        required property string label
        required property bool active
        signal clicked()

        width: labelTxt.implicitWidth + 52
        height: 30

        Rectangle {
            anchors.fill: parent
            color: mt.active ? "#FFFFFF" : "#AA12040B"
            border.color: mt.active ? win.walletAccent : "#55FFFFFF"
            border.width: mt.active ? 2 : 1
            antialiasing: true
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
        }

        Row {
            anchors.centerIn: parent
            spacing: 7

            Rectangle {
                width: 18; height: 18
                color: mt.active ? win.inkBlack : "#FFFFFF"
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: mt.keyTag
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 11
                    font.weight: Font.Black
                    color: mt.active ? "#FFFFFF" : win.inkBlack
                }
            }

            Text {
                id: labelTxt
                text: mt.label
                font.family: Dat.Colors.fontUI
                font.pixelSize: 12
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: 1.0
                color: mt.active ? win.inkBlack : "#FFFFFF"
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: mt.clicked()
        }
    }

    // Authentic Sharp Zero-Radius Skewed P3R Parallelogram Action Blade (NO rounded gray AI boxes!)
    component P3RBladeBtn: Item {
        id: blade
        required property string label
        required property string glyph
        required property bool danger
        signal triggered()

        height: 36
        property real hoverShift: bMa.containsMouse ? 6 : 0
        Behavior on hoverShift { NumberAnimation { duration: 120; easing.type: Easing.OutExpo } }

        Item {
            x: blade.hoverShift
            width: parent.width
            height: parent.height

            // Offset pink/crimson kinetic drop-slab
            Rectangle {
                x: -4
                y: 4
                width: parent.width
                height: parent.height - 2
                color: blade.danger ? "#FF6B8B" : win.accentInk
                opacity: bMa.containsMouse ? 1.0 : 0.72
                antialiasing: true
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                }
            }

            // Sharp zero-radius obsidian / crimson blade face
            Rectangle {
                x: 0
                y: 0
                width: parent.width
                height: parent.height - 2
                color: bMa.containsMouse
                    ? (blade.danger ? "#E11D48" : win.accentInk)
                    : (blade.danger ? "#9F1239" : win.inkBlack)
                antialiasing: true
                Behavior on color { ColorAnimation { duration: 90 } }
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                }

                // Razor-sharp left white/cyan accent slash
                Rectangle {
                    x: 0; y: 0
                    width: 4
                    height: parent.height
                    color: bMa.containsMouse ? "#FFFFFF" : (blade.danger ? "#FFF033" : win.walletAccent)
                }
            }

            Row {
                anchors.centerIn: parent
                spacing: 8

                Text {
                    text: blade.glyph
                    font.family: Dat.Colors.fontIcons
                    font.pixelSize: 12
                    color: bMa.containsMouse ? "#FFFFFF" : (blade.danger ? "#FFF033" : win.walletAccent)
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: blade.label
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 12
                    font.weight: Font.Black
                    font.italic: true
                    font.letterSpacing: 0.9
                    color: "#FFFFFF"
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            MouseArea {
                id: bMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: blade.triggered()
            }
        }
    }
}

import QtQuick
import QtQuick.Shapes
import "../data" as Dat
import "../widgets" as Wid

// Phase B Tactile Edition: FeMC Shop-Style Alt+Tab + Sliding Hidden Tray Icons Mode!
// - 100% Pure GPU (ZERO fullscreen CPU Canvas elements!) with smooth Q/E gradual gradation + directional wipe
// - Authentic 2-Layer Moving Selection Bar: Fast Pure-White Bar (OutQuint) + Lagging Electric-Cyan Trail (OutCubic)
// - Solo TAB / Shift+TAB cycles the 6 bottom P3R Action Blades (+ Enter executes, Up/Down returns to window list!)
// - Multi-Silhouette Reactive Kotone (all 6 seasonal outfits in assets/shop/ + lagging 2-layer stride echo!)
// - Split-edge kinetic entrance/exit (ZERO opacity fades!) & fixed layout (zero overlap with WINDOWS watermark!)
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
    property int lastCurIdx: 0
    property int actionIdx: -1          // -1 = Window List active; 0..5 = Bottom Action Blade focused via TAB!
    property int outfitIdx: 1           // Cycles 0..5 across kotone_walk_01..06
    property int prevOutfitIdx: 0
    property real enterT: 0.0           // 0 = off-edge, 1 = seated (pure GPU split-edge slide!)
    property real modeWhip: 0.0         // 0 = resting, 1 = whipped out during Q/E swap
    property real tabWipeT: 0.0
    property int tabWipeDir: 1
    property real counterTickY: 0.0
    property bool colorAnimEnabled: true
    property real sweepT: 1.0
    property real sweepTrailT: 1.0
    property color chevFaceCol: "#FF4D7A"
    property color chevSlabCol: "#B01842"
    readonly property real sweepTipX: -60 + (win.width + 440) * win.sweepT

    // Top-Right S.E.E.S. Circle Emblem + Seamless Alt+Q <-> Alt+Tab Handoff + Dual-Ring Aura!
    readonly property real cornerCircleR: 60
    readonly property real cornerCircleX: win.width - 224
    readonly property real cornerCircleY: 74
    property real circleSwapT: 1.0
    property real circleStartX: cornerCircleX
    property real circleStartY: cornerCircleY
    property real circleStartScale: 1.0
    property real circleInnerAngle: 10.0
    property real circleRingAngle: 0.0
    property bool circleSpinAnimEnabled: true
    property int nextAuraSlot: 0

    readonly property real curCircleX: circleStartX + (cornerCircleX - circleStartX) * circleSwapT
    readonly property real curCircleY: circleStartY + (cornerCircleY - circleStartY) * circleSwapT
    readonly property real curCircleScale: circleStartScale + (1.0 - circleStartScale) * circleSwapT

    readonly property color seesGrey: isDh ? "#6B7D76" : "#8D848B"
    readonly property color quadLight: isDh ? "#E4FAF0" : "#FCE8F0"
    readonly property color quadMauve: isDh ? "#6BA892" : "#C58DA6"
    readonly property var seesChars: [
        { ch: "S", deg: -33.0 }, { ch: ".", deg: -22.5 },
        { ch: "E", deg: -13.0 }, { ch: ".", deg:  -3.5 },
        { ch: "E", deg:  +6.0 }, { ch: ".", deg: +15.5 },
        { ch: "S", deg: +25.0 }, { ch: ".", deg: +34.0 }
    ]

    function fireAuraRing() {
        if (!auraRepeater || auraRepeater.count <= 0) return;
        var slot = auraRepeater.itemAt(nextAuraSlot % auraRepeater.count);
        nextAuraSlot = (nextAuraSlot + 1) % auraRepeater.count;
        if (slot) slot.trigger();
    }

    function spinCircle(dir) {
        circleInnerAngle += (dir >= 0 ? 90 : -90);
        fireAuraRing();
    }

    readonly property var activeList: trayMode ? ActiveWindows.trayApps : ActiveWindows.windows
    readonly property int curIdx: trayMode
        ? Math.max(0, Math.min(trayIdx, Math.max(0, activeList.length - 1)))
        : Math.max(0, Math.min(Shell.altTabIndex, Math.max(0, activeList.length - 1)))
    readonly property var curWin: (activeList && activeList.length > curIdx) ? activeList[curIdx] : null

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property bool isMakoto: Dat.Colors.makoto
    readonly property string themeSuffix: Dat.Colors.themeSuffix
    readonly property color inkBlack: "#12040B"
    readonly property color cyanTrail: isDh ? "#4ADE80" : "#00D8FF"

    // Target 3-stop gradual gradation palette:
    // - On open: briefly flashes opposite theme (Dark Hour Green <-> Kotone Sunset Coral-Pink) then smoothly morphs!
    // - On Q/E: smoothly morphs between WINDOWS (Sunset Coral / Dark Hour Emerald) <-> TRAY (Electric Violet / Teal)
    // Horizontal center-out gradation helpers: Deep vivid edges (0.0 & 1.0) -> Bright glowing lighter center (midStopPos)!
    function palTop(isTray, dh) {
        if (isTray) return dh ? "#F0064E63" : "#F04C1D95";
        return dh ? "#F0066E4B" : "#F0D91B52";
    }
    function palMid(isTray, dh) {
        if (isTray) return dh ? "#F222D3EE" : "#F2A855F7";
        return dh ? "#F234E8A8" : "#F2FF78B4";
    }
    function palBot(isTray, dh) {
        if (isTray) return dh ? "#F4064E63" : "#F44C1D95";
        return dh ? "#F4066E4B" : "#F4D91B52";
    }

    property color baseTop: palTop(false, isDh)
    property color baseMid: palMid(false, isDh)
    property color baseBot: palBot(false, isDh)
    property color sweepTop: palTop(false, isDh)
    property color sweepMid: palMid(false, isDh)
    property color sweepBot: palBot(false, isDh)

    readonly property color targetAccentInk: trayMode
        ? (isDh ? "#0891B2" : "#6D28D9")
        : (isDh ? "#0B7A4D" : "#D93D54")
    readonly property color targetWalletBg: trayMode
        ? (isDh ? "#EC083344" : "#EC2E1065")
        : (isDh ? "#EC0A4D32" : "#EC6B1624")
    readonly property color targetWalletAccent: trayMode
        ? (isDh ? "#22D3EE" : "#A78BFA")
        : (isDh ? "#34D399" : "#FF7E4F")

    property color accentInk: targetAccentInk
    Behavior on accentInk { enabled: win.colorAnimEnabled; ColorAnimation { duration: Dat.Motion.ms(260); easing.type: Easing.OutCubic } }
    property color walletBg: targetWalletBg
    Behavior on walletBg { enabled: win.colorAnimEnabled; ColorAnimation { duration: Dat.Motion.ms(260); easing.type: Easing.OutCubic } }
    property color walletAccent: targetWalletAccent
    Behavior on walletAccent { enabled: win.colorAnimEnabled; ColorAnimation { duration: Dat.Motion.ms(260); easing.type: Easing.OutCubic } }

    // 2-Layer Moving Selection Bar Physics (Fast Pure-White Front + Lagging Electric-Cyan Trail!)
    readonly property real targetBarY: curIdx * 48 + 2
    property real whiteBarY: targetBarY
    Behavior on whiteBarY {
        NumberAnimation { duration: Dat.Motion.ms(95); easing.type: Easing.OutQuint }
    }
    property real lagBarY: targetBarY
    Behavior on lagBarY {
        NumberAnimation { duration: Dat.Motion.ms(225); easing.type: Easing.OutCubic }
    }

    function outfitFile(idx) {
        if (win.isMakoto) {
            return AssetsBaseUrl + "shop/makoto_alt_" + (win.isDh ? "dh" : "blue") + ".png";
        }
        var n = ((idx % 6) + 6) % 6 + 1;
        return AssetsBaseUrl + "shop/kotone_walk_0" + n + "_" + (win.isDh ? "dh" : "pink") + ".png";
    }

    function advanceOutfit() {
        prevOutfitIdx = outfitIdx;
        outfitIdx = (outfitIdx + 1) % 6;
    }

    function pulseCounter(dir) {
        counterTickAnim.stop();
        counterTickY = (dir >= 0 ? 11 : -11);
        counterTickAnim.restart();
    }

    // Unified Left->Right Color Paint + Matching Incoming Double-Chevron (>>) in 100% Pixel-Locked Unison!
    function triggerColorSweep(toTray, isInitialOpen) {
        var dh = win.isDh;
        if (isInitialOpen) {
            // Never draw blank: base starts with deep rich Kotone rose / dark emerald tone
            baseTop = dh ? "#F00B6E4A" : "#F0B8245C";
            baseMid = dh ? "#F2064A32" : "#F28C123E";
            baseBot = dh ? "#F40B6E4A" : "#F4B8245C";
        } else {
            // Hold the previous tab's gradient solidly on the right while the new tab paints over it!
            baseTop = sweepTop;
            baseMid = sweepMid;
            baseBot = sweepBot;
        }
        sweepTop = palTop(toTray, dh);
        sweepMid = palMid(toTray, dh);
        sweepBot = palBot(toTray, dh);

        // Vector color ALWAYS matches the NEW incoming color being drawn!
        chevFaceCol = toTray
            ? (dh ? "#22D3EE" : "#9B6DFF")
            : (dh ? "#18D48E" : "#FF4D7A");
        chevSlabCol = toTray
            ? (dh ? "#085A70" : "#3B178A")
            : (dh ? "#065C3E" : "#B01842");

        colorSweepAnim.stop();
        sweepT = 0.0;
        sweepTrailT = 0.0;
        colorSweepAnim.restart();
    }

    function switchMode(toTray) {
        if (win.trayMode === toTray) return;
        Sfx.play("cursor_shop");
        win.actionIdx = -1;
        // New incoming color + matching-color >> vector sweep Left -> Right in unison!
        triggerColorSweep(toTray, false);
        modeSwapSeq.targetTrayMode = toTray;
        modeSwapSeq.restart();
        spinCircle(toTray ? 1 : -1);
    }

    function setSelection(idx) {
        win.actionIdx = -1;
        if (win.trayMode) {
            win.trayIdx = idx;
        } else {
            Shell.setAltTabIndex(idx);
        }
    }

    function cycleAction(delta) {
        if (!win.curWin) return;
        if (win.actionIdx < 0) {
            win.actionIdx = (delta > 0) ? 0 : 5;
        } else {
            win.actionIdx = (win.actionIdx + delta + 6) % 6;
        }
        Sfx.play("cursor_shop");
        spinCircle(delta);
    }

    function executeAction(idx) {
        if (!win.curWin) return;
        if (idx === 0) {
            Sfx.play("confirm_1");
            var exe = win.curWin.exePath;
            Shell.closeAltTab();
            ActiveWindows.launchNewInstance(exe);
        } else if (idx === 1) {
            Sfx.play("confirm_1");
            if (win.trayMode) {
                Shell.closeAltTab();
                ActiveWindows.openHiddenTrayIcons();
            } else {
                var hMax = win.curWin.hwnd;
                Shell.closeAltTab();
                ActiveWindows.toggleMaximizeWindow(hMax);
            }
        } else if (idx === 2) {
            Sfx.play("confirm_1");
            if (win.trayMode) {
                ActiveWindows.refreshTrayApps();
            } else {
                var hMin = win.curWin.hwnd;
                Shell.closeAltTab();
                ActiveWindows.minimizeWindow(hMin);
            }
        } else if (idx === 3) {
            Sfx.play("confirm_1");
            var exeLoc = win.curWin.exePath;
            Shell.closeAltTab();
            ActiveWindows.openFileLocation(exeLoc);
        } else if (idx === 4) {
            if (win.trayMode) {
                win.switchMode(false);
            } else {
                Sfx.play("cancel");
                ActiveWindows.closeWindow(win.curWin.hwnd);
            }
        } else if (idx === 5) {
            Sfx.play("error");
            ActiveWindows.endTask(win.curWin.pid);
            if (win.trayMode) ActiveWindows.refreshTrayApps();
        }
    }

    function commitSelection() {
        if (win.actionIdx >= 0 && win.curWin) {
            executeAction(win.actionIdx);
            return;
        }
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
            var n = win.activeList.length;
            var dir = 1;
            if (n > 1) {
                var wrapDown = (win.lastCurIdx === n - 1 && win.curIdx === 0);
                var wrapUp = (win.lastCurIdx === 0 && win.curIdx === n - 1);
                if (wrapUp || (!wrapDown && win.curIdx < win.lastCurIdx)) dir = -1;
            }
            win.lastCurIdx = win.curIdx;
            Sfx.play("cursor_shop");
            ensureListVisible();
            pulseCounter(dir);
            spinCircle(dir);
        } else {
            win.lastCurIdx = win.curIdx;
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
        win.y = geo.y + 2;
        win.width = geo.width;
        win.height = geo.height - 2;

        allowAutoClose = false;
        bottomArmed = false;
        trayMode = false;
        trayIdx = 0;
        lastCurIdx = curIdx;
        actionIdx = -1;
        win.modeWhip = 0.0;
        win.tabWipeT = 0.0;
        win.counterTickY = 0.0;
        advanceOutfit();
        if (listFlick) listFlick.contentY = 0;

        // Check if transitioning directly from Alt+Q -> glide S.E.E.S. circle smoothly from Hub center to top-right!
        circleSwapAnim.stop();
        if (Dat.Motion.canConsumeCircle("hub")) {
            circleStartX = Dat.Motion.circleHandoffX;
            circleStartY = Dat.Motion.circleHandoffY;
            circleStartScale = Math.max(0.5, Dat.Motion.circleHandoffR / cornerCircleR);
            circleRingAngle = Dat.Motion.circleHandoffRingAngle;
            circleSpinAnimEnabled = false;
            circleInnerAngle = Dat.Motion.circleHandoffInnerAngle;
            circleSpinAnimEnabled = true;
            circleSwapT = 0.0;
            Dat.Motion.clearCircleHandoff();
            circleSwapAnim.restart();
        } else {
            circleStartX = cornerCircleX;
            circleStartY = cornerCircleY;
            circleStartScale = 1.0;
            circleSwapT = 1.0;
        }

        closeAnim.stop();
        win.enterT = 0.0;
        win.show();
        win.raise();
        WindowHelper.activateOverlay(win);
        keyScope.forceActiveFocus();
        Sfx.play("alttab_open");
        openAnim.restart();
        // Pre-fill deep rose/emerald base immediately (never blank!) and fire the Left->Right sweep
        // once leftShopPanel has slid onto the screen (120ms) so you see the full pass + >> burst!
        colorSweepAnim.stop();
        baseTop = win.isDh ? "#F00B6E4A" : "#F0B8245C";
        baseMid = win.isDh ? "#F2064A32" : "#F28C123E";
        baseBot = win.isDh ? "#F40B6E4A" : "#F4B8245C";
        sweepTop = palTop(false, win.isDh);
        sweepMid = palMid(false, win.isDh);
        sweepBot = palBot(false, win.isDh);
        sweepT = 0.0;
        sweepTrailT = 0.0;
        openSweepTimer.restart();
        auraOpenTimer.restart();
        focusTimer.restart();
        focusRetryTimer.restart();
        graceTimer.restart();
    }

    onIsOpenChanged: {
        if (isOpen) openNow();
        else {
            Dat.Motion.stashCircle("alttab", cornerCircleX, cornerCircleY, cornerCircleR, circleInnerAngle, circleRingAngle);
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

    Connections {
        target: Shell
        function onAltTabCommitRequested() {
            if (win.isOpen) win.commitSelection();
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
        id: focusRetryTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (win.isOpen && !win.active) {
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

    NumberAnimation {
        id: counterTickAnim
        target: win; property: "counterTickY"; to: 0.0
        duration: Dat.Motion.ms(125); easing.type: Easing.OutQuint
    }

    Timer {
        id: openSweepTimer
        interval: 55
        repeat: false
        onTriggered: {
            if (win.visible && win.isOpen && !win.trayMode) {
                win.triggerColorSweep(false, true);
            }
        }
    }

    // Single unified Left -> Right sweep: punchy OutCubic burst matching original >> rocket speed!
    ParallelAnimation {
        id: colorSweepAnim
        NumberAnimation {
            target: win; property: "sweepT"; from: 0.0; to: 1.0
            duration: Dat.Motion.ms(420); easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            PauseAnimation { duration: 62 }
            NumberAnimation {
                target: win; property: "sweepTrailT"; from: 0.0; to: 1.0
                duration: Dat.Motion.ms(420); easing.type: Easing.OutCubic
            }
        }
    }

    NumberAnimation {
        id: circleSwapAnim
        target: win; property: "circleSwapT"; from: 0.0; to: 1.0
        duration: Dat.Motion.ms(245); easing.type: Easing.OutQuint
    }

    Timer {
        id: auraOpenTimer
        interval: 165
        repeat: false
        onTriggered: if (win.visible && win.isOpen) win.fireAuraRing()
    }

    NumberAnimation on circleRingAngle {
        running: win.visible && win.isOpen
        from: 0; to: 360
        duration: 54000
        loops: Animation.Infinite
    }

    // Mode-switch whip: whips list + blades + Kotone echo out -> swaps mode & outfit -> whips back in!
    SequentialAnimation {
        id: modeSwapSeq
        property bool targetTrayMode: false
        NumberAnimation { target: win; property: "modeWhip"; to: 1.0; duration: Dat.Motion.exitMs(135); easing.type: Easing.InCubic }
        ScriptAction {
            script: {
                win.trayMode = modeSwapSeq.targetTrayMode;
                win.advanceOutfit();
                if (win.trayMode) {
                    win.trayIdx = 0;
                    ActiveWindows.refreshTrayApps();
                } else {
                    ActiveWindows.refresh();
                }
            }
        }
        NumberAnimation { target: win; property: "modeWhip"; from: 1.0; to: 0.0; duration: Dat.Motion.ms(195); easing.type: Easing.OutQuint }
    }

    property bool bottomArmed: false

    // Pure-GPU Split-Edge Kinetic Entrance & Exit (ZERO opacity fades!)
    NumberAnimation {
        id: openAnim
        target: win; property: "enterT"; from: 0.0; to: 1.0
        duration: Dat.Motion.ms(185); easing.type: Easing.OutQuint
    }

    SequentialAnimation {
        id: closeAnim
        NumberAnimation {
            target: win; property: "enterT"; to: 0.0
            duration: Dat.Motion.exitMs(155); easing.type: Easing.InCubic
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

    // Zero-hitch VRAM preload of all 6 tiny seasonal Kotone silhouettes (< 0.25 MB total!)
    Item {
        visible: false
        Repeater {
            model: 6
            delegate: Image {
                required property int index
                width: 1; height: 1
                source: win.outfitFile(index)
                cache: true
            }
        }
    }

    Item {
        id: rootWrap
        anchors.fill: parent

        // =====================================================================
        // 1. LEFT DIAGONAL SHOP PANEL (100% PURE GPU — ZERO CPU CANVAS!)
        //    Slides cleanly from off-left edge; top has smooth 3-stop gradation + directional Q/E wipe!
        // =====================================================================
        Item {
            id: leftShopPanel
            x: 0; y: 0
            width: Math.round(win.width * 0.56)
            height: win.height
            z: 0
            transform: Translate { x: -(1.0 - win.enterT) * (leftShopPanel.width + 48) }

            readonly property real splitY: Math.round(win.height * 0.515)

            // 1A. Top Slanted Center-Out Panel: Base Layer (never blank!) + Pixel-Locked Left->Right Reveal Layer!
            Item {
                id: topColorPanel
                x: -60; y: 0
                width: Math.round(win.width * 0.505) + 60
                height: leftShopPanel.splitY
                clip: true
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, 0.048, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                // Base Layer: holds previous color solidly (NEVER blank!)
                Rectangle {
                    anchors.fill: parent
                    antialiasing: true
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: win.baseTop }
                        GradientStop { position: 0.50; color: win.baseMid }
                        GradientStop { position: 1.0; color: win.baseBot }
                    }
                }

                // Incoming Reveal Layer: right edge is locked 1:1 to win.sweepTipX (the >> spearhead!)
                Item {
                    x: 0; y: 0
                    width: Math.max(0, Math.min(topColorPanel.width, win.sweepTipX + 60))
                    height: topColorPanel.height
                    clip: true

                    Rectangle {
                        x: 0; y: 0
                        width: topColorPanel.width
                        height: topColorPanel.height
                        antialiasing: true
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: win.sweepTop }
                            GradientStop { position: 0.50; color: win.sweepMid }
                            GradientStop { position: 1.0; color: win.sweepBot }
                        }
                    }

                    // Continuous Left -> Right bright glow pass locked 1:1 to win.sweepTipX (>> spearhead!)
                    Rectangle {
                        visible: win.sweepT > 0.002 && win.sweepT < 0.998
                        x: (win.sweepTipX + 60) - 210
                        y: 0
                        width: 240
                        height: parent.height
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.00; color: "transparent" }
                            GradientStop { position: 0.48; color: Qt.rgba(win.sweepMid.r, win.sweepMid.g, win.sweepMid.b, 0.72) }
                            GradientStop { position: 0.82; color: "#58FFFFFF" }
                            GradientStop { position: 1.00; color: "transparent" }
                        }
                    }
                }
            }

            // 1B. Bottom Pure-White Slanted Actions Deck (matches exact slant of top panel!)
            Rectangle {
                x: -60
                y: leftShopPanel.splitY
                width: Math.round(win.width * 0.505) + 60 + Math.round(leftShopPanel.splitY * 0.048)
                height: win.height - leftShopPanel.splitY + 4
                color: "#FFFFFF"
                antialiasing: true
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, 0.052, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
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

            // 3. Sliding Scrollable List Area with 2-Layer Lagging Electric-Cyan Trail Bar!
            Item {
                id: listArea
                x: 0
                y: 56
                width: Math.round(win.width * 0.485)
                height: leftShopPanel.splitY - 64
                clip: true

                Flickable {
                    id: listFlick
                    anchors.fill: parent
                    contentWidth: width
                    contentHeight: winCol.implicitHeight + 12
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    transform: Translate { x: -560 * win.modeWhip }
                    Behavior on contentY { NumberAnimation { duration: 120; easing.type: Easing.OutQuint } }

                    WheelHandler {
                        onWheel: event => {
                            var maxY = Math.max(0, listFlick.contentHeight - listFlick.height);
                            listFlick.contentY = Math.max(0, Math.min(maxY, listFlick.contentY - event.angleDelta.y * 0.65));
                        }
                    }

                    // Layer 1 (Behind): Lagging Electric-Cyan Trail Bar stretching across stepped rows!
                    Rectangle {
                        id: cyanTrailBar
                        visible: win.activeList.length > 0
                        readonly property real topEdge: Math.min(win.whiteBarY, win.lagBarY) - 5
                        readonly property real botEdge: Math.max(win.whiteBarY + 44, win.lagBarY + 44)
                        x: 0
                        y: Math.round(topEdge)
                        width: Math.round(win.width * 0.468)
                        height: Math.max(44, Math.round(botEdge - topEdge))
                        color: win.cyanTrail
                        opacity: win.actionIdx >= 0 ? 0.45 : 1.0
                        z: 0
                    }

                    // Layer 2 (Front): Fast Pure-White Active Row Bar
                    Rectangle {
                        id: activeBar
                        visible: win.activeList.length > 0
                        x: 0
                        y: Math.round(win.whiteBarY)
                        width: Math.round(win.width * 0.468)
                        height: 44
                        color: "#FFFFFF"
                        z: 1
                    }

                    Column {
                        id: winCol
                        width: parent.width
                        spacing: 0
                        z: 2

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

            // 4. Bottom-Left Pure White P3R Kinetic Action Blades (TAB cycles all 6! Never collides with WINDOWS!)
            Item {
                x: 0
                y: leftShopPanel.splitY
                width: Math.round(win.width * 0.50)
                height: win.height - y

                Column {
                    x: Math.round(win.width * 0.038)
                    y: 18
                    width: Math.round(win.width * 0.405)
                    spacing: 12

                    // Selected App Header + [TAB] Action Cycle Hint
                    Column {
                        width: parent.width
                        spacing: 5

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
                                width: parent.width - 156
                                text: win.curWin ? win.curWin.title : (win.trayMode ? "No background tray apps" : "No open windows")
                                font.family: Dat.Colors.fontDialogue
                                font.pixelSize: 20
                                font.weight: Font.DemiBold
                                renderType: Text.NativeRendering
                                elide: Text.ElideRight
                                color: win.accentInk
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            // Crisp [TAB] Actions Guide Pill
                            Row {
                                spacing: 5
                                anchors.verticalCenter: parent.verticalCenter
                                Wid.P3RKeycap { keyText: "TAB"; capSize: 20; fontSize: 9; anchors.verticalCenter: parent.verticalCenter }
                                Text {
                                    text: win.actionIdx >= 0 ? "↵ Run" : "Actions"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.Black
                                    font.italic: true
                                    color: win.actionIdx >= 0 ? win.accentInk : "#645660"
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width * 0.92
                            height: 2
                            color: win.accentInk
                        }
                    }

                    // Skewed Sharp P3R Parallelogram Action Blades (2 columns x 3 rows — keyboard-cyclable via TAB!)
                    Grid {
                        width: parent.width
                        columns: 2
                        rowSpacing: 11
                        columnSpacing: 16
                        visible: win.curWin !== null
                        transform: Translate { x: -160 * win.modeWhip }

                        P3RBladeBtn {
                            width: (parent.width - 16) * 0.5
                            label: win.trayMode ? "OPEN APP" : "NEW WINDOW"
                            glyph: "\ue8a7"
                            danger: false
                            focused: win.actionIdx === 0
                            onTriggered: win.executeAction(0)
                        }

                        P3RBladeBtn {
                            width: (parent.width - 16) * 0.5
                            label: win.trayMode ? "WINDOWS TRAY ^" : ((win.curWin && win.curWin.maximized) ? "RESTORE SIZE" : "MAXIMIZE")
                            glyph: win.trayMode ? "\ue70e" : "\ue922"
                            danger: false
                            focused: win.actionIdx === 1
                            onTriggered: win.executeAction(1)
                        }

                        P3RBladeBtn {
                            width: (parent.width - 16) * 0.5
                            label: win.trayMode ? "RESCAN TRAY" : "MINIMIZE"
                            glyph: win.trayMode ? "\ue72c" : "\ue921"
                            danger: false
                            focused: win.actionIdx === 2
                            onTriggered: win.executeAction(2)
                        }

                        P3RBladeBtn {
                            width: (parent.width - 16) * 0.5
                            label: "FILE LOCATION"
                            glyph: "\ue8b7"
                            danger: false
                            focused: win.actionIdx === 3
                            onTriggered: win.executeAction(3)
                        }

                        P3RBladeBtn {
                            width: (parent.width - 16) * 0.5
                            label: win.trayMode ? "BACK TO WINDOWS" : "CLOSE WINDOW"
                            glyph: win.trayMode ? "\ue72b" : "\ue8bb"
                            danger: false
                            focused: win.actionIdx === 4
                            onTriggered: win.executeAction(4)
                        }

                        P3RBladeBtn {
                            width: (parent.width - 16) * 0.5
                            label: "END TASK"
                            glyph: "\ue711"
                            danger: true
                            focused: win.actionIdx === 5
                            onTriggered: win.executeAction(5)
                        }
                    }
                }

                // Bottom-left "Open" Counter + Skewed Native Tray Switcher (synced with modeWhip)
                Row {
                    x: 0
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 20
                    spacing: 22
                    transform: Translate { x: -240 * win.modeWhip }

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

                    P3RBladeBtn {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 16
                        width: 196
                        label: win.trayMode ? "OPEN WINDOWS" : "HIDDEN ICONS"
                        glyph: win.trayMode ? "\ue737" : "\ue70e"
                        danger: false
                        focused: false
                        onTriggered: win.switchMode(!win.trayMode)
                    }
                }
            }
        }

        // =====================================================================
        // 4B. TOP-RIGHT S.E.E.S. CIRCLE EMBLEM + 4-SLOT DUAL-RING AURA BURST!
        //     Tucked behind the bottom-left corner of the TAB 2/3 card; glides seamlessly from/to Alt+Q!
        // =====================================================================
        Item {
            id: seesCircleHost
            readonly property real r: win.cornerCircleR
            readonly property real outerThick: 13
            readonly property real gapPx: 4
            readonly property real innerR: r - outerThick - gapPx
            readonly property real midR: r - outerThick * 0.5

            x: Math.round(win.curCircleX - r)
            y: Math.round(win.curCircleY - r)
            width: r * 2
            height: r * 2
            z: 4
            transform: [
                Scale {
                    origin.x: seesCircleHost.r
                    origin.y: seesCircleHost.r
                    xScale: win.curCircleScale
                    yScale: win.curCircleScale
                },
                Translate {
                    // Only slide from off-right when opened fresh (not handing off from Alt+Q center!)
                    x: (win.circleSwapT > 0.99 && win.circleStartScale < 1.05) ? ((1.0 - win.enterT) * 260) : 0
                }
            ]

            // 4-Slot Pure-GPU Dual-Ring Expanding Circle Aura Pool (kotone_eff_click_rings style!)
            Repeater {
                id: auraRepeater
                model: 4
                delegate: Item {
                    id: auraSlot
                    anchors.fill: parent
                    property real prog: 0.0
                    visible: prog > 0.002 && prog < 0.998

                    function trigger() {
                        slotAnim.restart();
                    }

                    NumberAnimation {
                        id: slotAnim
                        target: auraSlot
                        property: "prog"
                        from: 0.0
                        to: 1.0
                        duration: Dat.Motion.ms(520)
                        easing.type: Easing.Linear
                    }

                    readonly property real invP: 1.0 - prog
                    readonly property real ease: 1.0 - invP * invP * invP
                    readonly property real fade: Math.pow(Math.max(0.0, invP), 1.4)

                    // Main expanding aura ring (Cross-Realm / active accent color!)
                    Rectangle {
                        anchors.centerIn: parent
                        width: seesCircleHost.r * 2
                        height: seesCircleHost.r * 2
                        radius: seesCircleHost.r
                        color: "transparent"
                        border.color: win.walletAccent
                        border.width: Math.max(2, Math.round(7 * (0.45 + 0.55 * auraSlot.invP)))
                        opacity: auraSlot.fade * 0.92
                        antialiasing: true
                        transform: Scale {
                            origin.x: seesCircleHost.r
                            origin.y: seesCircleHost.r
                            xScale: 1.0 + auraSlot.ease * 2.5
                            yScale: 1.0 + auraSlot.ease * 2.5
                        }
                    }

                    // Trailing echo ring (10% behind main ring, thinner bright highlight!)
                    Rectangle {
                        visible: auraSlot.ease > 0.10
                        anchors.centerIn: parent
                        width: seesCircleHost.r * 2
                        height: seesCircleHost.r * 2
                        radius: seesCircleHost.r
                        color: "transparent"
                        border.color: win.isDh ? "#D8FFEC" : "#FFE4F0"
                        border.width: Math.max(1.5, Math.round(3.5 * (0.45 + 0.55 * auraSlot.invP)))
                        opacity: auraSlot.fade * 0.58
                        antialiasing: true
                        transform: Scale {
                            origin.x: seesCircleHost.r
                            origin.y: seesCircleHost.r
                            xScale: 1.0 + Math.max(0.0, auraSlot.ease - 0.10) * 2.0
                            yScale: 1.0 + Math.max(0.0, auraSlot.ease - 0.10) * 2.0
                        }
                    }
                }
            }

            // Static Hollow White S.E.E.S. Outer Ring (same 2-stamp geometry as Alt+Q!)
            Item {
                anchors.fill: parent
                rotation: win.circleRingAngle

                Shape {
                    anchors.fill: parent
                    antialiasing: true
                    vendorExtensionsEnabled: false
                    ShapePath {
                        strokeWidth: seesCircleHost.outerThick
                        strokeColor: "#FFFFFF"
                        fillColor: "transparent"
                        PathAngleArc {
                            centerX: seesCircleHost.r; centerY: seesCircleHost.r
                            radiusX: seesCircleHost.midR; radiusY: seesCircleHost.midR
                            startAngle: 0; sweepAngle: 360
                        }
                    }
                }

                Repeater {
                    model: [45, 225]
                    delegate: Item {
                        required property real modelData
                        x: seesCircleHost.r; y: seesCircleHost.r
                        width: 0; height: 0; rotation: modelData

                        Repeater {
                            model: win.seesChars
                            delegate: Item {
                                required property var modelData
                                width: 0; height: 0
                                rotation: modelData.deg

                                Text {
                                    x: -implicitWidth * 0.5
                                    y: -seesCircleHost.midR - implicitHeight * 0.5
                                    text: modelData.ch
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 8
                                    font.weight: Font.Black
                                    color: win.seesGrey
                                }
                            }
                        }
                    }
                }
            }

            // Static Inner 4-Quadrant Disc (steps exact +/-90 deg OutQuint, fixed scale, zero overshoot!)
            Shape {
                anchors.centerIn: parent
                width: seesCircleHost.innerR * 2
                height: seesCircleHost.innerR * 2
                rotation: win.circleInnerAngle
                transformOrigin: Item.Center
                antialiasing: true
                vendorExtensionsEnabled: false

                Behavior on rotation {
                    enabled: win.circleSpinAnimEnabled
                    NumberAnimation { duration: Dat.Motion.ms(190); easing.type: Easing.OutQuint }
                }

                ShapePath {
                    strokeWidth: 0; strokeColor: "transparent"; fillColor: win.quadMauve
                    PathAngleArc {
                        centerX: seesCircleHost.innerR; centerY: seesCircleHost.innerR
                        radiusX: seesCircleHost.innerR; radiusY: seesCircleHost.innerR
                        startAngle: 0; sweepAngle: 360
                    }
                }
                ShapePath {
                    strokeWidth: 0; strokeColor: "transparent"; fillColor: win.quadLight
                    startX: seesCircleHost.innerR; startY: seesCircleHost.innerR
                    PathLine { x: seesCircleHost.innerR * 2; y: seesCircleHost.innerR }
                    PathAngleArc {
                        centerX: seesCircleHost.innerR; centerY: seesCircleHost.innerR
                        radiusX: seesCircleHost.innerR; radiusY: seesCircleHost.innerR
                        startAngle: 0; sweepAngle: 90; moveToStart: false
                    }
                    PathLine { x: seesCircleHost.innerR; y: seesCircleHost.innerR }
                }
                ShapePath {
                    strokeWidth: 0; strokeColor: "transparent"; fillColor: win.quadLight
                    startX: seesCircleHost.innerR; startY: seesCircleHost.innerR
                    PathLine { x: 0; y: seesCircleHost.innerR }
                    PathAngleArc {
                        centerX: seesCircleHost.innerR; centerY: seesCircleHost.innerR
                        radiusX: seesCircleHost.innerR; radiusY: seesCircleHost.innerR
                        startAngle: 180; sweepAngle: 90; moveToStart: false
                    }
                    PathLine { x: seesCircleHost.innerR; y: seesCircleHost.innerR }
                }
            }
        }

        // =====================================================================
        // 5. TOP-RIGHT SLANTED STATUS CARD (drops from top-right edge + tactile counter tick!)
        // =====================================================================
        Item {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: 12
            anchors.rightMargin: 14
            width: 224
            height: 76
            z: 5
            transform: Translate {
                x: (1.0 - win.enterT) * 260 + 180 * win.modeWhip
            }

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

                    Item {
                        width: parent.width - 56
                        height: 32
                        clip: true

                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: (win.curIdx + 1) + " / " + Math.max(1, win.activeList.length)
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 26
                            font.weight: Font.Bold
                            color: "#FFFFFF"
                            transform: Translate { y: win.counterTickY }
                        }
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

        // =====================================================================
        // 5B. GIANT 2X CEL-SHADED DOUBLE-CHEVRON (>>) DRAWING THE COLOR FROM X=0 & SHOOTING OUT RIGHT!
        //     Strictly UNDER leftShopPanel (z: -1), pixel-locked to win.sweepTipX!
        // =====================================================================
        Item {
            id: doubleChevronWrap
            readonly property bool leadVis: win.sweepT > 0.002 && win.sweepT < 0.998
            readonly property bool trailVis: win.sweepTrailT > 0.002 && win.sweepTrailT < 0.998
            visible: leadVis || trailVis
            x: 0
            y: 0
            width: win.width
            height: Math.round(win.height * 0.515)
            z: -1

            readonly property real trailTipX: -60 + (win.width + 440) * win.sweepTrailT

            // Trailing Chevron (2-Layer Cel-Shaded, staggered 72ms behind lead!)
            Item {
                width: 340; height: parent.height
                visible: doubleChevronWrap.trailVis
                transform: Translate {
                    x: doubleChevronWrap.trailTipX - 356
                }

                Shape {
                    x: -11; y: 12
                    width: parent.width; height: parent.height
                    antialiasing: true
                    vendorExtensionsEnabled: false
                    ShapePath {
                        strokeWidth: 22
                        strokeColor: win.chevSlabCol
                        fillColor: "transparent"
                        capStyle: ShapePath.FlatCap
                        joinStyle: ShapePath.MiterJoin
                        startX: 24; startY: 11
                        PathLine { x: 296; y: doubleChevronWrap.height * 0.50 }
                        PathLine { x: 24;  y: doubleChevronWrap.height - 11 }
                    }
                }

                Shape {
                    anchors.fill: parent
                    antialiasing: true
                    vendorExtensionsEnabled: false
                    ShapePath {
                        strokeWidth: 22
                        strokeColor: win.chevFaceCol
                        fillColor: "transparent"
                        capStyle: ShapePath.FlatCap
                        joinStyle: ShapePath.MiterJoin
                        startX: 24; startY: 11
                        PathLine { x: 296; y: doubleChevronWrap.height * 0.50 }
                        PathLine { x: 24;  y: doubleChevronWrap.height - 11 }
                    }
                }
            }

            // Lead Chevron (2-Layer Cel-Shaded, tip locked 1:1 to win.sweepTipX!)
            Item {
                width: 340; height: parent.height
                visible: doubleChevronWrap.leadVis
                transform: Translate {
                    x: win.sweepTipX - 306
                }

                Shape {
                    x: -13; y: 14
                    width: parent.width; height: parent.height
                    antialiasing: true
                    vendorExtensionsEnabled: false
                    ShapePath {
                        strokeWidth: 26
                        strokeColor: win.chevSlabCol
                        fillColor: "transparent"
                        capStyle: ShapePath.FlatCap
                        joinStyle: ShapePath.MiterJoin
                        startX: 24; startY: 13
                        PathLine { x: 306; y: doubleChevronWrap.height * 0.50 }
                        PathLine { x: 24;  y: doubleChevronWrap.height - 13 }
                    }
                }

                Shape {
                    anchors.fill: parent
                    antialiasing: true
                    vendorExtensionsEnabled: false
                    ShapePath {
                        strokeWidth: 26
                        strokeColor: win.chevFaceCol
                        fillColor: "transparent"
                        capStyle: ShapePath.FlatCap
                        joinStyle: ShapePath.MiterJoin
                        startX: 24; startY: 13
                        PathLine { x: 306; y: doubleChevronWrap.height * 0.50 }
                        PathLine { x: 24;  y: doubleChevronWrap.height - 13 }
                    }
                }
            }
        }

        // =====================================================================
        // 6. BOTTOM-RIGHT PURE-GPU WHITE DIAGONAL BAND + "WINDOWS"/"TRAY" + MULTI-SILHOUETTE KOTONE!
        //    Cleanly bounded to right half so "W" NEVER overlaps "END TASK"!
        // =====================================================================
        Item {
            id: rightStageWrap
            anchors.fill: parent
            z: 2
            transform: Translate {
                x: (1.0 - win.enterT) * (win.width * 0.52)
            }

            // Pure-GPU Slanted Pure-White Diagonal Floor Band (replaces fullscreen CPU Canvas!)
            Rectangle {
                x: Math.round(win.width * 0.505)
                y: Math.round(win.height * 0.815)
                width: Math.round(win.width * 0.56)
                height: Math.round(win.height * 0.30)
                color: "#FFFFFF"
                antialiasing: true
                z: 1
                transform: Rotation { angle: -3.2 }
            }

            // Oversized Black "WINDOWS" / "TRAY" + Prompt (strictly right of x = 52%!)
            Item {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                width: Math.round(win.width * 0.46)
                height: 210
                z: 2
                clip: false
                transform: Translate { x: 260 * win.modeWhip }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: -6
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 56
                    text: win.trayMode ? "TRAY" : "WINDOWS"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: Math.min(144, Math.round(win.width * 0.092))
                    font.weight: Font.Black
                    font.italic: true
                    font.letterSpacing: -5
                    color: win.inkBlack
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 24
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 52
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

            // MULTI-SILHOUETTE STATIC KOTONE (6 official seasonal outfits + offset translucent echo, zero shaking!)
            Image {
                id: echoKotone
                z: 3
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 20
                x: Math.round(win.width * 0.565) - 34
                height: Math.min(520, Math.round(win.height * 0.63))
                width: Math.round(height * (303.0 / 560.0))
                source: win.outfitFile(win.prevOutfitIdx)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                cache: true
                opacity: 0.34
                transform: Translate {
                    x: 190 * win.modeWhip
                }
            }

            Image {
                id: walkingKotone
                z: 4
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 16
                x: Math.round(win.width * 0.565)
                height: Math.min(532, Math.round(win.height * 0.65))
                width: Math.round(height * (303.0 / 560.0))
                source: win.outfitFile(win.outfitIdx)
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                cache: true
                transform: Translate {
                    x: 140 * win.modeWhip
                }
            }
        }

        // Bottom-edge dismiss strip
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

        // =====================================================================
        // KEYBOARD CONTROLLER
        // - Up/Down/W/S: step window list (returns focus to list if an action blade was focused)
        // - Solo TAB / Shift+TAB (or Left/Right when on blades): cycle the 6 bottom Action Blades!
        // - Q / E: switch WINDOWS <-> HIDDEN ICONS (with directional gradation wipe + Kotone outfit swap)
        // - Enter / Space: run focused Action Blade (if actionIdx >= 0) OR switch to selected window!
        // - Esc: unfocus action blade first (if focused), else close Alt+Tab
        // =====================================================================
        FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: true
            z: 30

            Keys.onPressed: event => {
                var n = win.activeList.length;
                if (event.key === Qt.Key_Escape) {
                    if (win.actionIdx >= 0) {
                        win.actionIdx = -1;
                        Sfx.play("cancel");
                    } else {
                        Sfx.play("cancel");
                        Shell.closeAltTab();
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_Q) {
                    win.switchMode(false);
                    event.accepted = true;
                } else if (event.key === Qt.Key_E) {
                    win.switchMode(true);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Tab && !(event.modifiers & Qt.AltModifier)) {
                    win.cycleAction((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Backtab && !(event.modifiers & Qt.AltModifier)) {
                    win.cycleAction(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Right && win.actionIdx >= 0) {
                    win.cycleAction(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Left && win.actionIdx >= 0) {
                    win.cycleAction(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                    if (n > 0) win.setSelection((win.curIdx + 1) % n);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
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

    // Authentic Sharp Zero-Radius Skewed P3R Parallelogram Action Blade (Mouse hover OR TAB keyboard focus!)
    component P3RBladeBtn: Item {
        id: blade
        required property string label
        required property string glyph
        required property bool danger
        property bool focused: false
        signal triggered()

        readonly property bool highlighted: bMa.containsMouse || blade.focused

        height: 36
        property real hoverShift: blade.highlighted ? 8 : 0
        Behavior on hoverShift { NumberAnimation { duration: 115; easing.type: Easing.OutQuint } }

        Item {
            x: blade.hoverShift
            width: parent.width
            height: parent.height

            // Offset kinetic drop-slab (electric cyan when TAB-focused!)
            Rectangle {
                x: -5
                y: 5
                width: parent.width
                height: parent.height - 2
                color: blade.focused ? win.cyanTrail : (blade.danger ? "#FF6B8B" : win.accentInk)
                opacity: blade.highlighted ? 1.0 : 0.72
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
                color: blade.highlighted
                    ? (blade.danger ? "#E11D48" : win.accentInk)
                    : (blade.danger ? "#9F1239" : win.inkBlack)
                antialiasing: true
                Behavior on color { ColorAnimation { duration: 90 } }
                transform: Matrix4x4 {
                    matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                }

                // Razor-sharp left electric-cyan / white accent slash
                Rectangle {
                    x: 0; y: 0
                    width: blade.focused ? 6 : 4
                    height: parent.height
                    color: blade.focused ? win.cyanTrail : (blade.highlighted ? "#FFFFFF" : (blade.danger ? "#FFF033" : win.walletAccent))
                }
            }

            Row {
                anchors.centerIn: parent
                spacing: 8

                Text {
                    text: blade.glyph
                    font.family: Dat.Colors.fontIcons
                    font.pixelSize: 12
                    color: blade.highlighted ? "#FFFFFF" : (blade.danger ? "#FFF033" : win.walletAccent)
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

                Text {
                    visible: blade.focused
                    text: "↵"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 13
                    font.weight: Font.Black
                    color: win.cyanTrail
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

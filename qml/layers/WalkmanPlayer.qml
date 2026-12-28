import QtQuick
import QtQuick.Effects
import "../data" as Dat
import "../widgets" as Wid

// Phase B Rev 2: Cohesive P3R Layered Bright-Pink Media Blade
// - Matches SeesBackdrop & WalkmanDeviceDock exact tonal ramp (deep shadow slab + bright pink face + crisp white leading edge)
// - Bold spinning vinyl/cover disc with white ring, high-contrast dark-ink typography, skewed zero-radius parallelogram transport buttons
// - Fixes MediaBackend.playPause() call & uses Dat.Motion.ms(...) 3x pacing
Window {
    id: win

    title: "P3R Kotone — Walkman"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    visible: false

    width: 446
    height: 144

    property bool kotoneMode: Shell.dialogueHubOpen && Shell.dialogueSubMode === "" && !Shell.calendarOpen
    property bool peekMode: Shell.mediaPeekOpen && !kotoneMode
    property bool shouldShow: kotoneMode || Shell.mediaPeekOpen
    property bool handedOffToSearch: false
    readonly property bool anyHovered: hoverGuard.containsMouse || cdMa.containsMouse || prevMa.containsMouse || ppMa.containsMouse || nextMa.containsMouse

    onAnyHoveredChanged: Shell.setMediaBladeHovered(win.visible && win.anyHovered)
    onVisibleChanged: {
        if (!win.visible) Shell.setMediaBladeHovered(false);
    }

    Connections {
        target: Shell
        function onDialogueActivated() {
            if (win.visible && win.shouldShow) {
                WindowHelper.raiseInteractiveNoFocus(win);
            }
        }
    }

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property string themeSuffix: isDh ? "dh" : "pink"
    // Strictly 2-color, 2-layer P3R blade (matches SeesBackdrop & WalkmanDeviceDock)
    readonly property color facePink: Dat.Colors.brightPink
    readonly property color shadowSlab: isDh ? "#066E4B" : "#C42466"
    readonly property color inkDeep: isDh ? "#072219" : "#220015"
    readonly property color inkSub: isDh ? "#0B3D2C" : "#4A0728"
    readonly property color activeCyan: isDh ? "#4ADE80" : "#00F0FF"

    Timer {
        id: handoffReturnTimer
        // Synced with HubSearchStage's 80ms sibling wake stagger so Walkman lands pixel-locked at morphT=0!
        interval: Math.max(40, Dat.Motion.ms(230) - 80)
        repeat: false
        onTriggered: {
            if (win.shouldShow) {
                var geo = WindowHelper.activeScreenGeometry();
                win.x = geo.x;
                win.y = geo.y + Math.round(geo.height * 0.45);
                bladeWrap.slideX = 0;
                win.show();
                WindowHelper.raiseInteractiveNoFocus(win);
                raiseTimer.restart();
                MediaBackend.refresh();
            }
        }
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x;
        win.y = geo.y + Math.round(geo.height * 0.45);

        closeAnim.stop();
        handoffReturnTimer.stop();
        if (win.handedOffToSearch) {
            // Wait exact duration of HubSearchStage's blade glide-down, then appear pixel-locked right on top!
            win.handedOffToSearch = false;
            handoffReturnTimer.restart();
            return;
        }

        bladeWrap.slideX = -(win.width + 24);
        win.show();
        WindowHelper.raiseInteractiveNoFocus(win);
        raiseTimer.restart();
        MediaBackend.refresh();

        if (win.peekMode) {
            Sfx.play("peek_hud");
            peekAutoHide.restart();
        } else {
            peekAutoHide.stop();
        }
        openAnim.restart();
    }

    Timer {
        id: raiseTimer
        interval: 65
        repeat: false
        onTriggered: {
            if (win.visible && win.shouldShow) {
                WindowHelper.raiseInteractiveNoFocus(win);
            }
        }
    }

    onShouldShowChanged: {
        if (shouldShow) {
            openNow();
        } else {
            peekAutoHide.stop();
            handoffReturnTimer.stop();
            openAnim.stop();
            // When morphing Alt+Q -> Search, hand off immediately to HubSearchStage's gliding pink blade!
            if (Shell.dialogueHubOpen && (Shell.dialogueSubMode === "search" || Shell.searchAppOpen)) {
                win.handedOffToSearch = true;
                closeAnim.stop();
                win.hide();
                return;
            }
            win.handedOffToSearch = false;
            closeAnim.restart();
        }
    }

    onPeekModeChanged: {
        if (win.visible && win.shouldShow) {
            if (peekMode) peekAutoHide.restart();
            else peekAutoHide.stop();
        }
    }

    Timer {
        interval: 1500
        repeat: true
        running: win.visible && win.shouldShow
        onTriggered: MediaBackend.refresh()
    }

    Timer {
        id: peekAutoHide
        interval: 6000
        repeat: false
        onTriggered: {
            if (Shell.mediaPeekOpen && !win.anyHovered) {
                Shell.closeMediaPeek();
            }
        }
    }

    NumberAnimation {
        id: openAnim
        target: bladeWrap
        property: "slideX"
        to: 0
        duration: Dat.Motion.ms(225)
        easing.type: Easing.OutQuint
    }

    SequentialAnimation {
        id: closeAnim
        NumberAnimation {
            target: bladeWrap
            property: "slideX"
            to: -(win.width + 24)
            duration: Dat.Motion.exitMs(205)
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: {
                if (!win.shouldShow) {
                    win.hide();
                    win.closedCompletely();
                }
            }
        }
    }

    // Shared static 128x128 circle mask for spinning album-art disc
    Rectangle {
        id: circleMask
        width: 128
        height: 128
        radius: 64
        color: "#FFFFFF"
        visible: false
        layer.enabled: true
        layer.smooth: true
    }

    Item {
        id: bladeWrap
        anchors.fill: parent
        property real slideX: -(win.width + 24)
        transform: Translate { x: bladeWrap.slideX }

        MouseArea {
            id: hoverGuard
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
            onEntered: peekAutoHide.stop()
            onExited: {
                if (win.peekMode) peekAutoHide.restart();
            }
        }

        // Layer 1: Offset back shadow slab
        Rectangle {
            x: -18
            y: 22
            width: 422
            height: 108
            color: win.shadowSlab
            antialiasing: true
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }

        // Layer 2: Solid flat matte bright-pink blade (strictly 2 colors, 2 layers — zero borders, zero extra stripes!)
        Rectangle {
            id: mainBlade
            x: -12
            y: 12
            width: 422
            height: 108
            color: win.facePink
            clip: true
            antialiasing: true
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }

        // Top Skewed "NOW PLAYING" Tag breaking slightly out of the top frame + [M] P3RKeycap
        Row {
            x: 102
            y: 1
            spacing: 6
            z: 6

            Item {
                width: tagText.implicitWidth + 22
                height: 20

                Rectangle {
                    anchors.fill: parent
                    color: win.inkDeep
                    border.color: "#FFFFFF"
                    border.width: 1
                    transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                }

                Text {
                    id: tagText
                    anchors.centerIn: parent
                    text: MediaBackend.playing ? "NOW PLAYING" : "MEDIA BLADE"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 10
                    font.weight: Font.Black
                    font.italic: true
                    font.letterSpacing: 1.1
                    color: "#FFFFFF"
                }
            }

            Wid.P3RKeycap {
                keyText: "M"
                capSize: 20
                fontSize: 11
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // Crisp Foreground Content Row
        Row {
            x: 16
            y: 26
            width: 374
            height: 82
            spacing: 14
            z: 4

            // Left: Bold 76x76 Spinning Album-Art Disc with Crisp White Ring + Deep Plum Drop
            Item {
                width: 76
                height: 76
                anchors.verticalCenter: parent.verticalCenter
                scale: cdMa.containsMouse ? 0.93 : 1.0
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }

                // Hard offset disc shadow
                Rectangle {
                    x: 4; y: 4
                    width: parent.width; height: parent.height
                    radius: width * 0.5
                    color: win.inkDeep
                    antialiasing: true
                }

                Item {
                    id: cdSpin
                    anchors.fill: parent
                    rotation: 0

                    NumberAnimation on rotation {
                        running: win.visible && win.shouldShow && MediaBackend.playing
                        from: 0
                        to: 360
                        duration: 9500
                        loops: Animation.Infinite
                    }

                    // Crisp white outer ring
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -3
                        radius: width * 0.5
                        color: "#FFFFFF"
                        antialiasing: true
                    }

                    Image {
                        anchors.fill: parent
                        visible: MediaBackend.coverUrl !== ""
                        source: MediaBackend.coverUrl
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        mipmap: true
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: circleMask
                        }
                    }

                    Rectangle {
                        visible: MediaBackend.coverUrl === ""
                        anchors.fill: parent
                        radius: width * 0.5
                        color: win.inkDeep
                        antialiasing: true

                        Image {
                            anchors.centerIn: parent
                            width: 36
                            height: 36
                            source: AssetsBaseUrl + "audio/music_note_" + win.themeSuffix + ".png"
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                    }

                    // Center spindle hole
                    Rectangle {
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        radius: 8
                        color: win.inkDeep
                        border.color: "#FFFFFF"
                        border.width: 2
                        antialiasing: true
                    }
                }

                // Hover Play/Pause overlay
                Rectangle {
                    anchors.fill: parent
                    radius: width * 0.5
                    color: "#B8220015"
                    opacity: cdMa.containsMouse ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 110 } }

                    Text {
                        anchors.centerIn: parent
                        text: MediaBackend.playing ? "\ue769" : "\ue768"
                        font.family: Dat.Colors.fontIcons
                        font.pixelSize: 22
                        color: "#FFFFFF"
                    }
                }

                MouseArea {
                    id: cdMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        Sfx.play("confirm_1");
                        MediaBackend.playPause();
                        if (win.peekMode) peekAutoHide.restart();
                    }
                }
            }

            // Right: High-Contrast Dark Ink Track Title + Italic Artist + Skewed Parallelogram Transport Blades
            Column {
                width: parent.width - 92
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                // Scrolling Title Marquee (large bold dark ink on bright pink!)
                Item {
                    id: titleClip
                    width: parent.width
                    height: 24
                    clip: true

                    Text {
                        id: titleTxt
                        text: MediaBackend.hasMedia ? MediaBackend.title : "No Media Playing"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 17
                        font.weight: Font.Black
                        color: win.inkDeep
                        anchors.verticalCenter: parent.verticalCenter
                        property real scrollX: 0
                        transform: Translate { x: titleTxt.scrollX }

                        SequentialAnimation on scrollX {
                            running: win.visible && win.shouldShow && titleTxt.implicitWidth > titleClip.width
                            loops: Animation.Infinite
                            PauseAnimation { duration: 1600 }
                            NumberAnimation {
                                to: -(titleTxt.implicitWidth - titleClip.width + 18)
                                duration: Math.max(1800, (titleTxt.implicitWidth - titleClip.width) * 26)
                                easing.type: Easing.Linear
                            }
                            PauseAnimation { duration: 1400 }
                            NumberAnimation { to: 0; duration: 450; easing.type: Easing.OutQuad }
                        }
                    }
                }

                // Artist Line
                Text {
                    width: parent.width
                    text: MediaBackend.hasMedia ? (MediaBackend.artist || " ") : "Press Alt+M anytime to peek"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    font.italic: true
                    elide: Text.ElideRight
                    color: win.inkSub
                }

                // Skewed Sharp Zero-Radius Parallelogram Transport Buttons
                Row {
                    spacing: 10
                    topPadding: 3

                    // Previous (dark ink blade, inverts on hover)
                    Item {
                        width: 40; height: 26

                        Rectangle {
                            anchors.fill: parent
                            color: prevMa.containsMouse ? "#FFFFFF" : win.inkDeep
                            border.color: prevMa.containsMouse ? win.activeCyan : "#FFFFFF"
                            border.width: 1.5
                            antialiasing: true
                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "\ue892"
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 13
                            color: prevMa.containsMouse ? win.inkDeep : "#FFFFFF"
                        }

                        MouseArea {
                            id: prevMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Sfx.play("confirm_1");
                                MediaBackend.prevTrack();
                                if (win.peekMode) peekAutoHide.restart();
                            }
                        }
                    }

                    // Play / Pause (crisp white primary blade, inverts to dark ink + cyan edge on hover)
                    Item {
                        width: 58; height: 26

                        Rectangle {
                            anchors.fill: parent
                            color: ppMa.containsMouse ? win.inkDeep : "#FFFFFF"
                            border.color: ppMa.containsMouse ? win.activeCyan : win.inkDeep
                            border.width: 1.5
                            antialiasing: true
                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: MediaBackend.playing ? "\ue769" : "\ue768"
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 14
                            color: ppMa.containsMouse ? "#FFFFFF" : win.inkDeep
                        }

                        MouseArea {
                            id: ppMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Sfx.play("confirm_1");
                                MediaBackend.playPause();
                                if (win.peekMode) peekAutoHide.restart();
                            }
                        }
                    }

                    // Next (dark ink blade, inverts on hover)
                    Item {
                        width: 40; height: 26

                        Rectangle {
                            anchors.fill: parent
                            color: nextMa.containsMouse ? "#FFFFFF" : win.inkDeep
                            border.color: nextMa.containsMouse ? win.activeCyan : "#FFFFFF"
                            border.width: 1.5
                            antialiasing: true
                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: "\ue893"
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 13
                            color: nextMa.containsMouse ? win.inkDeep : "#FFFFFF"
                        }

                        MouseArea {
                            id: nextMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Sfx.play("confirm_1");
                                MediaBackend.nextTrack();
                                if (win.peekMode) peekAutoHide.restart();
                            }
                        }
                    }
                }
            }
        }
    }
}

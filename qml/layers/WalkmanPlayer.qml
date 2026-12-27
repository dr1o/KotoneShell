import QtQuick
import QtQuick.Effects
import "../data" as Dat

// Phase 5B (Vector Edition): Sleek P3R FeMC Skewed Media Blade
// - Pure 4x MSAA vector geometry matching Dialogue Hub, Search & Config 1-to-1
// - Uses FeMC's exact plum/pink tonal ramp, real select_bar gradient, & FeMC music_note fallback
// - Slides smoothly in/out from the LEFT edge into the mid-left zone; 0 MB idle!
Window {
    id: win

    title: "P3R Kotone — Walkman"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    visible: false

    width: 426
    height: 132

    property bool kotoneMode: Shell.dialogueHubOpen && Shell.dialogueSubMode === "" && !Shell.calendarOpen
    property bool peekMode: Shell.mediaPeekOpen && !kotoneMode
    property bool shouldShow: kotoneMode || Shell.mediaPeekOpen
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

    readonly property string themeSuffix: Dat.Colors.darkHour ? "dh" : "pink"
    readonly property color backSlab: Dat.Colors.darkHour ? "#149460" : "#E5467D"
    readonly property color borderCol: Dat.Colors.darkHour ? "#3CE896" : "#FA508B"
    readonly property color fillTop: Dat.Colors.darkHour ? "#FF0B291F" : "#FF2E0519"
    readonly property color fillBot: Dat.Colors.darkHour ? "#FF0B291F" : "#FF2E0519"
    readonly property color inkPrimary: Dat.Colors.darkHour ? "#F0FCF6" : "#FCF0F4"
    readonly property color inkAccent: Dat.Colors.darkHour ? "#64FFBE" : "#FF85B3"
    readonly property color pillBg: Dat.Colors.darkHour ? "#ECFDF5" : "#FFF1F8"
    readonly property color inkDark: Dat.Colors.darkHour ? "#0A261D" : "#220015"
    readonly property color btnBg: Dat.Colors.darkHour ? "#88103126" : "#8834061C"
    readonly property color btnHover: Dat.Colors.darkHour ? "#CC1B5440" : "#CC661138"

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        // Flush to LEFT edge in the open mid-left zone right above Kotone's nameplate
        win.x = geo.x;
        win.y = geo.y + Math.round(geo.height * 0.46);

        bladeWrap.slideX = -win.width;
        bladeWrap.opacity = 0.0;

        closeAnim.stop();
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

    // Re-raise above DialogueHub after DialogueHub's 35ms focusTimer brings Kotone to foreground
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
            openAnim.stop();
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

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: bladeWrap; property: "slideX"; to: 0; duration: 215; easing.type: Easing.OutExpo }
        NumberAnimation { target: bladeWrap; property: "opacity"; to: 1.0; duration: 150; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: bladeWrap; property: "slideX"; to: -win.width; duration: 140; easing.type: Easing.InCubic }
            NumberAnimation { target: bladeWrap; property: "opacity"; to: 0.0; duration: 115 }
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

    // Shared static 128x128 circle mask for the spinning album-art CD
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
        opacity: 0.0
        property real slideX: -win.width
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

        // Offset saturated FeMC pink / Dark Hour emerald back-slab
        Rectangle {
            x: -16
            y: 17
            width: 404
            height: 102
            color: win.backSlab
            opacity: 1.0
            antialiasing: true
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.14, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
        }

        // Main skewed deep plum -> berry vector blade (4x MSAA smooth!)
        Rectangle {
            id: mainBlade
            x: -10
            y: 10
            width: 404
            height: 102
            border.color: win.borderCol
            border.width: 2
            clip: true
            antialiasing: true
            gradient: Gradient {
                GradientStop { position: 0.0; color: win.fillTop }
                GradientStop { position: 1.0; color: win.fillBot }
            }
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.14, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }

            // FeMC real gradient bar along the top edge
            Image {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 4
                source: AssetsBaseUrl + "search/select_bar_" + win.themeSuffix + ".png"
                fillMode: Image.Stretch
                smooth: true
                cache: false
            }
        }

        // Unskewed crisp foreground content (zero clipping, ample room!)
        Row {
            x: 16
            y: 22
            width: 356
            height: 78
            spacing: 14

            // Left: Spinning 72x72 Album-Art Disc (click to Play/Pause!)
            Item {
                width: 72
                height: 72
                anchors.verticalCenter: parent.verticalCenter
                scale: cdMa.containsMouse ? 0.92 : 1.0
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutQuad } }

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

                    // Subtle outer rim ring
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -2
                        radius: 38
                        color: "transparent"
                        border.color: win.borderCol
                        border.width: 2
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
                        radius: 36
                        color: win.inkDark
                        antialiasing: true

                        Image {
                            anchors.centerIn: parent
                            width: 34
                            height: 34
                            source: AssetsBaseUrl + "audio/music_note_" + win.themeSuffix + ".png"
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                    }

                    // Center vinyl spindle hole
                    Rectangle {
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        radius: 7
                        color: win.inkDark
                        border.color: win.pillBg
                        border.width: 2
                        antialiasing: true
                    }
                }

                // Hover Play/Pause overlay
                Rectangle {
                    anchors.fill: parent
                    radius: 36
                    color: "#99220015"
                    opacity: cdMa.containsMouse ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 110 } }

                    Text {
                        anchors.centerIn: parent
                        text: MediaBackend.playing ? "\ue769" : "\ue768"
                        font.family: Dat.Colors.fontIcons
                        font.pixelSize: 20
                        color: "#FFFFFF"
                    }
                }

                MouseArea {
                    id: cdMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        MediaBackend.togglePlayPause();
                        if (win.peekMode) peekAutoHide.restart();
                    }
                }
            }

            // Right: Track Title Marquee + Artist + Sleek Transport Controls
            Column {
                width: parent.width - 86
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                // Scrolling Title Marquee
                Item {
                    id: titleClip
                    width: parent.width
                    height: 22
                    clip: true

                    Text {
                        id: titleTxt
                        text: MediaBackend.hasMedia ? MediaBackend.title : "No Media Playing"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: win.inkPrimary
                        anchors.verticalCenter: parent.verticalCenter
                        property real scrollX: 0
                        transform: Translate { x: titleTxt.scrollX }

                        SequentialAnimation on scrollX {
                            running: win.visible && win.shouldShow && titleTxt.implicitWidth > titleClip.width
                            loops: Animation.Infinite
                            PauseAnimation { duration: 1600 }
                            NumberAnimation {
                                to: -(titleTxt.implicitWidth - titleClip.width + 16)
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
                    text: MediaBackend.hasMedia ? (MediaBackend.artist || " ") : " "
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.italic: true
                    elide: Text.ElideRight
                    color: win.inkAccent
                }

                // Transport Buttons (Prev / Play-Pause / Next)
                Row {
                    spacing: 8

                    // Previous
                    Rectangle {
                        width: 34; height: 26; radius: 3; antialiasing: true
                        color: prevMa.containsMouse ? win.btnHover : win.btnBg
                        border.color: "#44FA508B"

                        Text {
                            anchors.centerIn: parent
                            text: "\ue892"
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 13
                            color: win.inkPrimary
                        }
                        MouseArea {
                            id: prevMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                MediaBackend.prevTrack();
                                if (win.peekMode) peekAutoHide.restart();
                            }
                        }
                    }

                    // Inverted Blush-White Play / Pause Pill
                    Rectangle {
                        width: 48; height: 26; radius: 3; antialiasing: true
                        color: ppMa.containsMouse ? win.borderCol : win.pillBg
                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: MediaBackend.playing ? "\ue769" : "\ue768"
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 13
                            color: ppMa.containsMouse ? "#FFFFFF" : win.inkDark
                        }
                        MouseArea {
                            id: ppMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                MediaBackend.togglePlayPause();
                                if (win.peekMode) peekAutoHide.restart();
                            }
                        }
                    }

                    // Next
                    Rectangle {
                        width: 34; height: 26; radius: 3; antialiasing: true
                        color: nextMa.containsMouse ? win.btnHover : win.btnBg
                        border.color: "#44FA508B"

                        Text {
                            anchors.centerIn: parent
                            text: "\ue893"
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 13
                            color: win.inkPrimary
                        }
                        MouseArea {
                            id: nextMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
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

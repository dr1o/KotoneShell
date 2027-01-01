import QtQuick
import QtQuick.Shapes
import KotoneExplorer 1.0
import "../data" as Dat
import "../widgets" as Wid

// P3R Title-Screen "S.E.E.S." This PC Greeting Stage
// - Left: Hot-pink vertical accent bar + giant stacked white "S.E.E.S. / THIS PC" typography
// - Right: Blank Pink Kotone standing by the moonlit classroom window (60 FPS title_loop PNG sequence!)
// - Bottom-Left: Equal keyboard + mouse Drives & Pinned Quick Access cards
Item {
    id: home

    property bool active: true
    property var drives: Explorer.drives
    property var pins: Explorer.quickPins
    property int focusSection: 0 // 0 = Drives, 1 = Quick Access Pins
    property int driveIdx: 0
    property int pinIdx: 0

    signal openPath(string targetPath)

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property bool isMakoto: Dat.Colors.makoto
    readonly property color accentBar: isDh ? "#10B981" : (isMakoto ? "#1E90FF" : "#FF4D88")
    readonly property color cyanPop: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color skyTop: isDh ? "#05221B" : (isMakoto ? "#0B296E" : "#122B78")
    readonly property color skyMid: isDh ? "#0B4D3C" : (isMakoto ? "#1953BA" : "#2258BF")
    readonly property color skyLow: isDh ? "#072B23" : (isMakoto ? "#0E2D6E" : "#16337A")
    readonly property color sillDark: isDh ? "#041410" : "#09132B"

    function activateSelection() {
        if (focusSection === 0 && drives && driveIdx >= 0 && driveIdx < drives.length) {
            Sfx.play("confirm_2");
            openPath(drives[driveIdx].path);
            return true;
        }
        if (focusSection === 1 && pins && pinIdx >= 0 && pinIdx < pins.length) {
            Sfx.play("confirm_2");
            openPath(pins[pinIdx].path);
            return true;
        }
        return false;
    }

    function handleKey(event) {
        if (!active) return false;
        const dLen = drives ? drives.length : 0;
        const pLen = pins ? pins.length : 0;

        if (event.key === Qt.Key_Right || event.key === Qt.Key_D) {
            if (focusSection === 0 && dLen > 0) {
                driveIdx = (driveIdx + 1) % dLen;
                Sfx.play("cursor_menu");
                return true;
            }
            if (focusSection === 1 && pLen > 0) {
                pinIdx = (pinIdx + 1) % pLen;
                Sfx.play("cursor_menu");
                return true;
            }
        }
        if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
            if (focusSection === 0 && dLen > 0) {
                driveIdx = (driveIdx - 1 + dLen) % dLen;
                Sfx.play("cursor_menu");
                return true;
            }
            if (focusSection === 1 && pLen > 0) {
                pinIdx = (pinIdx - 1 + pLen) % pLen;
                Sfx.play("cursor_menu");
                return true;
            }
        }
        if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
            if (focusSection === 0 && pLen > 0) {
                focusSection = 1;
                pinIdx = Math.min(pinIdx, pLen - 1);
                Sfx.play("cursor_menu");
                return true;
            }
        }
        if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
            if (focusSection === 1 && dLen > 0) {
                focusSection = 0;
                driveIdx = Math.min(driveIdx, dLen - 1);
                Sfx.play("cursor_menu");
                return true;
            }
        }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_F) {
            return activateSelection();
        }
        return false;
    }

    // =========================================================================
    // 1. MOONLIT CLASSROOM WINDOW BACKDROP (Exact P3R Title Screen Mood!)
    // =========================================================================
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: home.skyTop }
            GradientStop { position: 0.55; color: home.skyMid }
            GradientStop { position: 1.0; color: home.skyLow }
        }
    }

    // Luminous Full Moon behind the classroom window panes
    Item {
        anchors.fill: parent
        clip: true

        // Outer soft moonlight halo
        Rectangle {
            readonly property real moonR: Math.min(parent.width, parent.height) * 0.64
            x: parent.width * 0.64 - moonR * 0.5
            y: parent.height * 0.36 - moonR * 0.5
            width: moonR
            height: moonR
            radius: moonR * 0.5
            color: home.isDh ? "#2664FFBE" : "#30C8E8FF"
            antialiasing: true
        }

        // Crisp Full Moon disc
        Rectangle {
            readonly property real moonD: Math.min(parent.width, parent.height) * 0.52
            x: parent.width * 0.65 - moonD * 0.5
            y: parent.height * 0.35 - moonD * 0.5
            width: moonD
            height: moonD
            radius: moonD * 0.5
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: home.isDh ? "#D8FFF0" : "#F5FAFF" }
                GradientStop { position: 0.65; color: home.isDh ? "#9EEFD0" : "#C4E2FF" }
                GradientStop { position: 1.0; color: home.isDh ? "#58C8A0" : "#89BDF7" }
            }
            antialiasing: true
        }

        // Angled Classroom Window Mullions (Perspective Tilted Grid)
        Item {
            anchors.fill: parent
            rotation: -7
            transformOrigin: Item.Center

            // Vertical window beams
            Rectangle { x: parent.width * 0.21; y: -80; width: 12; height: parent.height + 220; color: home.sillDark; opacity: 0.86 }
            Rectangle { x: parent.width * 0.44; y: -80; width: 18; height: parent.height + 220; color: home.sillDark; opacity: 0.94 }
            Rectangle { x: parent.width * 0.69; y: -80; width: 14; height: parent.height + 220; color: home.sillDark; opacity: 0.90 }
            // Horizontal transom bar
            Rectangle { x: -80; y: parent.height * 0.34; width: parent.width + 200; height: 18; color: home.sillDark; opacity: 0.92 }
        }

        // Right-edge dark classroom curtain silhouette
        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            width: parent.width * 0.14
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#2806122B" }
                GradientStop { position: 0.35; color: "#BB091633" }
                GradientStop { position: 1.0; color: "#F2060D21" }
            }
        }

        // Bottom dark windowsill bar grounding Kotone
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 76
            color: home.sillDark
            opacity: 0.92
        }
    }

    // =========================================================================
    // 2. RIGHT SIDE: 60 FPS 3D BLANK PINK KOTONE STANDING BY THE WINDOW
    // =========================================================================
    KotoneLoopPlayer {
        id: titleKotone
        clipName: "title_loop"
        playing: home.active && home.visible
        fillMode: KotoneLoopPlayer.AlignBottomFit
        anchors.right: parent.right
        anchors.rightMargin: Math.round(parent.width * 0.13)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -24
        width: Math.max(220, Math.round(parent.height * 0.28))
        height: Math.round(parent.height * 0.88)
        z: 3
    }

    // =========================================================================
    // 3. LEFT HERO: HOT-PINK BAR + STACKED "S.E.E.S. / THIS PC" TITLE
    // =========================================================================
    Item {
        id: titleBlock
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.topMargin: 72
        width: Math.min(parent.width * 0.60, 740)
        height: 248
        z: 4

        // Signature Hot-Pink Vertical Accent Bar flush left
        Rectangle {
            x: 0
            y: 26
            width: 34
            height: 196
            color: home.accentBar
        }

        Column {
            x: 48
            y: 0
            spacing: -14

            Row {
                spacing: 12
                Text {
                    text: "Kotone Explorer"
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 22
                    font.weight: Font.Black
                    font.letterSpacing: 0.8
                    color: "#FFFFFF"
                    renderType: Text.NativeRendering
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: hostLbl.implicitWidth + 14
                    height: 20
                    color: home.accentBar
                    Text {
                        id: hostLbl
                        anchors.centerIn: parent
                        text: Explorer.computerName.toUpperCase()
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 11
                        font.weight: Font.Black
                        color: "#FFFFFF"
                    }
                }
            }

            Item { width: 1; height: 14 }

            Text {
                text: "S.E.E.S."
                font.family: Dat.Colors.fontDisplay
                font.pixelSize: 92
                font.weight: Font.Black
                font.letterSpacing: -3
                color: "#FFFFFF"
                renderType: Text.NativeRendering
            }

            Text {
                text: "THIS PC"
                font.family: Dat.Colors.fontDisplay
                font.pixelSize: 78
                font.weight: Font.Black
                font.letterSpacing: -2
                color: Qt.rgba(1, 1, 1, 0.92)
                renderType: Text.NativeRendering
            }
        }
    }

    // =========================================================================
    // 4. DRIVES & PINNED QUICK ACCESS DECK (BOTTOM-LEFT, KEYBOARD + MOUSE!)
    // =========================================================================
    Column {
        id: deckCol
        anchors.left: parent.left
        anchors.leftMargin: 48
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 72
        anchors.right: titleKotone.left
        anchors.rightMargin: 28
        spacing: 20
        z: 5

        // ── SECTION A: INSTALLED DRIVES (C:, D:, WALKMAN, etc.) ──
        Column {
            width: parent.width
            spacing: 10

            Row {
                spacing: 10
                Rectangle {
                    width: 6
                    height: 16
                    color: home.focusSection === 0 ? home.cyanPop : home.accentBar
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "DEVICES & DRIVES"
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 13
                    font.weight: Font.Black
                    font.letterSpacing: 2.2
                    color: "#FFFFFF"
                }
                Text {
                    text: "(" + (home.drives ? home.drives.length : 0) + ")"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: home.cyanPop
                }
            }

            Flow {
                width: parent.width
                spacing: 14

                Repeater {
                    model: home.drives
                    delegate: Item {
                        id: driveCard
                        required property var modelData
                        required property int index

                        readonly property bool isFocused: home.focusSection === 0 && home.driveIdx === index
                        width: Math.min(286, Math.max(228, (deckCol.width - 28) / Math.min(3, Math.max(1, home.drives.length))))
                        height: 92

                        // Solid saturated offset shadow slab (zero blur!)
                        Rectangle {
                            x: driveCard.isFocused ? 7 : 4
                            y: driveCard.isFocused ? 7 : 4
                            width: parent.width
                            height: parent.height
                            color: driveCard.isFocused ? home.accentBar : "#CC070C1C"
                            Behavior on x { NumberAnimation { duration: Dat.Motion.ms(90); easing.type: Easing.OutQuint } }
                            Behavior on y { NumberAnimation { duration: Dat.Motion.ms(90); easing.type: Easing.OutQuint } }
                        }

                        // Card face (Polarity-inverted pure white when focused, deep plum-navy otherwise)
                        Rectangle {
                            anchors.fill: parent
                            color: driveCard.isFocused ? "#FFFFFF" : "#EB150718"
                            border.width: driveCard.isFocused ? 0 : 1
                            border.color: Qt.rgba(1, 1, 1, 0.16)

                            // Crisp Electric-Cyan top accent lip on active drive
                            Rectangle {
                                visible: driveCard.isFocused
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 5
                                color: home.cyanPop
                            }

                            Column {
                                anchors.fill: parent
                                anchors.margins: 12
                                anchors.topMargin: driveCard.isFocused ? 13 : 11
                                spacing: 7

                                Row {
                                    width: parent.width
                                    spacing: 8

                                    // Skewed Drive Letter Badge
                                    Rectangle {
                                        width: 36
                                        height: 24
                                        color: driveCard.isFocused ? "#150718" : home.accentBar
                                        Text {
                                            anchors.centerIn: parent
                                            text: driveCard.modelData.letter
                                            font.family: Dat.Colors.fontDisplay
                                            font.pixelSize: 13
                                            font.weight: Font.Black
                                            color: "#FFFFFF"
                                        }
                                    }

                                    Column {
                                        width: parent.width - 110
                                        spacing: 0
                                        Text {
                                            width: parent.width
                                            elide: Text.ElideRight
                                            text: driveCard.modelData.label
                                            font.family: Dat.Colors.fontDisplay
                                            font.pixelSize: 15
                                            font.weight: Font.Black
                                            color: driveCard.isFocused ? "#150718" : "#FFFFFF"
                                        }
                                        Text {
                                            text: driveCard.modelData.kind + (driveCard.modelData.fs ? (" · " + driveCard.modelData.fs) : "")
                                            font.family: Dat.Colors.fontUI
                                            font.pixelSize: 10
                                            font.weight: Font.Bold
                                            color: driveCard.isFocused ? "#781A49" : "#B8A2B8"
                                        }
                                    }
                                }

                                // P3R HP/SP-Style Capacity Gauge
                                Rectangle {
                                    width: parent.width
                                    height: 8
                                    color: driveCard.isFocused ? "#E5DCE5" : "#2D1630"
                                    Rectangle {
                                        width: Math.max(4, Math.round(parent.width * driveCard.modelData.usedRatio))
                                        height: parent.height
                                        color: driveCard.modelData.lowSpace
                                            ? "#FF3358"
                                            : (driveCard.isFocused ? home.accentBar : home.cyanPop)
                                    }
                                }

                                Text {
                                    text: driveCard.modelData.freeText + " free of " + driveCard.modelData.totalText
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    color: driveCard.isFocused ? "#2D0E21" : "#FCE9A8"
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                if (home.focusSection !== 0 || home.driveIdx !== index) {
                                    home.focusSection = 0;
                                    home.driveIdx = index;
                                    Sfx.play("cursor_menu");
                                }
                            }
                            onClicked: {
                                Sfx.play("confirm_2");
                                home.openPath(driveCard.modelData.path);
                            }
                        }
                    }
                }
            }
        }

        // ── SECTION B: QUICK ACCESS PINS ──
        Column {
            width: parent.width
            spacing: 10

            Row {
                spacing: 10
                Rectangle {
                    width: 6
                    height: 16
                    color: home.focusSection === 1 ? home.cyanPop : home.accentBar
                    anchors.verticalCenter: parent.verticalCenter
                }
                Text {
                    text: "QUICK ACCESS"
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 13
                    font.weight: Font.Black
                    font.letterSpacing: 2.2
                    color: "#FFFFFF"
                }
            }

            Flow {
                width: parent.width
                spacing: 10

                Repeater {
                    model: home.pins
                    delegate: Item {
                        id: pinChip
                        required property var modelData
                        required property int index

                        readonly property bool isFocused: home.focusSection === 1 && home.pinIdx === index
                        width: Math.max(138, pinLabel.implicitWidth + 68)
                        height: 40

                        Rectangle {
                            x: pinChip.isFocused ? 5 : 3
                            y: pinChip.isFocused ? 5 : 3
                            width: parent.width
                            height: parent.height
                            color: pinChip.isFocused ? home.accentBar : "#A8060B18"
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: pinChip.isFocused ? "#FFFFFF" : "#E617081B"
                            border.width: pinChip.isFocused ? 0 : 1
                            border.color: Qt.rgba(1, 1, 1, 0.14)

                            Rectangle {
                                visible: pinChip.isFocused
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 4
                                color: home.cyanPop
                            }

                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 10
                                spacing: 8

                                Rectangle {
                                    width: 38
                                    height: 20
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: pinChip.isFocused ? home.accentBar : "#2E122B"
                                    Text {
                                        anchors.centerIn: parent
                                        text: pinChip.modelData.tag || "PIN"
                                        font.family: Dat.Colors.fontDisplay
                                        font.pixelSize: 9
                                        font.weight: Font.Black
                                        color: "#FFFFFF"
                                    }
                                }

                                Text {
                                    id: pinLabel
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: pinChip.modelData.label
                                    font.family: Dat.Colors.fontDisplay
                                    font.pixelSize: 13
                                    font.weight: Font.Bold
                                    color: pinChip.isFocused ? "#150718" : "#FCF0F4"
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: {
                                if (home.focusSection !== 1 || home.pinIdx !== index) {
                                    home.focusSection = 1;
                                    home.pinIdx = index;
                                    Sfx.play("cursor_menu");
                                }
                            }
                            onClicked: {
                                Sfx.play("confirm_2");
                                home.openPath(pinChip.modelData.path);
                            }
                        }
                    }
                }
            }
        }
    }

    // Bottom-Left Minimal Stamp (Echoes ATLUS bottom-left mark)
    Column {
        anchors.left: parent.left
        anchors.leftMargin: 48
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        spacing: 1
        z: 5

        Text {
            text: "S.E.E.S. // FILE TERMINAL"
            font.family: Dat.Colors.fontDisplay
            font.pixelSize: 14
            font.weight: Font.Black
            font.letterSpacing: 2.5
            color: "#FFFFFF"
        }
        Text {
            text: "USER: " + Explorer.userName.toUpperCase() + "  ·  QT6 NATIVE WIN32 ENGINE"
            font.family: Dat.Colors.fontUI
            font.pixelSize: 10
            font.weight: Font.Bold
            color: Qt.rgba(1, 1, 1, 0.56)
        }
    }

    // Bottom-Right P3R Guide Strip
    Column {
        anchors.right: parent.right
        anchors.rightMargin: 28
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 16
        spacing: 6
        z: 5

        Text {
            anchors.right: parent.right
            text: "Where would you like to explore?"
            font.family: Dat.Colors.fontDialogue
            font.pixelSize: 16
            font.italic: true
            color: "#FFFFFF"
        }

        Rectangle {
            width: Math.max(260, homeGuideRow.implicitWidth)
            height: 1.5
            color: Qt.rgba(1, 1, 1, 0.72)
        }

        Row {
            id: homeGuideRow
            anchors.right: parent.right
            spacing: 14

            Row {
                spacing: 6
                Wid.P3RKeycap { keyText: "W"; capSize: 22 }
                Wid.P3RKeycap { keyText: "A"; capSize: 22 }
                Wid.P3RKeycap { keyText: "S"; capSize: 22 }
                Wid.P3RKeycap { keyText: "D"; capSize: 22 }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Select"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
            }
            Row {
                spacing: 6
                Wid.P3RKeycap { keyText: "F"; capSize: 22 }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Open"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
            }
            Row {
                spacing: 6
                Wid.P3RKeycap { keyText: "Ctrl+L"; capSize: 22 }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Type Path"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
            }
        }
    }
}

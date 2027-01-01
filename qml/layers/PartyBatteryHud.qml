import QtQuick
import "../data" as Dat

// Authentic Persona 3 Reload Right-Side Battle Party HUD (Kris Full-Color Kotone!)
// Exact 6-layer P3R Battle Party Stack (anchored right-hand side, facing inward like in-game):
//   1. Sharp Pink P3R Diamond backing behind portrait & bars
//   2. Full-color Kris Battle Portrait (Kotone normal/low, Fuuka Walkman, Aigis Wireless)
//   3. Multi-layer Translucent Prism Theurgy Wing OVERLAPPING back hair = Real Battery %
//      (layered smoky-glass unfilled track + triple-layer luminous gradient fill)
//   4. Heavy Black Slanted Dual Bar Frame (-20 deg tilt):
//      - Top HP Bar (Deep Blue track -> Electric Cyan fill) = Live CPU %
//      - Bottom SP Bar (Deep Gold track -> Vivid Yellow fill) = Live RAM %
//   5. Oversized Bold Italic White Numbers with Heavy Black Outline tucked at bar edge
Window {
    id: win

    title: "P3R Kotone — Party Battle HUD"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    color: "transparent"
    visible: false
    width: 336
    height: Math.max(166, BatteryParty.devices.length * 154 + 28)

    readonly property bool shouldShow:
        (Shell.dialogueHubOpen && Shell.dialogueSubMode === "" && !Shell.calendarOpen && !Shell.monthlyCalendarOpen)
        || Shell.clockPeekOpen

    readonly property color diamondPink: Dat.Colors.darkHour ? "#1DB978" : (Dat.Colors.makoto ? "#38A8FF" : "#FF7EB0")
    readonly property color hpTrackBlue: "#0F56A8"
    readonly property color hpCyan: "#3BF4FF"
    readonly property color spTrackGold: "#7C5F10"
    readonly property color spYellow: "#FFE94A"
    readonly property color lowCrimson: "#FF2052"
    readonly property color inkBlack: "#0A060B"

    signal closedCompletely()

    Timer {
        id: raiseTimer
        interval: 65
        repeat: false
        onTriggered: {
            if (win.visible && win.shouldShow) {
                WindowHelper.showPassiveOsd(win);
            }
        }
    }

    Connections {
        target: Shell
        function onDialogueActivated() {
            if (win.visible && win.shouldShow) {
                WindowHelper.showPassiveOsd(win);
            }
        }
    }

    Timer {
        id: deferredRefreshTimer
        interval: 240
        repeat: false
        onTriggered: {
            if (win.visible && win.shouldShow) {
                BatteryParty.refresh();
            }
        }
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        // Right-hand side of screen (authentic P3R battle placement — Kotone faces inward!)
        win.x = geo.x + geo.width - win.width - 18;
        win.y = geo.y + 82;
        wrap.slideX = win.width + 36;
        closeAnim.stop();
        // Defer Win32 battery/device polling off Frame 0 so slide-in & Search->Hub morph stay 144 FPS!
        if (BatteryParty.devices.length === 0) BatteryParty.refresh();
        else deferredRefreshTimer.restart();
        BatteryParty.setLivePolling(true);
        win.show();
        WindowHelper.showPassiveOsd(win);
        raiseTimer.restart();
        openAnim.restart();
    }

    onShouldShowChanged: {
        if (shouldShow) openNow();
        else {
            deferredRefreshTimer.stop();
            BatteryParty.setLivePolling(false);
            closeAnim.restart();
        }
    }

    NumberAnimation {
        id: openAnim
        target: wrap
        property: "slideX"
        to: 0
        duration: Dat.Motion.ms(225)
        easing.type: Easing.OutQuint
    }

    SequentialAnimation {
        id: closeAnim
        NumberAnimation {
            target: wrap
            property: "slideX"
            to: win.width + 36
            duration: Dat.Motion.exitMs(200)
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

    Item {
        id: wrap
        anchors.fill: parent
        property real slideX: win.width + 36
        transform: Translate { x: wrap.slideX }

        Column {
            x: 8
            y: 8
            spacing: 14

            Repeater {
                model: BatteryParty.devices
                delegate: Item {
                    id: card
                    required property var modelData
                    required property int index

                    width: 318
                    height: 142

                    readonly property bool isLow: !modelData.charging && modelData.percent <= 20
                    readonly property real batNorm: Math.max(0.0, Math.min(1.0, modelData.percent / 100.0))
                    readonly property real cpuNorm: Math.max(0.0, Math.min(1.0, BatteryParty.cpuPercent / 100.0))
                    readonly property real ramNorm: Math.max(0.0, Math.min(1.0, BatteryParty.ramPercent / 100.0))

                    // Authentic P3R Theurgy fill color (theme-independent! Changes by charge tier:
                    // 99-100% Full = Fiery Orange, 50-98% = Electric Lime, 21-49% = Vivid Cyan, <=20% = Crimson)
                    readonly property bool isFull: modelData.percent >= 99
                    readonly property color wingStart: isFull
                        ? "#FF7800"
                        : (modelData.percent >= 50
                            ? "#54EE00"
                            : (modelData.percent > 20 ? "#00BFFF" : "#D91648"))
                    readonly property color wingEnd: isFull
                        ? "#FFA800"
                        : (modelData.percent >= 50
                            ? "#82FF1A"
                            : (modelData.percent > 20 ? "#38F2FF" : "#FF2E5B"))

                    // LAYER 1: Sharp Pink P3R Backing Diamond behind portrait & bars (exact close-up geometry!)
                    Canvas {
                        x: 6
                        y: 2
                        width: 176
                        height: 138
                        z: 0
                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            ctx.fillStyle = win.diamondPink;
                            ctx.globalAlpha = 0.88;
                            ctx.beginPath();
                            ctx.moveTo(96, 4);
                            ctx.lineTo(158, 56);
                            ctx.lineTo(54, 134);
                            ctx.lineTo(12, 74);
                            ctx.closePath();
                            ctx.fill();
                        }
                    }

                    // LAYER 2: Full-Color Kris Side-Profile Portrait + Bold Black Silhouette Offset
                    Item {
                        x: 22
                        y: 4
                        width: 112
                        height: 108
                        z: 1

                        Image {
                            id: portraitImg
                            anchors.fill: parent
                            source: {
                                if (card.modelData.avatar === "kotone") {
                                    var prefix = Dat.Colors.makoto ? "makoto_" : "kotone_";
                                    return Qt.resolvedUrl("../../assets/party_hud/" + prefix + (card.isLow ? "low.png" : "normal.png"));
                                }
                                if (card.modelData.avatar === "fuuka") {
                                    return Qt.resolvedUrl("../../assets/party_hud/fuuka_normal.png");
                                }
                                return Qt.resolvedUrl("../../assets/party_hud/aigis_normal.png");
                            }
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                        }
                    }

                    // LAYER 3: Shorter, Chunkier 3-Layer Stacked P3R Theurgy Wing — 100% Pure GPU Transforms!
                    // (Zero Canvas.requestPaint() at 60 FPS -> 0 MB RAM allocation & ~0.0% CPU!)
                    Item {
                        id: theurgyWing
                        x: 98
                        y: 30
                        width: 90
                        height: 27
                        z: 3
                        transform: [
                            Matrix4x4 { matrix: Qt.matrix4x4(1, -0.62, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) },
                            Rotation { angle: -18.5 }
                        ]

                        property real fillW: Math.max(0, Math.round(width * card.batNorm))
                        property real wave: 0.0
                        property real sweep: 0.0

                        SequentialAnimation on wave {
                            running: win.visible
                            loops: Animation.Infinite
                            NumberAnimation { from: 0.0; to: 1.0; duration: card.isLow ? 420 : (card.isFull ? 700 : 1150); easing.type: Easing.InOutSine }
                            NumberAnimation { from: 1.0; to: 0.0; duration: card.isLow ? 420 : (card.isFull ? 700 : 1150); easing.type: Easing.InOutSine }
                        }

                        NumberAnimation on sweep {
                            running: win.visible && (card.modelData.charging || card.isFull)
                            loops: Animation.Infinite
                            from: -0.25
                            to: 1.15
                            duration: card.isFull ? 1400 : 1150
                            easing.type: Easing.InOutQuad
                        }

                        // 1. Cast Drop-Shade directly beneath onto hair/diamond
                        Rectangle {
                            x: 3; y: 6
                            width: parent.width; height: parent.height - 2
                            color: "#94120408"
                        }

                        // 2. Backmost Stacked Layer (stepped double-tip silhouette, animated GPU offset!)
                        Rectangle {
                            x: 10 + (card.isFull ? theurgyWing.wave * 4.5 : theurgyWing.wave * 1.6)
                            y: 2 - (card.isFull ? theurgyWing.wave * 2.2 : theurgyWing.wave * 0.6)
                            width: parent.width; height: parent.height - 1
                            color: "#6B0A080C"

                            Rectangle {
                                width: theurgyWing.fillW; height: parent.height
                                opacity: card.isFull ? (0.42 + theurgyWing.wave * 0.36)
                                    : (card.isLow ? (0.28 + theurgyWing.wave * 0.52) : (0.46 + theurgyWing.wave * 0.16))
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: card.wingStart }
                                    GradientStop { position: 1.0; color: card.wingEnd }
                                }
                            }
                        }

                        // 3. Mid Stacked Layer
                        Rectangle {
                            x: 5 + (card.isFull ? theurgyWing.wave * 2.2 : theurgyWing.wave * 0.8)
                            y: -1 - (card.isFull ? theurgyWing.wave * 1.1 : theurgyWing.wave * 0.3)
                            width: parent.width; height: parent.height
                            color: "#940C0A0F"

                            Rectangle {
                                width: theurgyWing.fillW; height: parent.height
                                opacity: card.isFull ? (0.68 + theurgyWing.wave * 0.24)
                                    : (card.isLow ? (0.55 + theurgyWing.wave * 0.35) : (0.70 + theurgyWing.wave * 0.14))
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: card.wingStart }
                                    GradientStop { position: 1.0; color: card.wingEnd }
                                }
                            }
                        }

                        // 4. Front Primary Layer (smoky-glass unfilled track + crisp gradient fill + sweep!)
                        Rectangle {
                            anchors.fill: parent
                            color: "#B80E0C12"
                            clip: true

                            Rectangle {
                                width: theurgyWing.fillW; height: parent.height
                                clip: true
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0.0; color: card.wingStart }
                                    GradientStop { position: 1.0; color: card.wingEnd }
                                }

                                // Pure-GPU Charge Sweep / Maxxed Overdrive Gleam
                                Rectangle {
                                    visible: card.modelData.charging || card.isFull
                                    x: Math.round(theurgyWing.sweep * parent.width)
                                    width: 22; height: parent.height
                                    color: card.isFull ? "#FFF7CC" : "#FFFFFF"
                                    opacity: card.isFull ? 0.42 : 0.38
                                }

                                // Soft bottom internal shade for 3D depth
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    height: 5
                                    color: "#381A0500"
                                }
                            }
                        }
                    }

                    // LAYER 4: Heavy Black Slanted Dual Battle Bars (lowered cleanly onto her neck/collar border!)
                    Canvas {
                        id: barsCanvas
                        x: 16
                        y: 74
                        width: 146
                        height: 64
                        z: 4
                        visible: card.modelData.isLaptop
                        property real cpuVal: card.cpuNorm
                        property real ramVal: card.ramNorm
                        onCpuValChanged: requestPaint()
                        onRamValChanged: requestPaint()
                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);

                            function slantBar(x0, y0, w, h) {
                                var slope = -0.255;
                                var dy = w * slope;
                                ctx.beginPath();
                                ctx.moveTo(x0, y0);
                                ctx.lineTo(x0 + w, y0 + dy);
                                ctx.lineTo(x0 + w - 4, y0 + dy + h);
                                ctx.lineTo(x0 - 4, y0 + h);
                                ctx.closePath();
                            }

                            // Heavy solid black battle bar frame (matches close-up thickness!)
                            ctx.fillStyle = win.inkBlack;
                            slantBar(8, 36, 128, 25);
                            ctx.fill();

                            // Top Bar = HP (Deep saturated Blue unfilled track + Electric Cyan CPU fill!)
                            ctx.fillStyle = win.hpTrackBlue;
                            slantBar(14, 39, 114, 8);
                            ctx.fill();
                            if (cpuVal > 0.01) {
                                ctx.fillStyle = win.hpCyan;
                                slantBar(14, 39, Math.max(8, 114 * cpuVal), 8);
                                ctx.fill();
                            }

                            // Bottom Bar = SP (Deep saturated Gold unfilled track + Vivid Yellow RAM fill!)
                            ctx.fillStyle = win.spTrackGold;
                            slantBar(13, 49, 114, 7);
                            ctx.fill();
                            if (ramVal > 0.01) {
                                ctx.fillStyle = win.spYellow;
                                slantBar(13, 49, Math.max(8, 114 * ramVal), 7);
                                ctx.fill();
                            }
                        }
                    }

                    // LAYER 5: Oversized Bold Italic P3R Battle Numbers (649 / 217 style!) with heavy black outline
                    Column {
                        visible: card.modelData.isLaptop
                        x: 146
                        y: 62
                        z: 5
                        spacing: -8

                        Row {
                            spacing: 4
                            Text {
                                text: "CPU"
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 10
                                font.weight: Font.Black
                                font.italic: true
                                color: win.hpCyan
                                style: Text.Outline
                                styleColor: win.inkBlack
                                anchors.baseline: cpuValTxt.baseline
                            }
                            Text {
                                id: cpuValTxt
                                text: BatteryParty.cpuPercent.toString().padStart(2, "0") + "%"
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 30
                                font.weight: Font.Black
                                font.italic: true
                                color: "#FFFFFF"
                                style: Text.Outline
                                styleColor: win.inkBlack
                            }
                        }

                        Row {
                            x: 12
                            spacing: 4
                            Text {
                                text: "RAM"
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 10
                                font.weight: Font.Black
                                font.italic: true
                                color: win.spYellow
                                style: Text.Outline
                                styleColor: win.inkBlack
                                anchors.baseline: ramValTxt.baseline
                            }
                            Text {
                                id: ramValTxt
                                text: BatteryParty.ramPercent.toString().padStart(2, "0") + "%"
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 27
                                font.weight: Font.Black
                                font.italic: true
                                color: "#FFFFFF"
                                style: Text.Outline
                                styleColor: win.inkBlack
                            }
                        }
                    }

                    // Peripheral Name Tag (Walkman / Bluetooth Mouse)
                    Item {
                        visible: !card.modelData.isLaptop
                        x: 118
                        y: 66
                        width: 162
                        height: 24
                        z: 5

                        Rectangle {
                            anchors.fill: parent
                            color: win.inkBlack
                            border.color: card.wingEnd
                            border.width: 1.5
                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: card.modelData.name
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 12
                            font.weight: Font.Black
                            font.italic: true
                            color: "#FFFFFF"
                        }
                    }
                }
            }
        }
    }
}

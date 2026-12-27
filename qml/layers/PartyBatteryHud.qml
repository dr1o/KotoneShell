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

    readonly property color diamondPink: "#FF7EB0"
    readonly property color hpTrackBlue: "#0F56A8"
    readonly property color hpCyan: "#3BF4FF"
    readonly property color spTrackGold: "#7C5F10"
    readonly property color spYellow: "#FFE94A"
    readonly property color lowCrimson: "#FF2052"
    readonly property color inkBlack: "#0A060B"

    signal closedCompletely()

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        // Right-hand side of screen (authentic P3R battle placement — Kotone faces inward!)
        win.x = geo.x + geo.width - win.width - 18;
        win.y = geo.y + 82;
        wrap.slideX = 52;
        wrap.opacity = 0.0;
        BatteryParty.refresh();
        BatteryParty.setLivePolling(true);
        win.show();
        win.raise();
        openAnim.restart();
    }

    onShouldShowChanged: {
        if (shouldShow) openNow();
        else {
            BatteryParty.setLivePolling(false);
            closeAnim.restart();
        }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: wrap; property: "slideX"; to: 0; duration: 220; easing.type: Easing.OutExpo }
        NumberAnimation { target: wrap; property: "opacity"; to: 1.0; duration: 155; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: wrap; property: "slideX"; to: 42; duration: 140; easing.type: Easing.InCubic }
            NumberAnimation { target: wrap; property: "opacity"; to: 0.0; duration: 110 }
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
        opacity: 0.0
        property real slideX: 52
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
                                    return Qt.resolvedUrl("../../assets/party_hud/" + (card.isLow ? "kotone_low.png" : "kotone_normal.png"));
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

                    // LAYER 3: Shorter, Chunkier 3-Layer Stacked P3R Theurgy Wing with Live Kinetic Animations!
                    // - On Battery: calm organic layer float & breathe (urgent crimson heartbeat if <=20%)
                    // - Plugged In (Charging): luminous energy surge sweeping continuously up the wing
                    // - Maxxed (99-100%): full P3R Theurgy Ready overdrive pulse + golden-white gleam slash!
                    // (Animation runs ONLY while win.visible -> strictly 0.0% idle CPU!)
                    Canvas {
                        id: theurgyWing
                        x: 84
                        y: 6
                        width: 158
                        height: 68
                        z: 3
                        property real fillPct: card.batNorm
                        property bool isCharging: Boolean(card.modelData.charging)
                        property bool isFull: card.isFull
                        property bool isLow: card.isLow
                        property color c0: card.wingStart
                        property color c1: card.wingEnd
                        property real phase: 0.0

                        NumberAnimation on phase {
                            running: win.visible
                            loops: Animation.Infinite
                            from: 0.0
                            to: 1.0
                            duration: card.isLow ? 850 : (card.isFull ? 1400 : (card.modelData.charging ? 1150 : 2400))
                        }

                        onPhaseChanged: requestPaint()
                        onFillPctChanged: requestPaint()
                        onC0Changed: requestPaint()
                        onC1Changed: requestPaint()

                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);

                            var wave = 0.5 - 0.5 * Math.cos(phase * Math.PI * 2.0); // smooth 0 -> 1 -> 0

                            // Short, chunky P3R Theurgy parallelogram with steep upward-right slash
                            function wingSlice(frac0, frac1, ox, oy, thickness) {
                                var baseX = 10 + ox;
                                var baseY = 56 + oy;
                                var spanX = 86;      // shorter & chunkier like close-up!
                                var slope = -0.34;   // steeper upward-right angle!
                                var shearX = 18;     // steep slanted left & right edges!

                                var xA = baseX + spanX * frac0;
                                var yA = baseY + spanX * frac0 * slope;
                                var xB = baseX + spanX * frac1;
                                var yB = baseY + spanX * frac1 * slope;

                                ctx.beginPath();
                                ctx.moveTo(xA + shearX, yA - thickness);
                                ctx.lineTo(xB + shearX, yB - thickness);
                                ctx.lineTo(xB, yB);
                                ctx.lineTo(xA, yA);
                                ctx.closePath();
                            }

                            // Dynamic layer offset drift per state
                            var backDriftX = isFull ? (10 + wave * 4.5) : (isCharging ? (10 + wave * 2.5) : (10 + wave * 1.4));
                            var backDriftY = isFull ? (2 - wave * 2.5) : (isCharging ? (2 - wave * 1.2) : (2 - wave * 0.6));
                            var midDriftX  = isFull ? (5 + wave * 2.2) : (isCharging ? (5 + wave * 1.2) : (5 + wave * 0.7));
                            var midDriftY  = isFull ? (-1 - wave * 1.2) : (-1 - wave * 0.4);

                            // 1. Cast Drop-Shade directly beneath the wing onto hair/diamond
                            ctx.fillStyle = "rgba(18, 4, 8, 0.58)";
                            wingSlice(0.0, 1.0, 4, 6, 24);
                            ctx.fill();

                            // 2. Backmost Stacked Layer (stepped double-tip silhouette)
                            ctx.fillStyle = "rgba(10, 8, 12, 0.42)";
                            wingSlice(0.0, 1.0, backDriftX, backDriftY, 26);
                            ctx.fill();

                            // 3. Mid Stacked Layer
                            ctx.fillStyle = "rgba(12, 10, 15, 0.58)";
                            wingSlice(0.0, 1.0, midDriftX, midDriftY, 27);
                            ctx.fill();

                            // 4. Front Unfilled Smoky-Glass Base Layer
                            ctx.fillStyle = "rgba(14, 12, 18, 0.72)";
                            wingSlice(0.0, 1.0, 0, 0, 27);
                            ctx.fill();

                            // 5. Filled Battery Cascade (3 stacked colored layers, zero borders!)
                            if (fillPct > 0.01) {
                                var gBack = ctx.createLinearGradient(10, 56, 124, 10);
                                gBack.addColorStop(0.0, c0);
                                gBack.addColorStop(1.0, c1);

                                // Back stacked color layer (pulses stronger when maxxed or low-battery!)
                                var backAlpha = isFull ? (0.42 + wave * 0.36)
                                    : (isLow ? (0.28 + wave * 0.52)
                                        : (isCharging ? (0.45 + wave * 0.25) : (0.46 + wave * 0.14)));
                                ctx.save();
                                ctx.globalAlpha = backAlpha;
                                ctx.fillStyle = gBack;
                                wingSlice(0.0, fillPct, backDriftX, backDriftY, 26);
                                ctx.fill();
                                ctx.restore();

                                // Mid stacked color layer
                                var midAlpha = isFull ? (0.68 + wave * 0.24)
                                    : (isLow ? (0.55 + wave * 0.35) : (0.70 + wave * 0.14));
                                ctx.save();
                                ctx.globalAlpha = midAlpha;
                                ctx.fillStyle = gBack;
                                wingSlice(0.0, fillPct, midDriftX, midDriftY, 27);
                                ctx.fill();
                                ctx.restore();

                                // Front crisp primary color layer
                                ctx.fillStyle = gBack;
                                wingSlice(0.0, fillPct, 0, 0, 27);
                                ctx.fill();

                                // Active Charge Sweep (Plugged In & Charging) OR Golden Overdrive Slash (Maxxed)
                                if (isCharging || isFull) {
                                    var sweepHead = phase * (fillPct + 0.38) - 0.18;
                                    var s0 = Math.max(0.0, sweepHead - 0.22);
                                    var s1 = Math.min(fillPct, sweepHead);
                                    if (s1 > s0 + 0.01) {
                                        ctx.save();
                                        ctx.globalAlpha = isFull ? (0.48 * (1.0 - Math.abs(phase - 0.5) * 1.4)) : 0.42;
                                        ctx.fillStyle = isFull ? "#FFF7CC" : "#FFFFFF";
                                        wingSlice(s0, s1, 0, 0, 27);
                                        ctx.fill();
                                        ctx.restore();
                                    }
                                }

                                // Soft bottom internal shade along lower edge for 3D depth
                                ctx.save();
                                ctx.globalAlpha = 0.22;
                                ctx.fillStyle = "#1A0500";
                                wingSlice(0.0, fillPct, 0, 0, 5);
                                ctx.fill();
                                ctx.restore();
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

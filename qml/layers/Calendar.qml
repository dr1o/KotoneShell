import QtQuick
import QtQuick.Effects
import "../data" as Dat

Window {
    id: win

    title: "P3R Kotone — Calendar"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.calendarOpen
    property string animState: "closed" // "closed" | "entering" | "open" | "exiting"
    property int dayOffset: 0
    property real visualOffset: 0.0

    signal closedCompletely()

    // Exact colors measured from reference frames (with automatic Dark Hour support)
    readonly property color bgPlum: Dat.Colors.darkHour ? "#0B1A15" : "#261820"
    readonly property color bandPink: Dat.Colors.darkHour ? "#147A53" : "#B63D67"
    readonly property color edgeLightPink: Dat.Colors.darkHour ? "#5CE6AE" : "#EE739C"
    readonly property color ringCoral: Dat.Colors.darkHour ? "#42F0A8" : "#F45468"
    readonly property color moonActiveDark: "#1A1B28"
    readonly property color moonActiveGold: "#F5D822"
    readonly property color moonInactiveGray: "#8F8C94"
    readonly property color satBlue: "#29A8DF"
    readonly property color sunRed: "#E53924"

    // Exact geometry derived from frame 2 (16:9 proportional, scales cleanly to any display)
    readonly property real ribbonAngle: 16.3
    readonly property real ribbonTargetH: Math.round(win.height * 0.238)
    readonly property real ribbonFullH: Math.ceil(Math.hypot(win.width, win.height) * 1.45)
    readonly property real ribbonCenterX: win.width * 0.50
    readonly property real ribbonCenterY: win.height * 0.528

    // Steep white diagonal spine from bottom-left (0.335*W, H) to right edge (W, 0.195*H)
    readonly property real spineStartX: win.width * 0.335
    readonly property real spineStartY: win.height * 1.00
    readonly property real spineEndX: win.width * 1.00
    readonly property real spineEndY: win.height * 0.195
    readonly property real spineDx: spineEndX - spineStartX
    readonly property real spineDy: spineEndY - spineStartY
    readonly property real spineLength: Math.hypot(spineDx, spineDy)
    readonly property real spineAngleDeg: Math.atan2(spineDy, spineDx) * 180.0 / Math.PI

    // Exact intersection of spine & ribbon centerline (t = 0.485 along spine)
    readonly property real centerT: 0.485
    readonly property real slotStepT: 0.148
    readonly property real activeScreenX: spineStartX + spineDx * centerT
    readonly property real activeScreenY: spineStartY + spineDy * centerT

    // Animated choreography properties (pure GPU transforms — max FPS)
    property real curtainX: win.width
    property real backdropExitX: 0
    property real bandThickness: ribbonFullH
    property real bandOffsetY: 0
    property real lineProgress: 0.0
    property real itemsReveal: 0.0
    property real labelOpacity: 0.0

    // Smooth continuous scroll along the white diagonal spine when switching dates
    Behavior on visualOffset {
        enabled: win.animState === "open"
        NumberAnimation {
            duration: 210
            easing.type: Easing.OutCubic
        }
    }

    readonly property var focusDate: {
        var d = new Date(Dat.Time.now);
        d.setDate(d.getDate() + dayOffset);
        d.setHours(12, 0, 0, 0);
        return d;
    }

    function changeDay(delta) {
        if (animState !== "open") return;
        dayOffset += delta;
        visualOffset = dayOffset;
        ringPool.burst();
    }

    function resetToday() {
        if (animState !== "open" || dayOffset === 0) return;
        dayOffset = 0;
        visualOffset = 0;
        ringPool.burst();
    }

    function beginOpen() {
        exitSeq.stop();
        enterSeq.stop();

        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x;
        win.y = geo.y;
        win.width = geo.width;
        win.height = geo.height;

        dayOffset = 0;
        visualOffset = 0;
        animState = "entering";

        // Reset Stage 1 starting state cleanly
        curtainLayer.visible = true;
        sceneLayer.visible = false;
        curtainX = win.width;
        backdropExitX = 0;
        bandThickness = win.ribbonFullH;
        bandOffsetY = 0;
        lineProgress = 0.0;
        itemsReveal = 0.0;
        labelOpacity = 0.0;
        ringPool.clearAll();

        win.show();
        win.raise();
        WindowHelper.activateOverlay(win);
        enterSeq.restart();
        focusTimer.restart();
    }

    function beginClose() {
        if (animState === "closed" || animState === "exiting") return;
        enterSeq.stop();
        animState = "exiting";
        if (!sceneLayer.visible) {
            // Closed mid-Stage-1 curtain: sweep straight back out to the right
            curtainAbortAnim.restart();
        } else {
            exitSeq.restart();
        }
    }

    onIsOpenChanged: {
        if (isOpen) beginOpen();
        else beginClose();
    }

    Timer {
        id: focusTimer
        interval: 40
        repeat: false
        onTriggered: {
            if (win.isOpen) {
                WindowHelper.activateOverlay(win);
                keyScope.forceActiveFocus();
            }
        }
    }

    // Abort animation if user hits Esc during Stage 1 before Frame 1 completes
    SequentialAnimation {
        id: curtainAbortAnim
        NumberAnimation {
            target: win
            property: "curtainX"
            to: win.width + 80
            duration: 180
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: {
                win.animState = "closed";
                win.hide();
                win.closedCompletely();
            }
        }
    }

    // =========================================================================
    // ENTER CHOREOGRAPHY: Desktop -> Frame 1 -> Frame 2 (No Bubbles!)
    // =========================================================================
    SequentialAnimation {
        id: enterSeq

        // STAGE 1: Straight vertical curtain with lighter pink edge sweeps Right -> Left to Frame 1
        NumberAnimation {
            target: win
            property: "curtainX"
            from: win.width
            to: -76
            duration: 240
            easing.type: Easing.OutExpo
        }

        // Seamless zero-gap handoff from Frame 1 solid pink to rotating giant pinkBand
        ScriptAction {
            script: {
                win.bandThickness = win.ribbonFullH;
                win.bandOffsetY = 0;
                win.backdropExitX = 0;
                sceneLayer.visible = true;
                curtainLayer.visible = false;
            }
        }

        // Brief crisp hold on Frame 1 solid pink
        PauseAnimation { duration: 40 }

        // STAGE 2: Frame 1 shrinks into Frame 2 diagonal ribbon + white line whips up + dates/moons whip out
        ParallelAnimation {
            // Shrink solid pink smoothly into diagonal ribbon
            NumberAnimation {
                target: win
                property: "bandThickness"
                from: win.ribbonFullH
                to: win.ribbonTargetH
                duration: 360
                easing.type: Easing.OutExpo
            }

            // Reveal stationary Year / Month / Giant Month Number inside the ribbon
            SequentialAnimation {
                PauseAnimation { duration: 90 }
                NumberAnimation {
                    target: win
                    property: "labelOpacity"
                    from: 0.0
                    to: 1.0
                    duration: 160
                    easing.type: Easing.OutQuad
                }
            }

            // White diagonal spine whips straight up from bottom-left to top-right
            SequentialAnimation {
                PauseAnimation { duration: 110 }
                NumberAnimation {
                    target: win
                    property: "lineProgress"
                    from: 0.0
                    to: 1.0
                    duration: 300
                    easing.type: Easing.OutExpo
                }
            }

            // Dates & moons whip straight out of both sides of the white diagonal line
            SequentialAnimation {
                PauseAnimation { duration: 185 }
                NumberAnimation {
                    target: win
                    property: "itemsReveal"
                    from: 0.0
                    to: 1.0
                    duration: 280
                    easing.type: Easing.OutExpo
                }
            }
        }

        ScriptAction {
            script: {
                win.animState = "open";
                ribbonMaskSrc.scheduleUpdate();
                keyScope.forceActiveFocus();
                ringPool.burst();
            }
        }
    }

    // =========================================================================
    // EXIT CHOREOGRAPHY: Frame 3 -> Line Retracts -> Ribbon Whips Up Slicing Stationary Month -> Leave Right
    // =========================================================================
    SequentialAnimation {
        id: exitSeq

        ParallelAnimation {
            // Dates & moons whip completely back behind the white diagonal spine
            NumberAnimation {
                target: win
                property: "itemsReveal"
                to: 0.0
                duration: 210
                easing.type: Easing.InCubic
            }

            // White diagonal line retracts straight back down-left to where it came from
            SequentialAnimation {
                PauseAnimation { duration: 55 }
                NumberAnimation {
                    target: win
                    property: "lineProgress"
                    to: 0.0
                    duration: 240
                    easing.type: Easing.InQuart
                }
            }

            // Diagonal pink ribbon whips straight UP off top of screen;
            // stationary Year/Month/Number is live-masked by it so it gets sliced away cleanly!
            SequentialAnimation {
                PauseAnimation { duration: 95 }
                NumberAnimation {
                    target: win
                    property: "bandOffsetY"
                    from: 0
                    to: -(win.height * 1.08)
                    duration: 280
                    easing.type: Easing.InCubic
                }
            }

            // Plum backdrop leaves back to the right (where Stage 1 came from!) with straight lighter edge
            SequentialAnimation {
                PauseAnimation { duration: 310 }
                NumberAnimation {
                    target: win
                    property: "backdropExitX"
                    from: 0
                    to: win.width + 76
                    duration: 240
                    easing.type: Easing.InQuart
                }
            }
        }

        ScriptAction {
            script: {
                sceneLayer.visible = false;
                win.animState = "closed";
                if (!win.isOpen) {
                    win.hide();
                    win.closedCompletely();
                }
            }
        }
    }

    // =========================================================================
    // STAGE 1 CURTAIN: Straight vertical edge aiming straight up (lighter pink edge + #B63D67 fill)
    // =========================================================================
    Item {
        id: curtainLayer
        anchors.fill: parent
        visible: false
        z: 50

        Item {
            x: win.curtainX
            y: 0
            width: win.width + 80
            height: win.height

            // Straight vertical lighter pink leading edge aiming upwards
            Rectangle {
                x: 0
                y: 0
                width: 72
                height: parent.height
                color: win.edgeLightPink
            }

            // Main Frame 1 solid Kotone pink curtain
            Rectangle {
                x: 72
                y: 0
                width: win.width + 8
                height: parent.height
                color: win.bandPink
            }
        }
    }

    // =========================================================================
    // MAIN SCENE LAYER (Stage 2, Stage 3, Stage 4)
    // =========================================================================
    Item {
        id: sceneLayer
        anchors.fill: parent
        visible: false
        z: 10

        // Deep plum-charcoal backdrop that exits straight back to the right (where Stage 1 came from!)
        Item {
            id: backdropWrapper
            x: win.backdropExitX
            y: 0
            width: win.width + 76
            height: win.height
            z: 0

            // Leading lighter-pink straight vertical edge visible as backdrop exits right
            Rectangle {
                x: -72
                y: 0
                width: 72
                height: parent.height
                color: win.edgeLightPink
                visible: win.backdropExitX > 0.5
            }

            Rectangle {
                x: 0
                y: 0
                width: win.width + 4
                height: parent.height
                color: win.bgPlum
            }
        }

        // Visible Diagonal Pink Ribbon (shrinks from full-screen Frame 1 -> Frame 2 ribbon -> whips UP on exit)
        Item {
            anchors.fill: parent
            clip: true
            z: 2

            Rectangle {
                id: pinkBand
                width: win.width * 2.5
                height: win.bandThickness
                x: win.ribbonCenterX - width * 0.5
                y: (win.ribbonCenterY + win.bandOffsetY) - height * 0.5
                color: win.bandPink
                transform: Rotation {
                    origin.x: pinkBand.width * 0.5
                    origin.y: pinkBand.height * 0.5
                    angle: win.ribbonAngle
                }
            }
        }

        // Live GPU Mask Source matching pinkBand pixel-for-pixel
        Item {
            id: ribbonMaskSourceItem
            anchors.fill: parent
            visible: false

            Rectangle {
                id: maskBandRect
                width: pinkBand.width
                height: pinkBand.height
                x: pinkBand.x
                y: pinkBand.y
                color: "#FFFFFF"
                transform: Rotation {
                    origin.x: maskBandRect.width * 0.5
                    origin.y: maskBandRect.height * 0.5
                    angle: win.ribbonAngle
                }
            }
        }

        ShaderEffectSource {
            id: ribbonMaskSrc
            sourceItem: ribbonMaskSourceItem
            // Only live-render GPU mask while pinkBand is animating; frozen static mask when open = 0% idle GPU!
            live: win.animState === "entering" || win.animState === "exiting"
            hideSource: true
            visible: false
        }

        // Single shared 128x128 static circle mask for ALL 9 moons (replaces 9 separate GPU framebuffers!)
        Rectangle {
            id: sharedMoonMaskShape
            width: 128
            height: 128
            radius: 64
            color: "#FFFFFF"
            visible: false
        }

        ShaderEffectSource {
            id: sharedMoonMaskSrc
            sourceItem: sharedMoonMaskShape
            live: false
            hideSource: true
            visible: false
        }

        // =====================================================================
        // RIBBON-MASKED LAYER:
        //   1) Stationary Year / Month / Giant Month Number (revealed ONLY inside pinkBand!)
        //   2) Expanding Coral-Pink Click-Style Concentric Rings (strictly clipped inside pinkBand like Frame 3!)
        // =====================================================================
        Item {
            id: maskedInterior
            anchors.fill: parent
            z: 3
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: ribbonMaskSrc
                maskThresholdMin: 0.45
                maskSpreadAtMin: 0.04
            }

            // Pooled expanding concentric #F45468 rings (like Kotone desktop click rings, Frame 3 style!)
            Item {
                id: ringPool
                anchors.fill: parent
                property int nextSlot: 0

                function burst() {
                    var item = ringRepeater.itemAt(nextSlot);
                    nextSlot = (nextSlot + 1) % ringRepeater.count;
                    if (item) item.fire();
                }

                function clearAll() {
                    for (var i = 0; i < ringRepeater.count; i++) {
                        var item = ringRepeater.itemAt(i);
                        if (item) item.reset();
                    }
                }

                Repeater {
                    id: ringRepeater
                    model: 4
                    delegate: Item {
                        id: ringUnit
                        // Centered right around the active day inside the pink ribbon (Frame 3 placement!)
                        x: win.activeScreenX - Math.round(win.width * 0.068) - width * 0.5
                        y: win.activeScreenY - Math.round(win.height * 0.025) - height * 0.5
                        width: Math.round(win.height * 0.46)
                        height: width
                        visible: false

                        property real outerScale: 0.28
                        property real outerAlpha: 0.0
                        property real innerScale: 0.16
                        property real innerAlpha: 0.0

                        function reset() {
                            burstAnim.stop();
                            visible = false;
                            outerAlpha = 0.0;
                            innerAlpha = 0.0;
                        }

                        function fire() {
                            burstAnim.stop();
                            visible = true;
                            outerScale = 0.26;
                            outerAlpha = 0.92;
                            innerScale = 0.14;
                            innerAlpha = 0.96;
                            burstAnim.restart();
                        }

                        // Outer crisp ring (Frame 3 wide ring)
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width * ringUnit.outerScale
                            height: width
                            radius: width * 0.5
                            color: "transparent"
                            border.color: win.ringCoral
                            border.width: Math.max(10, Math.round(win.height * 0.017))
                            opacity: ringUnit.outerAlpha
                        }

                        // Inner bold ring (Frame 3 thick inner ring)
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width * ringUnit.innerScale
                            height: width
                            radius: width * 0.5
                            color: "transparent"
                            border.color: win.ringCoral
                            border.width: Math.max(18, Math.round(win.height * 0.030))
                            opacity: ringUnit.innerAlpha
                        }

                        SequentialAnimation {
                            id: burstAnim
                            ParallelAnimation {
                                NumberAnimation {
                                    target: ringUnit
                                    property: "outerScale"
                                    from: 0.26
                                    to: 1.15
                                    duration: 540
                                    easing.type: Easing.OutCubic
                                }
                                SequentialAnimation {
                                    PauseAnimation { duration: 150 }
                                    NumberAnimation {
                                        target: ringUnit
                                        property: "outerAlpha"
                                        from: 0.92
                                        to: 0.0
                                        duration: 390
                                        easing.type: Easing.InQuad
                                    }
                                }
                                NumberAnimation {
                                    target: ringUnit
                                    property: "innerScale"
                                    from: 0.14
                                    to: 0.72
                                    duration: 500
                                    easing.type: Easing.OutCubic
                                }
                                SequentialAnimation {
                                    PauseAnimation { duration: 140 }
                                    NumberAnimation {
                                        target: ringUnit
                                        property: "innerAlpha"
                                        from: 0.96
                                        to: 0.0
                                        duration: 360
                                        easing.type: Easing.InQuad
                                    }
                                }
                            }
                            ScriptAction {
                                script: ringUnit.visible = false
                            }
                        }
                    }
                }
            }

            // Stationary Year / Month / Giant Upright Month Number (NEVER MOVES — sliced away by pinkBand on exit!)
            Item {
                id: yearMonthOverlay
                anchors.fill: parent
                opacity: win.labelOpacity

                Column {
                    x: Math.round(win.width * 0.090)
                    y: Math.round(win.height * 0.278)
                    spacing: -4

                    Text {
                        text: win.focusDate.getFullYear().toString()
                        font.family: "Arial"
                        font.pixelSize: Math.round(win.height * 0.068)
                        font.bold: true
                        color: "#FFFFFF"
                    }

                    Text {
                        text: Qt.formatDate(win.focusDate, "MMMM")
                        font.family: "Arial"
                        font.pixelSize: Math.round(win.height * 0.036)
                        font.bold: true
                        color: "#FFFFFF"
                    }
                }

                // Giant bold upright Month Numeral (e.g. "4" in April, "12" in December)
                Text {
                    readonly property string monthStr: (win.focusDate.getMonth() + 1).toString()
                    text: monthStr
                    x: Math.round(win.width * 0.205)
                    y: Math.round(win.height * (monthStr.length > 1 ? 0.244 : 0.214))
                    font.family: "Arial Black"
                    font.pixelSize: Math.round(win.height * (monthStr.length > 1 ? 0.210 : 0.280))
                    font.bold: true
                    font.letterSpacing: monthStr.length > 1 ? -10 : 0
                    color: "#FFFFFF"
                }
            }
        }

        // =====================================================================
        // SPINE-ALIGNED TIMELINE SYSTEM:
        //   Rotated along exact white line (-34.25°):
        //     local +X = bottom-left -> top-right along white line
        //     local Y < 0 = clipped upper-left side (Dates whip UP out of line)
        //     local Y > 0 = clipped lower-right side (Moons whip DOWN out of line)
        // =====================================================================
        Item {
            id: spineSpace
            x: win.spineStartX
            y: win.spineStartY
            width: win.spineLength
            height: 2
            z: 5
            transform: Rotation {
                origin.x: 0
                origin.y: 0
                angle: win.spineAngleDeg
            }

            // Crisp White Diagonal Timeline Spine (whips up from P0 on enter, retracts back to P0 on exit!)
            Rectangle {
                id: whiteSpine
                x: -60
                y: -2.5
                width: win.spineLength + 160
                height: 5
                color: "#FFFFFF"
                transformOrigin: Item.Left
                transform: Scale {
                    origin.x: 0
                    origin.y: 2.5
                    xScale: win.lineProgress
                    yScale: 1.0
                }
            }

            // UPPER-LEFT CLIPPED ZONE: Dates & Weekdays whip straight OUT of (and 100% back behind) the white line!
            Item {
                id: datesClipBand
                x: -240
                y: -380
                width: win.lineProgress <= 0.001 ? 0 : (240 + (win.spineLength + 240) * win.lineProgress)
                height: 378
                clip: true

                Repeater {
                    model: 9
                    delegate: Item {
                        id: dateSlot
                        required property int index
                        readonly property int relIdx: index - 4
                        readonly property int baseOffset: Math.floor(win.visualOffset)
                        readonly property real frac: win.visualOffset - baseOffset
                        readonly property real slotT: win.centerT + (relIdx - frac) * win.slotStepT

                        readonly property var entryDate: {
                            var d = new Date(Dat.Time.now);
                            d.setDate(d.getDate() + baseOffset + relIdx);
                            d.setHours(12, 0, 0, 0);
                            return d;
                        }
                        readonly property int dow: entryDate.getDay()
                        readonly property var dayNames: ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
                        readonly property bool isSun: dow === 0
                        readonly property bool isSat: dow === 6

                        // Staggered emergence bottom-to-top; reaches 0.0 cleanly before white line disappears
                        readonly property real stagger: Math.max(0.0, Math.min(1.0, (win.itemsReveal * 1.45) - (index * 0.055)))

                        // Positioned along spine (offset +240 because datesClipBand starts at x=-240)
                        x: 240 + slotT * win.spineLength
                        // Animates from y = 555 (100% below clip bottom y=378 even when counter-rotated) -> y = 308 (above line)
                        y: 555 - stagger * 247
                        width: 1
                        height: 1

                        // Counter-rotate back to crisp upright horizontal typography
                        Item {
                            transform: Rotation {
                                origin.x: 0
                                origin.y: 0
                                angle: -win.spineAngleDeg
                            }

                            Row {
                                anchors.right: parent.left
                                anchors.rightMargin: Math.round(win.width * 0.010)
                                anchors.verticalCenter: parent.top
                                anchors.verticalCenterOffset: 2
                                spacing: 10

                                Text {
                                    text: dateSlot.entryDate.getDate().toString()
                                    font.family: "Arial Black"
                                    font.pixelSize: Math.round(win.height * 0.090)
                                    font.bold: true
                                    color: "#FFFFFF"
                                    anchors.baseline: wdCol.bottom
                                }

                                Column {
                                    id: wdCol
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.verticalCenterOffset: 10
                                    spacing: 4

                                    Text {
                                        id: wdLabel
                                        text: dateSlot.dayNames[dateSlot.dow]
                                        font.family: "Arial"
                                        font.pixelSize: Math.round(win.height * 0.032)
                                        font.bold: true
                                        font.letterSpacing: 3
                                        color: "#FFFFFF"
                                    }

                                    // Exact Frame 2 sky-blue SAT & vermilion SUN underline bars
                                    Rectangle {
                                        visible: dateSlot.isSat || dateSlot.isSun
                                        width: wdLabel.implicitWidth
                                        height: 6
                                        color: dateSlot.isSun ? win.sunRed : win.satBlue
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // LOWER-RIGHT CLIPPED ZONE: Moons whip straight OUT of (and 100% back behind) the white line!
            Item {
                id: moonsClipBand
                x: -240
                y: 3
                width: win.lineProgress <= 0.001 ? 0 : (240 + (win.spineLength + 240) * win.lineProgress)
                height: 220
                clip: true

                Repeater {
                    model: 9
                    delegate: Item {
                        id: moonSlot
                        required property int index
                        readonly property int relIdx: index - 4
                        readonly property int baseOffset: Math.floor(win.visualOffset)
                        readonly property real frac: win.visualOffset - baseOffset
                        readonly property real slotT: win.centerT + (relIdx - frac) * win.slotStepT
                        readonly property real distFromCenter: Math.abs(relIdx - frac)
                        readonly property bool isCenterActive: distFromCenter < 0.42

                        readonly property var entryDate: {
                            var d = new Date(Dat.Time.now);
                            d.setDate(d.getDate() + baseOffset + relIdx);
                            d.setHours(12, 0, 0, 0);
                            return d;
                        }
                        readonly property real moonDeg: Dat.Time.moonDegreeFor(entryDate)
                        readonly property real moonDiam: Math.round(win.height * (isCenterActive ? 0.098 : 0.088))

                        // Staggered emergence bottom-to-top following the white spine
                        readonly property real stagger: Math.max(0.0, Math.min(1.0, (win.itemsReveal * 1.45) - (index * 0.055)))

                        x: 240 + slotT * win.spineLength
                        // Animates from y = -115 (100% above clip top y=0 including white ring) -> y = 74 (below-right of line)
                        y: -115 + stagger * 189
                        width: 1
                        height: 1

                        // Counter-rotate moon upright so lunar phase orientation matches real sky
                        Item {
                            transform: Rotation {
                                origin.x: 0
                                origin.y: 0
                                angle: -win.spineAngleDeg
                            }

                            // Subtle drop offset behind active white-ringed moon (Frame 2 detail)
                            Rectangle {
                                visible: moonSlot.isCenterActive
                                x: -width * 0.5 + 4
                                y: -height * 0.5 + 5
                                width: moonSlot.moonDiam + 12
                                height: width
                                radius: width * 0.5
                                color: "#38000000"
                            }

                            // Crisp Stark-White outer border ring on active moon ONLY
                            Rectangle {
                                visible: moonSlot.isCenterActive
                                x: -width * 0.5
                                y: -height * 0.5
                                width: moonSlot.moonDiam + 12
                                height: width
                                radius: width * 0.5
                                color: "#FFFFFF"
                            }

                            // 3D Astronomical Moon Sphere
                            Item {
                                id: moonDisc
                                x: -width * 0.5
                                y: -height * 0.5
                                width: moonSlot.moonDiam
                                height: width
                                clip: true

                                readonly property color litColor: moonSlot.isCenterActive ? win.moonActiveGold : "#FFFFFF"
                                readonly property color darkColor: moonSlot.isCenterActive ? win.moonActiveDark : win.moonInactiveGray

                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: sharedMoonMaskSrc
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 0.05
                                }

                                // Left hemisphere
                                Rectangle {
                                    x: 0
                                    y: 0
                                    width: parent.width * 0.5
                                    height: parent.height
                                    color: moonSlot.moonDeg < 180 ? moonDisc.litColor : moonDisc.darkColor
                                }
                                // Right hemisphere
                                Rectangle {
                                    x: parent.width * 0.5
                                    y: 0
                                    width: parent.width * 0.5
                                    height: parent.height
                                    color: moonSlot.moonDeg < 180 ? moonDisc.darkColor : moonDisc.litColor
                                }
                                // Cosine-projected elliptical terminator disc
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width
                                    height: parent.height
                                    radius: width * 0.5
                                    transform: Scale {
                                        origin.x: moonDisc.width * 0.5
                                        origin.y: moonDisc.height * 0.5
                                        xScale: Math.cos(moonSlot.moonDeg * Math.PI / 180.0)
                                        yScale: 1.0
                                    }
                                    color: Math.cos(moonSlot.moonDeg * Math.PI / 180.0) >= 0 ? moonDisc.darkColor : moonDisc.litColor
                                }
                            }
                        }
                    }
                }
            }
        }

        // Interaction Layer (Click to close, Scroll/Arrows to browse days & trigger Frame 3 ring bursts!)
        FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: true
            z: 20

            MouseArea {
                anchors.fill: parent
                onClicked: Shell.closeCalendar()
                onWheel: wheel => {
                    if (wheel.angleDelta.y > 0) win.changeDay(1);
                    else if (wheel.angleDelta.y < 0) win.changeDay(-1);
                }
            }

            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    Sfx.play("cancel");
                    Shell.closeCalendar();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    Sfx.play("calendar_monthly");
                    Shell.openMonthlyCalendarFromCalendar();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Right || event.key === Qt.Key_D || event.key === Qt.Key_Up) {
                    Sfx.play("calendar_day");
                    win.changeDay(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Left || event.key === Qt.Key_A || event.key === Qt.Key_Down) {
                    Sfx.play("calendar_day");
                    win.changeDay(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Home || event.key === Qt.Key_Space) {
                    Sfx.play("calendar_day");
                    win.resetToday();
                    event.accepted = true;
                }
            }
        }
    }
}

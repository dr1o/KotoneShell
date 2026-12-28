import QtQuick
import QtQuick.Shapes
import "../data" as Dat

// 144 FPS Pure-GPU Bidirectional Stage Backdrop (UI #1 Alt+Q <-> UI #2 Alt+Space):
// - ZERO per-frame ShapePath CPU re-tessellation! Every Shape uses constant geometry and animates
//   strictly via GPU Translate / Scale / Rotation!
// - Zero-seam 2-layer bright-pink diagonal ribbon <-> bright-pink Diagonal App Highway (back slabs z:0, faces z:1)
// - 100% round Atlus Circle-to-Bar Unroll (never squished into an oval!)
Item {
    id: root

    property bool active: false
    property real morphT: 0.0
    property bool directSearchMode: false

    // Hub resting layout
    property real hubCircleX: width * 0.56
    property real hubCircleY: height * 0.48
    property real circleRadius: 162
    property real hubRibbonThickness: 172
    property real hubRibbonAngle: -31

    // Search resting layout
    readonly property real searchHighwayCenterX: Math.round(width * 0.36)
    readonly property real searchHighwayCenterY: Math.round(height * 0.50)
    readonly property real searchHighwayAngle: -62.0
    readonly property real searchHighwayThickness: 468
    readonly property real searchDividerX: Math.round(width * 0.645)

    // Dynamic active-row intersection target
    property real targetBarCenterX: searchHighwayCenterX
    property real targetBarCenterY: Math.round(height * 0.20)

    // Pure GPU motion properties
    property real ribbonSlide: 0.0
    property real arcMorph: 0.0
    property real entryRingSpin: -52.0
    property real idleRingAngle: 0.0
    property real circleSlide: 0.0
    property real targetInnerAngle: 10.0
    property bool innerSpinAnimEnabled: true

    // Interpolated Ribbon -> Highway transforms (pure GPU!)
    readonly property real curPivotX: hubCircleX + (searchHighwayCenterX - hubCircleX) * morphT
    readonly property real curPivotY: hubCircleY + (searchHighwayCenterY - hubCircleY) * morphT
    readonly property real curAngle: hubRibbonAngle + (searchHighwayAngle - hubRibbonAngle) * morphT
    readonly property real curThickness: hubRibbonThickness + (searchHighwayThickness - hubRibbonThickness) * morphT
    readonly property real hubGapStop: circleRadius + Math.round(circleRadius * 0.34)
    readonly property real curGapStop: hubGapStop * Math.max(0.0, 1.0 - morphT * 1.18)
    readonly property real tipScaleX: Math.max(0.0, 1.0 - morphT * 1.35)
    readonly property real tipScaleY: curThickness / 172.0
    readonly property real armLen: Math.max(width, height) * 1.45
    readonly property real travelDist: armLen + 180
    readonly property real circleDropDist: Math.max(height - hubCircleY + circleRadius + 80, 600)

    // Static ring constants (ZERO per-frame PathAngleArc re-tessellation!)
    readonly property real outerRingThickness: 34
    readonly property real innerRingGap: 11
    readonly property real innerRadius: Math.max(40, circleRadius - outerRingThickness - innerRingGap)
    readonly property real ringMidR: circleRadius - outerRingThickness * 0.5
    // Pure GPU uniform scale contraction for the converging white half-arcs (4.6x -> 1.0x!)
    readonly property real arcConvergeScale: 4.6 + (1.0 - 4.6) * arcMorph

    // True Atlus Circle-to-Bar Unroll (100% ROUND!)
    readonly property real circleMoveT: Math.max(0.0, Math.min(1.0, morphT / 0.50))
    readonly property real whiteBarExpandT: Math.max(0.0, Math.min(1.0, (morphT - 0.42) / 0.58))
    readonly property real circleCurX: hubCircleX + (targetBarCenterX - hubCircleX) * circleMoveT
    readonly property real circleCurY: hubCircleY + (targetBarCenterY - hubCircleY) * circleMoveT
    readonly property real uniformCircleScale: Math.max(0.0, 1.0 - Math.max(0.0, (morphT - 0.48) / 0.34))

    // Strictly 2-color, 2-layer Kotone Bright-Pink Ramp
    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color curFaceCol: Dat.Colors.brightPink            // #FF5D9E / #10B981
    readonly property color curSlabCol: isDh ? "#066E4B" : "#C42466"

    readonly property color ringWhite: "#FFFFFF"
    readonly property color seesGrey: isDh ? "#6B7D76" : "#8D848B"
    readonly property color quadLight: isDh ? "#E4FAF0" : "#FCE8F0"
    readonly property color quadMauve: isDh ? "#6BA892" : "#C58DA6"

    readonly property var seesChars: [
        { ch: "S", deg: -33.0 },
        { ch: ".", deg: -22.5 },
        { ch: "E", deg: -13.0 },
        { ch: ".", deg:  -3.5 },
        { ch: "E", deg:  +6.0 },
        { ch: ".", deg: +15.5 },
        { ch: "S", deg: +25.0 },
        { ch: ".", deg: +34.0 }
    ]

    function playOpenHub() {
        closeAnim.stop();
        closeSearchDirectAnim.stop();
        directSearchMode = false;
        ribbonSlide = 0.0;
        arcMorph = 0.0;
        entryRingSpin = -52.0;
        circleSlide = 0.0;
        innerSpinAnimEnabled = false;
        targetInnerAngle = 10.0;
        innerSpinAnimEnabled = true;
        openHubAnim.restart();
    }

    function playOpenSearchDirect() {
        closeAnim.stop();
        closeSearchDirectAnim.stop();
        directSearchMode = true;
        ribbonSlide = 0.0;
        arcMorph = 1.0;
        entryRingSpin = 0.0;
        circleSlide = 0.0;
        openSearchDirectAnim.restart();
    }

    function playCloseHub() {
        openHubAnim.stop();
        openSearchDirectAnim.stop();
        closeAnim.restart();
    }

    function playCloseSearchDirect() {
        openHubAnim.stop();
        openSearchDirectAnim.stop();
        closeSearchDirectAnim.restart();
    }

    function spinRight() { targetInnerAngle += 90; }
    function spinLeft() { targetInnerAngle -= 90; }

    ParallelAnimation {
        id: openHubAnim
        NumberAnimation { target: root; property: "ribbonSlide"; from: 0.0; to: 1.0; duration: Dat.Motion.ms(230); easing.type: Easing.OutQuint }
        NumberAnimation { target: root; property: "arcMorph"; from: 0.0; to: 1.0; duration: Dat.Motion.ms(275); easing.type: Easing.OutQuint }
        NumberAnimation { target: root; property: "entryRingSpin"; from: -52.0; to: 0.0; duration: Dat.Motion.ms(275); easing.type: Easing.OutQuint }
        SequentialAnimation {
            PauseAnimation { duration: Dat.Motion.ms(35) }
            NumberAnimation { target: root; property: "circleSlide"; from: 0.0; to: 1.0; duration: Dat.Motion.ms(240); easing.type: Easing.OutQuint }
        }
    }

    ParallelAnimation {
        id: openSearchDirectAnim
        NumberAnimation { target: root; property: "ribbonSlide"; from: 0.0; to: 1.0; duration: Dat.Motion.ms(230); easing.type: Easing.OutQuint }
        NumberAnimation { target: root; property: "circleSlide"; from: 0.0; to: 1.0; duration: Dat.Motion.ms(220); easing.type: Easing.OutQuint }
    }

    ParallelAnimation {
        id: closeAnim
        NumberAnimation { target: root; property: "arcMorph"; to: 0.0; duration: Dat.Motion.exitMs(225); easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "entryRingSpin"; to: -42.0; duration: Dat.Motion.exitMs(225); easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "circleSlide"; to: 0.0; duration: Dat.Motion.exitMs(210); easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "ribbonSlide"; to: 0.0; duration: Dat.Motion.exitMs(220); easing.type: Easing.InCubic }
    }

    ParallelAnimation {
        id: closeSearchDirectAnim
        NumberAnimation { target: root; property: "ribbonSlide"; to: 0.0; duration: Dat.Motion.exitMs(210); easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "circleSlide"; to: 0.0; duration: Dat.Motion.exitMs(200); easing.type: Easing.InCubic }
    }

    NumberAnimation on idleRingAngle {
        running: root.active && root.visible && root.morphT < 0.05
        from: 0
        to: 360
        duration: 54000
        loops: Animation.Infinite
    }

    // Reusable STATIC swallowtail tip (66x172 constant geometry — tessellated ONCE, scaled purely on GPU!)
    component SwallowtailCap: Shape {
        property color fillCol: root.curFaceCol
        property bool flipRight: false
        width: 66
        height: 172
        antialiasing: true
        vendorExtensionsEnabled: false

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: fillCol
            startX: flipRight ? 66 : 0; startY: 0
            PathLine { x: flipRight ? 0 : 66; y: 0 }
            PathLine { x: flipRight ? 66 : 0; y: 86 }
            PathLine { x: flipRight ? 0 : 66; y: 172 }
            PathLine { x: flipRight ? 66 : 0; y: 172 }
            PathLine { x: flipRight ? 66 : 0; y: 0 }
        }
    }

    // =========================================================================
    // 1. PURE-GPU ZERO-SEAM 2-LAYER BRIGHT-PINK DIAGONAL RIBBON <-> APP HIGHWAY
    //    Zero ShapePath vertex mutations during animation!
    // =========================================================================
    Item {
        id: ribbonPivot
        x: root.curPivotX
        y: root.curPivotY
        rotation: root.curAngle

        readonly property real leftArmEnd: -root.curGapStop - (66 * root.tipScaleX) + (root.morphT > 0.7 ? 18 : 0)
        readonly property real rightArmStart: root.curGapStop + (66 * root.tipScaleX) - (root.morphT > 0.7 ? 18 : 0)

        // ── LAYER 1 (z: 0): BOTH BACK SHADOW SLABS (Pure GPU Rectangles + Static Caps) ──
        Item {
            z: 0

            // Left-bottom back slab
            Item {
                x: -root.armLen + ribbonPivot.leftArmEnd - 8
                y: -root.curThickness * 0.5 + 14
                width: root.armLen
                height: root.curThickness
                transform: Translate { x: -(1.0 - root.ribbonSlide) * root.travelDist }

                Rectangle {
                    anchors.fill: parent
                    color: root.curSlabCol
                    antialiasing: true
                }

                SwallowtailCap {
                    visible: root.tipScaleX > 0.01
                    x: parent.width - 1
                    y: 0
                    fillCol: root.curSlabCol
                    flipRight: false
                    transform: Scale { xScale: root.tipScaleX; yScale: root.tipScaleY }
                }
            }

            // Right-top back slab
            Item {
                x: ribbonPivot.rightArmStart + 8
                y: -root.curThickness * 0.5 + 14
                width: root.armLen
                height: root.curThickness
                transform: Translate { x: (1.0 - root.ribbonSlide) * root.travelDist }

                Rectangle {
                    anchors.fill: parent
                    color: root.curSlabCol
                    antialiasing: true
                }

                SwallowtailCap {
                    visible: root.tipScaleX > 0.01
                    x: -66 * root.tipScaleX + 1
                    y: 0
                    fillCol: root.curSlabCol
                    flipRight: true
                    transform: Scale { xScale: root.tipScaleX; yScale: root.tipScaleY }
                }
            }
        }

        // ── LAYER 2 (z: 1): BOTH BRIGHT-PINK FRONT FACES (Always cleanly above BOTH slabs!) ──
        Item {
            z: 1

            // Left-bottom front face
            Item {
                x: -root.armLen + ribbonPivot.leftArmEnd
                y: -root.curThickness * 0.5
                width: root.armLen
                height: root.curThickness
                transform: Translate { x: -(1.0 - root.ribbonSlide) * root.travelDist }

                Rectangle {
                    anchors.fill: parent
                    color: root.curFaceCol
                    antialiasing: true
                }

                SwallowtailCap {
                    visible: root.tipScaleX > 0.01
                    x: parent.width - 1
                    y: 0
                    fillCol: root.curFaceCol
                    flipRight: false
                    transform: Scale { xScale: root.tipScaleX; yScale: root.tipScaleY }
                }
            }

            // Right-top front face
            Item {
                x: ribbonPivot.rightArmStart
                y: -root.curThickness * 0.5
                width: root.armLen
                height: root.curThickness
                transform: Translate { x: (1.0 - root.ribbonSlide) * root.travelDist }

                Rectangle {
                    anchors.fill: parent
                    color: root.curFaceCol
                    antialiasing: true
                }

                SwallowtailCap {
                    visible: root.tipScaleX > 0.01
                    x: -66 * root.tipScaleX + 1
                    y: 0
                    fillCol: root.curFaceCol
                    flipRight: true
                    transform: Scale { xScale: root.tipScaleX; yScale: root.tipScaleY }
                }
            }
        }
    }

    // =========================================================================
    // 2. STATIC PURE-GPU WHITE S.E.E.S. OUTER RING (Tessellated ONCE, 0 CPU cost!)
    // =========================================================================
    Item {
        id: outerRingMorphContainer
        visible: !root.directSearchMode && root.uniformCircleScale > 0.01
        x: root.circleCurX - root.circleRadius
        y: root.circleCurY - root.circleRadius
        width: root.circleRadius * 2
        height: root.circleRadius * 2
        transform: [
            Scale {
                origin.x: root.circleRadius
                origin.y: root.circleRadius
                xScale: root.uniformCircleScale * root.arcConvergeScale
                yScale: root.uniformCircleScale * root.arcConvergeScale
            },
            Rotation {
                origin.x: root.circleRadius
                origin.y: root.circleRadius
                angle: root.idleRingAngle + root.entryRingSpin
            }
        ]

        Shape {
            anchors.fill: parent
            antialiasing: true
            vendorExtensionsEnabled: false

            ShapePath {
                strokeWidth: root.outerRingThickness
                strokeColor: root.ringWhite
                fillColor: "transparent"
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: root.circleRadius; centerY: root.circleRadius
                    radiusX: root.ringMidR; radiusY: root.ringMidR
                    startAngle: 45; sweepAngle: 181
                }
            }

            ShapePath {
                strokeWidth: root.outerRingThickness
                strokeColor: root.ringWhite
                fillColor: "transparent"
                capStyle: ShapePath.FlatCap
                PathAngleArc {
                    centerX: root.circleRadius; centerY: root.circleRadius
                    radiusX: root.ringMidR; radiusY: root.ringMidR
                    startAngle: 225; sweepAngle: 181
                }
            }
        }

        Repeater {
            model: [45, 225]
            delegate: Item {
                required property real modelData
                x: root.circleRadius; y: root.circleRadius
                width: 0; height: 0; rotation: modelData

                Repeater {
                    model: root.seesChars
                    delegate: Item {
                        required property var modelData
                        width: 0; height: 0
                        rotation: modelData.deg

                        Text {
                            x: -implicitWidth * 0.5
                            y: -root.ringMidR - implicitHeight * 0.5
                            text: modelData.ch
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 21
                            font.weight: Font.Black
                            color: root.seesGrey
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 3. INNER 4-QUADRANT DISC (Static GPU Shape — 0 per-frame tessellation!)
    // =========================================================================
    Item {
        id: innerDiscCarrier
        visible: !root.directSearchMode && root.uniformCircleScale > 0.01
        x: root.circleCurX - root.innerRadius
        y: root.circleCurY - root.innerRadius
        width: root.innerRadius * 2
        height: root.innerRadius * 2
        transform: [
            Translate { y: (1.0 - root.circleSlide) * root.circleDropDist },
            Scale {
                origin.x: root.innerRadius
                origin.y: root.innerRadius
                xScale: root.uniformCircleScale
                yScale: root.uniformCircleScale
            }
        ]

        Shape {
            id: innerQuadDisc
            anchors.fill: parent
            rotation: root.targetInnerAngle
            transformOrigin: Item.Center
            antialiasing: true
            vendorExtensionsEnabled: false

            Behavior on rotation {
                enabled: root.innerSpinAnimEnabled
                NumberAnimation { duration: Dat.Motion.ms(190); easing.type: Easing.OutQuint }
            }

            ShapePath {
                strokeWidth: 0; strokeColor: "transparent"; fillColor: root.quadMauve
                PathAngleArc {
                    centerX: root.innerRadius; centerY: root.innerRadius
                    radiusX: root.innerRadius; radiusY: root.innerRadius
                    startAngle: 0; sweepAngle: 360
                }
            }

            ShapePath {
                strokeWidth: 0; strokeColor: "transparent"; fillColor: root.quadLight
                startX: root.innerRadius; startY: root.innerRadius
                PathLine { x: root.innerRadius * 2; y: root.innerRadius }
                PathAngleArc {
                    centerX: root.innerRadius; centerY: root.innerRadius
                    radiusX: root.innerRadius; radiusY: root.innerRadius
                    startAngle: 0; sweepAngle: 90; moveToStart: false
                }
                PathLine { x: root.innerRadius; y: root.innerRadius }
            }

            ShapePath {
                strokeWidth: 0; strokeColor: "transparent"; fillColor: root.quadLight
                startX: root.innerRadius; startY: root.innerRadius
                PathLine { x: 0; y: root.innerRadius }
                PathAngleArc {
                    centerX: root.innerRadius; centerY: root.innerRadius
                    radiusX: root.innerRadius; radiusY: root.innerRadius
                    startAngle: 180; sweepAngle: 90; moveToStart: false
                }
                PathLine { x: root.innerRadius; y: root.innerRadius }
            }
        }
    }
}

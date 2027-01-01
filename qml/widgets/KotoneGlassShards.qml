import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../data" as Dat

// Authentic P3R Status-Screen Right Plane + Clipped Kotone Glass Window + 6 Floating Rotating S.E.E.S. Eye-Glass Shards
// - Layer 0 (z:0): Cool Slate-Gray plane right of the divider line + tab-synced accent edge slab + white divider
// - Layer 1 (z:1): Masked Kotone Glass Polygon (2 sheen bands + 1-to-1 matched shadow + clean unobstructed Kotone inside!)
// - Layer 2 (z:2): Double-line cut-glass bevel frame ON TOP of Kotone's glass edges + dark charcoal bottom-right corner
// - Layer 3 (z:3): 6 uniquely shaped & angled floating S.E.E.S. eye-glass shards around Kotone:
//     * Each renders its S.E.E.S. eye close-up texture STRICTLY inside its own angular MultiEffect glass mask
//     * Slow weightless staggered GPU float (Translate + micro-Rotation, 0 CPU re-tessellation!)
//     * On Q/E tab switch: directional cascade (left->right on E, right->left on Q) 3D edge-on crystal prism flip
//       rotating all 9 S.E.E.S. party members (Yukari, Junpei, Akihiko, Mitsuru, Fuuka, Aigis, Ken, Koromaru, Shinjiro)!
// - Layer 4 (z:5-6): Top active-item slash header + bottom-right skewed SELECT stamp
Item {
    id: root

    property bool active: false
    property int activeTab: 0
    property real mouseNormX: 0.0
    property real mouseNormY: 0.0
    property string headerTag: "APPS · 0"
    property string activeItemName: "KOTONE SHELL"
    property string activeItemMeta: "S.E.E.S. LAUNCHER"

    // Smooth GPU mouse parallax channels (zero jitter, weightless 3D depth!)
    property real parX: mouseNormX
    Behavior on parX { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
    property real parY: mouseNormY
    Behavior on parY { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

    // Gradual constant weightless drift for Kotone & her shadow inside the main glass shard (+60% more noticeable!)
    property real heroDriftY: 0.0
    property real shadowDriftX: 0.0
    SequentialAnimation on heroDriftY {
        running: root.active && root.visible
        loops: Animation.Infinite
        NumberAnimation { to: -9.0; duration: 4300; easing.type: Easing.InOutSine }
        NumberAnimation { to:  9.0; duration: 4300; easing.type: Easing.InOutSine }
    }
    SequentialAnimation on shadowDriftX {
        running: root.active && root.visible
        loops: Animation.Infinite
        NumberAnimation { to: -13.5; duration: 5100; easing.type: Easing.InOutSine }
        NumberAnimation { to:  12.5; duration: 5100; easing.type: Easing.InOutSine }
    }

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property bool isMakoto: Dat.Colors.makoto
    readonly property color slateGrayBg: isDh ? "#1E2E2B" : (isMakoto ? "#243045" : "#3B404C")
    readonly property color glassTopCol: isDh ? "#3D5B55" : (isMakoto ? "#4C6B94" : "#7A8291")
    readonly property color glassBotCol: isDh ? "#263B37" : (isMakoto ? "#2E4669" : "#58606F")
    readonly property color cornerCharcoal: isDh ? "#131F1D" : (isMakoto ? "#101B2E" : "#22252E")
    property color accentSlab: isDh ? "#10B981" : (isMakoto ? "#005CE6" : "#D81B5B")
    property color accentBright: Dat.Colors.brightPink
    readonly property color activeCyan: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color inkDeep: isDh ? "#072219" : "#160610"

    // Tighter glass shard polygon matching user's red outline (hugs Kotone's crown & left silhouette)
    readonly property real gxTopL: Math.round(root.width * 0.56)
    readonly property real gyTopL: Math.round(root.height * 0.37)
    readonly property real gyTopR: Math.round(root.height * 0.36)
    readonly property real gxPeak: Math.round(root.width * 0.14)
    readonly property real gyPeak: Math.round(root.height * 0.58)
    readonly property real gxBotL: Math.round(root.width * 0.24)
    readonly property real gxBotR: Math.round(root.width * 0.74)
    readonly property real gyBevelR: Math.round(root.height * 0.73)

    // Pixel-exact size sync: all 4 Kotone portraits & duotone shadows share identical 960x960 aligned canvases
    readonly property real portraitCanvasH: Math.min(root.height * 0.92, 975)

    // 4-Tab Hero Kotone Shard Swap State (0=Esa, 1=Shiosakana, 2=Blackwing/PatManDX, 3=Ely)
    property int displayedKotoneTab: 0
    property int pendingKotoneTab: 0
    property int heroSwapDir: 1
    property real heroSwapX: 0.0
    property real shadowSwapX: 0.0
    property real heroSwapAlpha: 1.0
    property real heroGlintAlpha: 0.0

    SequentialAnimation {
        id: heroSwapSeq
        ParallelAnimation {
            NumberAnimation { target: root; property: "heroSwapX";      to: root.heroSwapDir * 48; duration: Dat.Motion.ms(90); easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "shadowSwapX";    to: root.heroSwapDir * 76; duration: Dat.Motion.ms(90); easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "heroSwapAlpha";  to: 0.0;                   duration: Dat.Motion.ms(90); easing.type: Easing.InCubic }
            NumberAnimation { target: root; property: "heroGlintAlpha"; to: 0.34;                  duration: Dat.Motion.ms(90); easing.type: Easing.InCubic }
        }
        ScriptAction {
            script: {
                root.displayedKotoneTab = root.pendingKotoneTab;
                root.heroSwapX = -root.heroSwapDir * 62;
                root.shadowSwapX = -root.heroSwapDir * 98;
            }
        }
        ParallelAnimation {
            NumberAnimation { target: root; property: "heroSwapX";      to: 0.0; duration: Dat.Motion.ms(215); easing.type: Easing.OutQuint }
            NumberAnimation { target: root; property: "shadowSwapX";    to: 0.0; duration: Dat.Motion.ms(240); easing.type: Easing.OutQuint }
            NumberAnimation { target: root; property: "heroSwapAlpha";  to: 1.0; duration: Dat.Motion.ms(185); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "heroGlintAlpha"; to: 0.0; duration: Dat.Motion.ms(215); easing.type: Easing.OutQuad }
        }
    }

    // 4-Tab Curated S.E.E.S. Eye-Shard Lineups (all 9 party members spotlighted across Q/E!)
    // IDs: 0002=Yukari, 0003=Junpei, 0004=Akihiko, 0005=Mitsuru, 0006=Fuuka, 0007=Aigis, 0008=Ken, 0009=Koromaru, 0010=Shinjiro
    // Slot order (left -> right): [0:Lower-Left, 1:Mid-Left, 2:Upper-Left, 3:Top-Mid, 4:Top-Right, 5:Right-Edge]
    readonly property var tabLineups: [
        ["0004", "0006", "0002", "0005", "0007", "0003"], // Tab 0 APPS:     Akihiko, Fuuka, Yukari, Mitsuru, Aigis, Junpei
        ["0009", "0008", "0003", "0002", "0010", "0007"], // Tab 1 FREQUENT: Koromaru, Ken, Junpei, Yukari, Shinjiro, Aigis
        ["0010", "0004", "0006", "0008", "0005", "0009"], // Tab 2 FILES:    Shinjiro, Akihiko, Fuuka, Ken, Mitsuru, Koromaru
        ["0006", "0009", "0007", "0010", "0002", "0005"]  // Tab 3 SETTINGS: Fuuka, Koromaru, Aigis, Shinjiro, Yukari, Mitsuru
    ]

    function lineupForTab(tabIdx) {
        var idx = Math.max(0, Math.min(tabLineups.length - 1, tabIdx));
        return tabLineups[idx];
    }

    function triggerTabFlip(tabIdx, dir) {
        var idx = Math.max(0, Math.min(tabLineups.length - 1, tabIdx));
        var lineup = tabLineups[idx];
        var d = (dir >= 0) ? 1 : -1;
        pendingKotoneTab = idx;
        heroSwapDir = d;
        heroSwapSeq.restart();
        for (var i = 0; i < floatingShardsRepeater.count; i++) {
            var item = floatingShardsRepeater.itemAt(i);
            if (item) {
                var orderIdx = (d > 0) ? i : (floatingShardsRepeater.count - 1 - i);
                item.triggerFlip(lineup[i], d, orderIdx * 22);
            }
        }
    }

    function snapTabLineup(tabIdx) {
        var idx = Math.max(0, Math.min(tabLineups.length - 1, tabIdx));
        var lineup = tabLineups[idx];
        heroSwapSeq.stop();
        displayedKotoneTab = idx;
        pendingKotoneTab = idx;
        heroSwapX = 0.0;
        shadowSwapX = 0.0;
        heroSwapAlpha = 1.0;
        heroGlintAlpha = 0.0;
        for (var i = 0; i < floatingShardsRepeater.count; i++) {
            var item = floatingShardsRepeater.itemAt(i);
            if (item) item.snapImmediate(lineup[i]);
        }
    }

    // Zero-hitch VRAM preload of all 9 S.E.E.S. eye glass PNGs + all 4 Kotone hero portraits & shadows!
    Item {
        visible: false
        Repeater {
            model: ["0002", "0003", "0004", "0005", "0006", "0007", "0008", "0009", "0010"]
            delegate: Image {
                required property string modelData
                width: 1; height: 1
                source: AssetsBaseUrl + "search/party_shards/glass_" + modelData + ".png"
                sourceSize.width: 280; sourceSize.height: 140
                cache: true
            }
        }
        Repeater {
            model: [0, 1, 2, 3]
            delegate: Item {
                id: preHero
                required property int modelData
                Image {
                    width: 1; height: 1
                    source: AssetsBaseUrl + (root.isMakoto
                        ? ("search/makoto_shards/shard_" + preHero.modelData + ".png")
                        : ("search/kotone_shards/kotone_" + preHero.modelData + ".png"))
                    sourceSize.width: 960; sourceSize.height: 960
                    cache: true
                }
                Image {
                    width: 1; height: 1
                    source: AssetsBaseUrl + (root.isMakoto
                        ? ("search/makoto_shards/shard_" + preHero.modelData + "_shadow.png")
                        : ("search/kotone_shards/kotone_" + preHero.modelData + "_shadow.png"))
                    sourceSize.width: 960; sourceSize.height: 960
                    cache: true
                }
            }
        }
    }

    // =========================================================================
    // REUSABLE PURE-GPU FLOATING CUT-GLASS S.E.E.S. EYE SHARD
    // - Constant 5-vertex angular polygon (tessellated ONCE, 0 CPU cost per frame!)
    // - Eye texture masked strictly INSIDE its own glass polygon
    // - Staggered slow weightless float + 3-beat edge-on crystal prism flip on Q/E!
    // =========================================================================
    component FloatingEyeShard: Item {
        id: shardRoot

        property string displayedId: "0002"
        property string pendingId: "0002"
        property var pts: [[0.0, 0.2], [0.8, 0.0], [1.0, 0.6], [0.5, 1.0], [0.1, 0.85]]
        property real baseRot: 0.0
        property real driftAmpY: 15.0
        property real driftAmpX: 7.5
        property real swayAmpDeg: 4.6
        property real yaw3DAmpDeg: 18.0
        property real pitch3DAmpDeg: 13.0
        property real parallaxDepth: 14.0
        property int floatDur: 4200
        property int floatPhasePause: 0

        // Pure GPU flip, 3D tilt & float channels
        property real idleY: 0.0
        property real idleX: 0.0
        property real idleRot: 0.0
        property real idleYaw3D: 0.0
        property real idlePitch3D: 0.0
        property real flipScaleX: 1.0
        property real flipShiftX: 0.0
        property real flipTilt: 0.0
        property real glintAlpha: 0.0
        property int flipDir: 1
        property int cascadeDelayMs: 0

        function snapImmediate(charId) {
            flipSeq.stop();
            displayedId = charId;
            pendingId = charId;
            flipScaleX = 1.0;
            flipShiftX = 0.0;
            flipTilt = 0.0;
            glintAlpha = 0.0;
        }

        function triggerFlip(nextId, dir, delayMs) {
            pendingId = nextId;
            flipDir = (dir >= 0) ? 1 : -1;
            cascadeDelayMs = delayMs;
            flipSeq.restart();
        }

        transform: [
            Scale {
                origin.x: shardRoot.width * 0.5
                origin.y: shardRoot.height * 0.5
                xScale: shardRoot.flipScaleX
                yScale: 1.0
            },
            // True 3D Crystal Yaw (Y-axis) & Pitch (X-axis) so each glass shard turns in 3D space!
            Rotation {
                origin.x: shardRoot.width * 0.5
                origin.y: shardRoot.height * 0.5
                axis { x: 0; y: 1; z: 0 }
                angle: shardRoot.idleYaw3D + root.parX * 8.0
            },
            Rotation {
                origin.x: shardRoot.width * 0.5
                origin.y: shardRoot.height * 0.5
                axis { x: 1; y: 0; z: 0 }
                angle: shardRoot.idlePitch3D - root.parY * 6.0
            },
            Rotation {
                origin.x: shardRoot.width * 0.5
                origin.y: shardRoot.height * 0.5
                angle: shardRoot.baseRot + shardRoot.idleRot + shardRoot.flipTilt
            },
            Translate {
                x: shardRoot.idleX + shardRoot.flipShiftX + root.parX * shardRoot.parallaxDepth
                y: shardRoot.idleY + root.parY * (shardRoot.parallaxDepth * 0.65)
            }
        ]

        // Weightless staggered idle drift & organic 3D crystal tumble (paused automatically when Search is closed)
        SequentialAnimation on idleY {
            running: root.active && root.visible
            loops: Animation.Infinite
            PauseAnimation { duration: shardRoot.floatPhasePause }
            NumberAnimation { to: -shardRoot.driftAmpY; duration: shardRoot.floatDur; easing.type: Easing.InOutSine }
            NumberAnimation { to: shardRoot.driftAmpY * 0.8; duration: shardRoot.floatDur; easing.type: Easing.InOutSine }
        }

        SequentialAnimation on idleX {
            running: root.active && root.visible
            loops: Animation.Infinite
            PauseAnimation { duration: Math.round(shardRoot.floatPhasePause * 0.6) }
            NumberAnimation { to: shardRoot.driftAmpX; duration: Math.round(shardRoot.floatDur * 1.15); easing.type: Easing.InOutSine }
            NumberAnimation { to: -shardRoot.driftAmpX; duration: Math.round(shardRoot.floatDur * 1.15); easing.type: Easing.InOutSine }
        }

        SequentialAnimation on idleRot {
            running: root.active && root.visible
            loops: Animation.Infinite
            NumberAnimation { to: shardRoot.swayAmpDeg; duration: Math.round(shardRoot.floatDur * 1.18); easing.type: Easing.InOutSine }
            NumberAnimation { to: -shardRoot.swayAmpDeg; duration: Math.round(shardRoot.floatDur * 1.18); easing.type: Easing.InOutSine }
        }

        SequentialAnimation on idleYaw3D {
            running: root.active && root.visible
            loops: Animation.Infinite
            PauseAnimation { duration: Math.round(shardRoot.floatPhasePause * 0.8) }
            NumberAnimation { to: shardRoot.yaw3DAmpDeg; duration: Math.round(shardRoot.floatDur * 1.05); easing.type: Easing.InOutSine }
            NumberAnimation { to: -shardRoot.yaw3DAmpDeg; duration: Math.round(shardRoot.floatDur * 1.05); easing.type: Easing.InOutSine }
        }

        SequentialAnimation on idlePitch3D {
            running: root.active && root.visible
            loops: Animation.Infinite
            PauseAnimation { duration: Math.round(shardRoot.floatPhasePause * 0.4) }
            NumberAnimation { to: shardRoot.pitch3DAmpDeg; duration: Math.round(shardRoot.floatDur * 1.32); easing.type: Easing.InOutSine }
            NumberAnimation { to: -shardRoot.pitch3DAmpDeg; duration: Math.round(shardRoot.floatDur * 1.32); easing.type: Easing.InOutSine }
        }

        // 3-Beat 3D Edge-On Crystal Prism Flip (invisible swap at flipScaleX === 0!)
        SequentialAnimation {
            id: flipSeq
            PauseAnimation { duration: shardRoot.cascadeDelayMs }
            ParallelAnimation {
                NumberAnimation { target: shardRoot; property: "flipScaleX"; to: 0.0; duration: Dat.Motion.ms(105); easing.type: Easing.InCubic }
                NumberAnimation { target: shardRoot; property: "flipShiftX"; to: shardRoot.flipDir * 16; duration: Dat.Motion.ms(105); easing.type: Easing.InCubic }
                NumberAnimation { target: shardRoot; property: "flipTilt";   to: shardRoot.flipDir * 16; duration: Dat.Motion.ms(105); easing.type: Easing.InCubic }
                NumberAnimation { target: shardRoot; property: "glintAlpha"; to: 0.65; duration: Dat.Motion.ms(105); easing.type: Easing.InCubic }
            }
            ScriptAction {
                script: {
                    shardRoot.displayedId = shardRoot.pendingId;
                    shardRoot.flipShiftX = -shardRoot.flipDir * 12;
                    shardRoot.flipTilt = -shardRoot.flipDir * 10;
                }
            }
            ParallelAnimation {
                NumberAnimation { target: shardRoot; property: "flipScaleX"; to: 1.0; duration: Dat.Motion.ms(195); easing.type: Easing.OutQuint }
                NumberAnimation { target: shardRoot; property: "flipShiftX"; to: 0.0; duration: Dat.Motion.ms(195); easing.type: Easing.OutQuint }
                NumberAnimation { target: shardRoot; property: "flipTilt";   to: 0.0; duration: Dat.Motion.ms(195); easing.type: Easing.OutQuint }
                NumberAnimation { target: shardRoot; property: "glintAlpha"; to: 0.0; duration: Dat.Motion.ms(195); easing.type: Easing.OutQuad }
            }
        }

        // Static Polygon Mask (tessellated ONCE!)
        Item {
            id: shardMask
            anchors.fill: parent
            visible: false
            layer.enabled: true

            Shape {
                anchors.fill: parent
                antialiasing: true
                vendorExtensionsEnabled: false
                ShapePath {
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillColor: "#FFFFFF"
                    startX: shardRoot.pts[0][0] * shardRoot.width
                    startY: shardRoot.pts[0][1] * shardRoot.height
                    PathLine { x: shardRoot.pts[1][0] * shardRoot.width; y: shardRoot.pts[1][1] * shardRoot.height }
                    PathLine { x: shardRoot.pts[2][0] * shardRoot.width; y: shardRoot.pts[2][1] * shardRoot.height }
                    PathLine { x: shardRoot.pts[3][0] * shardRoot.width; y: shardRoot.pts[3][1] * shardRoot.height }
                    PathLine { x: shardRoot.pts[4][0] * shardRoot.width; y: shardRoot.pts[4][1] * shardRoot.height }
                    PathLine { x: shardRoot.pts[0][0] * shardRoot.width; y: shardRoot.pts[0][1] * shardRoot.height }
                }
            }
        }

        // Masked Glass Interior: S.E.E.S. Eye Texture + Specular Glass Sheen + Edge-On Glint
        Item {
            anchors.fill: parent
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: shardMask
            }

            Rectangle {
                anchors.fill: parent
                color: root.isDh ? "#2C4640" : "#5A6272"
            }

            Image {
                anchors.fill: parent
                source: AssetsBaseUrl + "search/party_shards/glass_" + shardRoot.displayedId + ".png"
                sourceSize.width: 280
                sourceSize.height: 140
                fillMode: Image.PreserveAspectCrop
                smooth: true
                cache: true
                opacity: 0.88
            }

            // Subtle translucent glass reflection veil & diagonal crystal sheen stripe
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: "#22DCE8FA" }
                    GradientStop { position: 0.5; color: "#08FFFFFF" }
                    GradientStop { position: 1.0; color: "#28161A26" }
                }
            }

            Rectangle {
                x: -parent.width * 0.2 + shardRoot.idleYaw3D * 1.4
                y: parent.height * 0.34 + shardRoot.idlePitch3D * 0.7
                width: parent.width * 1.5
                height: Math.max(10, parent.height * 0.14)
                rotation: -16
                color: "#2CFFFFFF"
            }

            // Bright specular flash as the glass shard catches light edge-on during flip (plus subtle 3D tilt sheen!)
            Rectangle {
                anchors.fill: parent
                color: "#FFFFFF"
                opacity: Math.min(0.72, shardRoot.glintAlpha + Math.abs(shardRoot.idleYaw3D) * 0.0045)
            }
        }

        // Crisp Cut-Glass Outer Crystal Rim
        Shape {
            anchors.fill: parent
            antialiasing: true
            vendorExtensionsEnabled: false
            ShapePath {
                strokeWidth: 2.2
                strokeColor: "#E4EEF9"
                fillColor: "transparent"
                startX: shardRoot.pts[0][0] * shardRoot.width
                startY: shardRoot.pts[0][1] * shardRoot.height
                PathLine { x: shardRoot.pts[1][0] * shardRoot.width; y: shardRoot.pts[1][1] * shardRoot.height }
                PathLine { x: shardRoot.pts[2][0] * shardRoot.width; y: shardRoot.pts[2][1] * shardRoot.height }
                PathLine { x: shardRoot.pts[3][0] * shardRoot.width; y: shardRoot.pts[3][1] * shardRoot.height }
                PathLine { x: shardRoot.pts[4][0] * shardRoot.width; y: shardRoot.pts[4][1] * shardRoot.height }
                PathLine { x: shardRoot.pts[0][0] * shardRoot.width; y: shardRoot.pts[0][1] * shardRoot.height }
            }
        }

        // Subtle Inner Parallel Cut-Glass Bevel Line (pure GPU scale!)
        Shape {
            anchors.fill: parent
            antialiasing: true
            vendorExtensionsEnabled: false
            transform: Scale {
                origin.x: shardRoot.width * 0.5
                origin.y: shardRoot.height * 0.5
                xScale: 0.90
                yScale: 0.88
            }
            ShapePath {
                strokeWidth: 1.1
                strokeColor: "#66FFFFFF"
                fillColor: "transparent"
                startX: shardRoot.pts[0][0] * shardRoot.width
                startY: shardRoot.pts[0][1] * shardRoot.height
                PathLine { x: shardRoot.pts[1][0] * shardRoot.width; y: shardRoot.pts[1][1] * shardRoot.height }
                PathLine { x: shardRoot.pts[2][0] * shardRoot.width; y: shardRoot.pts[2][1] * shardRoot.height }
                PathLine { x: shardRoot.pts[3][0] * shardRoot.width; y: shardRoot.pts[3][1] * shardRoot.height }
                PathLine { x: shardRoot.pts[4][0] * shardRoot.width; y: shardRoot.pts[4][1] * shardRoot.height }
                PathLine { x: shardRoot.pts[0][0] * shardRoot.width; y: shardRoot.pts[0][1] * shardRoot.height }
            }
        }
    }

    // =========================================================================
    // LAYER 0: COOL SLATE-GRAY RIGHT PLANE + TAB-SYNCED EDGE SLAB + DIVIDER LINE
    // =========================================================================
    Shape {
        anchors.fill: parent
        z: 0
        antialiasing: true
        vendorExtensionsEnabled: false

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.accentSlab
            startX: 8; startY: 0
            PathLine { x: root.width; y: 0 }
            PathLine { x: root.width; y: root.height }
            PathLine { x: -4; y: root.height }
            PathLine { x: 8; y: 0 }
        }

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.slateGrayBg
            startX: 18; startY: 0
            PathLine { x: root.width; y: 0 }
            PathLine { x: root.width; y: root.height }
            PathLine { x: 6; y: root.height }
            PathLine { x: 18; y: 0 }
        }

        ShapePath {
            strokeWidth: 5
            strokeColor: "#FFFFFF"
            fillColor: "transparent"
            startX: 18; startY: 0
            PathLine { x: 6; y: root.height }
        }
    }

    // =========================================================================
    // LAYER 1: MASKED KOTONE GLASS WINDOW (2 SHEEN LINES + SAME-SIZE SHADOW + KOTONE INSIDE!)
    // =========================================================================
    Item {
        id: glassWindowMask
        anchors.fill: parent
        visible: false
        layer.enabled: true

        Shape {
            anchors.fill: parent
            antialiasing: true
            vendorExtensionsEnabled: false
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: "#FFFFFF"
                startX: root.gxTopL; startY: root.gyTopL
                PathLine { x: root.width; y: root.gyTopR }
                PathLine { x: root.width; y: root.gyBevelR }
                PathLine { x: root.gxBotR; y: root.height }
                PathLine { x: root.gxBotL; y: root.height }
                PathLine { x: root.gxPeak; y: root.gyPeak }
                PathLine { x: root.gxTopL; y: root.gyTopL }
            }
        }
    }

    Item {
        id: glassInterior
        anchors.fill: parent
        z: 1
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: glassWindowMask
        }

        // 1A. Translucent cool silver-gray glass base
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.34; color: root.glassTopCol }
                GradientStop { position: 0.72; color: root.glassBotCol }
                GradientStop { position: 1.00; color: root.slateGrayBg }
            }
        }

        // 1B. ONLY TWO CLEAN GLASS SHEEN BANDS (1 THICK + 1 THIN, lowered inside the tighter shard!)
        Item {
            x: root.width * 0.56
            y: root.height * 0.64
            width: 1
            height: 1
            rotation: -3

            Rectangle {
                x: -600; y: -56
                width: 1200; height: 56
                color: "#32FFFFFF"
            }
            Rectangle {
                x: -600; y: 18
                width: 1200; height: 13
                color: "#48FFFFFF"
            }
        }

        // 1C. SAME-SIZE PROTAGONIST / S.E.E.S. DUOTONE SHADOW (1:1 aligned per tab, trailing directional swap + parallax!)
        Image {
            anchors.right: parent.right
            anchors.rightMargin: -124
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -38
            height: root.portraitCanvasH
            width: root.portraitCanvasH
            source: AssetsBaseUrl + (root.isMakoto
                ? ("search/makoto_shards/shard_" + root.displayedKotoneTab + "_shadow.png")
                : ("search/kotone_shards/kotone_" + root.displayedKotoneTab + "_shadow.png"))
            sourceSize.width: 960
            sourceSize.height: 960
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            cache: true
            opacity: 0.84 * root.heroSwapAlpha
            transform: Translate {
                x: root.shadowDriftX + root.shadowSwapX + root.parX * 11.0
                y: root.heroDriftY * 1.25 + root.parY * 7.0
            }
        }

        // 1D. CLEAN HERO PORTRAIT (Kotone: Esa/Shiosakana/Blackwing/Ely | Makoto: Makoto/Yukari/Aigis/Mitsuru on Q/E!)
        Image {
            anchors.right: parent.right
            anchors.rightMargin: -212
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -34
            height: root.portraitCanvasH
            width: root.portraitCanvasH
            source: AssetsBaseUrl + (root.isMakoto
                ? ("search/makoto_shards/shard_" + root.displayedKotoneTab + ".png")
                : ("search/kotone_shards/kotone_" + root.displayedKotoneTab + ".png"))
            sourceSize.width: 960
            sourceSize.height: 960
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            cache: true
            opacity: root.heroSwapAlpha
            transform: Translate {
                x: root.heroSwapX + root.parX * 6.0
                y: root.heroDriftY + root.parY * 4.0
            }
        }

        // 1E. Subtle specular crystal glint across the main glass shard during Q/E swap
        Rectangle {
            anchors.fill: parent
            color: "#FFFFFF"
            opacity: root.heroGlintAlpha
        }
    }

    // =========================================================================
    // LAYER 2: DOUBLE-LINE CUT-GLASS BEVEL FRAME ON TOP + BOTTOM-RIGHT CHARCOAL CORNER
    // =========================================================================
    Shape {
        anchors.fill: parent
        z: 2
        antialiasing: true
        vendorExtensionsEnabled: false

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.cornerCharcoal
            startX: root.gxBotR + 2; startY: root.height
            PathLine { x: root.width; y: root.gyBevelR + 2 }
            PathLine { x: root.width; y: root.height }
            PathLine { x: root.gxBotR + 2; y: root.height }
        }

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: "#1CFFFFFF"
            startX: root.width; startY: root.gyTopR
            PathLine { x: root.gxTopL; y: root.gyTopL }
            PathLine { x: root.gxPeak; y: root.gyPeak }
            PathLine { x: root.gxBotL; y: root.height }
            PathLine { x: root.gxBotL + 11; y: root.height }
            PathLine { x: root.gxPeak + 12; y: root.gyPeak + 4 }
            PathLine { x: root.gxTopL + 7; y: root.gyTopL + 11 }
            PathLine { x: root.width; y: root.gyTopR + 11 }
            PathLine { x: root.width; y: root.gyTopR }
        }

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: "#1AFFFFFF"
            startX: root.gxBotR; startY: root.height
            PathLine { x: root.width; y: root.gyBevelR }
            PathLine { x: root.width; y: root.gyBevelR - 13 }
            PathLine { x: root.gxBotR - 14; y: root.height }
            PathLine { x: root.gxBotR; y: root.height }
        }

        ShapePath {
            strokeWidth: 2.8
            strokeColor: "#E8F0FA"
            fillColor: "transparent"
            startX: root.width; startY: root.gyTopR
            PathLine { x: root.gxTopL; y: root.gyTopL }
            PathLine { x: root.gxPeak; y: root.gyPeak }
            PathLine { x: root.gxBotL; y: root.height }
        }

        ShapePath {
            strokeWidth: 1.6
            strokeColor: "#94FFFFFF"
            fillColor: "transparent"
            startX: root.width; startY: root.gyTopR + 11
            PathLine { x: root.gxTopL + 7; y: root.gyTopL + 11 }
            PathLine { x: root.gxPeak + 12; y: root.gyPeak + 4 }
            PathLine { x: root.gxBotL + 11; y: root.height }
        }

        ShapePath {
            strokeWidth: 2.8
            strokeColor: "#DCE6F4"
            fillColor: "transparent"
            startX: root.gxBotR; startY: root.height
            PathLine { x: root.width; y: root.gyBevelR }
        }

        ShapePath {
            strokeWidth: 1.6
            strokeColor: "#80FFFFFF"
            fillColor: "transparent"
            startX: root.gxBotR - 14; startY: root.height
            PathLine { x: root.width; y: root.gyBevelR - 13 }
        }
    }

    // =========================================================================
    // LAYER 3: 6 FLOATING S.E.E.S. EYE-GLASS SHARDS (MATCHING USER SKETCH POSITIONS!)
    // Clipped cleanly to the right of the divider line (x >= 18), NEVER covering Kotone's face!
    // =========================================================================
    Item {
        x: 18
        y: 0
        width: root.width - 18
        height: root.height
        clip: true
        z: 3

        Repeater {
            id: floatingShardsRepeater
            // Ordered left -> right so Q/E cascade sweeps continuously across the panel!
            model: [
                // 0: Lower-Left Sharp Sliver (+60% autonomous 3D float & crystal yaw/pitch!)
                {
                    px: 0.03, py: 0.65, w: 126, h: 120, rot: -12,
                    ampY: 16.0, ampX: 6.8, sway: 4.8, yaw3d: 20.0, pitch3d: 14.0, dur: 4000, phase: 180, depth: 12.0,
                    pts: [[0.06, 0.44], [0.96, 0.02], [0.74, 0.56], [0.36, 0.98], [0.02, 0.64]]
                },
                // 1: Mid-Left Steep Wedge
                {
                    px: 0.04, py: 0.44, w: 136, h: 134, rot: -16,
                    ampY: 18.5, ampX: 8.0, sway: 4.5, yaw3d: 18.0, pitch3d: 13.0, dur: 4500, phase: 480, depth: 16.0,
                    pts: [[0.14, 0.14], [0.84, 0.02], [0.98, 0.36], [0.22, 0.98], [0.02, 0.62]]
                },
                // 2: Upper-Left Slanted Blade
                {
                    px: 0.08, py: 0.27, w: 204, h: 86, rot: -9,
                    ampY: 14.0, ampX: 9.0, sway: 3.9, yaw3d: 16.0, pitch3d: 12.0, dur: 3800, phase: 0, depth: 11.0,
                    pts: [[0.02, 0.52], [0.86, 0.04], [0.99, 0.72], [0.46, 0.96], [0.05, 0.88]]
                },
                // 3: Top-Mid Faceted Kite/Triangle
                {
                    px: 0.38, py: 0.17, w: 174, h: 118, rot: 11,
                    ampY: 20.0, ampX: 6.5, sway: 5.4, yaw3d: 22.0, pitch3d: 15.0, dur: 4800, phase: 340, depth: 18.0,
                    pts: [[0.04, 0.18], [0.58, 0.02], [0.98, 0.32], [0.54, 0.98], [0.18, 0.52]]
                },
                // 4: Top-Right Large Cut-Glass Trapezoid
                {
                    px: 0.65, py: 0.15, w: 214, h: 142, rot: -6,
                    ampY: 16.0, ampX: 9.0, sway: 4.1, yaw3d: 17.0, pitch3d: 11.5, dur: 4300, phase: 720, depth: 14.0,
                    pts: [[0.16, 0.12], [0.96, 0.02], [0.90, 0.88], [0.04, 0.96], [0.08, 0.42]]
                },
                // 5: Right-Edge Angled Chip
                {
                    px: 0.81, py: 0.31, w: 138, h: 92, rot: 8,
                    ampY: 13.0, ampX: 5.5, sway: 4.7, yaw3d: 21.0, pitch3d: 14.5, dur: 3900, phase: 260, depth: 10.0,
                    pts: [[0.04, 0.14], [0.96, 0.04], [0.99, 0.86], [0.36, 0.98], [0.10, 0.66]]
                }
            ]
            delegate: FloatingEyeShard {
                required property var modelData
                required property int index

                x: Math.round((root.width - 18) * modelData.px)
                y: Math.round(root.height * modelData.py)
                width: modelData.w
                height: modelData.h
                pts: modelData.pts
                baseRot: modelData.rot
                driftAmpY: modelData.ampY
                driftAmpX: modelData.ampX
                swayAmpDeg: modelData.sway
                yaw3DAmpDeg: modelData.yaw3d
                pitch3DAmpDeg: modelData.pitch3d
                parallaxDepth: modelData.depth
                floatDur: modelData.dur
                floatPhasePause: modelData.phase
                Component.onCompleted: {
                    var initId = root.lineupForTab(root.activeTab)[index];
                    displayedId = initId;
                    pendingId = initId;
                }
            }
        }
    }

    // =========================================================================
    // LAYER 4: UPPER ACTIVE ITEM HEADER SLASH (CLEANLY ABOVE THE FLOATING SHARDS!)
    // =========================================================================
    Item {
        x: 42
        y: 26
        width: root.width - 68
        height: 112
        z: 5

        Text {
            x: 4
            y: 0
            text: root.headerTag
            font.family: Dat.Colors.fontUI
            font.pixelSize: 13
            font.weight: Font.Black
            font.italic: true
            font.letterSpacing: 1.6
            color: root.activeCyan
        }

        Item {
            x: 0
            y: 24
            width: parent.width
            height: 42

            Rectangle {
                anchors.fill: parent
                color: "#FFFFFF"
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.18, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 4
                    color: root.activeCyan
                }
            }

            Text {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                verticalAlignment: Text.AlignVCenter
                text: root.activeItemName
                font.family: Dat.Colors.fontUI
                font.pixelSize: 21
                font.weight: Font.Black
                font.italic: true
                elide: Text.ElideRight
                color: root.inkDeep
            }
        }

        Text {
            x: 6
            y: 74
            width: parent.width - 12
            text: root.activeItemMeta
            font.family: Dat.Colors.fontUI
            font.pixelSize: 12
            font.weight: Font.Bold
            font.italic: true
            elide: Text.ElideRight
            color: "#D8E0EC"
        }
    }

    // =========================================================================
    // LAYER 5: BOTTOM-RIGHT SKEWED "SELECT" STAMP + SUBTLE CORNER GLASS CONFETTI
    // =========================================================================
    Item {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 240
        height: 150
        z: 6

        Repeater {
            model: [
                { rx: 14,  ry: 62,  w: 22, h: 16, rot: -18, col: "#E8FF4F7A" },
                { rx: 196, ry: 22,  w: 20, h: 18, rot: 24,  col: "#E0FF7A45" },
                { rx: 152, ry: 108, w: 26, h: 14, rot: -32, col: "#D8FF3B5C" },
                { rx: 206, ry: 96,  w: 18, h: 20, rot: 14,  col: "#B8FFFFFF" },
                { rx: 58,  ry: 118, w: 18, h: 12, rot: 28,  col: "#CCFF8E52" }
            ]
            delegate: Shape {
                required property var modelData
                x: modelData.rx
                y: modelData.ry
                width: modelData.w
                height: modelData.h
                rotation: modelData.rot
                antialiasing: true
                vendorExtensionsEnabled: false
                ShapePath {
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillColor: root.isDh ? "#CC34D399" : modelData.col
                    startX: 0; startY: height * 0.65
                    PathLine { x: width; y: 0 }
                    PathLine { x: width * 0.72; y: height }
                    PathLine { x: 0; y: height * 0.65 }
                }
            }
        }

        Item {
            anchors.right: parent.right
            anchors.rightMargin: 28
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 36
            width: 176
            height: 44

            Rectangle {
                anchors.fill: parent
                color: "#15141C"
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.18, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }

            Rectangle { x: 14; y: 9;  width: 12; height: 12; color: root.accentBright }
            Rectangle { x: 26; y: 21; width: 12; height: 12; color: root.accentBright }

            Text {
                x: 48
                anchors.verticalCenter: parent.verticalCenter
                text: "SELECT"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 22
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: 1.4
                color: root.accentBright
            }
        }
    }
}

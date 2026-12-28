import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../data" as Dat

// Phase B Rev 6: Right-Side Charcoal-Slate Plane + Winking Kotone + Jagged Crystal Glass Shards
// - ZERO floating purple rectangles!
// - Full-height right charcoal-slate plane (#22202A / Dark Hour #111C19) with 2-layer saturated accent edge
// - Big unobstructed winking Kotone portrait + offset crimson silhouette shadow
// - Tight cluster of razor-sharp jagged crystal shards in the lower-left "glasses" zone,
//   including real clipped slices of kotone_shard_glass.png reflection + crisp white specular bevel edges!
Item {
    id: root

    property bool active: false
    property string headerTag: "APPS · 0"
    property string activeItemName: "KOTONE SHELL"
    property string activeItemMeta: "S.E.E.S. LAUNCHER"

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color charcoalFill: isDh ? "#111C19" : "#22202A"
    readonly property color accentSlab: isDh ? "#10B981" : "#D81B5B"
    readonly property color accentBright: Dat.Colors.brightPink
    readonly property color activeCyan: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color inkDeep: isDh ? "#072219" : "#160610"

    // 1. Full-Height Right Charcoal-Slate Vector Plane (strictly 2-layer P3R stack + crisp white left divider edge!)
    Shape {
        anchors.fill: parent
        antialiasing: true
        vendorExtensionsEnabled: false

        // Layer 1: Saturated Kotone magenta/emerald offset edge slab peeking past the left divider
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.accentSlab
            startX: 10; startY: 0
            PathLine { x: root.width; y: 0 }
            PathLine { x: root.width; y: root.height }
            PathLine { x: -4; y: root.height }
            PathLine { x: 10; y: 0 }
        }

        // Layer 2: Solid flat matte Charcoal-Slate plane
        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.charcoalFill
            startX: 20; startY: 0
            PathLine { x: root.width; y: 0 }
            PathLine { x: root.width; y: root.height }
            PathLine { x: 6; y: root.height }
            PathLine { x: 20; y: 0 }
        }

        // Crisp pure-white leading divider line along the left edge (where S.E.E.S. circle flattens & locks!)
        ShapePath {
            strokeWidth: 6
            strokeColor: "#FFFFFF"
            fillColor: "transparent"
            startX: 20; startY: 0
            PathLine { x: 6; y: root.height }
        }
    }

    // Subtle giant background vertical watermark inside charcoal plane
    Text {
        x: 36
        y: 120
        text: "SELECT"
        rotation: 90
        transformOrigin: Item.TopLeft
        font.family: Dat.Colors.fontUI
        font.pixelSize: 136
        font.weight: Font.Black
        font.italic: true
        font.letterSpacing: -4
        color: "#0CFFFFFF"
    }

    // 2. Upper-Left Active Item Header Slash inside the Charcoal Plane
    Item {
        x: 42
        y: 38
        width: root.width - 68
        height: 120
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

        // Crisp skewed white data banner for active app title
        Item {
            x: 0
            y: 26
            width: parent.width
            height: 44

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
                font.pixelSize: 22
                font.weight: Font.Black
                font.italic: true
                elide: Text.ElideRight
                color: root.inkDeep
            }
        }

        Text {
            x: 6
            y: 78
            width: parent.width - 12
            text: root.activeItemMeta
            font.family: Dat.Colors.fontUI
            font.pixelSize: 12
            font.weight: Font.Bold
            font.italic: true
            elide: Text.ElideRight
            color: "#C4BCC8"
        }
    }

    // 3. Offset Crimson Silhouette Shadow behind Winking Kotone (VRAM-bounded sourceSize!)
    Image {
        anchors.right: parent.right
        anchors.rightMargin: -12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -12
        height: Math.min(parent.height * 0.86, 860)
        width: height
        source: AssetsBaseUrl + "search/kotone_shard_shadow.png"
        sourceSize.width: 512
        sourceSize.height: 512
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        opacity: 0.72
        z: 2
    }

    // 4. Big Clean Winking Kotone Portrait (VRAM-bounded sourceSize instead of raw 2048x2048!)
    Image {
        anchors.right: parent.right
        anchors.rightMargin: -32
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -18
        height: Math.min(parent.height * 0.86, 860)
        width: height
        source: AssetsBaseUrl + "search/kotone_shard_portrait.png"
        sourceSize.width: 900
        sourceSize.height: 900
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        z: 3
    }

    // 5. LOWER-LEFT "GLASSES" ZONE: Tight Shattered Crystal Glass Shard Cluster!
    //    Includes 2 refractive shards displaying clipped slices of kotone_shard_glass.png +
    //    5 razor-sharp angular crystal splinters with pure white specular bevel edges!
    Item {
        id: glassZone
        x: 10
        y: Math.round(root.height * 0.44)
        width: Math.round(root.width * 0.62)
        height: Math.round(root.height * 0.56)
        z: 4

        // Static triangular masks for the 2 refractive kotone_shard_glass.png crystal shards
        Item {
            id: heroShardMaskA
            width: 240
            height: 170
            visible: false
            layer.enabled: true
            Shape {
                anchors.fill: parent
                antialiasing: true
                vendorExtensionsEnabled: false
                ShapePath {
                    strokeWidth: 0
                    fillColor: "#FFFFFF"
                    startX: 14; startY: 22
                    PathLine { x: 236; y: 0 }
                    PathLine { x: 168; y: 166 }
                    PathLine { x: 0; y: 124 }
                    PathLine { x: 14; y: 22 }
                }
            }
        }

        Item {
            id: heroShardMaskB
            width: 190
            height: 140
            visible: false
            layer.enabled: true
            Shape {
                anchors.fill: parent
                antialiasing: true
                vendorExtensionsEnabled: false
                ShapePath {
                    strokeWidth: 0
                    fillColor: "#FFFFFF"
                    startX: 0; startY: 42
                    PathLine { x: 186; y: 0 }
                    PathLine { x: 122; y: 138 }
                    PathLine { x: 0; y: 42 }
                }
            }
        }

        // Refractive Crystal Shard A (real kotone_shard_glass.png reflection slice + razor white bevel!)
        Item {
            x: 18
            y: Math.round(glassZone.height * 0.36)
            width: 240
            height: 170
            rotation: -11
            property real driftY: 0
            transform: Translate { y: driftY }

            SequentialAnimation on driftY {
                running: root.active && root.visible
                loops: Animation.Infinite
                NumberAnimation { to: -8; duration: 3600; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 3600; easing.type: Easing.InOutSine }
            }

            Image {
                anchors.fill: parent
                source: AssetsBaseUrl + "search/kotone_shard_glass.png"
                fillMode: Image.PreserveAspectCrop
                smooth: true
                opacity: 0.72
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: heroShardMaskA
                }
            }

            // Crisp specular crystal bevel + diagonal facet gleam
            Shape {
                anchors.fill: parent
                antialiasing: true
                vendorExtensionsEnabled: false
                ShapePath {
                    strokeWidth: 2.2
                    strokeColor: "#EEFFFFFF"
                    fillColor: "transparent"
                    startX: 14; startY: 22
                    PathLine { x: 236; y: 0 }
                    PathLine { x: 168; y: 166 }
                    PathLine { x: 0; y: 124 }
                    PathLine { x: 14; y: 22 }
                }
                ShapePath {
                    strokeWidth: 1.5
                    strokeColor: "#88FFFFFF"
                    fillColor: "#24FFFFFF"
                    startX: 14; startY: 22
                    PathLine { x: 236; y: 0 }
                    PathLine { x: 112; y: 84 }
                    PathLine { x: 14; y: 22 }
                }
            }
        }

        // Refractive Crystal Shard B (upper-left dagger shard reflecting kotone_shard_glass.png!)
        Item {
            x: 24
            y: Math.round(glassZone.height * 0.08)
            width: 190
            height: 140
            rotation: 16
            property real driftY: 0
            transform: Translate { y: driftY }

            SequentialAnimation on driftY {
                running: root.active && root.visible
                loops: Animation.Infinite
                NumberAnimation { to: 9; duration: 4200; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 4200; easing.type: Easing.InOutSine }
            }

            Image {
                anchors.fill: parent
                source: AssetsBaseUrl + "search/kotone_shard_glass.png"
                fillMode: Image.PreserveAspectCrop
                smooth: true
                opacity: 0.62
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: heroShardMaskB
                }
            }

            Shape {
                anchors.fill: parent
                antialiasing: true
                vendorExtensionsEnabled: false
                ShapePath {
                    strokeWidth: 2.0
                    strokeColor: "#DDFFFFFF"
                    fillColor: "transparent"
                    startX: 0; startY: 42
                    PathLine { x: 186; y: 0 }
                    PathLine { x: 122; y: 138 }
                    PathLine { x: 0; y: 42 }
                }
            }
        }

        // 5 Sharp Jagged Angular Crystal Splinters radiating tightly around the lower-left cluster!
        Repeater {
            model: [
                { px: 0.02, py: 0.24, w: 72,  h: 28, rot: -28, dur: 3100, dy: 7,  col: "#44FFFFFF", edge: "#FFFFFF" },
                { px: 0.44, py: 0.16, w: 96,  h: 34, rot: 22,  dur: 3900, dy: -6, col: "#36FF5D9E", edge: "#DDFFFFFF" },
                { px: 0.06, py: 0.72, w: 128, h: 46, rot: -16, dur: 4500, dy: 10, col: "#32FFFFFF", edge: "#FFFFFF" },
                { px: 0.56, py: 0.68, w: 84,  h: 30, rot: 34,  dur: 3400, dy: -8, col: "#40FF5D9E", edge: "#CCFFFFFF" },
                { px: 0.34, py: 0.84, w: 108, h: 32, rot: -7,  dur: 4100, dy: 6,  col: "#2CFFFFFF", edge: "#EEFFFFFF" }
            ]
            delegate: Item {
                required property var modelData
                x: glassZone.width * modelData.px
                y: glassZone.height * modelData.py
                width: modelData.w
                height: modelData.h
                rotation: modelData.rot

                property real driftY: 0
                transform: Translate { y: driftY }

                SequentialAnimation on driftY {
                    running: root.active && root.visible
                    loops: Animation.Infinite
                    NumberAnimation { to: modelData.dy; duration: modelData.dur; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0; duration: modelData.dur; easing.type: Easing.InOutSine }
                }

                Shape {
                    anchors.fill: parent
                    antialiasing: true
                    vendorExtensionsEnabled: false
                    ShapePath {
                        strokeWidth: 1.6
                        strokeColor: modelData.edge
                        fillColor: root.isDh && modelData.col.indexOf("FF5D9E") >= 0 ? "#3810B981" : modelData.col
                        startX: 0; startY: height * 0.55
                        PathLine { x: width; y: 0 }
                        PathLine { x: width * 0.68; y: height }
                        PathLine { x: 0; y: height * 0.55 }
                    }
                }
            }
        }
    }

    // 6. Iconic P3R Skewed "SELECT" Stamp anchored bottom-right
    Item {
        anchors.right: parent.right
        anchors.rightMargin: 28
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 32
        width: 172
        height: 42
        z: 6

        Rectangle {
            anchors.fill: parent
            color: root.inkDeep
            border.color: root.accentBright
            border.width: 2
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }

        Rectangle { x: 10; y: 8; width: 11; height: 11; color: root.accentBright }
        Rectangle { x: 21; y: 19; width: 11; height: 11; color: root.accentBright }

        Text {
            x: 42
            anchors.verticalCenter: parent.verticalCenter
            text: "SELECT"
            font.family: Dat.Colors.fontUI
            font.pixelSize: 21
            font.weight: Font.Black
            font.italic: true
            font.letterSpacing: 1.5
            color: "#FFFFFF"
        }
    }
}

import QtQuick
import QtQuick.Shapes
import "../data" as Dat

// Pure-GPU P3R Folder Browser Backdrop with subtle depth-based tonal progression & directional wipe
// Inspired by Main Pause Menu sunset-pink wash + subtle TUTORIAL/Alt+Space gradual gradation shift
Item {
    id: root

    property int folderDepth: 1
    property string leftWatermark: "C:"
    property int wipeDir: 1
    property real wipeT: 0.0

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property bool isMakoto: Dat.Colors.makoto
    readonly property int clampedDepth: Math.max(0, Math.min(5, folderDepth - 1))

    // Subtle FeMC one-hue depth ramp: bright sunset rose -> warm berry -> deep twilight rose-plum
    // Automatically hue-rotates to Emerald (Dark Hour) or Electric Blue (Makoto)
    readonly property color targetTop: {
        if (isDh) {
            const dh = ["#3CE8AE", "#2DD69F", "#21C292", "#18AD85", "#139678", "#10826B"];
            return dh[clampedDepth];
        }
        if (isMakoto) {
            const mk = ["#5BB8FF", "#46A3FA", "#338DF0", "#2578E0", "#1C66CC", "#1756B8"];
            return mk[clampedDepth];
        }
        const fe = ["#FF89B4", "#FA73A7", "#F05F9A", "#E24E8E", "#CF4183", "#BC3779"];
        return fe[clampedDepth];
    }

    readonly property color targetMid: {
        if (isDh) {
            const dh = ["#12B881", "#0FA374", "#0C8F68", "#0A7C5D", "#086B53", "#075C4A"];
            return dh[clampedDepth];
        }
        if (isMakoto) {
            const mk = ["#1D82F5", "#1871DF", "#1461C9", "#1153B3", "#0E469E", "#0C3B8A"];
            return mk[clampedDepth];
        }
        const fe = ["#F24285", "#E23479", "#CE296E", "#BA2265", "#A51C5D", "#911855"];
        return fe[clampedDepth];
    }

    readonly property color targetBot: {
        if (isDh) {
            const dh = ["#086E4E", "#075E45", "#064E3B", "#054032", "#04342A", "#032A22"];
            return dh[clampedDepth];
        }
        if (isMakoto) {
            const mk = ["#0C419E", "#0A3687", "#082C73", "#072361", "#061C50", "#051642"];
            return mk[clampedDepth];
        }
        const fe = ["#B51B5E", "#A11656", "#8C134E", "#781047", "#650D40", "#540B38"];
        return fe[clampedDepth];
    }

    readonly property color targetPlane: {
        if (isDh) return "#2206241B";
        if (isMakoto) return "#26051636";
        return "#2A1F0516";
    }

    property color curTop: targetTop
    Behavior on curTop { ColorAnimation { duration: Dat.Motion.ms(260); easing.type: Easing.OutCubic } }
    property color curMid: targetMid
    Behavior on curMid { ColorAnimation { duration: Dat.Motion.ms(260); easing.type: Easing.OutCubic } }
    property color curBot: targetBot
    Behavior on curBot { ColorAnimation { duration: Dat.Motion.ms(260); easing.type: Easing.OutCubic } }

    property color wipeAccent: targetMid

    function triggerDepthWipe(dir) {
        wipeDir = (dir >= 0) ? 1 : -1;
        wipeAccent = targetTop;
        wipeAnim.restart();
    }

    NumberAnimation {
        id: wipeAnim
        target: root
        property: "wipeT"
        from: 0.0
        to: 1.0
        duration: Dat.Motion.ms(270)
        easing.type: Easing.OutCubic
    }

    // 1. Base Smooth Sunset-to-Berry Depth Gradient
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.00; color: root.curTop }
            GradientStop { position: 0.42; color: root.curMid }
            GradientStop { position: 1.00; color: root.curBot }
        }
    }

    // 2. Subtle Warm Top-Right Horizon Wash (Echoes Main Pause Sunset Glow)
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: parent.height * 0.28
        opacity: Math.max(0.08, 0.34 - root.clampedDepth * 0.05)
        Behavior on opacity { NumberAnimation { duration: Dat.Motion.ms(260); easing.type: Easing.OutCubic } }
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: root.isDh ? "#9EFFD8" : (root.isMakoto ? "#B5E4FF" : "#FFE7B8") }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }

    // 3. Large Diagonal P3R Structural Plane Split (Static GPU Rect rotated cleanly)
    Item {
        anchors.fill: parent
        clip: true

        Rectangle {
            width: Math.max(parent.width, parent.height) * 1.4
            height: Math.max(parent.width, parent.height) * 0.95
            x: parent.width * 0.28
            y: -height * 0.22
            rotation: -18
            color: root.targetPlane
            antialiasing: true
        }

        // Subtle secondary accent slash ribbon behind the list seam
        Rectangle {
            width: 34
            height: parent.height * 1.7
            x: parent.width * 0.255
            y: -parent.height * 0.32
            rotation: 12
            color: Qt.rgba(1, 1, 1, 0.14)
            antialiasing: true
        }
    }

    // 4. Subtle Directional Feathered Depth-Shift Curtain (E = left->right, Q = right->left)
    Item {
        anchors.fill: parent
        clip: true
        visible: root.wipeT > 0.002 && root.wipeT < 0.998

        Rectangle {
            readonly property real bandW: parent.width * 0.58
            readonly property real startX: root.wipeDir > 0 ? -bandW : parent.width
            readonly property real endX: root.wipeDir > 0 ? parent.width : -bandW
            x: startX + (endX - startX) * root.wipeT
            y: -parent.height * 0.25
            width: bandW
            height: parent.height * 1.5
            rotation: -10
            opacity: Math.sin(root.wipeT * Math.PI) * 0.42
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.00; color: "transparent" }
                GradientStop { position: 0.32; color: Qt.rgba(root.wipeAccent.r, root.wipeAccent.g, root.wipeAccent.b, 0.45) }
                GradientStop { position: 0.52; color: Qt.rgba(1.0, 1.0, 1.0, 0.30) }
                GradientStop { position: 0.72; color: Qt.rgba(root.curBot.r, root.curBot.g, root.curBot.b, 0.38) }
                GradientStop { position: 1.00; color: "transparent" }
            }
        }
    }

    // 5. Giant Vertical Left-Edge Architectural Watermark (Exact Image 1 Main Pause Style!)
    Item {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: 156
        clip: true

        Text {
            x: -implicitWidth * 0.5 + 48
            y: parent.height * 0.56 - implicitHeight * 0.5
            rotation: 90
            text: (root.leftWatermark || "FILES").toUpperCase()
            font.family: Dat.Colors.fontDisplay
            font.pixelSize: 152
            font.weight: Font.Black
            font.letterSpacing: -6
            color: root.isDh ? "#C8041A13" : (root.isMakoto ? "#C804122B" : "#D60A040A")
            renderType: Text.NativeRendering
        }

        // Depth numeral badge bleeding softly behind top-left (like "08" in Main Pause)
        Text {
            x: -14
            y: 64
            text: "0" + Math.max(1, root.folderDepth)
            font.family: Dat.Colors.fontDisplay
            font.pixelSize: 126
            font.weight: Font.Black
            font.italic: true
            color: Qt.rgba(0.06, 0.02, 0.06, 0.24)
            renderType: Text.NativeRendering
        }
    }
}

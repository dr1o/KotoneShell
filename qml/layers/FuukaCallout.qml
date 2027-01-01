import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../data" as Dat

// 1-to-1 In-Game P3R Tartarus Support / Navigator Notification (Fuuka Yamagishi!)
// Uses the official ripped ATLUS SUPPORT typography sprite (assets/dialogue/support_word.png):
// - Anchored flush top-left (exact in-game Tartarus position; click-through & non-activating!)
// - Layer 1: Sharp diagonal Kotone Bright-Pink / Dark Hour / Warn / Critical slash triangle
// - Layer 2: Official tilted SUPPORT watermark clipped strictly inside the diagonal triangle
// - Layer 3: Horizontal translucent plum-berry fade ribbon fading cleanly to transparent on the right
// - Layer 4: Fuuka SEES headset portrait clipped along the bottom diagonal slope, head breaking above ribbon
// - Layer 5: Crisp italic white Amrys dialogue line + subtle compact eyebrow label
Window {
    id: win

    title: "P3R Kotone — Fuuka Support"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    color: "transparent"
    visible: false
    width: 740
    height: 186

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property string themeSuffix: Dat.Colors.themeSuffix
    readonly property string level: Shell.calloutLevel

    readonly property color triColor: {
        if (level === "critical") return "#FF2052";
        if (level === "warn") return "#F59E0B";
        return isDh ? "#10B981" : "#FF5690";
    }
    readonly property color watermarkTint: {
        if (level === "critical") return "#8A0A26";
        if (level === "warn") return "#8A4A00";
        return isDh ? "#065F46" : "#B81D56";
    }
    readonly property color ribbonStart: {
        if (level === "critical") return "#DF2A0510";
        if (level === "warn") return "#DF2B1805";
        return isDh ? "#DF06241B" : "#DF380820";
    }
    readonly property color ribbonMid: {
        if (level === "critical") return "#CC22040D";
        if (level === "warn") return "#CC241304";
        return isDh ? "#CC051D16" : "#CC2D061A";
    }
    readonly property color tagColor: {
        if (level === "critical") return "#FF85A1";
        if (level === "warn") return "#FDE68A";
        return isDh ? "#6EE7B7" : "#FFD4E5";
    }

    signal closedCompletely()

    function voiceBucketForCallout() {
        var combined = ((Shell.calloutTitle || "") + " " + (Shell.calloutMessage || "")).toLowerCase();
        if (combined.indexOf("overheat") >= 0 || combined.indexOf("thermal") >= 0 || combined.indexOf("gpu") >= 0) {
            return "overheat_danger";
        }
        if (combined.indexOf("battery") >= 0 || combined.indexOf("power") >= 0) {
            return "battery_low";
        }
        if (combined.indexOf("mail") >= 0 || combined.indexOf("message") >= 0 || combined.indexOf("notification") >= 0) {
            return "mail_arrived";
        }
        if (combined.indexOf("calendar") >= 0 || combined.indexOf("schedule") >= 0 || combined.indexOf("full moon") >= 0) {
            return "schedule_reminder";
        }
        if (combined.indexOf("oracle") >= 0 || combined.indexOf("capture") >= 0 || combined.indexOf("snip") >= 0) {
            return "oracle_scan";
        }
        if (level === "critical" || combined.indexOf("urgent") >= 0 || combined.indexOf("danger") >= 0 || combined.indexOf("alert") >= 0) {
            return "urgent_alert";
        }
        if (combined.indexOf("late night") >= 0 || combined.indexOf("midnight") >= 0 || combined.indexOf("dark hour") >= 0) {
            return "late_night";
        }
        return "greeting";
    }

    function showCallout() {
        var geo = WindowHelper.activeScreenGeometry();
        // Flush top-left edge like in-game Tartarus navigator comments!
        win.x = geo.x;
        win.y = geo.y + 18;

        closeAnim.stop();
        wrap.slideX = -(win.width + 40);
        ribbonWipe.wipeT = 0.0;
        win.show();
        WindowHelper.showPassiveOsd(win);
        Sfx.play(level === "critical" ? "error" : "alttab_open");
        if (FuukaBrain.voiceEnabled) {
            Sfx.playVoiceBucket(voiceBucketForCallout());
        }
        openAnim.restart();
        hideTimer.interval = (level === "critical") ? 6000 : 4400;
        hideTimer.restart();
    }

    Connections {
        target: Shell
        function onCalloutTriggered() {
            win.showCallout();
        }
    }

    Timer {
        id: hideTimer
        interval: 4400
        repeat: false
        onTriggered: closeAnim.restart()
    }

    // Pure-GPU Left-Edge Kinetic Whip Entrance (zero boxy opacity fade!)
    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: wrap; property: "slideX"; to: 0; duration: Dat.Motion.ms(210); easing.type: Easing.OutQuint }
        SequentialAnimation {
            PauseAnimation { duration: Dat.Motion.ms(40) }
            NumberAnimation { target: ribbonWipe; property: "wipeT"; from: 0.0; to: 1.0; duration: Dat.Motion.ms(220); easing.type: Easing.OutQuint }
        }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: ribbonWipe; property: "wipeT"; to: 0.0; duration: Dat.Motion.exitMs(160); easing.type: Easing.InCubic }
            NumberAnimation { target: wrap; property: "slideX"; to: -(win.width + 40); duration: Dat.Motion.exitMs(190); easing.type: Easing.InCubic }
        }
        ScriptAction {
            script: {
                win.hide();
                win.closedCompletely();
            }
        }
    }

    Item {
        id: wrap
        anchors.fill: parent
        property real slideX: -(win.width + 40)
        transform: Translate { x: wrap.slideX }

        // Static diagonal triangle mask (shared by SUPPORT watermark & Fuuka's diagonal bottom cut!)
        Item {
            id: diagTriMask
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
                    startX: 0; startY: 0
                    PathLine { x: Math.round(win.width * 0.62); y: 0 }
                    PathLine { x: 0; y: win.height }
                    PathLine { x: 0; y: 0 }
                }
            }
        }

        // LAYER 1 & 2: Sharp Diagonal Pink/Emerald Triangle + Official ATLUS Tilted SUPPORT Watermark!
        Item {
            anchors.fill: parent
            z: 1
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: diagTriMask
            }

            Rectangle {
                anchors.fill: parent
                color: win.triColor
            }

            // Official ripped ATLUS SUPPORT word-art tilted along the diagonal slash!
            Item {
                x: -24
                y: 52
                width: 440
                height: 76
                rotation: -22.5
                opacity: 0.30

                Image {
                    id: supportImg
                    anchors.fill: parent
                    source: AssetsBaseUrl + "dialogue/support_word.png"
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: win.watermarkTint
                    }
                }
            }
        }

        // LAYER 3: Horizontal Translucent Plum-Berry Fade Ribbon (fades cleanly to transparent on the right!)
        Item {
            id: ribbonWipe
            property real wipeT: 1.0
            x: 72
            y: 36
            width: Math.round((win.width - 72) * wipeT)
            height: 92
            clip: true
            z: 3

            Rectangle {
                x: 0; y: 0
                width: win.width - 72
                height: parent.height
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.00; color: win.ribbonStart }
                    GradientStop { position: 0.58; color: win.ribbonMid }
                    GradientStop { position: 0.84; color: Qt.rgba(win.ribbonMid.r, win.ribbonMid.g, win.ribbonMid.b, 0.42) }
                    GradientStop { position: 1.00; color: "transparent" }
                }
            }
        }

        // LAYER 4: Clean Fuuka SEES Headset Portrait clipped cleanly along the bottom diagonal slash!
        Item {
            anchors.fill: parent
            z: 4
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: diagTriMask
            }

            Image {
                x: 6
                y: 2
                width: 176
                height: 176
                source: AssetsBaseUrl + "dialogue/fuuka_e1_" + win.themeSuffix + ".png"
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                cache: true
            }
        }

        // LAYER 5: Crisp Italic White Amrys Dialogue Line + Subtle Eyebrow Tag
        Column {
            x: 186
            y: 44
            width: win.width - 234
            spacing: 2
            z: 5
            opacity: ribbonWipe.wipeT

            Text {
                text: Shell.calloutTitle
                font.family: Dat.Colors.fontUI
                font.pixelSize: 11
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: 1.4
                color: win.tagColor
                visible: text !== ""
            }

            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: Shell.calloutMessage
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 23
                font.weight: Font.DemiBold
                font.italic: true
                renderType: Text.NativeRendering
                color: "#FFFFFF"
            }
        }
    }
}

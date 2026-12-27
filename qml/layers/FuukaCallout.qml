import QtQuick
import "../data" as Dat

// In-Game P3R SEES Navigator Callout Pop-In (Fuuka Yamagishi!)
// - Tier 2 On-Demand Loader (0 MB idle RAM, 0.0% idle CPU)
// - Non-activating & click-through so it NEVER steals focus from apps or games
// - Anchored bottom-right so it never collides with top-right MAIL badge or PartyBatteryHud
Window {
    id: win

    title: "P3R Kotone — Fuuka Callout"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    color: "transparent"
    visible: false
    width: 456
    height: 152

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property string themeSuffix: isDh ? "dh" : "pink"
    readonly property string level: Shell.calloutLevel
    readonly property color accentColor: {
        if (level === "critical") return "#FF2052";
        if (level === "warn") return "#FFB000";
        return isDh ? "#10B981" : "#FF4D88";
    }
    readonly property color cardBg: {
        if (level === "critical") return "#FA22040D";
        return isDh ? "#FA072219" : "#FA240516";
    }

    signal closedCompletely()

    function showCallout() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x + geo.width - win.width - 22;
        win.y = geo.y + geo.height - win.height - 26;

        closeAnim.stop();
        wrap.slideX = 72;
        wrap.opacity = 0.0;
        win.show();
        win.raise();
        Sfx.play(level === "critical" ? "error" : "alttab_open");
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

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: wrap; property: "slideX"; to: 0; duration: 220; easing.type: Easing.OutExpo }
        NumberAnimation { target: wrap; property: "opacity"; to: 1.0; duration: 150; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: wrap; property: "slideX"; to: 56; duration: 155; easing.type: Easing.InCubic }
            NumberAnimation { target: wrap; property: "opacity"; to: 0.0; duration: 120 }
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
        opacity: 0.0
        property real slideX: 72
        transform: Translate { x: wrap.slideX }

        // Main Skewed Matte P3R Comms Card (offset down so Fuuka's head breaks cleanly above!)
        Item {
            x: 18
            y: 36
            width: parent.width - 28
            height: 102

            // Hard skewed shadow slab
            Rectangle {
                x: -6; y: 6
                width: parent.width; height: parent.height
                color: win.accentColor
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.14, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }

            // Opaque matte P3R plum/obsidian card
            Rectangle {
                anchors.fill: parent
                color: win.cardBg
                border.color: win.accentColor
                border.width: 2
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.14, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }

            // Text Content (right of Fuuka portrait)
            Column {
                x: 128
                y: 12
                width: parent.width - 144
                spacing: 6

                // Skewed Tag Pill ("FUUKA · NAVIGATOR" or "CRITICAL · BATTERY")
                Item {
                    width: Math.max(152, tagTxt.implicitWidth + 24)
                    height: 22

                    Rectangle {
                        anchors.fill: parent
                        color: win.accentColor
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                    }

                    Text {
                        id: tagTxt
                        anchors.centerIn: parent
                        text: Shell.calloutTitle
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 11
                        font.weight: Font.Black
                        font.italic: true
                        font.letterSpacing: 1.0
                        color: win.level === "warn" ? "#11040B" : "#FFFFFF"
                    }
                }

                // Dialogue Line in Official ATLUS Amrys Font
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    text: Shell.calloutMessage
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                    color: "#FFFFFF"
                }
            }
        }

        // Fuuka SEES Headset Bustup breaking cleanly out of the top-left of the comms frame!
        Item {
            x: 8
            y: 2
            width: 132
            height: 136
            clip: true

            Image {
                x: -6
                y: 0
                width: 148
                height: 148
                source: Qt.resolvedUrl("../../assets/dialogue/fuuka_e1_" + win.themeSuffix + ".png")
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
            }
        }
    }
}

import QtQuick
import "../data" as Dat

// Phase 3: Option A — P3R Kotone Angled Tactical Battle Gauge OSD
// 100% click-through, non-activating, high-contrast over every app, game, & wallpaper.
Window {
    id: win

    title: "P3R Kotone — OSD"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus | Qt.WindowTransparentForInput
    color: "transparent"
    visible: false

    width: 470
    height: 112

    property string kind: "volume"  // "volume" | "brightness"
    property int level: 85
    property bool muted: false
    property bool showing: false

    // Accent adapts cleanly: MUTE crimson | LUX Persona Gold | VOL Kotone Pink / Dark Hour Emerald
    readonly property color accentColor: {
        if (kind === "brightness") return "#F5D822";
        if (muted || level === 0) return "#E53924";
        return Dat.Colors.primary;
    }
    readonly property color secondarySlash: {
        if (kind === "brightness") return Dat.Colors.primary;
        if (muted || level === 0) return "#7A1220";
        return Dat.Colors.darkHour ? "#FF4D88" : Dat.Colors.primaryDeep;
    }
    readonly property color tagInk: (kind === "brightness") ? "#0D0D11" : "#FFFFFF"

    readonly property string glyphChar: {
        if (kind === "brightness") return "\ue706";
        if (muted || level === 0) return "\ue74f";
        if (level < 34) return "\ue993";
        if (level < 67) return "\ue994";
        return "\ue995";
    }
    readonly property string tagText: {
        if (kind === "brightness") return "LUX";
        if (muted) return "MUTE";
        return "VOL";
    }

    function showOsd(osdKind, osdLevel, isMuted) {
        kind = osdKind;
        level = Math.max(0, Math.min(100, osdLevel));
        muted = Boolean(isMuted);

        var geo = WindowHelper.primaryScreenGeometry();
        win.x = geo.x + Math.round((geo.width - win.width) * 0.5);
        // Cleanly anchored near top-center (YASB removed!) away from Kotone & Win11 bottom flyout
        win.y = geo.y + 22;

        hideAnim.stop();
        if (!win.showing) {
            win.showing = true;
            gaugeRoot.yOffset = -28;
            gaugeRoot.opacity = 0.0;
            win.show();
            WindowHelper.showPassiveOsd(win);
            showAnim.restart();
        } else {
            // Already open: keep topmost without stealing focus & pulse subtly
            gaugeRoot.opacity = 1.0;
            gaugeRoot.yOffset = 0;
            WindowHelper.showPassiveOsd(win);
        }
        autoHideTimer.restart();
    }

    Component.onCompleted: {
        // Silently pre-warm D3D11 swapchain at opacity 0 so the very first keypress is instant (<4ms)
        gaugeRoot.opacity = 0.0;
        win.x = -2000;
        win.y = -2000;
        win.show();
        WindowHelper.showPassiveOsd(win);
        warmupHideTimer.start();
    }

    Timer {
        id: warmupHideTimer
        interval: 160
        repeat: false
        onTriggered: {
            if (!win.showing) {
                win.hide();
            }
        }
    }

    Connections {
        target: OsdMonitor
        function onOsdTriggered(osdKind, osdLevel, isMuted) {
            win.showOsd(osdKind, osdLevel, isMuted);
        }
    }

    Timer {
        id: autoHideTimer
        interval: 1350
        repeat: false
        onTriggered: {
            win.showing = false;
            hideAnim.restart();
        }
    }

    ParallelAnimation {
        id: showAnim
        NumberAnimation {
            target: gaugeRoot
            property: "yOffset"
            from: -28
            to: 0
            duration: 165
            easing.type: Easing.OutExpo
        }
        NumberAnimation {
            target: gaugeRoot
            property: "opacity"
            from: 0.0
            to: 1.0
            duration: 130
            easing.type: Easing.OutQuad
        }
    }

    SequentialAnimation {
        id: hideAnim
        ParallelAnimation {
            NumberAnimation {
                target: gaugeRoot
                property: "yOffset"
                to: -24
                duration: 150
                easing.type: Easing.InCubic
            }
            NumberAnimation {
                target: gaugeRoot
                property: "opacity"
                to: 0.0
                duration: 135
                easing.type: Easing.InQuad
            }
        }
        ScriptAction {
            script: {
                if (!win.showing) {
                    win.hide();
                }
            }
        }
    }

    Item {
        id: gaugeRoot
        anchors.centerIn: parent
        width: 422
        height: 62
        opacity: 0.0
        property real yOffset: -28
        transform: Translate { y: gaugeRoot.yOffset }

        // Offset kinetic back-slash (antialiased with 4x MSAA)
        Rectangle {
            x: -7
            y: 7
            width: parent.width + 4
            height: parent.height - 2
            color: win.secondarySlash
            antialiasing: true
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
            Behavior on color { ColorAnimation { duration: 120 } }
        }

        // Main Cold Obsidian P3R skewed blade with razor-crisp 2px stark-white border (antialiased)
        Rectangle {
            id: bladeSurface
            anchors.fill: parent
            color: "#F40D0D11"
            border.color: "#FFFFFF"
            border.width: 2
            radius: 0
            clip: true
            antialiasing: true
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }

            // Left slanted accent tag block (VOL / MUTE / LUX)
            Rectangle {
                id: tagBlock
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 2
                width: 96
                color: win.accentColor
                Behavior on color { ColorAnimation { duration: 110 } }

                Row {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: win.glyphChar
                        font.family: Dat.Colors.fontIcons
                        font.pixelSize: 21
                        color: win.tagInk
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: win.tagText
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 21
                        font.bold: true
                        font.letterSpacing: 1.5
                        color: win.tagInk
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // Center P3R segmented vector gauge bar
            Item {
                id: meterArea
                anchors.left: tagBlock.right
                anchors.leftMargin: 16
                anchors.right: valueReadout.left
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                height: 22

                // Dark recessed track
                Rectangle {
                    anchors.fill: parent
                    color: "#221D2B"
                    border.color: "#38FFFFFF"
                    border.width: 1
                }

                // Live animated fill bar (fast 75ms OutCubic for responsive key holding)
                Rectangle {
                    id: fillBar
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.margins: 2
                    width: Math.max(0, (parent.width - 4) * ((win.kind === "volume" && win.muted) ? 0.0 : (win.level / 100.0)))
                    color: win.accentColor

                    Behavior on width {
                        NumberAnimation { duration: 75; easing.type: Easing.OutCubic }
                    }
                    Behavior on color {
                        ColorAnimation { duration: 110 }
                    }

                    // Razor-sharp stark white leading edge cap
                    Rectangle {
                        visible: fillBar.width > 5
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: 4
                        color: "#FFFFFF"
                    }
                }

                // Crisp P3R tactical tick notches across the gauge (10 segments)
                Repeater {
                    model: 9
                    delegate: Rectangle {
                        required property int index
                        x: Math.round(meterArea.width * ((index + 1) / 10.0))
                        y: 1
                        width: 2
                        height: meterArea.height - 2
                        color: "#CC0D0D11"
                    }
                }
            }

            // Right bold oversized numeric readout (dead-centered vertically)
            Item {
                id: valueReadout
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 78

                Row {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 1
                    spacing: 3

                    Text {
                        id: valNumTxt
                        text: (win.kind === "volume" && win.muted) ? "OFF" : win.level.toString()
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 32
                        font.bold: true
                        font.italic: true
                        color: (win.kind === "volume" && win.muted) ? "#E53924" : "#FFFFFF"
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        id: pctUnit
                        visible: !(win.kind === "volume" && win.muted)
                        text: "%"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 15
                        font.bold: true
                        color: win.accentColor
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 5
                    }
                }
            }
        }
    }
}

import QtQuick
import "../data" as Dat

// Phase B Rev 2: On-Demand Sony Walkman USB Mass Storage & MTP Dock
// - Unified bright-pink layered slab family matching WalkmanPlayer & SeesBackdrop!
// - Fixes WalkmanDevice.batteryPercent, percentFull, driveRoot, storageSummary, statusText bindings
// - Sharp P3R cyan/yellow telemetry bars + skewed parallelogram action blades + 3x Dat.Motion pacing
Window {
    id: win

    title: "P3R Kotone — Walkman Device Dock"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    visible: false

    width: 446
    height: 126

    property bool shouldShow: Shell.dialogueHubOpen && Shell.dialogueSubMode === "" && !Shell.calendarOpen && WalkmanDevice.connected
    readonly property bool anyHovered: hoverGuard.containsMouse || transferMa.containsMouse || folderMa.containsMouse

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color facePink: Dat.Colors.brightPink
    readonly property color shadowSlab: isDh ? "#066E4B" : "#C42466"
    readonly property color inkDeep: isDh ? "#072219" : "#220015"
    readonly property color inkSub: isDh ? "#0B3D2C" : "#4A0728"
    readonly property color barCyan: "#3BF4FF"
    readonly property color barYellow: "#FFE94A"

    readonly property color battColor: {
        if (WalkmanDevice.batteryPercent < 0) return barCyan;
        if (WalkmanDevice.batteryPercent <= 20) return "#FF2052";
        if (WalkmanDevice.batteryPercent <= 45) return barYellow;
        return barCyan;
    }

    onAnyHoveredChanged: Shell.setDeviceDockHovered(win.visible && win.anyHovered)
    onVisibleChanged: {
        if (!win.visible) Shell.setDeviceDockHovered(false);
    }

    Connections {
        target: Shell
        function onDialogueActivated() {
            if (win.visible && win.shouldShow) {
                WindowHelper.raiseInteractiveNoFocus(win);
            }
        }
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        // Stacks cleanly right above WalkmanPlayer in the mid-left zone
        win.x = geo.x;
        win.y = geo.y + Math.round(geo.height * 0.45) - win.height - 6;

        dockWrap.slideX = -(win.width + 24);

        closeAnim.stop();
        win.show();
        WindowHelper.raiseInteractiveNoFocus(win);
        raiseTimer.restart();
        openAnim.restart();
    }

    Timer {
        id: raiseTimer
        interval: 75
        repeat: false
        onTriggered: {
            if (win.visible && win.shouldShow) {
                WindowHelper.raiseInteractiveNoFocus(win);
            }
        }
    }

    onShouldShowChanged: {
        if (shouldShow) {
            openNow();
        } else {
            openAnim.stop();
            closeAnim.restart();
        }
    }

    NumberAnimation {
        id: openAnim
        target: dockWrap
        property: "slideX"
        to: 0
        duration: Dat.Motion.ms(230)
        easing.type: Easing.OutQuint
    }

    SequentialAnimation {
        id: closeAnim
        NumberAnimation {
            target: dockWrap
            property: "slideX"
            to: -(win.width + 24)
            duration: Dat.Motion.exitMs(205)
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
        id: dockWrap
        anchors.fill: parent
        property real slideX: -(win.width + 24)
        transform: Translate { x: dockWrap.slideX }

        MouseArea {
            id: hoverGuard
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }

        // Layer 1: Offset back shadow slab
        Rectangle {
            x: -18
            y: 18
            width: 414
            height: 96
            color: win.shadowSlab
            antialiasing: true
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }

        // Layer 2: Solid flat matte bright-pink blade (strictly 2 colors, 2 layers — zero borders, zero extra stripes!)
        Rectangle {
            x: -12
            y: 8
            width: 414
            height: 96
            color: win.facePink
            clip: true
            antialiasing: true
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }

        // Foreground Telemetry + Skewed Parallelogram Action Blades
        Column {
            x: 18
            y: 18
            width: 362
            spacing: 7
            z: 4

            // Row 1: Device Name + USB Drive / Live Battery Tag
            Item {
                width: parent.width
                height: 22

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7

                    Text {
                        text: "\ue8d6"
                        font.family: Dat.Colors.fontIcons
                        font.pixelSize: 15
                        color: win.inkDeep
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: WalkmanDevice.deviceName || "WALKMAN NWZ-B173F"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 14
                        font.weight: Font.Black
                        font.italic: true
                        color: win.inkDeep
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                // Right Tag: Live Battery % (when MTP reports it) OR Crisp USB Drive Tag (e.g. "USB · D:")
                Item {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: statusPillRow.implicitWidth + 16
                    height: 20

                    Rectangle {
                        anchors.fill: parent
                        color: win.inkDeep
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                    }

                    Row {
                        id: statusPillRow
                        anchors.centerIn: parent
                        spacing: 5

                        Rectangle {
                            visible: WalkmanDevice.batteryPercent >= 0
                            width: 18; height: 9
                            color: "transparent"
                            border.color: win.battColor
                            border.width: 1.5
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                x: 2; y: 2
                                width: Math.max(2, Math.round((parent.width - 4) * Math.min(100, Math.max(0, WalkmanDevice.batteryPercent)) / 100))
                                height: parent.height - 4
                                color: win.battColor
                            }
                        }

                        Text {
                            text: WalkmanDevice.batteryPercent >= 0
                                ? (WalkmanDevice.batteryPercent + "%")
                                : (WalkmanDevice.driveRoot !== "" ? ("USB · " + WalkmanDevice.driveRoot.slice(0, 2)) : "MTP")
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 11
                            font.weight: Font.Black
                            font.italic: true
                            color: win.battColor
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            // Row 2: P3R Dual-Accent Storage Bar (Dark Ink Track + Vivid Cyan/Yellow Fill) + Free Space / Copy Status
            Row {
                width: parent.width
                spacing: 10

                // Sharp zero-radius skewed storage bar
                Item {
                    width: 152
                    height: 10
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent
                        color: win.inkDeep
                        border.color: "#FFFFFF"
                        border.width: 1
                        clip: true
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                        Rectangle {
                            x: 1; y: 1
                            width: Math.max(4, Math.round((parent.width - 2) * Math.min(100, Math.max(0, WalkmanDevice.percentFull)) / 100))
                            height: parent.height - 2
                            color: WalkmanDevice.percentFull >= 85 ? win.barYellow : win.barCyan
                        }
                    }
                }

                Text {
                    width: parent.width - 164
                    horizontalAlignment: Text.AlignRight
                    text: WalkmanDevice.statusText !== ""
                        ? WalkmanDevice.statusText
                        : (WalkmanDevice.storageSummary !== "" ? WalkmanDevice.storageSummary : "Ready")
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.italic: true
                    elide: Text.ElideRight
                    color: win.inkSub
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // Row 3: Sharp Zero-Radius Skewed Parallelogram Action Blades
            Row {
                spacing: 12
                topPadding: 1

                // Primary: Transfer Music (White -> Dark Ink inversion on hover)
                Item {
                    width: 162
                    height: 26

                    Rectangle {
                        anchors.fill: parent
                        color: transferMa.containsMouse ? win.inkDeep : "#FFFFFF"
                        border.color: transferMa.containsMouse ? win.barCyan : win.inkDeep
                        border.width: 1.5
                        antialiasing: true
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "\ue898"
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 12
                            color: transferMa.containsMouse ? "#FFFFFF" : win.inkDeep
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "TRANSFER MUSIC"
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 11
                            font.weight: Font.Black
                            font.italic: true
                            color: transferMa.containsMouse ? "#FFFFFF" : win.inkDeep
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: transferMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Sfx.play("confirm_2");
                            WalkmanDevice.transferMusic();
                        }
                    }
                }

                // Secondary: Open MUSIC (Dark Ink -> White inversion on hover)
                Item {
                    width: 136
                    height: 26

                    Rectangle {
                        anchors.fill: parent
                        color: folderMa.containsMouse ? "#FFFFFF" : win.inkDeep
                        border.color: folderMa.containsMouse ? win.barCyan : "#FFFFFF"
                        border.width: 1.5
                        antialiasing: true
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "\ue8b7"
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 12
                            color: folderMa.containsMouse ? win.inkDeep : "#FFFFFF"
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: WalkmanDevice.driveRoot !== "" ? ("OPEN " + WalkmanDevice.driveRoot.slice(0, 2) + "\\MUSIC") : "OPEN MUSIC"
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 11
                            font.weight: Font.Black
                            font.italic: true
                            color: folderMa.containsMouse ? win.inkDeep : "#FFFFFF"
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: folderMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Sfx.play("confirm_1");
                            WalkmanDevice.openMusicFolder();
                        }
                    }
                }
            }
        }
    }
}

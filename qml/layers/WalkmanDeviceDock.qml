import QtQuick
import "../data" as Dat

// Phase 5C: On-Demand Sony Walkman Hardware Dock (shows in Alt+Q ONLY when plugged in!)
// - Live WPD MTP battery % (e.g. 97%) + storage capacity bar + 1-click Transfer Music & Open MUSIC
// - Matches WalkmanPlayer.qml's skewed FeMC plum->berry vector style; 0 MB when unplugged!
Window {
    id: win

    title: "P3R Kotone — Walkman Device Dock"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    visible: false

    width: 426
    height: 112

    property bool shouldShow: Shell.dialogueHubOpen && Shell.dialogueSubMode === "" && !Shell.calendarOpen && WalkmanDevice.connected
    readonly property bool anyHovered: hoverGuard.containsMouse || transferMa.containsMouse || folderMa.containsMouse

    signal closedCompletely()

    readonly property string themeSuffix: Dat.Colors.darkHour ? "dh" : "pink"
    readonly property color backSlab: Dat.Colors.darkHour ? "#149460" : "#E5467D"
    readonly property color borderCol: Dat.Colors.darkHour ? "#3CE896" : "#FA508B"
    readonly property color fillTop: Dat.Colors.darkHour ? "#FF0B291F" : "#FF2E0519"
    readonly property color fillBot: Dat.Colors.darkHour ? "#FF0B291F" : "#FF2E0519"
    readonly property color inkPrimary: Dat.Colors.darkHour ? "#F0FCF6" : "#FCF0F4"
    readonly property color inkAccent: Dat.Colors.darkHour ? "#64FFBE" : "#FF85B3"
    readonly property color pillBg: Dat.Colors.darkHour ? "#ECFDF5" : "#FFF1F8"
    readonly property color inkDark: Dat.Colors.darkHour ? "#0A261D" : "#220015"
    readonly property color btnBg: Dat.Colors.darkHour ? "#88103126" : "#8834061C"
    readonly property color btnHover: Dat.Colors.darkHour ? "#CC1B5440" : "#CC661138"

    readonly property color battColor: {
        if (WalkmanDevice.battery < 0) return inkAccent;
        if (WalkmanDevice.battery <= 20) return "#FF4D6D";
        if (WalkmanDevice.battery <= 45) return "#FDE047";
        return Dat.Colors.darkHour ? "#4ADE80" : "#64FFBE";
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
        // Sits cleanly RIGHT ABOVE WalkmanPlayer (y = 46% - 118px) in the open mid-left zone!
        win.x = geo.x;
        win.y = geo.y + Math.round(geo.height * 0.46) - win.height - 6;

        dockWrap.slideX = -win.width;
        dockWrap.opacity = 0.0;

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

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: dockWrap; property: "slideX"; to: 0; duration: 225; easing.type: Easing.OutExpo }
        NumberAnimation { target: dockWrap; property: "opacity"; to: 1.0; duration: 155; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: dockWrap; property: "slideX"; to: -win.width; duration: 135; easing.type: Easing.InCubic }
            NumberAnimation { target: dockWrap; property: "opacity"; to: 0.0; duration: 110 }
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
        opacity: 0.0
        property real slideX: -win.width
        transform: Translate { x: dockWrap.slideX }

        MouseArea {
            id: hoverGuard
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }

        // Offset FeMC / Dark Hour back-slab
        Rectangle {
            x: -16
            y: 13
            width: 396
            height: 88
            color: win.backSlab
            opacity: 1.0
            antialiasing: true
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.14, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
        }

        // Main skewed deep plum -> berry hardware blade
        Rectangle {
            x: -10
            y: 7
            width: 396
            height: 88
            border.color: win.borderCol
            border.width: 2
            clip: true
            antialiasing: true
            gradient: Gradient {
                GradientStop { position: 0.0; color: win.fillTop }
                GradientStop { position: 1.0; color: win.fillBot }
            }
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.14, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }

            Image {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 4
                source: AssetsBaseUrl + "search/select_bar_" + win.themeSuffix + ".png"
                fillMode: Image.Stretch
                smooth: true
                cache: false
            }
        }

        // Crisp foreground telemetry + actions
        Column {
            x: 18
            y: 17
            width: 344
            spacing: 7

            // Row 1: Device Name + Live Battery Pill
            Item {
                width: parent.width
                height: 20

                Row {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7

                    Text {
                        text: "\ue8d6" // Audio / Music device icon
                        font.family: Dat.Colors.fontIcons
                        font.pixelSize: 13
                        color: win.borderCol
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: WalkmanDevice.deviceName || "WALKMAN"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        font.italic: true
                        color: win.inkPrimary
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                // Live WPD Battery Badge
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5
                    visible: WalkmanDevice.battery >= 0

                    Rectangle {
                        width: 22
                        height: 11
                        radius: 2
                        color: "transparent"
                        border.color: win.battColor
                        border.width: 1.5
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            x: 2; y: 2
                            width: Math.max(2, Math.round((parent.width - 4) * Math.min(100, WalkmanDevice.battery) / 100))
                            height: parent.height - 4
                            radius: 1
                            color: win.battColor
                        }
                    }

                    Text {
                        text: WalkmanDevice.battery + "%"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: win.battColor
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }

            // Row 2: Storage Progress Bar + Free Space
            Row {
                width: parent.width
                spacing: 8

                Rectangle {
                    width: parent.width - 122
                    height: 6
                    radius: 2
                    color: "#55000000"
                    border.color: "#44FA508B"
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true

                    Rectangle {
                        width: Math.round(parent.width * Math.min(100, WalkmanDevice.percentFull) / 100)
                        height: parent.height
                        color: win.borderCol
                    }
                }

                Text {
                    width: 114
                    horizontalAlignment: Text.AlignRight
                    text: WalkmanDevice.transferStatus !== ""
                        ? WalkmanDevice.transferStatus
                        : (WalkmanDevice.freeText !== "" ? (WalkmanDevice.freeText + " free") : "")
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    color: win.inkAccent
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // Row 3: Action Buttons (Transfer Music + Open MUSIC Folder)
            Row {
                spacing: 8

                Rectangle {
                    width: 158
                    height: 26
                    radius: 3
                    antialiasing: true
                    color: transferMa.containsMouse ? win.borderCol : win.pillBg
                    Behavior on color { ColorAnimation { duration: 100 } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "\ue898" // Upload / Transfer icon
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 12
                            color: transferMa.containsMouse ? "#FFFFFF" : win.inkDark
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "Transfer Music"
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            font.italic: true
                            color: transferMa.containsMouse ? "#FFFFFF" : win.inkDark
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: transferMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: WalkmanDevice.transferMusic()
                    }
                }

                Rectangle {
                    width: 120
                    height: 26
                    radius: 3
                    antialiasing: true
                    color: folderMa.containsMouse ? win.btnHover : win.btnBg
                    border.color: "#55FA508B"

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "\ue8b7" // Folder icon
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 12
                            color: win.inkPrimary
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "Open MUSIC"
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: win.inkPrimary
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: folderMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: WalkmanDevice.openMusicFolder()
                    }
                }
            }
        }
    }
}

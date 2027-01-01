import QtQuick
import "../data" as Dat

// Non-Blocking P3R Async File-Ops Progress HUD + File Conflict Resolution Prompt
Item {
    id: hud

    property bool applyAllConflicts: false

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color accentPop: Dat.Colors.brightPink
    readonly property color cyanPop: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color creamInk: isDh ? "#D8FCEB" : "#FCE9A8"

    visible: FileOps.busy || FileOps.conflictActive
    width: Math.min(440, parent ? parent.width - 40 : 440)
    height: FileOps.conflictActive ? 176 : 94

    // Offset Solid Shadow Slab
    Rectangle {
        x: 6; y: 6
        width: parent.width
        height: parent.height
        color: hud.accentPop
    }

    Rectangle {
        anchors.fill: parent
        color: "#F614040E"
        border.width: 2
        border.color: hud.cyanPop

        // ── PROGRESS VIEW ──
        Column {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8
            visible: !FileOps.conflictActive

            Row {
                width: parent.width
                Text {
                    width: parent.width - 134
                    elide: Text.ElideRight
                    text: FileOps.jobLabel
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 12
                    font.weight: Font.Black
                    color: "#FFFFFF"
                }
                Text {
                    width: 72
                    horizontalAlignment: Text.AlignRight
                    text: FileOps.speedText !== "" ? FileOps.speedText : (Math.round(FileOps.percent * 100) + "%")
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 11
                    font.weight: Font.Black
                    color: hud.cyanPop
                }
                Rectangle {
                    width: 56; height: 20
                    color: cancelOpMa.containsMouse ? "#E81123" : "#26FFFFFF"
                    Text { anchors.centerIn: parent; text: "CANCEL"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 9; font.weight: Font.Black; color: "#FFFFFF" }
                    MouseArea { id: cancelOpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: FileOps.cancelCurrent() }
                }
            }

            Text {
                width: parent.width
                elide: Text.ElideMiddle
                text: FileOps.currentItem !== "" ? FileOps.currentItem : "Working..."
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 12
                font.italic: true
                color: hud.creamInk
            }

            // Razor-Sharp Cyan Progress Bar
            Rectangle {
                width: parent.width
                height: 8
                color: "#2C1226"
                Rectangle {
                    width: Math.max(8, Math.round(parent.width * FileOps.percent))
                    height: parent.height
                    color: hud.cyanPop
                    Behavior on width { NumberAnimation { duration: 60 } }
                }
            }
        }

        // ── FILE CONFLICT RESOLUTION PROMPT ──
        Column {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8
            visible: FileOps.conflictActive

            Text {
                text: "FILE CONFLICT — DESTINATION EXISTS"
                font.family: Dat.Colors.fontDisplay
                font.pixelSize: 12
                font.weight: Font.Black
                color: "#FF4D6D"
            }

            Text {
                width: parent.width
                elide: Text.ElideMiddle
                text: FileOps.conflictDest
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 13
                font.weight: Font.Bold
                color: "#FFFFFF"
            }

            Row {
                spacing: 8
                Rectangle {
                    width: 18; height: 18
                    color: hud.applyAllConflicts ? hud.cyanPop : "#24FFFFFF"
                    border.width: 1; border.color: hud.cyanPop
                    Text { anchors.centerIn: parent; visible: hud.applyAllConflicts; text: "✓"; font.pixelSize: 12; font.weight: Font.Black; color: "#12040C" }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: hud.applyAllConflicts = !hud.applyAllConflicts }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Apply choice to all remaining conflicts"
                    font.family: Dat.Colors.fontUI; font.pixelSize: 11; color: hud.creamInk
                }
            }

            Row {
                spacing: 8

                Rectangle {
                    width: 96; height: 28; color: ovMa.containsMouse ? "#FFFFFF" : hud.accentPop
                    Text { anchors.centerIn: parent; text: "OVERWRITE"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: ovMa.containsMouse ? "#12040C" : "#FFFFFF" }
                    MouseArea { id: ovMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: FileOps.resolveConflict(1, hud.applyAllConflicts) }
                }
                Rectangle {
                    width: 96; height: 28; color: kbMa.containsMouse ? "#FFFFFF" : "#26FFFFFF"; border.width: 1; border.color: hud.cyanPop
                    Text { anchors.centerIn: parent; text: "KEEP BOTH"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: kbMa.containsMouse ? "#12040C" : hud.cyanPop }
                    MouseArea { id: kbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: FileOps.resolveConflict(3, hud.applyAllConflicts) }
                }
                Rectangle {
                    width: 66; height: 28; color: skMa.containsMouse ? "#FFFFFF" : "#22FFFFFF"
                    Text { anchors.centerIn: parent; text: "SKIP"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: skMa.containsMouse ? "#12040C" : "#FFFFFF" }
                    MouseArea { id: skMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: FileOps.resolveConflict(2, hud.applyAllConflicts) }
                }
                Rectangle {
                    width: 72; height: 28; color: caMa.containsMouse ? "#E81123" : "#22FFFFFF"
                    Text { anchors.centerIn: parent; text: "CANCEL"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: "#FFFFFF" }
                    MouseArea { id: caMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: FileOps.resolveConflict(4, false) }
                }
            }
        }
    }
}

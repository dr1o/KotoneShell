import QtQuick
import QtQuick.Shapes
import KotoneExplorer 1.0
import "../data" as Dat
import "../widgets" as Wid

// Authentic P3R Deep File / Folder STATS Inspector (I / Alt+Enter)
// - Right: 60 FPS Stats Shard Kotone (camp_stats_start -> camp_stats_loop) inside rotating STATS ring dial!
// - Left: High-contrast P3R Stat Card with HP/SP-style Folder Storage Breakdown Bars OR SHA-256 Hash & Metadata!
Item {
    id: stats

    property bool open: false
    property real ringAngle: 0.0
    property real enterT: 0.0

    signal closed()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property bool isMakoto: Dat.Colors.makoto
    readonly property color accentPop: Dat.Colors.brightPink
    readonly property color cyanPop: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color spYellow: "#FFE14D"
    readonly property color creamInk: isDh ? "#D8FCEB" : (isMakoto ? "#DCEEFF" : "#FCE9A8")

    function inspect(filePath) {
        if (!filePath || filePath === "") return;
        open = true;
        enterAnim.restart();
        WinShell.inspectDeepStats(filePath);
        shardKotone.playSequence("camp_stats_start", "camp_stats_loop");
        Sfx.play("config_open");
    }

    function dismiss() {
        if (!open) return;
        open = false;
        WinShell.cancelStats();
        Sfx.play("cancel");
        closed();
    }

    function handleKey(event) {
        if (!open) return false;
        if (event.key === Qt.Key_Escape || event.key === Qt.Key_C || event.key === Qt.Key_I) {
            dismiss();
            return true;
        }
        if (event.key === Qt.Key_H && !WinShell.statsIsDir) {
            WinShell.computeSha256();
            Sfx.play("toggle");
            return true;
        }
        if (event.key === Qt.Key_P) {
            WinShell.showProperties(WinShell.statsPath);
            Sfx.play("confirm_1");
            return true;
        }
        return true;
    }

    visible: open || enterT > 0.01

    NumberAnimation {
        id: enterAnim
        target: stats
        property: "enterT"
        from: 0.0
        to: 1.0
        duration: Dat.Motion.ms(210)
        easing.type: Easing.OutQuint
    }

    NumberAnimation on ringAngle {
        running: stats.open && stats.visible
        from: 0; to: 360
        duration: 48000
        loops: Animation.Infinite
    }

    // Full-Stage Deep Sunset-Berry Wash
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: stats.isDh ? "#F40A3D2C" : (stats.isMakoto ? "#F40C2A6B" : "#F4C2296B") }
            GradientStop { position: 0.5; color: stats.isDh ? "#F806241B" : (stats.isMakoto ? "#F8081B45" : "#F8861349") }
            GradientStop { position: 1.0; color: stats.isDh ? "#FA041510" : (stats.isMakoto ? "#FA05112C" : "#FA340822") }
        }
        MouseArea { anchors.fill: parent; onClicked: stats.dismiss() }
    }

    // =========================================================================
    // RIGHT: ROTATING P3R "STATS" DIAL + 60 FPS SHARD KOTONE
    // =========================================================================
    Item {
        id: rightStage
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: Math.round(parent.width * 0.54)
        clip: true
        transform: Translate { x: (1.0 - stats.enterT) * 220 }

        // Giant White STATS Ring Dial
        Item {
            id: dial
            readonly property real r: Math.min(parent.width, parent.height) * 0.44
            x: parent.width * 0.54 - r
            y: parent.height * 0.48 - r
            width: r * 2
            height: r * 2
            rotation: stats.ringAngle

            Shape {
                anchors.fill: parent
                antialiasing: true
                vendorExtensionsEnabled: false

                ShapePath {
                    strokeWidth: 42
                    strokeColor: "#F2FFFFFF"
                    fillColor: "transparent"
                    PathAngleArc {
                        centerX: dial.r; centerY: dial.r
                        radiusX: dial.r - 22; radiusY: dial.r - 22
                        startAngle: 0; sweepAngle: 360
                    }
                }
            }

            // Inner Dark Maroon Ring Disc
            Rectangle {
                anchors.centerIn: parent
                width: (dial.r - 52) * 2
                height: width
                radius: width * 0.5
                color: "#B822081A"
            }
        }

        // Giant Static "STATS" Label hugging the ring edge
        Text {
            x: 34
            y: parent.height * 0.34
            rotation: -72
            text: "STATS"
            font.family: Dat.Colors.fontDisplay
            font.pixelSize: 64
            font.weight: Font.Black
            color: "#D08B7B85"
            renderType: Text.NativeRendering
        }

        // 60 FPS Stats Shard Kotone (camp_stats_start -> camp_stats_loop!)
        KotoneLoopPlayer {
            id: shardKotone
            playing: stats.open && stats.visible
            fillMode: KotoneLoopPlayer.PreserveAspectFit
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 24
            width: Math.min(parent.width * 0.96, 760)
            height: Math.min(parent.height * 0.84, 560)
            z: 4
        }
    }

    // =========================================================================
    // LEFT: P3R DEEP FILE / FOLDER STATS CARD (HP/SP Storage Bars + SHA-256!)
    // =========================================================================
    Item {
        id: leftCard
        anchors.left: parent.left
        anchors.leftMargin: 36
        anchors.top: parent.top
        anchors.topMargin: 32
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 76
        width: Math.min(590, parent.width * 0.48)
        transform: Translate { x: -(1.0 - stats.enterT) * 220 }
        z: 6

        // Prevent click-through dismiss
        MouseArea { anchors.fill: parent }

        // Saturated Offset Back Plate
        Rectangle {
            x: 8; y: 8
            width: parent.width; height: parent.height
            color: stats.accentPop
        }

        Rectangle {
            anchors.fill: parent
            color: "#F514040E"
            border.width: 2
            border.color: stats.cyanPop

            Column {
                anchors.fill: parent
                anchors.margins: 22
                spacing: 14

                // Top LEADER-style Header Strip
                Row {
                    width: parent.width
                    spacing: 12

                    Rectangle {
                        width: 92; height: 28
                        color: "#FFFFFF"
                        Text {
                            anchors.centerIn: parent
                            text: WinShell.statsIsDir ? "FOLDER" : "FILE STATS"
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 12
                            font.weight: Font.Black
                            font.italic: true
                            color: "#12040C"
                        }
                    }

                    Text {
                        width: parent.width - 110
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideMiddle
                        text: WinShell.statsName
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 22
                        font.weight: Font.Black
                        color: "#FFFFFF"
                        renderType: Text.NativeRendering
                    }
                }

                // Exact Full Path
                Text {
                    width: parent.width
                    elide: Text.ElideMiddle
                    text: WinShell.statsPath
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: Qt.rgba(1, 1, 1, 0.58)
                }

                // Big Size & Type Hero Strip
                Rectangle {
                    width: parent.width
                    height: 66
                    color: "#22FFFFFF"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.16)

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 24

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text { text: "TOTAL SIZE"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: stats.cyanPop }
                            Text {
                                text: WinShell.statsLoading ? "SCANNING..." : WinShell.statsSizeText
                                font.family: Dat.Colors.fontDisplay; font.pixelSize: 24; font.weight: Font.Black; color: "#FFFFFF"
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text { text: WinShell.statsIsDir ? "CONTENTS" : "EXACT BYTES"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: stats.spYellow }
                            Text {
                                text: WinShell.statsIsDir
                                    ? (WinShell.statsSubFolders + " folders · " + WinShell.statsSubFiles + " files")
                                    : WinShell.statsExactBytes
                                font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Bold; color: stats.creamInk
                            }
                        }
                    }
                }

                // Metadata Grid (Timestamps + Dimensions + Attributes)
                Grid {
                    width: parent.width
                    columns: 2
                    rowSpacing: 5
                    columnSpacing: 12

                    Text { text: "TYPE"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: stats.cyanPop; width: 90 }
                    Text { text: WinShell.statsTypeLabel + (WinShell.statsDimensions !== "" ? ("  (" + WinShell.statsDimensions + ")") : ""); font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }

                    Text { text: "CREATED"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: stats.cyanPop; width: 90 }
                    Text { text: WinShell.statsCreated; font.family: Dat.Colors.fontUI; font.pixelSize: 12; color: stats.creamInk }

                    Text { text: "MODIFIED"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: stats.cyanPop; width: 90 }
                    Text { text: WinShell.statsModified; font.family: Dat.Colors.fontUI; font.pixelSize: 12; color: stats.creamInk }

                    Text { text: "ACCESSED"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: stats.cyanPop; width: 90 }
                    Text { text: WinShell.statsAccessed; font.family: Dat.Colors.fontUI; font.pixelSize: 12; color: stats.creamInk }
                }

                // Attribute Pills
                Flow {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: WinShell.statsAttributes
                        delegate: Rectangle {
                            required property string modelData
                            height: 20
                            width: atLbl.implicitWidth + 14
                            color: "#28FFFFFF"
                            border.width: 1
                            border.color: stats.accentPop
                            Text {
                                id: atLbl
                                anchors.centerIn: parent
                                text: modelData
                                font.family: Dat.Colors.fontDisplay
                                font.pixelSize: 9
                                font.weight: Font.Black
                                color: "#FFFFFF"
                            }
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.16) }

                // ── FOLDER MODE: P3R CYAN/YELLOW HP/SP STORAGE BREAKDOWN BARS ──
                Column {
                    visible: WinShell.statsIsDir
                    width: parent.width
                    spacing: 8

                    Text {
                        text: "STORAGE BREAKDOWN (TOP ITEMS)"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 11
                        font.weight: Font.Black
                        font.letterSpacing: 1.4
                        color: stats.cyanPop
                    }

                    Repeater {
                        model: WinShell.statsBreakdown
                        delegate: Column {
                            required property var modelData
                            required property int index
                            width: parent.width
                            spacing: 3

                            Row {
                                width: parent.width
                                Text {
                                    width: parent.width - 120
                                    elide: Text.ElideRight
                                    text: (modelData.isDir ? "▸ " : "• ") + modelData.name
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                    color: "#FFFFFF"
                                }
                                Text {
                                    width: 120
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.sizeText + " (" + modelData.percentText + ")"
                                    font.family: Dat.Colors.fontDisplay
                                    font.pixelSize: 11
                                    font.weight: Font.Black
                                    color: (index % 2 === 0) ? stats.cyanPop : stats.spYellow
                                }
                            }

                            Rectangle {
                                width: parent.width
                                height: 7
                                color: "#2A1224"
                                Rectangle {
                                    width: Math.max(6, Math.round(parent.width * modelData.ratio))
                                    height: parent.height
                                    color: (index % 2 === 0) ? stats.cyanPop : stats.spYellow
                                }
                            }
                        }
                    }
                }

                // ── FILE MODE: ON-DEMAND SHA-256 INTEGRITY CHECKSUM ──
                Column {
                    visible: !WinShell.statsIsDir
                    width: parent.width
                    spacing: 8

                    Row {
                        spacing: 10
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "SHA-256 INTEGRITY HASH"
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 11
                            font.weight: Font.Black
                            font.letterSpacing: 1.4
                            color: stats.cyanPop
                        }

                        Rectangle {
                            width: 114; height: 24
                            color: hashMa.containsMouse ? "#FFFFFF" : stats.accentPop
                            Text {
                                anchors.centerIn: parent
                                text: WinShell.statsHashing ? "HASHING..." : "COMPUTE [H]"
                                font.family: Dat.Colors.fontDisplay
                                font.pixelSize: 10
                                font.weight: Font.Black
                                color: hashMa.containsMouse ? "#12040C" : "#FFFFFF"
                            }
                            MouseArea {
                                id: hashMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Sfx.play("toggle");
                                    WinShell.computeSha256();
                                }
                            }
                        }

                        Rectangle {
                            visible: WinShell.statsSha256 !== "" && !WinShell.statsHashing
                            width: 82; height: 24
                            color: cpHashMa.containsMouse ? "#FFFFFF" : "#26FFFFFF"
                            border.width: 1; border.color: stats.cyanPop
                            Text {
                                anchors.centerIn: parent
                                text: "COPY HASH"
                                font.family: Dat.Colors.fontDisplay
                                font.pixelSize: 9
                                font.weight: Font.Black
                                color: cpHashMa.containsMouse ? "#12040C" : stats.cyanPop
                            }
                            MouseArea {
                                id: cpHashMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Explorer.copyText(WinShell.statsSha256);
                                    Sfx.play("confirm_1");
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: 46
                        color: "#1F0817"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.16)
                        Text {
                            anchors.fill: parent
                            anchors.margins: 8
                            wrapMode: Text.WrapAnywhere
                            text: WinShell.statsSha256 !== "" ? WinShell.statsSha256 : "Press [H] or click COMPUTE to generate SHA-256 checksum."
                            font.family: "Consolas"
                            font.pixelSize: 11
                            color: WinShell.statsSha256 !== "" ? stats.spYellow : Qt.rgba(1, 1, 1, 0.5)
                        }
                    }
                }

                // Bottom Action Strip inside Card
                Row {
                    spacing: 10
                    Rectangle {
                        width: 146; height: 30
                        color: propMa.containsMouse ? "#FFFFFF" : "#24FFFFFF"
                        border.width: 1; border.color: stats.cyanPop
                        Text {
                            anchors.centerIn: parent
                            text: "WIN PROPERTIES [P]"
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 10
                            font.weight: Font.Black
                            color: propMa.containsMouse ? "#12040C" : "#FFFFFF"
                        }
                        MouseArea {
                            id: propMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Sfx.play("confirm_1");
                                WinShell.showProperties(WinShell.statsPath);
                            }
                        }
                    }

                    Rectangle {
                        width: 96; height: 30
                        color: closeStatMa.containsMouse ? "#FFFFFF" : stats.accentPop
                        Text {
                            anchors.centerIn: parent
                            text: "CLOSE [C]"
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 10
                            font.weight: Font.Black
                            color: closeStatMa.containsMouse ? "#12040C" : "#FFFFFF"
                        }
                        MouseArea {
                            id: closeStatMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: stats.dismiss()
                        }
                    }
                }
            }
        }
    }

    // Bottom-Right Guide Bar
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 28
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 20
        spacing: 14
        z: 10

        Row {
            visible: !WinShell.statsIsDir
            spacing: 5
            Wid.P3RKeycap { keyText: "H"; capSize: 22 }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "SHA-256"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
        }
        Row {
            spacing: 5
            Wid.P3RKeycap { keyText: "P"; capSize: 22 }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Win Properties"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
        }
        Row {
            spacing: 5
            Wid.P3RKeycap { keyText: "C"; capSize: 22 }
            Text { anchors.verticalCenter: parent.verticalCenter; text: "Close"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
        }
    }
}

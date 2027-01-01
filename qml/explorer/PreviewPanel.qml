import QtQuick
import QtQuick.Controls
import "../data" as Dat
import "../widgets" as Wid

// Authentic P3R Brightness-Settings Tilted Live Preview Panel
// - Tilted (-5.5 deg) white-bordered preview frame with hard zero-blur dark-navy offset shadow slab
// - Async live previews for images, code/text snippets, native ZIP archive listings, folders, & shell thumbs
// - Works both docked on the right (Single Pane) AND as a floating panel over the inactive pane (Split Mode)
Item {
    id: panel

    property bool floatingMode: false
    signal closeRequested()
    signal openTarget(string path)

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property bool isMakoto: Dat.Colors.makoto
    readonly property color panelBg: floatingMode
        ? (isDh ? "#F2081E17" : (isMakoto ? "#F2071530" : "#F21E0716"))
        : (isDh ? "#CC0B271D" : (isMakoto ? "#CC0B1C3D" : "#CC2A0B20"))
    readonly property color shadowSlab: isDh ? "#04120D" : "#0D061A"
    readonly property color cyanPop: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color accentPop: Dat.Colors.brightPink
    readonly property color creamInk: isDh ? "#D8FCEB" : (isMakoto ? "#DCEEFF" : "#FCE9A8")

    Rectangle {
        anchors.fill: parent
        color: panel.panelBg
        border.width: panel.floatingMode ? 2 : 1
        border.color: panel.floatingMode ? panel.cyanPop : Qt.rgba(1, 1, 1, 0.14)
        clip: true

        // Top accent bar
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 3
            color: panel.floatingMode ? panel.cyanPop : panel.accentPop
            z: 6
        }

        // Faint giant P3R watermark behind the tilted preview frame (echoes FEMC PROJECT P3 watermark in Config!)
        Text {
            anchors.right: parent.right
            anchors.rightMargin: -12
            anchors.top: parent.top
            anchors.topMargin: 20
            rotation: -9
            text: (Preview.typeLabel !== "" ? Preview.typeLabel : "PREVIEW").toUpperCase()
            font.family: Dat.Colors.fontDisplay
            font.pixelSize: 42
            font.weight: Font.Black
            font.italic: true
            color: Qt.rgba(1, 1, 1, 0.08)
            renderType: Text.NativeRendering
            z: 0
        }

        // Header strip
        Row {
            id: topHdr
            anchors.top: parent.top
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 12
            height: 24
            spacing: 8
            z: 5

            Rectangle {
                width: 6
                height: 16
                anchors.verticalCenter: parent.verticalCenter
                color: panel.cyanPop
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: panel.floatingMode ? "QUICK PREVIEW" : "LIVE PREVIEW"
                font.family: Dat.Colors.fontDisplay
                font.pixelSize: 12
                font.weight: Font.Black
                font.letterSpacing: 1.8
                color: "#FFFFFF"
            }

            Item { width: Math.max(4, parent.width - 178); height: 1 }

            Rectangle {
                visible: panel.floatingMode
                width: 64
                height: 22
                anchors.verticalCenter: parent.verticalCenter
                color: closePreMa.containsMouse ? "#FFFFFF" : "#33FFFFFF"
                Text {
                    anchors.centerIn: parent
                    text: "CLOSE [P]"
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 9
                    font.weight: Font.Black
                    color: closePreMa.containsMouse ? "#12040C" : "#FFFFFF"
                }
                MouseArea {
                    id: closePreMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.closeRequested()
                }
            }
        }

        // =====================================================================
        // SIGNATURE BRIGHTNESS-SETTINGS TILTED PREVIEW VIEWPORT (-5.5 DEG!)
        // =====================================================================
        Item {
            id: tiltedStage
            anchors.top: topHdr.bottom
            anchors.topMargin: 14
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.right: parent.right
            anchors.rightMargin: 18
            height: Math.max(190, Math.min(parent.height - 236, Math.round(width * 0.86)))
            z: 3

            // Hard Solid Angled Dark-Navy Shadow Slab (Exact Image 3 Offset Polygon, ZERO Blur!)
            Rectangle {
                anchors.centerIn: parent
                width: Math.max(120, parent.width - 14)
                height: Math.max(120, parent.height - 14)
                x: (parent.width - width) * 0.5 + 8
                y: (parent.height - height) * 0.5 + 12
                rotation: -11.5
                color: panel.shadowSlab
                antialiasing: true
            }

            // Crisp Tilted Pure-White Photo Border Frame
            Rectangle {
                id: whiteFrame
                anchors.centerIn: parent
                width: Math.max(120, parent.width - 16)
                height: Math.max(120, parent.height - 16)
                rotation: -5.2
                color: "#FFFFFF"
                antialiasing: true

                // Inner Clipped Live Viewport
                Rectangle {
                    id: innerViewport
                    anchors.fill: parent
                    anchors.margins: 5
                    color: "#150716"
                    clip: true

                    // ── 1. IMAGE PREVIEW ──
                    Item {
                        anchors.fill: parent
                        visible: Preview.previewKind === "image"

                        Image {
                            anchors.fill: parent
                            anchors.margins: 4
                            source: Preview.previewKind === "image" ? Preview.imageUrl : ""
                            asynchronous: true
                            cache: true
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }

                        Rectangle {
                            visible: Preview.imageDimensions !== ""
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 6
                            width: dimLbl.implicitWidth + 14
                            height: 20
                            color: "#DE12040D"
                            border.width: 1
                            border.color: panel.cyanPop
                            Text {
                                id: dimLbl
                                anchors.centerIn: parent
                                text: Preview.imageDimensions
                                font.family: Dat.Colors.fontDisplay
                                font.pixelSize: 10
                                font.weight: Font.Black
                                color: "#FFFFFF"
                            }
                        }
                    }

                    // ── 2. CODE / TEXT SNIPPET PREVIEW ──
                    Item {
                        anchors.fill: parent
                        visible: Preview.previewKind === "text"

                        Flickable {
                            anchors.fill: parent
                            anchors.margins: 8
                            anchors.bottomMargin: 24
                            contentWidth: width
                            contentHeight: codeTxt.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            Text {
                                id: codeTxt
                                width: parent.width
                                text: Preview.textSnippet
                                wrapMode: Text.WrapAnywhere
                                font.family: "Consolas"
                                font.pixelSize: 11
                                color: "#F6E7F0"
                                renderType: Text.NativeRendering
                            }
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: 20
                            color: "#E80F030B"
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                text: Preview.textLineCount + " lines" + (Preview.textTruncated ? " (preview truncated)" : "")
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: panel.cyanPop
                            }
                        }
                    }

                    // ── 3. NATIVE ZIP ARCHIVE PEEK ──
                    Item {
                        anchors.fill: parent
                        visible: Preview.previewKind === "archive"

                        Rectangle {
                            id: zipHdr
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 24
                            color: panel.accentPop
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                text: "ZIP PEEK · " + Preview.archiveSummary
                                font.family: Dat.Colors.fontDisplay
                                font.pixelSize: 10
                                font.weight: Font.Black
                                color: "#FFFFFF"
                                elide: Text.ElideRight
                                width: parent.width - 14
                            }
                        }

                        ListView {
                            anchors.top: zipHdr.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 6
                            model: Preview.archiveEntries
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Row {
                                required property var modelData
                                width: ListView.view.width
                                height: 21
                                spacing: 6

                                Text {
                                    width: 24
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.isDir ? "DIR" : "FIL"
                                    font.family: Dat.Colors.fontDisplay
                                    font.pixelSize: 9
                                    font.weight: Font.Black
                                    color: modelData.isDir ? panel.cyanPop : "#C798B3"
                                }
                                Text {
                                    width: parent.width - 84
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideMiddle
                                    text: modelData.name
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 11
                                    color: "#FFFFFF"
                                }
                                Text {
                                    width: 48
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.sizeText
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 10
                                    color: panel.creamInk
                                }
                            }
                        }
                    }

                    // ── 4. FOLDER SNEAK-PEEK ──
                    Item {
                        anchors.fill: parent
                        visible: Preview.previewKind === "folder"

                        Rectangle {
                            id: dirHdr
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 24
                            color: "#2E0C22"
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                text: Preview.folderChildFolders + " folders · " + Preview.folderChildFiles + " files"
                                font.family: Dat.Colors.fontDisplay
                                font.pixelSize: 10
                                font.weight: Font.Black
                                color: panel.cyanPop
                            }
                        }

                        ListView {
                            anchors.top: dirHdr.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 6
                            model: Preview.folderItems
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Row {
                                required property var modelData
                                width: ListView.view.width
                                height: 22
                                spacing: 6

                                Rectangle {
                                    width: 26
                                    height: 15
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: modelData.isDir ? panel.accentPop : "#3D1D33"
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.isDir ? "DIR" : "FIL"
                                        font.family: Dat.Colors.fontDisplay
                                        font.pixelSize: 8
                                        font.weight: Font.Black
                                        color: "#FFFFFF"
                                    }
                                }
                                Text {
                                    width: parent.width - 86
                                    anchors.verticalCenter: parent.verticalCenter
                                    elide: Text.ElideRight
                                    text: modelData.name
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 11
                                    color: modelData.isDir ? "#FFFFFF" : panel.creamInk
                                }
                                Text {
                                    width: 48
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.sizeText
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 10
                                    color: Qt.rgba(1, 1, 1, 0.65)
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: Preview.folderItems.length === 0
                            text: "EMPTY FOLDER"
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 13
                            font.weight: Font.Black
                            color: Qt.rgba(1, 1, 1, 0.45)
                        }
                    }

                    // ── 5. NATIVE SHELL THUMBNAIL (Videos, PDFs, EXEs, Audio) ──
                    Item {
                        anchors.fill: parent
                        visible: Preview.previewKind === "thumb"

                        Image {
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 28, 196)
                            height: Math.min(parent.height - 28, 196)
                            source: Preview.previewKind === "thumb" ? Preview.imageUrl : ""
                            asynchronous: true
                            cache: true
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                    }

                    // ── 6. IDLE / NO SELECTION ──
                    Column {
                        anchors.centerIn: parent
                        spacing: 4
                        visible: Preview.previewKind === "none"

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "S.E.E.S. PREVIEW"
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 14
                            font.weight: Font.Black
                            color: panel.accentPop
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Select any item to inspect"
                            font.family: Dat.Colors.fontDialogue
                            font.pixelSize: 12
                            font.italic: true
                            color: Qt.rgba(1, 1, 1, 0.65)
                        }
                    }
                }
            }
        }

        // =====================================================================
        // CRISP METADATA READOUT + QUICK ACTIONS BELOW THE TILTED FRAME
        // =====================================================================
        Column {
            anchors.top: tiltedStage.bottom
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            spacing: 8
            visible: Preview.previewKind !== "none"
            z: 4

            // Filename + Type Pill
            Column {
                width: parent.width
                spacing: 4

                Text {
                    width: parent.width
                    elide: Text.ElideMiddle
                    text: Preview.fileName
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 16
                    font.weight: Font.Black
                    color: "#FFFFFF"
                    renderType: Text.NativeRendering
                }

                Row {
                    spacing: 6
                    Rectangle {
                        height: 20
                        width: typeLbl.implicitWidth + 14
                        color: panel.accentPop
                        Text {
                            id: typeLbl
                            anchors.centerIn: parent
                            text: Preview.typeLabel
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 10
                            font.weight: Font.Black
                            color: "#FFFFFF"
                        }
                    }
                    Rectangle {
                        visible: Preview.imageDimensions !== ""
                        height: 20
                        width: dimChip.implicitWidth + 12
                        color: "#22FFFFFF"
                        border.width: 1
                        border.color: panel.cyanPop
                        Text {
                            id: dimChip
                            anchors.centerIn: parent
                            text: Preview.imageDimensions
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            color: panel.cyanPop
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Qt.rgba(1, 1, 1, 0.16)
            }

            // Key-Value Metadata Rows
            Grid {
                width: parent.width
                columns: 2
                rowSpacing: 4
                columnSpacing: 10

                Text { text: "SIZE"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: panel.cyanPop; width: 66 }
                Text {
                    text: Preview.folderCalcSizeText !== "" ? Preview.folderCalcSizeText : Preview.sizeText
                    font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: panel.creamInk
                    width: parent.width - 76; elide: Text.ElideRight
                }

                Text { text: "MODIFIED"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; color: panel.cyanPop; width: 66 }
                Text {
                    text: Preview.modifiedText
                    font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF"
                    width: parent.width - 76; elide: Text.ElideRight
                }
            }

            // Quick Action Buttons
            Flow {
                width: parent.width
                spacing: 6

                // Open button
                Rectangle {
                    width: 66
                    height: 26
                    color: openMa.containsMouse ? "#FFFFFF" : panel.accentPop
                    Text {
                        anchors.centerIn: parent
                        text: "OPEN"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 10
                        font.weight: Font.Black
                        color: openMa.containsMouse ? "#12040C" : "#FFFFFF"
                    }
                    MouseArea {
                        id: openMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.openTarget(Preview.targetPath)
                    }
                }

                // On-demand recursive folder size calculator
                Rectangle {
                    visible: Preview.previewKind === "folder"
                    width: 86
                    height: 26
                    color: calcMa.containsMouse ? "#FFFFFF" : "#28FFFFFF"
                    border.width: 1
                    border.color: panel.cyanPop
                    Text {
                        anchors.centerIn: parent
                        text: Preview.calculatingFolderSize ? "SCAN..." : "CALC SIZE"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 10
                        font.weight: Font.Black
                        color: calcMa.containsMouse ? "#12040C" : panel.cyanPop
                    }
                    MouseArea {
                        id: calcMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Sfx.play("toggle");
                            Preview.calculateFolderSize();
                        }
                    }
                }

                // Copy Path
                Rectangle {
                    width: 82
                    height: 26
                    color: cpMa.containsMouse ? "#FFFFFF" : "#22FFFFFF"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.25)
                    Text {
                        anchors.centerIn: parent
                        text: "COPY PATH"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 10
                        font.weight: Font.Black
                        color: cpMa.containsMouse ? "#12040C" : "#FFFFFF"
                    }
                    MouseArea {
                        id: cpMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Explorer.copyText(Preview.targetPath);
                            Sfx.play("confirm_1");
                        }
                    }
                }

                // Open in VS Code (for code/text/folders)
                Rectangle {
                    visible: Preview.previewKind === "text" || Preview.previewKind === "folder"
                    width: 68
                    height: 26
                    color: codeMa.containsMouse ? "#FFFFFF" : "#22FFFFFF"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.25)
                    Text {
                        anchors.centerIn: parent
                        text: "VS CODE"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 10
                        font.weight: Font.Black
                        color: codeMa.containsMouse ? "#12040C" : panel.creamInk
                    }
                    MouseArea {
                        id: codeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Explorer.openInCode(Preview.targetPath);
                            Sfx.play("confirm_2");
                        }
                    }
                }
            }
        }
    }
}

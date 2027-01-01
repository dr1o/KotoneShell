import QtQuick
import QtQuick.Controls
import "../data" as Dat
import "../widgets" as Wid

// Multi-Threaded Recursive Deep Search Overlay (Ctrl+F)
// Powered by FastSearchEngine (4 parallel Win32 FindFirstFileExW walkers with instant cancellation!)
Item {
    id: dlg

    property bool open: false
    property string folderScopePath: ""
    property string driveScopePath: "C:\\"
    property bool useDriveScope: false
    property int currentIdx: 0

    signal closed()
    signal jumpToHit(string parentDir, string itemPath, bool openNewTab)

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color accentPop: Dat.Colors.brightPink
    readonly property color cyanPop: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color creamInk: isDh ? "#D8FCEB" : "#FCE9A8"
    readonly property string activeScope: useDriveScope ? driveScopePath : (folderScopePath !== "" ? folderScopePath : driveScopePath)

    function show(curDir) {
        folderScopePath = curDir || "";
        driveScopePath = (curDir && curDir.length >= 2 && curDir[1] === ":") ? (curDir.slice(0, 2) + "\\") : "C:\\";
        useDriveScope = (folderScopePath === "");
        currentIdx = 0;
        open = true;
        searchInput.forceActiveFocus();
        searchInput.selectAll();
        Sfx.play("search_open");
    }

    function dismiss() {
        if (!open) return;
        DeepSearch.stopSearch();
        open = false;
        Sfx.play("cancel");
        closed();
    }

    function runNow() {
        currentIdx = 0;
        DeepSearch.startSearch(activeScope, searchInput.text, 1200);
    }

    function openSelected(inNewTab) {
        if (currentIdx < 0 || currentIdx >= DeepSearch.matchCount) return;
        const hit = DeepSearch.hitAt(currentIdx);
        if (!hit || !hit.path) return;
        DeepSearch.stopSearch();
        open = false;
        Sfx.play("confirm_2");
        jumpToHit(hit.parentDir, hit.path, Boolean(inNewTab));
    }

    Timer {
        id: searchDebounce
        interval: 120
        onTriggered: dlg.runNow()
    }

    visible: open

    Rectangle {
        anchors.fill: parent
        color: "#B407020A"
        MouseArea { anchors.fill: parent; onClicked: dlg.dismiss() }
    }

    // Center P3R Deep Search Card
    Item {
        anchors.centerIn: parent
        width: Math.min(860, parent.width - 80)
        height: Math.min(620, parent.height - 96)

        MouseArea { anchors.fill: parent }

        // Saturated Offset Back Plate
        Rectangle { x: 8; y: 8; width: parent.width; height: parent.height; color: dlg.accentPop }

        Rectangle {
            anchors.fill: parent
            color: "#F614040E"
            border.width: 2
            border.color: dlg.cyanPop

            Column {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                // Top Header + Scope Toggle
                Row {
                    width: parent.width
                    spacing: 10

                    Rectangle {
                        width: 118; height: 26
                        color: dlg.accentPop
                        Text {
                            anchors.centerIn: parent
                            text: "DEEP SEARCH"
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 11
                            font.weight: Font.Black
                            color: "#FFFFFF"
                        }
                    }

                    // Scope Toggle: Current Folder vs Whole Drive
                    Rectangle {
                        visible: dlg.folderScopePath !== ""
                        width: scopeLbl.implicitWidth + 20
                        height: 26
                        color: !dlg.useDriveScope ? "#FFFFFF" : "#22FFFFFF"
                        border.width: 1; border.color: !dlg.useDriveScope ? dlg.cyanPop : Qt.rgba(1, 1, 1, 0.2)
                        Text {
                            id: scopeLbl
                            anchors.centerIn: parent
                            text: "FOLDER: " + dlg.folderScopePath.split("\\").pop()
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 10
                            font.weight: Font.Black
                            color: !dlg.useDriveScope ? "#12040C" : "#FFFFFF"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                dlg.useDriveScope = false;
                                Sfx.play("toggle");
                                dlg.runNow();
                                searchInput.forceActiveFocus();
                            }
                        }
                    }

                    Rectangle {
                        width: drvLbl.implicitWidth + 20
                        height: 26
                        color: dlg.useDriveScope ? "#FFFFFF" : "#22FFFFFF"
                        border.width: 1; border.color: dlg.useDriveScope ? dlg.cyanPop : Qt.rgba(1, 1, 1, 0.2)
                        Text {
                            id: drvLbl
                            anchors.centerIn: parent
                            text: "DRIVE: " + dlg.driveScopePath
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 10
                            font.weight: Font.Black
                            color: dlg.useDriveScope ? "#12040C" : "#FFFFFF"
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                dlg.useDriveScope = true;
                                Sfx.play("toggle");
                                dlg.runNow();
                                searchInput.forceActiveFocus();
                            }
                        }
                    }

                    Item { width: Math.max(4, parent.width - 520); height: 1 }

                    // Live Speed Telemetry
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (DeepSearch.searching ? "SCANNING... " : "")
                              + DeepSearch.matchCount + " hits · "
                              + DeepSearch.scannedDirs + " dirs · "
                              + DeepSearch.elapsedMs.toFixed(0) + " ms"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 11
                        font.weight: Font.Black
                        color: dlg.cyanPop
                    }
                }

                // Pure-White P3R Input Blade
                Rectangle {
                    width: parent.width
                    height: 44
                    color: "#FFFFFF"

                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 4
                        color: dlg.cyanPop
                    }

                    TextInput {
                        id: searchInput
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        color: "#12040C"
                        selectionColor: dlg.accentPop
                        selectedTextColor: "#FFFFFF"
                        onTextEdited: searchDebounce.restart()

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: parent.text === ""
                            text: "Type filename or wildcard (e.g. *.png, kotone, CMakeLists)..."
                            font.family: Dat.Colors.fontDialogue
                            font.pixelSize: 15
                            font.italic: true
                            color: "#8E7384"
                        }

                        Keys.onEscapePressed: dlg.dismiss()
                        Keys.onDownPressed: {
                            if (DeepSearch.matchCount > 0) {
                                dlg.currentIdx = Math.min(DeepSearch.matchCount - 1, dlg.currentIdx + 1);
                                hitList.positionViewAtIndex(dlg.currentIdx, ListView.Contain);
                                Sfx.play("cursor_menu");
                            }
                        }
                        Keys.onUpPressed: {
                            if (DeepSearch.matchCount > 0) {
                                dlg.currentIdx = Math.max(0, dlg.currentIdx - 1);
                                hitList.positionViewAtIndex(dlg.currentIdx, ListView.Contain);
                                Sfx.play("cursor_menu");
                            }
                        }
                        Keys.onReturnPressed: dlg.openSelected(false)
                        Keys.onEnterPressed: dlg.openSelected(false)
                    }
                }

                // Virtualized Streaming Results List
                Rectangle {
                    width: parent.width
                    height: parent.height - 140
                    color: "#8A0A0208"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.14)
                    clip: true

                    ListView {
                        id: hitList
                        anchors.fill: parent
                        anchors.margins: 6
                        model: DeepSearch
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true

                        delegate: Item {
                            id: hRow
                            required property int index
                            required property string name
                            required property string path
                            required property string parentDir
                            required property string relDir
                            required property string sizeText
                            required property bool isDir
                            readonly property bool isAct: index === dlg.currentIdx

                            width: hitList.width
                            height: 44

                            Rectangle {
                                anchors.fill: parent
                                anchors.bottomMargin: 2
                                color: hRow.isAct ? "#FFFFFF" : (hMa.containsMouse ? "#24FFFFFF" : "transparent")
                                Rectangle {
                                    visible: hRow.isAct
                                    anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                    height: 3; color: dlg.cyanPop
                                }
                            }

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 10

                                Rectangle {
                                    width: 34; height: 18; anchors.verticalCenter: parent.verticalCenter
                                    color: hRow.isAct ? "#12040C" : (hRow.isDir ? dlg.accentPop : "#3D1D33")
                                    Text {
                                        anchors.centerIn: parent
                                        text: hRow.isDir ? "DIR" : "FIL"
                                        font.family: Dat.Colors.fontDisplay; font.pixelSize: 8; font.weight: Font.Black
                                        color: hRow.isAct ? dlg.cyanPop : "#FFFFFF"
                                    }
                                }

                                Column {
                                    width: parent.width - 132
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 0

                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: hRow.name
                                        font.family: Dat.Colors.fontDialogue
                                        font.pixelSize: 14
                                        font.weight: hRow.isAct ? Font.Black : Font.Bold
                                        color: hRow.isAct ? "#12040C" : "#FFFFFF"
                                    }
                                    Text {
                                        width: parent.width
                                        elide: Text.ElideMiddle
                                        text: hRow.relDir
                                        font.family: Dat.Colors.fontUI
                                        font.pixelSize: 10
                                        color: hRow.isAct ? "#691942" : Qt.rgba(1, 1, 1, 0.56)
                                    }
                                }

                                Text {
                                    width: 76
                                    anchors.verticalCenter: parent.verticalCenter
                                    horizontalAlignment: Text.AlignRight
                                    text: hRow.sizeText
                                    font.family: Dat.Colors.fontDisplay
                                    font.pixelSize: 11
                                    font.weight: Font.Black
                                    color: hRow.isAct ? "#12040C" : dlg.creamInk
                                }
                            }

                            MouseArea {
                                id: hMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: function(mouse) {
                                    dlg.currentIdx = hRow.index;
                                    if (mouse.button === Qt.MiddleButton) {
                                        dlg.openSelected(true);
                                    }
                                }
                                onDoubleClicked: dlg.openSelected(false)
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: DeepSearch.matchCount === 0 && !DeepSearch.searching
                        text: searchInput.text === "" ? "Start typing to scan recursively across 4 Win32 threads" : "No matches found"
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 14
                        font.italic: true
                        color: Qt.rgba(1, 1, 1, 0.55)
                    }
                }

                // Bottom Guide
                Row {
                    anchors.right: parent.right
                    spacing: 14
                    Row {
                        spacing: 5
                        Wid.P3RKeycap { keyText: "ENTER"; capSize: 20 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Jump to Folder"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                    }
                    Row {
                        spacing: 5
                        Wid.P3RKeycap { keyText: "MID"; capSize: 20 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Open in New Tab"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                    }
                    Row {
                        spacing: 5
                        Wid.P3RKeycap { keyText: "ESC"; capSize: 20 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Close"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                    }
                }
            }
        }
    }
}

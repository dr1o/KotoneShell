import QtQuick
import QtQuick.Controls
import "../data" as Dat
import "../widgets" as Wid

// 144 FPS Virtualized P3R File Pane (List/Details + Grid/Thumbnails + Split Mini-Header + Inline This PC)
Item {
    id: pane

    required property var dirModel
    property int paneIndex: 0
    property bool paneFocused: true
    property bool showMiniHeader: false
    property bool canClosePane: false
    property bool filterOpen: false
    property bool inlinePromptOpen: false
    property string inlinePromptMode: "" // "rename" | "newfolder"
    property int inlineTargetIdx: -1

    signal requestFocusPane(int idx)
    signal requestClosePane(int idx)
    signal requestOpenNewTab(string path)
    signal requestSummonMenu(int itemIdx)
    signal requestNativeMenu(int itemIdx)

    property bool dropHovering: false

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property bool isMakoto: Dat.Colors.makoto
    readonly property bool isGrid: dirModel && dirModel.viewMode === "grid"
    readonly property color panelDark: isDh ? "#EB071E16" : (isMakoto ? "#EB081630" : "#EC210615")
    readonly property color cyanTrail: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color accentPop: Dat.Colors.brightPink
    readonly property color creamInk: isDh ? "#D8FCEB" : (isMakoto ? "#DCEEFF" : "#FCE9A8")
    readonly property int rowH: 42
    readonly property int gridColumns: Math.max(2, Math.floor(Math.max(200, gridView.width) / 154))

    function openFilter() {
        filterOpen = true;
        filterInput.forceActiveFocus();
        filterInput.selectAll();
    }

    function closeFilter(clearText) {
        filterOpen = false;
        if (clearText && dirModel) {
            dirModel.filterText = "";
        }
        requestFocusPane(paneIndex);
    }

    function openInlineRename() {
        if (!dirModel || dirModel.isHome || dirModel.currentIndex < 0) return;
        const item = dirModel.itemAt(dirModel.currentIndex);
        if (!item || !item.name) return;
        inlinePromptMode = "rename";
        inlineTargetIdx = dirModel.currentIndex;
        inlineInput.text = item.name;
        inlinePromptOpen = true;
        inlineInput.forceActiveFocus();
        const dot = item.isDir ? -1 : item.name.lastIndexOf(".");
        if (dot > 0) inlineInput.select(0, dot);
        else inlineInput.selectAll();
    }

    function openNewFolder() {
        if (!dirModel || dirModel.isHome) return;
        inlinePromptMode = "newfolder";
        inlineTargetIdx = -1;
        inlineInput.text = "New Folder";
        inlinePromptOpen = true;
        inlineInput.forceActiveFocus();
        inlineInput.selectAll();
    }

    function closeInlinePrompt() {
        inlinePromptOpen = false;
        inlinePromptMode = "";
        requestFocusPane(paneIndex);
    }

    function scrollToCurrent() {
        if (!dirModel || dirModel.currentIndex < 0) return;
        if (isGrid) gridView.positionViewAtIndex(dirModel.currentIndex, GridView.Contain);
        else fileList.positionViewAtIndex(dirModel.currentIndex, ListView.Contain);
    }

    function moveCursor(delta) {
        if (!dirModel || dirModel.visibleCount <= 0) return;
        const cur = dirModel.currentIndex < 0 ? 0 : dirModel.currentIndex;
        const next = Math.max(0, Math.min(dirModel.visibleCount - 1, cur + delta));
        if (next !== cur) {
            dirModel.currentIndex = next;
            scrollToCurrent();
            Sfx.play("cursor_menu");
        }
    }

    function moveVertical(rowDelta) {
        moveCursor(isGrid ? (rowDelta * gridColumns) : rowDelta);
    }

    function moveHorizontal(colDelta) {
        if (isGrid) {
            moveCursor(colDelta);
            return true;
        }
        return false;
    }

    function jumpToEdge(toBottom) {
        if (!dirModel || dirModel.visibleCount <= 0) return;
        const next = toBottom ? (dirModel.visibleCount - 1) : 0;
        dirModel.currentIndex = next;
        scrollToCurrent();
        Sfx.play("cursor_menu");
    }

    function badgeColorFor(cat) {
        if (cat === "folder")  return pane.accentPop;
        if (cat === "image")   return "#00C8E6";
        if (cat === "video")   return "#A855F7";
        if (cat === "audio")   return "#F59E0B";
        if (cat === "code")    return "#10B981";
        if (cat === "archive") return "#F97316";
        if (cat === "exe")     return "#EF4444";
        return "#6B5263";
    }

    function shortTagFor(isDir, cat) {
        if (isDir) return "DIR";
        if (cat === "image") return "IMG";
        if (cat === "video") return "VID";
        if (cat === "audio") return "AUD";
        if (cat === "code") return "COD";
        if (cat === "archive") return "ZIP";
        if (cat === "exe") return "EXE";
        if (cat === "pdf") return "PDF";
        return "FIL";
    }

    // Main Dark-Plum Surface Container
    Rectangle {
        id: surface
        anchors.fill: parent
        color: pane.panelDark
        opacity: pane.paneFocused ? 1.0 : 0.84
        border.width: pane.paneFocused ? 1.5 : 1
        border.color: pane.paneFocused ? Qt.rgba(0, 0.94, 1.0, 0.48) : Qt.rgba(1, 1, 1, 0.12)
        clip: true

        // Click anywhere in an inactive split pane to immediately focus it
        MouseArea {
            anchors.fill: parent
            z: 0
            onPressed: function(mouse) {
                pane.requestFocusPane(pane.paneIndex);
                mouse.accepted = false;
            }
        }

        // Giant Tilted Folder Watermark bleeding up the right edge (Tutorial Screen Style!)
        Text {
            anchors.right: parent.right
            anchors.rightMargin: -24
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 28
            rotation: -36
            transformOrigin: Item.BottomRight
            text: (pane.dirModel ? pane.dirModel.folderName : "FILES").toUpperCase()
            font.family: Dat.Colors.fontDisplay
            font.pixelSize: pane.showMiniHeader ? 86 : 114
            font.weight: Font.Black
            font.letterSpacing: -4
            color: Qt.rgba(1, 1, 1, 0.08)
            renderType: Text.NativeRendering
            z: 0
        }

        // Top Active Electric-Cyan Accent Rule
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: pane.paneFocused ? 3 : 1
            color: pane.paneFocused ? pane.cyanTrail : Qt.rgba(1, 1, 1, 0.14)
            z: 10
        }

        // =====================================================================
        // SPLIT-PANE MINI-HEADER (Visible cleanly when 2-4 panes are open!)
        // =====================================================================
        Rectangle {
            id: miniHeader
            anchors.top: parent.top
            anchors.topMargin: 3
            anchors.left: parent.left
            anchors.right: parent.right
            height: pane.showMiniHeader ? 30 : 0
            visible: pane.showMiniHeader
            color: pane.paneFocused ? "#E0140410" : "#B80C030A"
            clip: true
            z: 9

            Row {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 8

                // Pane Number Badge
                Rectangle {
                    width: 56
                    height: 20
                    anchors.verticalCenter: parent.verticalCenter
                    color: pane.paneFocused ? "#FFFFFF" : "#30FFFFFF"
                    Text {
                        anchors.centerIn: parent
                        text: "PANE " + (pane.paneIndex + 1)
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 10
                        font.weight: Font.Black
                        color: pane.paneFocused ? "#12040C" : "#FCF0F4"
                    }
                }

                // Current Pane Path Readout
                Text {
                    width: Math.max(80, parent.width - 56 - 48 - (pane.canClosePane ? 26 : 0) - 24)
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideMiddle
                    text: pane.dirModel ? (pane.dirModel.isHome ? "THIS PC" : pane.dirModel.path) : ""
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: pane.paneFocused ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.65)
                }

                // Inline List / Grid Switch Chip
                Rectangle {
                    width: 44
                    height: 20
                    anchors.verticalCenter: parent.verticalCenter
                    color: miniViewMa.containsMouse ? "#FFFFFF" : "#26FFFFFF"
                    Text {
                        anchors.centerIn: parent
                        text: pane.isGrid ? "GRID" : "LIST"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 9
                        font.weight: Font.Black
                        color: miniViewMa.containsMouse ? "#12040C" : pane.cyanTrail
                    }
                    MouseArea {
                        id: miniViewMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            pane.requestFocusPane(pane.paneIndex);
                            if (pane.dirModel) {
                                pane.dirModel.toggleViewMode();
                                Sfx.play("toggle");
                            }
                        }
                    }
                }

                // Close Split Pane Button
                Rectangle {
                    visible: pane.canClosePane
                    width: 22
                    height: 20
                    anchors.verticalCenter: parent.verticalCenter
                    color: closePaneMa.containsMouse ? "#E81123" : "#22FFFFFF"
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        font.pixelSize: 10
                        font.weight: Font.Black
                        color: "#FFFFFF"
                    }
                    MouseArea {
                        id: closePaneMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pane.requestClosePane(pane.paneIndex)
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                z: -1
                onClicked: pane.requestFocusPane(pane.paneIndex)
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Qt.rgba(1, 1, 1, 0.14)
            }
        }

        // =====================================================================
        // LIVE '/' FILTER BLADE
        // =====================================================================
        Rectangle {
            id: filterBar
            anchors.top: miniHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: pane.filterOpen ? 40 : 0
            visible: height > 1
            color: "#FFFFFF"
            clip: true
            z: 9

            Behavior on height { NumberAnimation { duration: Dat.Motion.ms(125); easing.type: Easing.OutQuint } }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 3
                color: pane.cyanTrail
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                Rectangle {
                    width: 58
                    height: 22
                    anchors.verticalCenter: parent.verticalCenter
                    color: pane.accentPop
                    Text {
                        anchors.centerIn: parent
                        text: "FILTER"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 10
                        font.weight: Font.Black
                        color: "#FFFFFF"
                    }
                }

                TextInput {
                    id: filterInput
                    width: Math.max(80, parent.width - 160)
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 14
                    font.weight: Font.Bold
                    color: "#150510"
                    selectionColor: pane.accentPop
                    selectedTextColor: "#FFFFFF"
                    text: pane.dirModel ? pane.dirModel.filterText : ""
                    onTextEdited: {
                        if (pane.dirModel) pane.dirModel.filterText = text;
                    }

                    Keys.onEscapePressed: pane.closeFilter(true)
                    Keys.onReturnPressed: pane.closeFilter(false)
                    Keys.onDownPressed: pane.moveVertical(1)
                    Keys.onUpPressed: pane.moveVertical(-1)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (pane.dirModel ? pane.dirModel.visibleCount : 0) + " · ESC"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: "#7A5B6E"
                }
            }
        }

        // =====================================================================
        // INLINE F2 RENAME / NEW FOLDER PROMPT BLADE
        // =====================================================================
        Rectangle {
            id: inlineBar
            anchors.top: filterBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: pane.inlinePromptOpen ? 42 : 0
            visible: height > 1
            color: "#15040E"
            clip: true
            z: 9

            Behavior on height { NumberAnimation { duration: Dat.Motion.ms(115); easing.type: Easing.OutQuint } }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 2
                color: pane.accentPop
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 10

                Rectangle {
                    width: 90
                    height: 22
                    anchors.verticalCenter: parent.verticalCenter
                    color: pane.cyanTrail
                    Text {
                        anchors.centerIn: parent
                        text: pane.inlinePromptMode === "newfolder" ? "NEW FOLDER" : "RENAME"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 10
                        font.weight: Font.Black
                        color: "#12040C"
                    }
                }

                Rectangle {
                    width: Math.max(100, parent.width - 200)
                    height: 28
                    anchors.verticalCenter: parent.verticalCenter
                    color: "#FFFFFF"

                    TextInput {
                        id: inlineInput
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        color: "#12040C"
                        selectionColor: pane.accentPop
                        selectedTextColor: "#FFFFFF"

                        Keys.onReturnPressed: {
                            if (pane.dirModel) {
                                const oldIt = (pane.inlinePromptMode === "rename") ? pane.dirModel.itemAt(pane.inlineTargetIdx) : null;
                                const oldP = oldIt ? oldIt.path : "";
                                const ok = (pane.inlinePromptMode === "newfolder")
                                    ? pane.dirModel.createFolder(text)
                                    : pane.dirModel.renameItem(pane.inlineTargetIdx, text);
                                if (ok) {
                                    const base = pane.dirModel.path.endsWith("\\") ? pane.dirModel.path : (pane.dirModel.path + "\\");
                                    const newP = base + text.trim();
                                    if (pane.inlinePromptMode === "newfolder") FileOps.recordNewFolderUndo(newP);
                                    else if (oldP !== "") FileOps.recordRenameUndo(oldP, newP);
                                }
                                Sfx.play(ok ? "confirm_2" : "error");
                            }
                            pane.closeInlinePrompt();
                        }
                        Keys.onEnterPressed: {
                            if (pane.dirModel) {
                                const oldIt = (pane.inlinePromptMode === "rename") ? pane.dirModel.itemAt(pane.inlineTargetIdx) : null;
                                const oldP = oldIt ? oldIt.path : "";
                                const ok = (pane.inlinePromptMode === "newfolder")
                                    ? pane.dirModel.createFolder(text)
                                    : pane.dirModel.renameItem(pane.inlineTargetIdx, text);
                                if (ok) {
                                    const base = pane.dirModel.path.endsWith("\\") ? pane.dirModel.path : (pane.dirModel.path + "\\");
                                    const newP = base + text.trim();
                                    if (pane.inlinePromptMode === "newfolder") FileOps.recordNewFolderUndo(newP);
                                    else if (oldP !== "") FileOps.recordRenameUndo(oldP, newP);
                                }
                                Sfx.play(ok ? "confirm_2" : "error");
                            }
                            pane.closeInlinePrompt();
                        }
                        Keys.onEscapePressed: {
                            Sfx.play("cancel");
                            pane.closeInlinePrompt();
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "ENTER / ESC"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 10
                    font.weight: Font.Bold
                    color: "#FCE9A8"
                }
            }
        }

        // =====================================================================
        // INLINE COMPACT "THIS PC" VIEW (When a Split Pane navigates to Home!)
        // =====================================================================
        Flickable {
            anchors.top: inlineBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 16
            visible: pane.dirModel && pane.dirModel.isHome
            contentWidth: width
            contentHeight: splitHomeCol.implicitHeight
            clip: true
            z: 5

            Column {
                id: splitHomeCol
                width: parent.width
                spacing: 16

                Text {
                    text: "S.E.E.S. // DRIVES"
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 14
                    font.weight: Font.Black
                    font.letterSpacing: 1.8
                    color: pane.cyanTrail
                }

                Flow {
                    width: parent.width
                    spacing: 10
                    Repeater {
                        model: Explorer.drives
                        delegate: Rectangle {
                            required property var modelData
                            width: Math.min(230, splitHomeCol.width)
                            height: 68
                            color: shdMa.containsMouse ? "#FFFFFF" : "#D0160613"
                            border.width: 1
                            border.color: shdMa.containsMouse ? pane.cyanTrail : Qt.rgba(1, 1, 1, 0.18)

                            Column {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 5
                                Text {
                                    text: modelData.displayTitle
                                    font.family: Dat.Colors.fontDisplay
                                    font.pixelSize: 13
                                    font.weight: Font.Black
                                    color: shdMa.containsMouse ? "#12040C" : "#FFFFFF"
                                }
                                Rectangle {
                                    width: parent.width
                                    height: 6
                                    color: "#2C1227"
                                    Rectangle {
                                        width: Math.max(4, Math.round(parent.width * modelData.usedRatio))
                                        height: parent.height
                                        color: modelData.lowSpace ? "#FF3358" : pane.accentPop
                                    }
                                }
                                Text {
                                    text: modelData.freeText + " free of " + modelData.totalText
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: shdMa.containsMouse ? "#521434" : pane.creamInk
                                }
                            }

                            MouseArea {
                                id: shdMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    pane.requestFocusPane(pane.paneIndex);
                                    Sfx.play("confirm_2");
                                    pane.dirModel.navigateTo(modelData.path, true, false);
                                }
                            }
                        }
                    }
                }

                Text {
                    text: "QUICK ACCESS"
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 12
                    font.weight: Font.Black
                    font.letterSpacing: 1.8
                    color: "#FFFFFF"
                }

                Flow {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: Explorer.quickPins
                        delegate: Rectangle {
                            required property var modelData
                            width: Math.max(110, shpLbl.implicitWidth + 24)
                            height: 32
                            color: shpMa.containsMouse ? "#FFFFFF" : "#C8160613"
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.16)
                            Text {
                                id: shpLbl
                                anchors.centerIn: parent
                                text: modelData.label
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 12
                                font.weight: Font.Bold
                                color: shpMa.containsMouse ? "#12040C" : "#FCF0F4"
                            }
                            MouseArea {
                                id: shpMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    pane.requestFocusPane(pane.paneIndex);
                                    Sfx.play("confirm_1");
                                    pane.dirModel.navigateTo(modelData.path, true, false);
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // SORTABLE COLUMN HEADER BAR (List Mode)
        // =====================================================================
        Rectangle {
            id: colHeader
            anchors.top: inlineBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: (!pane.isGrid && pane.dirModel && !pane.dirModel.isHome) ? 30 : 0
            visible: height > 0
            color: Qt.rgba(0, 0, 0, 0.34)
            z: 6

            readonly property bool compactCols: width < 520

            Row {
                anchors.fill: parent
                anchors.leftMargin: 32
                anchors.rightMargin: 16

                Repeater {
                    model: colHeader.compactCols
                        ? [
                            { key: "name", label: "NAME", w: -1, align: Text.AlignLeft },
                            { key: "size", label: "SIZE", w: 78, align: Text.AlignRight }
                        ]
                        : [
                            { key: "name",     label: "NAME",     w: -1,  align: Text.AlignLeft },
                            { key: "type",     label: "TYPE",     w: 84,  align: Text.AlignLeft },
                            { key: "modified", label: "MODIFIED", w: 126, align: Text.AlignLeft },
                            { key: "size",     label: "SIZE",     w: 80,  align: Text.AlignRight }
                        ]
                    delegate: Item {
                        required property var modelData
                        readonly property int fixedSum: colHeader.compactCols ? 78 : (84 + 126 + 80)
                        width: modelData.w > 0 ? modelData.w : Math.max(120, colHeader.width - 48 - fixedSum)
                        height: parent.height

                        readonly property bool isSorted: pane.dirModel && pane.dirModel.sortField === modelData.key
                        readonly property string arrow: isSorted ? (pane.dirModel.sortAscending ? " ▲" : " ▼") : ""

                        Text {
                            anchors.fill: parent
                            anchors.rightMargin: 6
                            verticalAlignment: Text.AlignVCenter
                            horizontalAlignment: modelData.align
                            text: modelData.label + arrow
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 10
                            font.weight: Font.Black
                            font.letterSpacing: 1.2
                            color: isSorted ? pane.cyanTrail : Qt.rgba(1, 1, 1, 0.56)
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                pane.requestFocusPane(pane.paneIndex);
                                if (pane.dirModel) {
                                    pane.dirModel.toggleSort(modelData.key);
                                    Sfx.play("toggle");
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Qt.rgba(1, 1, 1, 0.12)
            }
        }

        // =====================================================================
        // VIEWPORT: LIST VIEW (2-Layer Lag-Trail) OR GRID VIEW (Native Thumbs!)
        // =====================================================================
        Item {
            id: listHost
            anchors.top: colHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            visible: pane.dirModel && !pane.dirModel.isHome
            clip: true
            z: 3

            // Signature Tutorial-Screen Vertical Black/White Scrollbar on the Left Edge!
            Item {
                id: p3rScrollbar
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.top: parent.top
                anchors.topMargin: 12
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 12
                width: 7
                readonly property real cHeight: pane.isGrid ? gridView.contentHeight : fileList.contentHeight
                readonly property real vHeight: pane.isGrid ? gridView.height : fileList.height
                readonly property real cY: pane.isGrid ? gridView.contentY : fileList.contentY
                visible: cHeight > vHeight
                z: 7

                Rectangle {
                    anchors.fill: parent
                    color: "#090208"
                }

                Rectangle {
                    readonly property real ratio: Math.min(1.0, p3rScrollbar.vHeight / Math.max(1, p3rScrollbar.cHeight))
                    readonly property real maxScroll: Math.max(1, p3rScrollbar.cHeight - p3rScrollbar.vHeight)
                    readonly property real posRatio: Math.max(0.0, Math.min(1.0, p3rScrollbar.cY / maxScroll))
                    width: parent.width - 2
                    x: 1
                    height: Math.max(26, Math.round(parent.height * ratio))
                    y: Math.round((parent.height - height) * posRatio)
                    color: "#FFFFFF"
                }
            }

            // ── MODE A: LIST / DETAILS VIEW WITH 2-LAYER LAG-TRAIL CURSOR ──
            Item {
                anchors.fill: parent
                visible: !pane.isGrid

                // Pure-GPU 2-Layer Moving Active Selection Bar
                Item {
                    id: selectionTrack
                    anchors.fill: parent
                    anchors.leftMargin: 24
                    anchors.rightMargin: 12
                    visible: pane.dirModel && pane.dirModel.visibleCount > 0 && pane.dirModel.currentIndex >= 0
                    z: 1

                    readonly property real rawTargetY: (pane.dirModel ? pane.dirModel.currentIndex : 0) * pane.rowH - fileList.contentY

                    property real whiteY: rawTargetY
                    Behavior on whiteY { NumberAnimation { duration: Dat.Motion.ms(95); easing.type: Easing.OutQuint } }

                    property real lagY: rawTargetY
                    Behavior on lagY { NumberAnimation { duration: Dat.Motion.ms(235); easing.type: Easing.OutCubic } }

                    readonly property real cyanTop: Math.min(whiteY, lagY) - 5
                    readonly property real cyanBot: Math.max(whiteY + pane.rowH, lagY + pane.rowH)

                    Rectangle {
                        x: 0
                        y: Math.round(selectionTrack.cyanTop)
                        width: parent.width
                        height: Math.max(pane.rowH, Math.round(selectionTrack.cyanBot - selectionTrack.cyanTop))
                        radius: 3
                        color: pane.cyanTrail
                        opacity: pane.paneFocused ? 0.96 : 0.25
                    }

                    Rectangle {
                        x: 0
                        y: Math.round(selectionTrack.whiteY)
                        width: parent.width
                        height: pane.rowH
                        radius: 3
                        color: pane.paneFocused ? "#FFFFFF" : "#34FFFFFF"
                    }
                }

                ListView {
                    id: fileList
                    anchors.fill: parent
                    anchors.leftMargin: 24
                    anchors.rightMargin: 12
                    model: pane.isGrid ? null : pane.dirModel
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    cacheBuffer: 420
                    maximumFlickVelocity: 4200
                    flickDeceleration: 3600
                    z: 4

                    delegate: Item {
                        id: rowItem
                        required property int index
                        required property string name
                        required property string path
                        required property string typeLabel
                        required property string category
                        required property string sizeText
                        required property string modifiedText
                        required property bool isDir
                        required property bool isHidden
                        required property bool isSelected
                        required property string encodedPath

                        readonly property bool isCurrent: pane.dirModel && pane.dirModel.currentIndex === index
                        readonly property bool invertedInk: isCurrent && pane.paneFocused

                        width: fileList.width
                        height: pane.rowH

                        Rectangle {
                            anchors.fill: parent
                            anchors.topMargin: 2
                            anchors.bottomMargin: 2
                            visible: !rowItem.isCurrent && (rowMouse.containsMouse || rowItem.isSelected)
                            color: rowItem.isSelected
                                ? Qt.rgba(pane.accentPop.r, pane.accentPop.g, pane.accentPop.b, 0.34)
                                : Qt.rgba(1, 1, 1, 0.08)
                            border.width: rowItem.isSelected ? 1 : 0
                            border.color: pane.cyanTrail
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 0

                            // Name Column
                            Item {
                                readonly property int fixedSum: colHeader.compactCols ? 78 : (84 + 126 + 80)
                                width: Math.max(120, parent.width - fixedSum)
                                height: parent.height

                                Row {
                                    anchors.fill: parent
                                    anchors.rightMargin: 8
                                    spacing: 7

                                    // Crisp Native Windows Icon (Async Cached)
                                    Image {
                                        width: 20
                                        height: 20
                                        anchors.verticalCenter: parent.verticalCenter
                                        source: "image://thumb/icon/" + rowItem.encodedPath
                                        asynchronous: true
                                        cache: true
                                        fillMode: Image.PreserveAspectFit
                                        opacity: rowItem.isHidden ? 0.6 : 1.0
                                    }

                                    // Crisp Category Tag
                                    Rectangle {
                                        width: 34
                                        height: 18
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: rowItem.invertedInk ? "#12040C" : pane.badgeColorFor(rowItem.category)
                                        opacity: rowItem.isHidden ? 0.65 : 1.0

                                        Text {
                                            anchors.centerIn: parent
                                            text: pane.shortTagFor(rowItem.isDir, rowItem.category)
                                            font.family: Dat.Colors.fontDisplay
                                            font.pixelSize: 8
                                            font.weight: Font.Black
                                            color: rowItem.invertedInk ? pane.cyanTrail : "#FFFFFF"
                                        }
                                    }

                                    // Filename
                                    Text {
                                        width: Math.max(40, parent.width - (rowItem.isSelected ? 106 : 70))
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        text: rowItem.name
                                        opacity: rowItem.isHidden ? 0.65 : 1.0
                                        font.family: Dat.Colors.fontDialogue
                                        font.pixelSize: 14
                                        font.weight: rowItem.isCurrent ? Font.Black : (rowItem.isDir ? Font.Bold : Font.Medium)
                                        color: rowItem.invertedInk
                                            ? "#11040B"
                                            : (rowItem.isDir ? "#FFFFFF" : pane.creamInk)
                                        renderType: Text.NativeRendering
                                    }

                                    // Skewed SEL Tag
                                    Rectangle {
                                        visible: rowItem.isSelected
                                        width: 30
                                        height: 17
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: rowItem.invertedInk ? pane.accentPop : pane.cyanTrail
                                        Text {
                                            anchors.centerIn: parent
                                            text: "SEL"
                                            font.family: Dat.Colors.fontDisplay
                                            font.pixelSize: 8
                                            font.weight: Font.Black
                                            color: rowItem.invertedInk ? "#FFFFFF" : "#12040C"
                                        }
                                    }
                                }
                            }

                            // Type Column
                            Text {
                                visible: !colHeader.compactCols
                                width: 84
                                height: parent.height
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                                text: rowItem.typeLabel
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: rowItem.invertedInk ? "#5E163B" : Qt.rgba(1, 1, 1, 0.56)
                                renderType: Text.NativeRendering
                            }

                            // Modified Column
                            Text {
                                visible: !colHeader.compactCols
                                width: 126
                                height: parent.height
                                verticalAlignment: Text.AlignVCenter
                                text: rowItem.modifiedText
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                color: rowItem.invertedInk ? "#3B1328" : Qt.rgba(1, 1, 1, 0.62)
                                renderType: Text.NativeRendering
                            }

                            // Size Column
                            Text {
                                width: colHeader.compactCols ? 78 : 80
                                height: parent.height
                                verticalAlignment: Text.AlignVCenter
                                horizontalAlignment: Text.AlignRight
                                text: rowItem.sizeText
                                font.family: Dat.Colors.fontDisplay
                                font.pixelSize: 11
                                font.weight: Font.Black
                                color: rowItem.invertedInk
                                    ? "#11040B"
                                    : (rowItem.isDir ? pane.cyanTrail : "#FCF0F4")
                                renderType: Text.NativeRendering
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            property real pressX: 0
                            property real pressY: 0
                            property bool draggingOut: false

                            onPressed: function(mouse) {
                                pressX = mouse.x;
                                pressY = mouse.y;
                                draggingOut = false;
                            }

                            onPositionChanged: function(mouse) {
                                if ((mouse.buttons & Qt.LeftButton) && !draggingOut && pane.dirModel) {
                                    const dx = mouse.x - pressX;
                                    const dy = mouse.y - pressY;
                                    if (dx * dx + dy * dy > 64) {
                                        draggingOut = true;
                                        let paths = pane.dirModel.selectedPaths();
                                        if (!paths || paths.length === 0 || paths.indexOf(rowItem.path) < 0) {
                                            paths = [rowItem.path];
                                        }
                                        WinShell.startNativeDrag(pane, paths);
                                    }
                                }
                            }

                            onClicked: function(mouse) {
                                if (draggingOut) return;
                                pane.requestFocusPane(pane.paneIndex);
                                if (!pane.dirModel) return;

                                if (mouse.button === Qt.MiddleButton && rowItem.isDir) {
                                    Sfx.play("confirm_1");
                                    pane.requestOpenNewTab(rowItem.path);
                                    return;
                                }
                                if (mouse.button === Qt.RightButton) {
                                    pane.dirModel.currentIndex = rowItem.index;
                                    if (mouse.modifiers & Qt.ShiftModifier) {
                                        pane.requestNativeMenu(rowItem.index);
                                    } else {
                                        pane.requestSummonMenu(rowItem.index);
                                    }
                                    return;
                                }
                                if (mouse.modifiers & Qt.ControlModifier) {
                                    pane.dirModel.currentIndex = rowItem.index;
                                    pane.dirModel.toggleSelect(rowItem.index);
                                    Sfx.play("toggle");
                                } else if (mouse.modifiers & Qt.ShiftModifier) {
                                    pane.dirModel.currentIndex = rowItem.index;
                                    pane.dirModel.selectRangeTo(rowItem.index);
                                    Sfx.play("toggle");
                                } else {
                                    if (pane.dirModel.currentIndex !== rowItem.index) {
                                        pane.dirModel.currentIndex = rowItem.index;
                                        Sfx.play("cursor_menu");
                                    }
                                    pane.dirModel.clearSelection();
                                }
                            }

                            onDoubleClicked: function(mouse) {
                                if (mouse.button !== Qt.LeftButton || !pane.dirModel) return;
                                Sfx.play(rowItem.isDir ? "confirm_1" : "confirm_2");
                                pane.dirModel.openIndex(rowItem.index);
                            }
                        }
                    }
                }
            }

            // ── MODE B: GRID / THUMBNAIL VIEW (Native Async Thumbnails + P3R Polarity Cards!) ──
            GridView {
                id: gridView
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 10
                anchors.topMargin: 8
                visible: pane.isGrid
                model: pane.isGrid ? pane.dirModel : null
                cellWidth: Math.floor(width / pane.gridColumns)
                cellHeight: 168
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                cacheBuffer: 420
                maximumFlickVelocity: 4200
                flickDeceleration: 3600
                z: 4

                delegate: Item {
                    id: tileItem
                    required property int index
                    required property string name
                    required property string path
                    required property string typeLabel
                    required property string category
                    required property string sizeText
                    required property bool isDir
                    required property bool isHidden
                    required property bool isSelected
                    required property string encodedPath

                    readonly property bool isCurrent: pane.dirModel && pane.dirModel.currentIndex === index
                    readonly property bool invertedInk: isCurrent && pane.paneFocused

                    width: gridView.cellWidth
                    height: gridView.cellHeight

                    // Hard solid offset shadow slab on active tile
                    Rectangle {
                        visible: tileItem.invertedInk
                        x: 11
                        y: 11
                        width: parent.width - 14
                        height: parent.height - 14
                        color: pane.accentPop
                    }

                    Rectangle {
                        x: 6
                        y: 6
                        width: parent.width - 14
                        height: parent.height - 14
                        color: tileItem.invertedInk
                            ? "#FFFFFF"
                            : (tileItem.isSelected
                                ? Qt.rgba(pane.accentPop.r, pane.accentPop.g, pane.accentPop.b, 0.34)
                                : (tileMouse.containsMouse ? "#38FFFFFF" : "#B814040F"))
                        border.width: tileItem.isSelected ? 1.5 : 1
                        border.color: tileItem.invertedInk
                            ? "#FFFFFF"
                            : (tileItem.isSelected ? pane.cyanTrail : Qt.rgba(1, 1, 1, 0.14))

                        // Electric-cyan top lip on active card
                        Rectangle {
                            visible: tileItem.invertedInk
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 4
                            color: pane.cyanTrail
                        }

                        // Thumbnail Well
                        Rectangle {
                            id: thumbBox
                            anchors.top: parent.top
                            anchors.topMargin: tileItem.invertedInk ? 8 : 6
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            height: 98
                            color: tileItem.invertedInk ? "#180614" : "#80090208"
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: 4
                                source: "image://thumb/grid/" + tileItem.encodedPath
                                asynchronous: true
                                cache: true
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                opacity: tileItem.isHidden ? 0.6 : 1.0
                            }

                            // Corner Type Badge
                            Rectangle {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                width: 32
                                height: 16
                                color: pane.badgeColorFor(tileItem.category)
                                Text {
                                    anchors.centerIn: parent
                                    text: pane.shortTagFor(tileItem.isDir, tileItem.category)
                                    font.family: Dat.Colors.fontDisplay
                                    font.pixelSize: 8
                                    font.weight: Font.Black
                                    color: "#FFFFFF"
                                }
                            }

                            // Selected Tag
                            Rectangle {
                                visible: tileItem.isSelected
                                anchors.right: parent.right
                                anchors.top: parent.top
                                width: 30
                                height: 16
                                color: pane.cyanTrail
                                Text {
                                    anchors.centerIn: parent
                                    text: "SEL"
                                    font.family: Dat.Colors.fontDisplay
                                    font.pixelSize: 8
                                    font.weight: Font.Black
                                    color: "#12040C"
                                }
                            }
                        }

                        // Filename & Size
                        Column {
                            anchors.top: thumbBox.bottom
                            anchors.topMargin: 5
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            spacing: 1

                            Text {
                                width: parent.width
                                maximumLineCount: 1
                                elide: Text.ElideRight
                                text: tileItem.name
                                font.family: Dat.Colors.fontDialogue
                                font.pixelSize: 12
                                font.weight: tileItem.isCurrent ? Font.Black : Font.Bold
                                color: tileItem.invertedInk ? "#11040B" : (tileItem.isDir ? "#FFFFFF" : pane.creamInk)
                                renderType: Text.NativeRendering
                            }

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: tileItem.sizeText
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: tileItem.invertedInk ? "#691942" : Qt.rgba(1, 1, 1, 0.56)
                            }
                        }
                    }

                    MouseArea {
                        id: tileMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        property real pressX: 0
                        property real pressY: 0
                        property bool draggingOut: false

                        onPressed: function(mouse) {
                            pressX = mouse.x;
                            pressY = mouse.y;
                            draggingOut = false;
                        }

                        onPositionChanged: function(mouse) {
                            if ((mouse.buttons & Qt.LeftButton) && !draggingOut && pane.dirModel) {
                                const dx = mouse.x - pressX;
                                const dy = mouse.y - pressY;
                                if (dx * dx + dy * dy > 64) {
                                    draggingOut = true;
                                    let paths = pane.dirModel.selectedPaths();
                                    if (!paths || paths.length === 0 || paths.indexOf(tileItem.path) < 0) {
                                        paths = [tileItem.path];
                                    }
                                    WinShell.startNativeDrag(pane, paths);
                                }
                            }
                        }

                        onClicked: function(mouse) {
                            if (draggingOut) return;
                            pane.requestFocusPane(pane.paneIndex);
                            if (!pane.dirModel) return;

                            if (mouse.button === Qt.MiddleButton && tileItem.isDir) {
                                Sfx.play("confirm_1");
                                pane.requestOpenNewTab(tileItem.path);
                                return;
                            }
                            if (mouse.button === Qt.RightButton) {
                                pane.dirModel.currentIndex = tileItem.index;
                                if (mouse.modifiers & Qt.ShiftModifier) {
                                    pane.requestNativeMenu(tileItem.index);
                                } else {
                                    pane.requestSummonMenu(tileItem.index);
                                }
                                return;
                            }
                            if (mouse.modifiers & Qt.ControlModifier) {
                                pane.dirModel.currentIndex = tileItem.index;
                                pane.dirModel.toggleSelect(tileItem.index);
                                Sfx.play("toggle");
                            } else if (mouse.modifiers & Qt.ShiftModifier) {
                                pane.dirModel.currentIndex = tileItem.index;
                                pane.dirModel.selectRangeTo(tileItem.index);
                                Sfx.play("toggle");
                            } else {
                                if (pane.dirModel.currentIndex !== tileItem.index) {
                                    pane.dirModel.currentIndex = tileItem.index;
                                    Sfx.play("cursor_menu");
                                }
                                pane.dirModel.clearSelection();
                            }
                        }

                        onDoubleClicked: function(mouse) {
                            if (mouse.button !== Qt.LeftButton || !pane.dirModel) return;
                            Sfx.play(tileItem.isDir ? "confirm_1" : "confirm_2");
                            pane.dirModel.openIndex(tileItem.index);
                        }
                    }
                }
            }

            // Empty Folder / Zero Filter Matches State
            Column {
                anchors.centerIn: parent
                spacing: 8
                visible: pane.dirModel && !pane.dirModel.loading && pane.dirModel.visibleCount === 0
                z: 5

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: pane.dirModel && pane.dirModel.lastError !== ""
                        ? "ACCESS RESTRICTED"
                        : (pane.dirModel && pane.dirModel.filterText !== "" ? "NO MATCHING FILES" : "EMPTY DIRECTORY")
                    font.family: Dat.Colors.fontDisplay
                    font.pixelSize: 20
                    font.weight: Font.Black
                    font.letterSpacing: 2
                    color: "#FFFFFF"
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: pane.dirModel && pane.dirModel.lastError !== ""
                        ? pane.dirModel.lastError
                        : (pane.dirModel && pane.dirModel.filterText !== ""
                            ? "Press ESC to clear the live filter."
                            : "Press Ctrl+Shift+N to create a new folder, or Q to step back.")
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 13
                    font.italic: true
                    color: pane.creamInk
                }
            }

            // Native OS + Cross-Pane Drag-and-Drop Receiver!
            DropArea {
                anchors.fill: parent
                z: 15
                onEntered: function(drag) {
                    if (drag.hasUrls && pane.dirModel && !pane.dirModel.isHome) {
                        drag.accept(Qt.CopyAction | Qt.MoveAction);
                        pane.dropHovering = true;
                    } else {
                        drag.accepted = false;
                    }
                }
                onExited: pane.dropHovering = false
                onDropped: function(drop) {
                    pane.dropHovering = false;
                    if (!drop.hasUrls || !pane.dirModel || pane.dirModel.isHome) return;
                    const localPaths = WinShell.urlsToLocalPaths(drop.urls);
                    if (!localPaths || localPaths.length === 0) return;

                    const dest = pane.dirModel.path;
                    const sameVol = WinShell.sameDrive(localPaths[0], dest);
                    // Ctrl forces Copy, Shift forces Move, default = Move on same drive / Copy across drives
                    const forceCopy = (drop.modifiers & Qt.ControlModifier) !== 0;
                    const forceMove = (drop.modifiers & Qt.ShiftModifier) !== 0;
                    const doMove = forceMove || (sameVol && !forceCopy);

                    if (doMove) FileOps.moveFiles(localPaths, dest);
                    else FileOps.copyFiles(localPaths, dest);
                    Sfx.play("confirm_2");
                    drop.acceptProposedAction();
                }
            }

            // Glowing Electric-Cyan Drop Target Overlay
            Rectangle {
                anchors.fill: parent
                visible: pane.dropHovering
                color: Qt.rgba(0, 0.94, 1.0, 0.14)
                border.width: 3
                border.color: pane.cyanTrail
                z: 16

                Rectangle {
                    anchors.centerIn: parent
                    width: dropLbl.implicitWidth + 32
                    height: 36
                    color: "#F012040C"
                    border.width: 2
                    border.color: pane.cyanTrail
                    Text {
                        id: dropLbl
                        anchors.centerIn: parent
                        text: "DROP INTO " + (pane.dirModel ? pane.dirModel.folderName.toUpperCase() : "FOLDER")
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 13
                        font.weight: Font.Black
                        color: "#FFFFFF"
                    }
                }
            }
        }
    }
}

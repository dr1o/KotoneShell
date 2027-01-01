import QtQuick
import KotoneExplorer 1.0
import "../data" as Dat
import "../widgets" as Wid

// Self-Contained Tab Workspace Supporting Adaptive 1..4 Panes
// - 1 Pane + This PC: S.E.E.S. Title Screen with 60 FPS Blank Window Kotone
// - 1 Pane + Folder:  Left Floaty Main Pause Kotone + Center FilePane + Right Brightness Tilted PreviewPanel
// - 2..4 Panes Split: Kotone & Docked Preview smoothly tuck away so Split Panes get 100% width;
//   pressing P or Space pops the Brightness Tilted Preview cleanly over the INACTIVE pane!
Item {
    id: ws

    property bool isCurrentTab: true
    property string initialPath: ""
    property int paneCount: 1 // 1..4
    property int activePaneIdx: 0
    property bool previewDocked: true
    property bool splitPreviewOpen: false
    property string statusToast: ""

    signal tabTitleChanged(string newTitle)
    signal requestNewTab(string path)
    signal requestFocusRoot()
    signal requestSummonMenu(int itemIdx)
    signal requestNativeMenu(int itemIdx)

    readonly property var models: [model0, model1, model2, model3]
    readonly property var paneItems: [pane0, pane1, pane2, pane3]
    readonly property var activeModel: models[Math.max(0, Math.min(paneCount - 1, activePaneIdx))]
    readonly property var activePane: paneItems[Math.max(0, Math.min(paneCount - 1, activePaneIdx))]
    readonly property bool isFullHome: (paneCount === 1 && model0.isHome)
    readonly property string computedTitle: {
        if (paneCount > 1) {
            return (activeModel.isHome ? "This PC" : activeModel.folderName) + " [" + paneCount + "P]";
        }
        return model0.isHome ? "This PC" : model0.folderName;
    }

    onComputedTitleChanged: tabTitleChanged(computedTitle)

    function syncPreview() {
        if (!isCurrentTab) return;
        if (!activeModel || activeModel.isHome || activeModel.currentIndex < 0) {
            Preview.clear();
            return;
        }
        const item = activeModel.itemAt(activeModel.currentIndex);
        if (item && item.path) {
            Preview.inspectPath(item.path);
        } else {
            Preview.clear();
        }
    }

    onIsCurrentTabChanged: if (isCurrentTab) syncPreview()
    onActivePaneIdxChanged: syncPreview()
    onPaneCountChanged: {
        if (activePaneIdx >= paneCount) activePaneIdx = paneCount - 1;
        if (paneCount === 1) splitPreviewOpen = false;
        syncPreview();
    }

    function toggleDualSplit() {
        if (paneCount === 1) {
            // Seed Pane 2 with Pane 1's current path (or C:\ if at Home)
            const seed = model0.isHome ? "C:\\" : model0.path;
            if (model0.isHome) model0.navigateTo("C:\\", true, false);
            model1.navigateTo(seed, true, false);
            paneCount = 2;
            activePaneIdx = 1;
        } else {
            paneCount = 1;
            activePaneIdx = 0;
        }
        Sfx.play("toggle");
    }

    function addSplitPane() {
        if (paneCount >= 4) {
            Sfx.play("error");
            return false;
        }
        if (paneCount === 1 && model0.isHome) {
            model0.navigateTo("C:\\", true, false);
        }
        const nextIdx = paneCount;
        const seed = activeModel.isHome ? "C:\\" : activeModel.path;
        models[nextIdx].navigateTo(seed, true, false);
        paneCount = nextIdx + 1;
        activePaneIdx = nextIdx;
        Sfx.play("confirm_1");
        return true;
    }

    function closeSplitPane(idx) {
        if (paneCount <= 1) return false;
        // Shift trailing pane paths left so closing Pane 1/2/3 feels natural
        for (let i = idx; i < paneCount - 1; ++i) {
            models[i].navigateTo(models[i + 1].path, true, false);
            models[i].viewMode = models[i + 1].viewMode;
        }
        paneCount -= 1;
        activePaneIdx = Math.min(activePaneIdx, paneCount - 1);
        Sfx.play("cancel");
        return true;
    }

    function cyclePane(delta) {
        if (paneCount <= 1) return;
        activePaneIdx = (activePaneIdx + delta + paneCount) % paneCount;
        Sfx.play("cursor_menu");
    }

    function focusPane(idx) {
        if (idx >= 0 && idx < paneCount) {
            activePaneIdx = idx;
        }
        requestFocusRoot();
    }

    function togglePreview() {
        if (paneCount > 1) {
            splitPreviewOpen = !splitPreviewOpen;
        } else {
            previewDocked = !previewDocked;
        }
        Sfx.play("toggle");
        syncPreview();
    }

    function beginPathEdit() {
        if (isFullHome) {
            model0.navigateTo("C:\\", true, false);
        }
        pathRibbon.beginPathEdit();
    }

    function handleHomeKey(event) {
        return homeView.handleKey(event);
    }

    function activateHomeSelection() {
        return homeView.activateSelection();
    }

    function reloadKotoneManifest() {
        campKotone.reloadManifest();
    }

    function otherPanePath() {
        if (paneCount <= 1) return "";
        const otherIdx = (activePaneIdx + 1) % paneCount;
        const m = models[otherIdx];
        return (m && !m.isHome) ? m.path : "";
    }

    function refreshIfAffected(affectedDirs) {
        if (!affectedDirs || affectedDirs.length === 0) return;
        for (let i = 0; i < paneCount; ++i) {
            const m = models[i];
            if (!m || m.isHome) continue;
            const curLow = m.path.toLowerCase();
            for (let j = 0; j < affectedDirs.length; ++j) {
                if (affectedDirs[j].toLowerCase() === curLow) {
                    m.refresh();
                    break;
                }
            }
        }
    }

    Component.onCompleted: {
        if (initialPath && initialPath !== "") {
            model0.navigateTo(initialPath, true, false);
        }
        tabTitleChanged(computedTitle);
    }

    // 4 Reusable Live Native Directory Models per Tab (Lazy — idle models cost 0 CPU & 0 threads!)
    FastDirModel {
        id: model0
        onNavTransitioned: function(dir, depth) {
            if (ws.activePaneIdx === 0 && !ws.isFullHome) backdrop.triggerDepthWipe(dir);
        }
        onIsHomeChanged: {
            if (!isHome && ws.paneCount === 1) campKotone.playSequence("camp_main_start", "camp_main_loop");
            ws.syncPreview();
        }
        onCurrentIndexChanged: if (ws.activePaneIdx === 0) ws.syncPreview()
        onPathChanged: if (ws.activePaneIdx === 0) ws.syncPreview()
    }
    FastDirModel {
        id: model1
        onNavTransitioned: function(dir, depth) {
            if (ws.activePaneIdx === 1) backdrop.triggerDepthWipe(dir);
        }
        onCurrentIndexChanged: if (ws.activePaneIdx === 1) ws.syncPreview()
        onPathChanged: if (ws.activePaneIdx === 1) ws.syncPreview()
    }
    FastDirModel {
        id: model2
        onNavTransitioned: function(dir, depth) {
            if (ws.activePaneIdx === 2) backdrop.triggerDepthWipe(dir);
        }
        onCurrentIndexChanged: if (ws.activePaneIdx === 2) ws.syncPreview()
        onPathChanged: if (ws.activePaneIdx === 2) ws.syncPreview()
    }
    FastDirModel {
        id: model3
        onNavTransitioned: function(dir, depth) {
            if (ws.activePaneIdx === 3) backdrop.triggerDepthWipe(dir);
        }
        onCurrentIndexChanged: if (ws.activePaneIdx === 3) ws.syncPreview()
        onPathChanged: if (ws.activePaneIdx === 3) ws.syncPreview()
    }

    // =========================================================================
    // STATE 0: S.E.E.S. TITLE SCREEN "THIS PC" (Single Pane at Home)
    // =========================================================================
    HomeThisPcView {
        id: homeView
        anchors.fill: parent
        active: ws.isCurrentTab && ws.isFullHome
        visible: ws.isFullHome
        onOpenPath: function(targetPath) {
            model0.navigateTo(targetPath, true, false);
            ws.requestFocusRoot();
        }
    }

    // =========================================================================
    // STATE 1: ACTIVE FOLDER BROWSER (Single OR Adaptive 2..4 Pane Split!)
    // =========================================================================
    Item {
        id: browserStage
        anchors.fill: parent
        visible: !ws.isFullHome

        // Depth-Shifting FeMC Backdrop
        ExplorerBackdrop {
            id: backdrop
            anchors.fill: parent
            folderDepth: ws.activeModel ? Math.max(1, ws.activeModel.folderDepth) : 1
            leftWatermark: ws.activeModel ? ws.activeModel.driveLetter : "FILES"
        }

        // TOP: Master Tutorial Q / E Breadcrumb Ribbon (Tracks Active Pane!)
        PathRibbon {
            id: pathRibbon
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            breadcrumbs: ws.activeModel ? ws.activeModel.breadcrumbs : []
            activeIndex: ws.activeModel ? ws.activeModel.activeCrumbIndex : 0
            currentPath: ws.activeModel ? ws.activeModel.path : ""
            showHidden: ws.activeModel ? ws.activeModel.showHidden : false
            loadTimeMs: ws.activeModel ? ws.activeModel.loadTimeMs : 0
            visibleCount: ws.activeModel ? ws.activeModel.visibleCount : 0
            z: 12

            onStepBreadcrumb: function(delta) {
                if (ws.activeModel && ws.activeModel.stepBreadcrumb(delta)) {
                    Sfx.play("cursor_shop");
                } else {
                    Sfx.play("error");
                }
                ws.requestFocusRoot();
            }

            onNavigatePath: function(targetPath) {
                Sfx.play("confirm_1");
                if (ws.activeModel) ws.activeModel.navigateTo(targetPath, true, false);
                ws.requestFocusRoot();
            }

            onToggleHiddenRequested: {
                if (ws.activeModel) ws.activeModel.showHidden = !ws.activeModel.showHidden;
                Sfx.play("toggle");
                ws.requestFocusRoot();
            }

            onRefreshRequested: {
                if (ws.activeModel) ws.activeModel.refresh();
                Sfx.play("toggle");
                ws.requestFocusRoot();
            }

            onOpenTerminalRequested: {
                Sfx.play("confirm_2");
                Explorer.openInTerminal(ws.activeModel ? ws.activeModel.path : "");
                ws.requestFocusRoot();
            }

            onEditCancelled: ws.requestFocusRoot()
        }

        // LEFT STAGE: 60 FPS Main Pause Kotone + 1px Wallet/Drive Box (Visible in Single Pane, tucks cleanly in Split!)
        Item {
            id: leftStage
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: ws.paneCount === 1
                ? Math.max(240, Math.min(340, Math.round(parent.width * 0.235)))
                : 0
            visible: ws.paneCount === 1
            z: 2

            KotoneLoopPlayer {
                id: campKotone
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.leftMargin: 2
                anchors.right: parent.right
                anchors.rightMargin: -28
                fillMode: KotoneLoopPlayer.AlignTopFit
                playing: ws.isCurrentTab && !ws.isFullHome && ws.paneCount === 1 && ws.visible
            }

            // Crisp 1px White Top-Left Wallet / Drive Status Box
            Rectangle {
                x: 20
                y: 72
                width: Math.min(198, Math.max(156, parent.width - 32))
                height: 60
                color: "#FFFFFF"
                border.width: 1.5
                border.color: "#12040C"
                z: 5

                Column {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    anchors.topMargin: 7
                    spacing: 2

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: ws.activeModel && ws.activeModel.selectedCount > 0
                            ? (ws.activeModel.selectedCount + " items")
                            : (ws.activeModel && ws.activeModel.driveFreeText !== "" ? ws.activeModel.driveFreeText : "FILES")
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 21
                        font.weight: Font.Black
                        color: "#11040B"
                        renderType: Text.NativeRendering
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: ws.activeModel && ws.activeModel.selectedCount > 0
                            ? (ws.activeModel.selectedTotalBytes > 0 ? (Explorer.formatSize(ws.activeModel.selectedTotalBytes) + " selected") : "current selection")
                            : ("free on " + (ws.activeModel ? ws.activeModel.driveLetter : "") + " of " + (ws.activeModel ? ws.activeModel.driveTotalText : ""))
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 11
                        font.italic: true
                        font.weight: Font.Bold
                        color: "#2D1221"
                        renderType: Text.NativeRendering
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 4
                    color: "#EADBE3"
                    Rectangle {
                        width: Math.round(parent.width * (ws.activeModel ? ws.activeModel.driveUsedRatio : 0))
                        height: parent.height
                        color: (ws.activeModel && ws.activeModel.driveUsedRatio >= 0.88) ? "#FF3358" : Dat.Colors.brightPink
                    }
                }
            }

            // Bottom-Left Quick Jump Rail
            Row {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 14
                spacing: 5
                z: 6

                Rectangle {
                    width: 60
                    height: 24
                    color: homeChipMa.containsMouse ? "#FFFFFF" : "#DE12040D"
                    border.width: 1
                    border.color: Dat.Colors.accentPop
                    Text {
                        anchors.centerIn: parent
                        text: "THIS PC"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 9
                        font.weight: Font.Black
                        color: homeChipMa.containsMouse ? "#12040D" : "#FFFFFF"
                    }
                    MouseArea {
                        id: homeChipMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            Sfx.play("cancel");
                            model0.goHome();
                            ws.requestFocusRoot();
                        }
                    }
                }

                Repeater {
                    model: Math.min(3, Explorer.quickPins.length)
                    delegate: Rectangle {
                        required property int index
                        readonly property var pin: Explorer.quickPins[index]
                        width: Math.max(46, qLbl.implicitWidth + 12)
                        height: 24
                        color: qMa.containsMouse ? "#FFFFFF" : "#CC12040D"
                        border.width: 1
                        border.color: Qt.rgba(1, 1, 1, 0.22)
                        Text {
                            id: qLbl
                            anchors.centerIn: parent
                            text: pin.tag || pin.label
                            font.family: Dat.Colors.fontDisplay
                            font.pixelSize: 9
                            font.weight: Font.Black
                            color: qMa.containsMouse ? "#12040D" : "#FCE9A8"
                        }
                        MouseArea {
                            id: qMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                Sfx.play("confirm_1");
                                ws.activeModel.navigateTo(pin.path, true, false);
                                ws.requestFocusRoot();
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // ADAPTIVE CONTENT GRID (1, 2, 3, or 4 Panes + Docked/Floating Preview)
        // =====================================================================
        Item {
            id: contentArea
            anchors.top: pathRibbon.bottom
            anchors.topMargin: 8
            anchors.left: ws.paneCount === 1 ? leftStage.right : parent.left
            anchors.leftMargin: ws.paneCount === 1 ? 6 : 16
            anchors.right: (ws.paneCount === 1 && ws.previewDocked) ? dockedPreview.left : parent.right
            anchors.rightMargin: (ws.paneCount === 1 && ws.previewDocked) ? 10 : 18
            anchors.bottom: footerBar.top
            anchors.bottomMargin: 8
            z: 5

            readonly property int gap: 8
            readonly property real halfW: (width - gap) * 0.5
            readonly property real halfH: (height - gap) * 0.5

            // Pane 0
            FilePane {
                id: pane0
                dirModel: model0
                paneIndex: 0
                paneFocused: ws.activePaneIdx === 0
                showMiniHeader: ws.paneCount > 1
                canClosePane: ws.paneCount > 1
                x: 0
                y: 0
                width: ws.paneCount === 1 ? contentArea.width : contentArea.halfW
                height: (ws.paneCount === 4) ? contentArea.halfH : contentArea.height
                onRequestFocusPane: function(idx) { ws.focusPane(idx); }
                onRequestClosePane: function(idx) { ws.closeSplitPane(idx); }
                onRequestOpenNewTab: function(p) { ws.requestNewTab(p); }
                onRequestSummonMenu: function(i) { ws.requestSummonMenu(i); }
                onRequestNativeMenu: function(i) { ws.requestNativeMenu(i); }
            }

            // Pane 1
            FilePane {
                id: pane1
                dirModel: model1
                paneIndex: 1
                paneFocused: ws.activePaneIdx === 1
                showMiniHeader: ws.paneCount > 1
                canClosePane: ws.paneCount > 1
                visible: ws.paneCount >= 2
                x: contentArea.halfW + contentArea.gap
                y: 0
                width: contentArea.halfW
                height: (ws.paneCount >= 3) ? contentArea.halfH : contentArea.height
                onRequestFocusPane: function(idx) { ws.focusPane(idx); }
                onRequestClosePane: function(idx) { ws.closeSplitPane(idx); }
                onRequestOpenNewTab: function(p) { ws.requestNewTab(p); }
                onRequestSummonMenu: function(i) { ws.requestSummonMenu(i); }
                onRequestNativeMenu: function(i) { ws.requestNativeMenu(i); }
            }

            // Pane 2
            FilePane {
                id: pane2
                dirModel: model2
                paneIndex: 2
                paneFocused: ws.activePaneIdx === 2
                showMiniHeader: ws.paneCount > 1
                canClosePane: ws.paneCount > 1
                visible: ws.paneCount >= 3
                x: (ws.paneCount === 3) ? (contentArea.halfW + contentArea.gap) : 0
                y: contentArea.halfH + contentArea.gap
                width: contentArea.halfW
                height: contentArea.halfH
                onRequestFocusPane: function(idx) { ws.focusPane(idx); }
                onRequestClosePane: function(idx) { ws.closeSplitPane(idx); }
                onRequestOpenNewTab: function(p) { ws.requestNewTab(p); }
                onRequestSummonMenu: function(i) { ws.requestSummonMenu(i); }
                onRequestNativeMenu: function(i) { ws.requestNativeMenu(i); }
            }

            // Pane 3
            FilePane {
                id: pane3
                dirModel: model3
                paneIndex: 3
                paneFocused: ws.activePaneIdx === 3
                showMiniHeader: ws.paneCount > 1
                canClosePane: ws.paneCount > 1
                visible: ws.paneCount >= 4
                x: contentArea.halfW + contentArea.gap
                y: contentArea.halfH + contentArea.gap
                width: contentArea.halfW
                height: contentArea.halfH
                onRequestFocusPane: function(idx) { ws.focusPane(idx); }
                onRequestClosePane: function(idx) { ws.closeSplitPane(idx); }
                onRequestOpenNewTab: function(p) { ws.requestNewTab(p); }
                onRequestSummonMenu: function(i) { ws.requestSummonMenu(i); }
                onRequestNativeMenu: function(i) { ws.requestNativeMenu(i); }
            }

            // Split-Mode Floating Brightness Preview (Pops cleanly over the INACTIVE side!)
            PreviewPanel {
                id: splitFloatingPreview
                visible: ws.paneCount > 1 && ws.splitPreviewOpen
                floatingMode: true
                readonly property bool placeOnLeft: (ws.activePaneIdx === 1 || ws.activePaneIdx === 3 || (ws.paneCount === 3 && ws.activePaneIdx === 2))
                x: placeOnLeft ? 0 : (contentArea.halfW + contentArea.gap)
                y: 0
                width: contentArea.halfW
                height: contentArea.height
                z: 20

                onCloseRequested: {
                    ws.splitPreviewOpen = false;
                    Sfx.play("cancel");
                    ws.requestFocusRoot();
                }
                onOpenTarget: function(p) {
                    if (Explorer.pathExists(p)) {
                        Sfx.play("confirm_2");
                        Explorer.openExternal(p);
                    }
                }
            }
        }

        // DOCKED RIGHT PREVIEW PANEL (Single Pane Default — Brightness Settings Aesthetic!)
        PreviewPanel {
            id: dockedPreview
            visible: ws.paneCount === 1 && ws.previewDocked
            floatingMode: false
            anchors.top: pathRibbon.bottom
            anchors.topMargin: 8
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.bottom: footerBar.top
            anchors.bottomMargin: 8
            width: Math.max(270, Math.min(360, Math.round(parent.width * 0.265)))
            z: 6

            onOpenTarget: function(p) {
                if (ws.activeModel && ws.activeModel.currentIndex >= 0) {
                    const it = ws.activeModel.itemAt(ws.activeModel.currentIndex);
                    Sfx.play(it && it.isDir ? "confirm_1" : "confirm_2");
                    ws.activeModel.openIndex(ws.activeModel.currentIndex);
                    ws.requestFocusRoot();
                }
            }
        }

        // BOTTOM P3R GUIDE FOOTER
        Item {
            id: footerBar
            anchors.left: ws.paneCount === 1 ? leftStage.right : parent.left
            anchors.leftMargin: ws.paneCount === 1 ? 6 : 16
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            height: 50
            z: 8

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 6
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                text: ws.statusToast !== ""
                    ? ("◆ " + ws.statusToast)
                    : ((ws.activeModel ? ws.activeModel.folderCount : 0) + " folders  ·  "
                       + (ws.activeModel ? ws.activeModel.fileCount : 0) + " files"
                       + (ws.activeModel && ws.activeModel.selectedSummary !== "" ? ("  ·  " + ws.activeModel.selectedSummary) : ""))
                font.family: Dat.Colors.fontUI
                font.pixelSize: 12
                font.weight: Font.Black
                color: ws.statusToast !== "" ? Dat.Colors.accentPop : "#FFFFFF"
            }

            Column {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                spacing: 4

                Row {
                    anchors.right: parent.right
                    spacing: 10
                    Text {
                        text: "Guide"
                        font.family: Dat.Colors.fontDisplay
                        font.pixelSize: 10
                        font.weight: Font.Black
                        color: "#FCE9A8"
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                    }
                    Text {
                        text: ws.paneCount > 1
                            ? ("Split Mode (" + ws.paneCount + " panes) — Tab switches pane")
                            : (ws.activeModel && ws.activeModel.visibleCount > 0 ? "Which file will you open?" : "Directory is empty")
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 14
                        font.italic: true
                        color: "#FFFFFF"
                    }
                }

                Rectangle {
                    width: Math.max(400, guideKeys.implicitWidth)
                    height: 1.5
                    color: Qt.rgba(1, 1, 1, 0.78)
                }

                Row {
                    id: guideKeys
                    anchors.right: parent.right
                    spacing: 11

                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "Q"; capSize: 20 }
                        Wid.P3RKeycap { keyText: "E"; capSize: 20 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Path"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                    }
                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "V"; capSize: 20 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Grid"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                    }
                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "P"; capSize: 20 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Preview"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                    }
                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "F3"; capSize: 20 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Split"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                    }
                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "F"; capSize: 20 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Summon"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                    }
                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "/"; capSize: 20 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Filter"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                    }
                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "C"; capSize: 20 }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: "Back"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Bold; color: "#FFFFFF" }
                    }
                }
            }
        }
    }
}

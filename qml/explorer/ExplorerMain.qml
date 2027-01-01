import QtQuick
import QtQuick.Controls
import KotoneExplorer 1.0
import "../data" as Dat
import "../widgets" as Wid

// KotoneExplorer Master Window (Phase 3: Full P3R Explorer!)
// - Multi-Tab Strip + Adaptive 1..4 Pane Split View + Grid/List Modes + Brightness Tilted Preview
// - Persona Summoning Action Overlay (60 FPS persona_summon + 144 FPS persona_flip Evoker!)
// - Deep STATS Inspector (60 FPS camp_stats_start -> camp_stats_loop Shard Kotone + HP/SP Bars + SHA-256!)
// - Multi-Threaded Deep Search (Ctrl+F), Batch Rename (Ctrl+R), Async FileOps Queue + Undo (Ctrl+Z),
//   Native CF_HDROP Clipboard, OS Drag-and-Drop, & Classic Windows IContextMenu Fallback!
Window {
    id: win

    readonly property var curWs: (activeTabIdx >= 0 && activeTabIdx < wsRepeater.count)
        ? wsRepeater.itemAt(activeTabIdx)
        : null
    readonly property var curModel: curWs ? curWs.activeModel : null
    readonly property var curPane: curWs ? curWs.activePane : null

    title: curModel ? (curModel.isHome ? "KotoneExplorer — This PC" : ("KotoneExplorer — " + curModel.folderName)) : "KotoneExplorer"
    width: 1440
    height: 840
    minimumWidth: 960
    minimumHeight: 620
    visible: true
    color: "#0D0D11"
    flags: Qt.Window | Qt.FramelessWindowHint

    // Sync shared KotoneShell theme singleton live
    Binding { target: Dat.Colors; property: "darkHour"; value: Explorer.darkHour }
    Binding { target: Dat.Colors; property: "makoto";   value: Explorer.makoto }

    property int nextTabId: 1
    property int activeTabIdx: 0
    property string statusToast: ""

    ListModel {
        id: tabsModel
    }

    function flashStatus(msg) {
        statusToast = msg;
        toastTimer.restart();
    }

    Timer {
        id: toastTimer
        interval: 2600
        onTriggered: win.statusToast = ""
    }

    // Collect either all multi-selected paths or the single focused item path
    function activeTargetPaths() {
        if (!curModel || curModel.isHome) return [];
        let sel = curModel.selectedPaths();
        if (sel && sel.length > 0) return sel;
        if (curModel.currentIndex >= 0) {
            const it = curModel.itemAt(curModel.currentIndex);
            if (it && it.path) return [it.path];
        }
        return [];
    }

    function activePrimaryItem() {
        if (!curModel || curModel.isHome || curModel.currentIndex < 0) return null;
        return curModel.itemAt(curModel.currentIndex);
    }

    function summonPersonaOverlay() {
        if (!curWs || !curModel || curModel.isHome) return;
        const paths = activeTargetPaths();
        const item = activePrimaryItem();
        const isDir = item ? Boolean(item.isDir) : false;
        const ext = item && item.extension ? item.extension.toLowerCase() : "";
        const isArc = (ext === "zip" || ext === "tar" || ext === "7z" || ext === "gz" || ext === "rar");
        const pinned = (paths.length === 1 && isDir) ? Explorer.isPinned(paths[0]) : false;
        personaOverlay.summon(paths, curModel.path, curWs.otherPanePath(), curWs.paneCount > 1, isDir, isArc, pinned);
    }

    function openDeepStatsForCurrent() {
        const item = activePrimaryItem();
        if (item && item.path) {
            statsOverlay.inspect(item.path);
        } else if (curModel && !curModel.isHome) {
            statsOverlay.inspect(curModel.path);
        }
    }

    function openBatchRenameForCurrent() {
        const paths = activeTargetPaths();
        if (paths.length === 0) {
            Sfx.play("error");
            flashStatus("Select one or more items to Batch Rename");
            return;
        }
        batchRenameModal.openWithPaths(paths);
    }

    function showNativeMenuForCurrent() {
        const paths = activeTargetPaths();
        if (paths.length > 0) {
            WinShell.showNativeContextMenu(win, paths, 0, 0);
        }
    }

    function executePersonaAction(actionId) {
        if (!curWs || !curModel) return;
        const paths = activeTargetPaths();
        const item = activePrimaryItem();

        if (actionId === "open") {
            if (curModel.currentIndex >= 0) curModel.openIndex(curModel.currentIndex);
        } else if (actionId === "open_tab") {
            if (item && item.isDir) addTab(item.path);
        } else if (actionId === "copy") {
            if (paths.length > 0 && FileOps.copyToClipboard(paths)) {
                flashStatus("Copied " + paths.length + " item(s) to clipboard");
            }
        } else if (actionId === "cut") {
            if (paths.length > 0 && FileOps.cutToClipboard(paths)) {
                flashStatus("Cut " + paths.length + " item(s) — Ctrl+V to move");
            }
        } else if (actionId === "paste") {
            if (!FileOps.pasteFromClipboard(curModel.path)) {
                Sfx.play("error");
                flashStatus("No files on clipboard");
            }
        } else if (actionId === "duplicate") {
            if (paths.length > 0) FileOps.duplicateFiles(paths);
        } else if (actionId === "rename") {
            if (curPane) curPane.openInlineRename();
        } else if (actionId === "new_folder") {
            if (curPane) curPane.openNewFolder();
        } else if (actionId === "recycle") {
            if (paths.length > 0) FileOps.recycleFiles(paths);
        } else if (actionId === "shred") {
            if (paths.length > 0) FileOps.permanentDeleteFiles(paths);
        } else if (actionId === "copy_other") {
            const dst = curWs.otherPanePath();
            if (paths.length > 0 && dst !== "") FileOps.copyFiles(paths, dst);
        } else if (actionId === "move_other") {
            const dst = curWs.otherPanePath();
            if (paths.length > 0 && dst !== "") FileOps.moveFiles(paths, dst);
        } else if (actionId === "zip") {
            if (paths.length > 0) {
                const baseName = (paths.length === 1 && item) ? item.name.replace(/\.[^.]+$/, "") : curModel.folderName;
                const dir = curModel.path.endsWith("\\") ? curModel.path : (curModel.path + "\\");
                FileOps.compressToZip(paths, dir + baseName + ".zip");
            }
        } else if (actionId === "extract") {
            if (paths.length === 1 && item) {
                const stem = item.name.replace(/\.[^.]+$/, "");
                const dir = curModel.path.endsWith("\\") ? curModel.path : (curModel.path + "\\");
                FileOps.extractArchive(paths[0], dir + stem);
            }
        } else if (actionId === "terminal") {
            const dir = (item && item.isDir && paths.length === 1) ? item.path : curModel.path;
            Explorer.openInTerminal(dir);
        } else if (actionId === "vscode") {
            Explorer.openInCode(paths.length >= 1 ? paths[0] : curModel.path);
        } else if (actionId === "copy_path") {
            Explorer.copyText(paths.length > 0 ? paths.join("\n") : curModel.path);
            flashStatus("Copied path to clipboard");
        } else if (actionId === "deep_stats") {
            openDeepStatsForCurrent();
        } else if (actionId === "batch_rename") {
            openBatchRenameForCurrent();
        } else if (actionId === "toggle_pin") {
            if (paths.length === 1 && item && item.isDir) {
                if (Explorer.isPinned(paths[0])) {
                    Explorer.unpinFolder(paths[0]);
                    flashStatus("Unpinned " + item.name);
                } else {
                    Explorer.pinFolder(paths[0], item.name);
                    flashStatus("Pinned " + item.name + " to Quick Access");
                }
            }
        } else if (actionId === "properties") {
            if (paths.length > 0) WinShell.showProperties(paths[0]);
        } else if (actionId === "open_with") {
            if (paths.length === 1) WinShell.showOpenWith(paths[0]);
        } else if (actionId === "native_menu") {
            showNativeMenuForCurrent();
        } else if (actionId === "new_window") {
            Explorer.openNewWindow(curModel.path);
        }
        keyScope.forceActiveFocus();
    }

    function addTab(startPath) {
        const id = nextTabId++;
        const title = (startPath && startPath !== "") ? startPath : "This PC";
        tabsModel.append({ tabId: id, title: title, initPath: startPath || "" });
        activeTabIdx = tabsModel.count - 1;
        Sfx.play("confirm_1");
        keyScope.forceActiveFocus();
    }

    function closeTab(idx) {
        if (tabsModel.count <= 1) {
            if (curModel && !curModel.isHome) {
                curModel.goHome();
                Sfx.play("cancel");
            } else {
                Frameless.closeWindow();
            }
            return;
        }
        tabsModel.remove(idx);
        if (activeTabIdx >= tabsModel.count) {
            activeTabIdx = tabsModel.count - 1;
        }
        Sfx.play("cancel");
        keyScope.forceActiveFocus();
    }

    function cycleTab(delta) {
        if (tabsModel.count <= 1) return;
        activeTabIdx = (activeTabIdx + delta + tabsModel.count) % tabsModel.count;
        Sfx.play("cursor_shop");
    }

    Component.onCompleted: {
        Frameless.titleBarHeight = 38;
        Frameless.rightExcludeWidth = 390;
        Frameless.leftExcludeWidth = 260;
        Frameless.attachWindow(win);

        tabsModel.append({
            tabId: nextTabId++,
            title: (InitialPath && InitialPath !== "") ? InitialPath : "This PC",
            initPath: InitialPath || ""
        });
        activeTabIdx = 0;
        keyScope.forceActiveFocus();
    }

    Binding {
        target: Frameless
        property: "leftExcludeWidth"
        value: Math.min(Math.round(win.width * 0.65), Math.round(leftTitleRow.implicitWidth + 24))
    }
    Binding {
        target: Frameless
        property: "rightExcludeWidth"
        value: Math.round(rightTitleRow.implicitWidth + 16)
    }

    Connections {
        target: Frameless
        function onMouseBackPressed() {
            if (personaOverlay.open) { personaOverlay.dismiss(); return; }
            if (statsOverlay.open) { statsOverlay.dismiss(); return; }
            if (curModel && curModel.canGoBack) {
                Sfx.play("cancel");
                curModel.goBack();
            }
        }
        function onMouseForwardPressed() {
            if (personaOverlay.open || statsOverlay.open) return;
            if (curModel && curModel.canGoForward) {
                Sfx.play("confirm_1");
                curModel.goForward();
            }
        }
    }

    Connections {
        target: FileOps
        function onOperationFinished(ok, summary, affectedDirs) {
            win.flashStatus(summary);
            Sfx.play(ok ? "confirm_2" : "error");
            for (let i = 0; i < wsRepeater.count; ++i) {
                const w = wsRepeater.itemAt(i);
                if (w) w.refreshIfAffected(affectedDirs);
            }
        }
    }

    // =========================================================================
    // GLOBAL MODAL P3R + STANDARD WINDOWS KEYBOARD ROUTER
    // =========================================================================
    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
            // Route to active modal overlays first!
            if (personaOverlay.open) {
                event.accepted = personaOverlay.handleKey(event);
                return;
            }
            if (statsOverlay.open) {
                event.accepted = statsOverlay.handleKey(event);
                return;
            }
            if (deepSearchOverlay.open || batchRenameModal.open) {
                return;
            }

            if (!curWs || !curModel) return;

            // ── Ctrl Shortcuts ──
            if (event.modifiers & Qt.ControlModifier) {
                if (event.key === Qt.Key_T) { win.addTab(""); event.accepted = true; return; }
                if (event.key === Qt.Key_W) {
                    if (event.modifiers & Qt.ShiftModifier) curWs.closeSplitPane(curWs.activePaneIdx);
                    else win.closeTab(win.activeTabIdx);
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Tab) {
                    win.cycleTab((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_D) {
                    if (event.modifiers & Qt.ShiftModifier) {
                        if (curWs.addSplitPane()) win.flashStatus("Split View: " + curWs.paneCount + " panes (Tab swaps)");
                        else win.flashStatus("Maximum 4 split panes reached");
                    } else if (!curModel.isHome) {
                        const p = win.activeTargetPaths();
                        if (p.length > 0) FileOps.duplicateFiles(p);
                    }
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_C && !curModel.isHome) {
                    const p = win.activeTargetPaths();
                    if (p.length > 0 && FileOps.copyToClipboard(p)) {
                        Sfx.play("confirm_1");
                        win.flashStatus("Copied " + p.length + " item(s)");
                    }
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_X && !curModel.isHome) {
                    const p = win.activeTargetPaths();
                    if (p.length > 0 && FileOps.cutToClipboard(p)) {
                        Sfx.play("toggle");
                        win.flashStatus("Cut " + p.length + " item(s)");
                    }
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_V && !curModel.isHome) {
                    if (FileOps.pasteFromClipboard(curModel.path)) Sfx.play("confirm_2");
                    else { Sfx.play("error"); win.flashStatus("Clipboard has no files"); }
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Z) {
                    if (FileOps.canUndo) {
                        Sfx.play("toggle");
                        FileOps.undo();
                    } else {
                        Sfx.play("error");
                        win.flashStatus("Nothing to undo");
                    }
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_R) {
                    if (event.modifiers & Qt.ShiftModifier) {
                        curWs.reloadKotoneManifest();
                        win.flashStatus("Reloaded 3D Kotone manifest.json");
                        Sfx.play("confirm_2");
                    } else if (!curModel.isHome) {
                        win.openBatchRenameForCurrent();
                    }
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_F) {
                    deepSearchOverlay.show(curModel.path);
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_L) {
                    curWs.beginPathEdit();
                    Sfx.play("toggle");
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_N) {
                    if (event.modifiers & Qt.ShiftModifier) {
                        if (!curModel.isHome && curPane) { curPane.openNewFolder(); Sfx.play("toggle"); }
                    } else {
                        Explorer.openNewWindow(curModel.path);
                        Sfx.play("confirm_1");
                    }
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_H) {
                    curModel.showHidden = !curModel.showHidden;
                    Sfx.play("toggle");
                    win.flashStatus(curModel.showHidden ? "Showing hidden files" : "Hiding system & hidden files");
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_A && !curModel.isHome) {
                    curModel.selectAll();
                    Sfx.play("toggle");
                    event.accepted = true;
                    return;
                }
            }

            // ── Alt Shortcuts (History + Deep Stats Alt+Enter + Direct Pane Jump Alt+1..4) ──
            if (event.modifiers & Qt.AltModifier) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    win.openDeepStatsForCurrent();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Left && curModel.canGoBack) { Sfx.play("cancel"); curModel.goBack(); event.accepted = true; return; }
                if (event.key === Qt.Key_Right && curModel.canGoForward) { Sfx.play("confirm_1"); curModel.goForward(); event.accepted = true; return; }
                if (event.key === Qt.Key_Up && curModel.canGoUp) { Sfx.play("cancel"); curModel.goUp(); event.accepted = true; return; }
                if (event.key >= Qt.Key_1 && event.key <= Qt.Key_4) {
                    const pIdx = event.key - Qt.Key_1;
                    if (pIdx < curWs.paneCount) { curWs.focusPane(pIdx); Sfx.play("cursor_menu"); }
                    event.accepted = true;
                    return;
                }
            }

            // ── Function Keys ──
            if (event.key === Qt.Key_F3) {
                curWs.toggleDualSplit();
                win.flashStatus(curWs.paneCount > 1 ? "Dual-Pane Split Active (F5 Copy / F6 Move / Tab Switch)" : "Returned to Single Pane");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_F5) {
                if (curWs.paneCount > 1 && !(event.modifiers & Qt.ControlModifier)) {
                    const dst = curWs.otherPanePath();
                    const p = win.activeTargetPaths();
                    if (p.length > 0 && dst !== "") {
                        FileOps.copyFiles(p, dst);
                        Sfx.play("confirm_2");
                    } else {
                        Sfx.play("error");
                    }
                } else {
                    if (curModel.isHome) Explorer.refreshDrives();
                    else curModel.refresh();
                    Sfx.play("toggle");
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_F6 && curWs.paneCount > 1) {
                const dst = curWs.otherPanePath();
                const p = win.activeTargetPaths();
                if (p.length > 0 && dst !== "") {
                    FileOps.moveFiles(p, dst);
                    Sfx.play("confirm_2");
                } else {
                    Sfx.play("error");
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)) {
                win.summonPersonaOverlay();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Tab && curWs.paneCount > 1) {
                curWs.cyclePane((event.modifiers & Qt.ShiftModifier) ? -1 : 1);
                event.accepted = true;
                return;
            }

            // ── State 0: Full-Screen This PC Home Routing ──
            if (curWs.isFullHome) {
                if (event.key === Qt.Key_E) {
                    if (curModel.stepBreadcrumb(1)) Sfx.play("cursor_shop");
                    else curWs.activateHomeSelection();
                    event.accepted = true;
                    return;
                }
                if (curWs.handleHomeKey(event)) event.accepted = true;
                return;
            }

            // ── State 1: Active Folder Browser Modal P3R Keys ──
            if (event.key === Qt.Key_Q) {
                if (curModel.stepBreadcrumb(-1)) Sfx.play("cursor_shop");
                else Sfx.play("error");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_E) {
                if (curModel.stepBreadcrumb(1)) Sfx.play("cursor_shop");
                else Sfx.play("error");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_F) {
                win.summonPersonaOverlay();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_I) {
                win.openDeepStatsForCurrent();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_V) {
                curModel.toggleViewMode();
                Sfx.play("toggle");
                win.flashStatus(curModel.viewMode === "grid" ? "Grid / Thumbnail View" : "P3R List View");
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_P) {
                curWs.togglePreview();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                if (curPane) curPane.moveVertical(1);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
                if (curPane) curPane.moveVertical(-1);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Right || event.key === Qt.Key_D) {
                if (curPane && curPane.moveHorizontal(1)) { event.accepted = true; return; }
                if (curModel.currentIndex >= 0) {
                    const it = curModel.itemAt(curModel.currentIndex);
                    if (it && it.isDir) { Sfx.play("confirm_1"); curModel.openIndex(curModel.currentIndex); }
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
                if (curPane && curPane.moveHorizontal(-1)) { event.accepted = true; return; }
                Sfx.play("cancel");
                curModel.goUp();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_PageDown) {
                if (curPane) curPane.moveCursor(curPane.isGrid ? (curPane.gridColumns * 3) : 10);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_PageUp) {
                if (curPane) curPane.moveCursor(curPane.isGrid ? -(curPane.gridColumns * 3) : -10);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Home) { if (curPane) curPane.jumpToEdge(false); event.accepted = true; return; }
            if (event.key === Qt.Key_End)  { if (curPane) curPane.jumpToEdge(true);  event.accepted = true; return; }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (curModel.currentIndex >= 0) {
                    const item = curModel.itemAt(curModel.currentIndex);
                    Sfx.play(item && item.isDir ? "confirm_1" : "confirm_2");
                    curModel.openIndex(curModel.currentIndex);
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Backspace || event.key === Qt.Key_C) {
                if (curWs.paneCount > 1 && curWs.splitPreviewOpen && event.key === Qt.Key_C) {
                    curWs.splitPreviewOpen = false;
                    Sfx.play("cancel");
                } else {
                    Sfx.play("cancel");
                    curModel.goUp();
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Slash) {
                if (curPane) { curPane.openFilter(); Sfx.play("search_open"); }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Space) {
                if (curWs.paneCount > 1 && (event.modifiers & Qt.ShiftModifier)) curWs.togglePreview();
                else if (curModel.currentIndex >= 0) { curModel.toggleSelect(curModel.currentIndex); Sfx.play("toggle"); }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_F2) {
                if (curPane) { curPane.openInlineRename(); Sfx.play("toggle"); }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Delete) {
                const p = win.activeTargetPaths();
                if (p.length > 0) {
                    if (event.modifiers & Qt.ShiftModifier) FileOps.permanentDeleteFiles(p);
                    else FileOps.recycleFiles(p);
                    Sfx.play("cancel");
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Escape) {
                if (curWs.paneCount > 1 && curWs.splitPreviewOpen) { curWs.splitPreviewOpen = false; Sfx.play("cancel"); }
                else if (curModel.filterText !== "") { curModel.filterText = ""; Sfx.play("cancel"); }
                else if (curModel.selectedCount > 0) { curModel.clearSelection(); Sfx.play("cancel"); }
                event.accepted = true;
                return;
            }
        }

        // =====================================================================
        // CUSTOM P3R FRAMELESS TITLE BAR + INTEGRATED SKEWED TAB STRIP (38px)
        // =====================================================================
        Rectangle {
            id: titleBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 38
            color: Dat.Colors.darkHour ? "#071813" : (Dat.Colors.makoto ? "#071329" : "#12040D")
            z: 50

            Row {
                id: leftTitleRow
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5

                Rectangle {
                    width: 122; height: 24; anchors.verticalCenter: parent.verticalCenter
                    color: Dat.Colors.brightPink
                    Text { anchors.centerIn: parent; text: "KOTONE // FILES"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 10; font.weight: Font.Black; font.letterSpacing: 1.0; color: "#FFFFFF" }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (curModel) { Sfx.play("confirm_1"); curModel.goHome(); keyScope.forceActiveFocus(); } } }
                }

                Rectangle {
                    width: 26; height: 24; anchors.verticalCenter: parent.verticalCenter
                    readonly property bool en: curModel && curModel.canGoBack
                    color: backMa.containsMouse && en ? "#FFFFFF" : "#22FFFFFF"
                    opacity: en ? 1.0 : 0.32
                    Text { anchors.centerIn: parent; text: "←"; font.pixelSize: 12; font.weight: Font.Black; color: backMa.containsMouse && parent.en ? "#12040D" : "#FFFFFF" }
                    MouseArea { id: backMa; anchors.fill: parent; hoverEnabled: true; onClicked: if (parent.en) { Sfx.play("cancel"); curModel.goBack(); keyScope.forceActiveFocus(); } }
                }
                Rectangle {
                    width: 26; height: 24; anchors.verticalCenter: parent.verticalCenter
                    readonly property bool en: curModel && curModel.canGoForward
                    color: fwdMa.containsMouse && en ? "#FFFFFF" : "#22FFFFFF"
                    opacity: en ? 1.0 : 0.32
                    Text { anchors.centerIn: parent; text: "→"; font.pixelSize: 12; font.weight: Font.Black; color: fwdMa.containsMouse && parent.en ? "#12040D" : "#FFFFFF" }
                    MouseArea { id: fwdMa; anchors.fill: parent; hoverEnabled: true; onClicked: if (parent.en) { Sfx.play("confirm_1"); curModel.goForward(); keyScope.forceActiveFocus(); } }
                }
                Rectangle {
                    width: 26; height: 24; anchors.verticalCenter: parent.verticalCenter
                    readonly property bool en: curModel && curModel.canGoUp
                    color: upMa.containsMouse && en ? "#FFFFFF" : "#22FFFFFF"
                    opacity: en ? 1.0 : 0.32
                    Text { anchors.centerIn: parent; text: "↑"; font.pixelSize: 12; font.weight: Font.Black; color: upMa.containsMouse && parent.en ? "#12040D" : "#FFFFFF" }
                    MouseArea { id: upMa; anchors.fill: parent; hoverEnabled: true; onClicked: if (parent.en) { Sfx.play("cancel"); curModel.goUp(); keyScope.forceActiveFocus(); } }
                }

                Rectangle { width: 1; height: 18; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.18) }

                Row {
                    spacing: 4
                    anchors.verticalCenter: parent.verticalCenter

                    Repeater {
                        model: tabsModel
                        delegate: Item {
                            id: tabBtn
                            required property int index
                            required property string title
                            readonly property bool isAct: index === win.activeTabIdx
                            width: Math.min(160, Math.max(92, tabLbl.implicitWidth + 38))
                            height: 28

                            Rectangle {
                                anchors.fill: parent
                                color: tabBtn.isAct ? "#FFFFFF" : (tabMa.containsMouse ? "#38FFFFFF" : "#20FFFFFF")
                                Rectangle { visible: tabBtn.isAct; anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 3; color: Dat.Colors.accentPop }
                            }

                            Text {
                                id: tabLbl
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left; anchors.leftMargin: 10
                                width: parent.width - 30; elide: Text.ElideRight
                                text: tabBtn.title
                                font.family: Dat.Colors.fontDisplay; font.pixelSize: 11; font.weight: tabBtn.isAct ? Font.Black : Font.Bold
                                color: tabBtn.isAct ? "#12040C" : "#FCF0F4"
                            }

                            Rectangle {
                                anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                                width: 18; height: 18
                                color: tabCloseMa.containsMouse ? "#E81123" : "transparent"
                                Text { anchors.centerIn: parent; text: "×"; font.pixelSize: 13; font.weight: Font.Bold; color: tabCloseMa.containsMouse ? "#FFFFFF" : (tabBtn.isAct ? "#42122A" : "#C5A8B8") }
                                MouseArea { id: tabCloseMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.closeTab(tabBtn.index) }
                            }

                            MouseArea {
                                id: tabMa
                                anchors.fill: parent; anchors.rightMargin: 22; hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton; cursorShape: Qt.PointingHandCursor
                                onClicked: function(mouse) {
                                    if (mouse.button === Qt.MiddleButton) { win.closeTab(tabBtn.index); return; }
                                    if (win.activeTabIdx !== tabBtn.index) { win.activeTabIdx = tabBtn.index; Sfx.play("cursor_shop"); }
                                    keyScope.forceActiveFocus();
                                }
                            }
                        }
                    }

                    Rectangle {
                        width: 26; height: 26; anchors.verticalCenter: parent.verticalCenter
                        color: addTabMa.containsMouse ? "#FFFFFF" : "#22FFFFFF"
                        Text { anchors.centerIn: parent; text: "+"; font.pixelSize: 15; font.weight: Font.Black; color: addTabMa.containsMouse ? "#12040C" : Dat.Colors.accentPop }
                        MouseArea { id: addTabMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.addTab("") }
                    }
                }
            }

            Row {
                id: rightTitleRow
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                spacing: 4

                // Deep Search Button [Ctrl+F]
                Rectangle {
                    width: 58; height: 24; anchors.verticalCenter: parent.verticalCenter
                    color: srchBtnMa.containsMouse ? "#FFFFFF" : "#1EFFFFFF"
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
                    Text { anchors.centerIn: parent; text: "SEARCH"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 9; font.weight: Font.Black; color: srchBtnMa.containsMouse ? "#12040C" : Dat.Colors.accentPop }
                    MouseArea { id: srchBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: deepSearchOverlay.show(curModel ? curModel.path : "") }
                }

                // Undo Indicator Button [Ctrl+Z]
                Rectangle {
                    visible: FileOps.canUndo
                    width: 50; height: 24; anchors.verticalCenter: parent.verticalCenter
                    color: undoBtnMa.containsMouse ? "#FFFFFF" : "#28FFFFFF"
                    border.width: 1; border.color: "#FFE14D"
                    Text { anchors.centerIn: parent; text: "UNDO"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 9; font.weight: Font.Black; color: undoBtnMa.containsMouse ? "#12040C" : "#FFE14D" }
                    MouseArea { id: undoBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { Sfx.play("toggle"); FileOps.undo(); keyScope.forceActiveFocus(); } }
                }

                // LIST / GRID Toggle [V]
                Rectangle {
                    visible: curWs && !curWs.isFullHome
                    width: 48; height: 24; anchors.verticalCenter: parent.verticalCenter
                    readonly property bool isGrid: curModel && curModel.viewMode === "grid"
                    color: isGrid ? "#FFFFFF" : (vBtnMa.containsMouse ? "#38FFFFFF" : "#1EFFFFFF")
                    border.width: 1; border.color: isGrid ? Dat.Colors.accentPop : Qt.rgba(1, 1, 1, 0.16)
                    Text { anchors.centerIn: parent; text: parent.isGrid ? "GRID" : "LIST"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 9; font.weight: Font.Black; color: parent.isGrid ? "#12040C" : "#FFFFFF" }
                    MouseArea { id: vBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (curModel) { curModel.toggleViewMode(); Sfx.play("toggle"); keyScope.forceActiveFocus(); } } }
                }

                // PREVIEW Toggle [P]
                Rectangle {
                    visible: curWs && !curWs.isFullHome
                    width: 50; height: 24; anchors.verticalCenter: parent.verticalCenter
                    readonly property bool isOn: curWs && (curWs.paneCount > 1 ? curWs.splitPreviewOpen : curWs.previewDocked)
                    color: isOn ? "#FFFFFF" : (pBtnMa.containsMouse ? "#38FFFFFF" : "#1EFFFFFF")
                    border.width: 1; border.color: isOn ? Dat.Colors.accentPop : Qt.rgba(1, 1, 1, 0.16)
                    Text { anchors.centerIn: parent; text: "PREV"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 9; font.weight: Font.Black; color: parent.isOn ? "#12040C" : "#FFFFFF" }
                    MouseArea { id: pBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (curWs) { curWs.togglePreview(); keyScope.forceActiveFocus(); } } }
                }

                // SPLIT Toggle [F3]
                Rectangle {
                    width: 50; height: 24; anchors.verticalCenter: parent.verticalCenter
                    readonly property bool isSplit: curWs && curWs.paneCount > 1
                    color: isSplit ? Dat.Colors.brightPink : (spBtnMa.containsMouse ? "#38FFFFFF" : "#1EFFFFFF")
                    border.width: 1; border.color: isSplit ? Dat.Colors.accentPop : Qt.rgba(1, 1, 1, 0.16)
                    Text { anchors.centerIn: parent; text: parent.isSplit ? (curWs.paneCount + "P") : "SPLIT"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 9; font.weight: Font.Black; color: "#FFFFFF" }
                    MouseArea { id: spBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (curWs) { curWs.toggleDualSplit(); keyScope.forceActiveFocus(); } } }
                }

                // +PANE Button
                Rectangle {
                    visible: curWs && curWs.paneCount >= 2 && curWs.paneCount < 4
                    width: 46; height: 24; anchors.verticalCenter: parent.verticalCenter
                    color: addPBtnMa.containsMouse ? "#FFFFFF" : "#24FFFFFF"
                    border.width: 1; border.color: Dat.Colors.accentPop
                    Text { anchors.centerIn: parent; text: "+PANE"; font.family: Dat.Colors.fontDisplay; font.pixelSize: 9; font.weight: Font.Black; color: addPBtnMa.containsMouse ? "#12040C" : Dat.Colors.accentPop }
                    MouseArea { id: addPBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { if (curWs) { curWs.addSplitPane(); keyScope.forceActiveFocus(); } } }
                }

                // Minimize / Maximize / Close
                Rectangle {
                    width: 42; height: parent.height
                    color: minMa.containsMouse ? "#28FFFFFF" : "transparent"
                    Text { anchors.centerIn: parent; text: "─"; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
                    MouseArea { id: minMa; anchors.fill: parent; hoverEnabled: true; onClicked: Frameless.minimizeWindow() }
                }
                Rectangle {
                    width: 42; height: parent.height
                    color: maxMa.containsMouse ? "#28FFFFFF" : "transparent"
                    Text { anchors.centerIn: parent; text: Frameless.isMaximized ? "❐" : "□"; font.pixelSize: 13; font.weight: Font.Bold; color: "#FFFFFF" }
                    MouseArea { id: maxMa; anchors.fill: parent; hoverEnabled: true; onClicked: Frameless.toggleMaximize() }
                }
                Rectangle {
                    width: 44; height: parent.height
                    color: closeMa.containsMouse ? "#E81123" : "transparent"
                    Text { anchors.centerIn: parent; text: "✕"; font.pixelSize: 13; font.weight: Font.Bold; color: "#FFFFFF" }
                    MouseArea { id: closeMa; anchors.fill: parent; hoverEnabled: true; onClicked: Frameless.closeWindow() }
                }
            }

            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Qt.rgba(1, 1, 1, 0.14) }
        }

        // =====================================================================
        // MULTI-TAB WORKSPACE HOST + PHASE 3 OVERLAYS
        // =====================================================================
        Item {
            anchors.top: titleBar.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            clip: true

            Repeater {
                id: wsRepeater
                model: tabsModel

                delegate: ExplorerWorkspace {
                    required property int index
                    required property string initPath

                    anchors.fill: parent
                    initialPath: initPath
                    isCurrentTab: index === win.activeTabIdx
                    visible: index === win.activeTabIdx
                    statusToast: win.statusToast

                    onTabTitleChanged: function(newTitle) {
                        if (index >= 0 && index < tabsModel.count) {
                            tabsModel.setProperty(index, "title", newTitle);
                        }
                    }
                    onRequestNewTab: function(p) { win.addTab(p); }
                    onRequestFocusRoot: keyScope.forceActiveFocus()
                    onRequestSummonMenu: function(itemIdx) { win.summonPersonaOverlay(); }
                    onRequestNativeMenu: function(itemIdx) { win.showNativeMenuForCurrent(); }
                }
            }

            // ── 1. BATTLE PERSONA SUMMONING ACTION OVERLAY (F / Right-Click) ──
            PersonaActionOverlay {
                id: personaOverlay
                anchors.fill: parent
                z: 80
                onClosed: keyScope.forceActiveFocus()
                onActionTriggered: function(actionId) { win.executePersonaAction(actionId); }
            }

            // ── 2. DEEP FILE / FOLDER STATS SHARD KOTONE INSPECTOR (I / Alt+Enter) ──
            StatsInspectOverlay {
                id: statsOverlay
                anchors.fill: parent
                z: 82
                onClosed: keyScope.forceActiveFocus()
            }

            // ── 3. MULTI-THREADED RECURSIVE DEEP SEARCH OVERLAY (Ctrl+F) ──
            DeepSearchOverlay {
                id: deepSearchOverlay
                anchors.fill: parent
                z: 84
                onClosed: keyScope.forceActiveFocus()
                onJumpToHit: function(parentDir, itemPath, openNewTab) {
                    if (openNewTab) {
                        win.addTab(parentDir);
                    } else if (curModel) {
                        curModel.navigateTo(parentDir, true, false);
                    }
                    keyScope.forceActiveFocus();
                }
            }

            // ── 4. P3R BATCH RENAME MODAL (Ctrl+R) ──
            BatchRenameModal {
                id: batchRenameModal
                anchors.fill: parent
                z: 86
                onClosed: keyScope.forceActiveFocus()
            }

            // ── 5. NON-BLOCKING ASYNC FILE-OPS PROGRESS HUD & CONFLICT PROMPT ──
            FileOpsToast {
                anchors.right: parent.right
                anchors.rightMargin: 24
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 68
                z: 92
            }
        }
    }
}

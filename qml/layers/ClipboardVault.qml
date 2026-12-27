import QtQuick
import "../data" as Dat

// P3R Clipboard Vault & Quick Memos Overlay (Alt+V, Tier 2 On-Demand Loader, 0 MB idle!)
// - [Q] CLIPBOARD: Live text & screenshot history -> Enter auto-pastes into your active app, P pins, Del removes, X clears unpinned
// - [E] MEMOS: Persistent P3R Sticky Notes (memos.json) -> type & Enter to add, Enter on a note copies it, Del deletes!
Window {
    id: win

    title: "P3R Kotone — Clipboard & Memos"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.clipboardOpen
    property bool allowAutoClose: false
    property int activeTab: 0 // 0=Clipboard, 1=Quick Memos
    property int selectedIdx: 0

    readonly property var curList: activeTab === 0 ? ClipboardVaultBackend.items : ClipboardVaultBackend.memos
    readonly property var curEntry: (curList && curList.length > selectedIdx) ? curList[selectedIdx] : null

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color accentPink: isDh ? "#10B981" : "#FF4D88"
    readonly property color activeCyan: isDh ? "#4ADE80" : "#5CF2FF"
    readonly property color frameDark: isDh ? "#FA09241B" : "#FA1D0513"
    readonly property color inkBlack: "#11040B"
    readonly property color labelCream: isDh ? "#D1FAE5" : "#FCE9A8"

    function switchTab(t) {
        var nxt = (t + 2) % 2;
        if (nxt === activeTab) return;
        Sfx.play("toggle");
        activeTab = nxt;
        selectedIdx = 0;
        listFlick.contentY = 0;
        tabSlideAnim.restart();
    }

    function ensureVisible() {
        var step = activeTab === 0 ? 78 : 74;
        var rowTop = selectedIdx * step;
        var rowBot = rowTop + step;
        if (rowTop < listFlick.contentY) {
            listFlick.contentY = Math.max(0, rowTop - 8);
        } else if (rowBot > listFlick.contentY + listFlick.height) {
            listFlick.contentY = Math.min(Math.max(0, listFlick.contentHeight - listFlick.height), rowBot - listFlick.height + 14);
        }
    }

    onSelectedIdxChanged: {
        if (win.visible && win.isOpen) {
            Sfx.play("cursor_menu");
            ensureVisible();
        }
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x;
        win.y = geo.y;
        win.width = geo.width;
        win.height = geo.height;

        allowAutoClose = false;
        selectedIdx = 0;
        listFlick.contentY = 0;
        memoInput.text = "";
        cardWrap.slideY = 54;
        cardWrap.opacity = 0.0;

        win.show();
        win.raise();
        Sfx.play("alttab_open");
        openAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
    }

    onIsOpenChanged: {
        if (isOpen) openNow();
        else {
            allowAutoClose = false;
            closeAnim.restart();
        }
    }

    onActiveChanged: {
        if (!active && isOpen && allowAutoClose) {
            Shell.closeClipboard();
        }
    }

    Timer {
        id: focusTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (win.isOpen) {
                WindowHelper.activateOverlay(win);
                keyScope.forceActiveFocus();
            }
        }
    }

    Timer {
        id: graceTimer
        interval: 260
        repeat: false
        onTriggered: if (win.isOpen) win.allowAutoClose = true
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: cardWrap; property: "slideY"; to: 0; duration: 195; easing.type: Easing.OutExpo }
        NumberAnimation { target: cardWrap; property: "opacity"; to: 1.0; duration: 140; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: cardWrap; property: "slideY"; to: 44; duration: 120; easing.type: Easing.InCubic }
            NumberAnimation { target: cardWrap; property: "opacity"; to: 0.0; duration: 100 }
        }
        ScriptAction {
            script: {
                if (!win.isOpen) {
                    win.hide();
                    win.closedCompletely();
                }
            }
        }
    }

    // Translucent Backdrop
    Rectangle {
        anchors.fill: parent
        color: "#800B0409"
        opacity: cardWrap.opacity
        MouseArea {
            anchors.fill: parent
            onClicked: {
                Sfx.play("cancel");
                Shell.closeClipboard();
            }
        }
    }

    // Center-Docked Sharp P3R Vault Card
    Item {
        id: cardWrap
        width: Math.min(680, Math.round(win.width * 0.48))
        height: Math.min(720, Math.round(win.height * 0.80))
        x: Math.round((win.width - width) * 0.5)
        y: Math.round((win.height - height) * 0.5)
        opacity: 0.0
        property real slideY: 54
        transform: Translate { y: cardWrap.slideY }

        MouseArea { anchors.fill: parent }

        // Hard offset shadow
        Rectangle {
            x: -8; y: 8
            width: parent.width; height: parent.height
            color: win.accentPink
            opacity: 0.92
        }

        // Opaque matte P3R plum card
        Rectangle {
            anchors.fill: parent
            color: win.frameDark
            border.color: win.accentPink
            border.width: 2
            clip: true

            // Subtle oversized background watermark
            Text {
                x: -10
                y: parent.height - 138
                text: win.activeTab === 0 ? "VAULT" : "MEMOS"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 132
                font.weight: Font.Black
                font.italic: true
                color: win.accentPink
                opacity: 0.09
            }
        }

        // Top Header + [Q] CLIPBOARD / [E] MEMOS Tabs
        Row {
            x: 26
            y: 20
            spacing: 12

            TabBtn { keyTag: "Q"; label: "CLIPBOARD"; active: win.activeTab === 0; onClicked: win.switchTab(0) }
            TabBtn { keyTag: "E"; label: "QUICK MEMOS"; active: win.activeTab === 1; onClicked: win.switchTab(1) }
        }

        // Clear Unpinned Blade (Clipboard tab)
        Item {
            visible: win.activeTab === 0 && ClipboardVaultBackend.items.length > 0
            anchors.right: parent.right
            anchors.rightMargin: 24
            y: 20
            width: 124; height: 30
            Rectangle {
                anchors.fill: parent
                color: clrMa.containsMouse ? win.accentPink : "#FFFFFF"
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }
            Text {
                anchors.centerIn: parent
                text: "CLEAR ALL"
                font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; font.italic: true
                color: clrMa.containsMouse ? "#FFFFFF" : win.inkBlack
            }
            MouseArea {
                id: clrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: { Sfx.play("error"); ClipboardVaultBackend.clearUnpinned(); }
            }
        }

        // Add Memo Input Bar (visible on Memos tab!)
        Item {
            id: memoBar
            visible: win.activeTab === 1
            x: 26
            y: 66
            width: cardWrap.width - 52
            height: 40

            Rectangle {
                anchors.fill: parent
                color: "#12030B"
                border.color: memoInput.activeFocus ? win.activeCyan : win.accentPink
                border.width: 1.5
            }

            TextInput {
                id: memoInput
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 82
                verticalAlignment: Text.AlignVCenter
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 18
                color: "#FFFFFF"
                selectionColor: win.accentPink
                Keys.onReturnPressed: {
                    if (text.trim() !== "") {
                        Sfx.play("confirm_2");
                        ClipboardVaultBackend.addMemo(text);
                        text = "";
                        win.selectedIdx = 0;
                    }
                    keyScope.forceActiveFocus();
                }
                Keys.onEscapePressed: keyScope.forceActiveFocus()
            }

            Text {
                visible: memoInput.text === "" && !memoInput.activeFocus
                anchors.left: parent.left; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter
                text: "Press N or click to jot a quick note..."
                font.family: Dat.Colors.fontDialogue; font.pixelSize: 16; color: "#88FCE9A8"
            }

            Rectangle {
                anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                width: 72
                color: addMa.containsMouse ? win.activeCyan : win.accentPink
                Text {
                    anchors.centerIn: parent; text: "+ ADD"
                    font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Black; font.italic: true
                    color: addMa.containsMouse ? win.inkBlack : "#FFFFFF"
                }
                MouseArea {
                    id: addMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (memoInput.text.trim() !== "") {
                            Sfx.play("confirm_2");
                            ClipboardVaultBackend.addMemo(memoInput.text);
                            memoInput.text = "";
                            win.selectedIdx = 0;
                        } else {
                            memoInput.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // Scrollable List Area
        Flickable {
            id: listFlick
            x: 24
            y: win.activeTab === 1 ? 118 : 68
            width: cardWrap.width - 48
            height: cardWrap.height - (win.activeTab === 1 ? 174 : 124)
            contentWidth: width
            contentHeight: listCol.implicitHeight + 16
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            property real slideX: 0
            transform: Translate { x: listFlick.slideX }
            Behavior on contentY { NumberAnimation { duration: 110; easing.type: Easing.OutExpo } }

            ParallelAnimation {
                id: tabSlideAnim
                NumberAnimation { target: listFlick; property: "slideX"; from: -26; to: 0; duration: 155; easing.type: Easing.OutExpo }
                NumberAnimation { target: listFlick; property: "opacity"; from: 0.3; to: 1.0; duration: 130; easing.type: Easing.OutQuad }
            }

            WheelHandler {
                onWheel: event => {
                    var maxY = Math.max(0, listFlick.contentHeight - listFlick.height);
                    listFlick.contentY = Math.max(0, Math.min(maxY, listFlick.contentY - event.angleDelta.y * 0.8));
                }
            }

            Column {
                id: listCol
                width: parent.width
                spacing: 10

                Item {
                    visible: win.curList.length === 0
                    width: listCol.width; height: 140
                    Text {
                        anchors.centerIn: parent
                        text: win.activeTab === 0 ? "Clipboard vault is empty. Copy anything!" : "No memos yet — press N to add a sticky note."
                        font.family: Dat.Colors.fontDialogue; font.pixelSize: 19; renderType: Text.NativeRendering
                        color: win.labelCream
                    }
                }

                Repeater {
                    model: win.curList
                    delegate: Item {
                        id: cardItem
                        required property var modelData
                        required property int index
                        width: listCol.width
                        height: (win.activeTab === 0 && modelData.kind === "image") ? 88 : 66
                        property bool isSel: win.selectedIdx === index

                        Rectangle {
                            anchors.fill: parent
                            color: cardItem.isSel ? "#FFFFFF" : "#15030D"
                            border.color: cardItem.isSel ? win.activeCyan : (modelData.pinned ? win.accentPink : "#44FF4D88")
                            border.width: cardItem.isSel ? 2 : 1

                            Rectangle {
                                visible: cardItem.isSel
                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                height: 4; color: win.activeCyan
                            }

                            Row {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 12

                                // Optional Thumbnail for Clipboard Images
                                Image {
                                    visible: win.activeTab === 0 && cardItem.modelData.kind === "image"
                                    width: 96; height: 64
                                    source: (win.activeTab === 0 && cardItem.modelData.kind === "image") ? cardItem.modelData.preview : ""
                                    fillMode: Image.PreserveAspectCrop
                                    cache: false
                                    smooth: true
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Column {
                                    width: parent.width - (win.activeTab === 0 && cardItem.modelData.kind === "image" ? 186 : 82)
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 3

                                    Text {
                                        width: parent.width
                                        maximumLineCount: 2
                                        wrapMode: Text.WordWrap
                                        elide: Text.ElideRight
                                        text: win.activeTab === 0
                                            ? (cardItem.modelData.kind === "image" ? cardItem.modelData.text : cardItem.modelData.preview)
                                            : cardItem.modelData.text
                                        font.family: Dat.Colors.fontDialogue
                                        font.pixelSize: 17
                                        font.weight: cardItem.isSel ? Font.DemiBold : Font.Normal
                                        renderType: Text.NativeRendering
                                        color: cardItem.isSel ? win.inkBlack : "#FFFFFF"
                                    }

                                    Text {
                                        text: (cardItem.modelData.pinned ? "★ PINNED  ·  " : "") + (cardItem.modelData.timeStr || "")
                                        font.family: Dat.Colors.fontUI
                                        font.pixelSize: 10
                                        font.weight: Font.Black
                                        color: cardItem.modelData.pinned ? win.accentPink : (cardItem.isSel ? "#6B4D5D" : win.labelCream)
                                    }
                                }

                                // Right quick action buttons (Pin / Delete)
                                Row {
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 6

                                    Rectangle {
                                        visible: win.activeTab === 0
                                        width: 28; height: 28
                                        color: pinMa.containsMouse ? win.accentPink : (cardItem.modelData.pinned ? "#33FF4D88" : "transparent")
                                        Text {
                                            anchors.centerIn: parent; text: "★"
                                            font.pixelSize: 14
                                            color: cardItem.modelData.pinned || pinMa.containsMouse ? "#FFFFFF" : (cardItem.isSel ? win.inkBlack : "#88FFFFFF")
                                        }
                                        MouseArea {
                                            id: pinMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: { Sfx.play("toggle"); ClipboardVaultBackend.togglePin(cardItem.modelData.id); }
                                        }
                                    }

                                    Rectangle {
                                        width: 28; height: 28
                                        color: delMa.containsMouse ? "#E11D48" : "transparent"
                                        Text {
                                            anchors.centerIn: parent; text: "×"
                                            font.family: Dat.Colors.fontUI; font.pixelSize: 18; font.weight: Font.Black
                                            color: delMa.containsMouse ? "#FFFFFF" : (cardItem.isSel ? win.accentPink : "#88FFFFFF")
                                        }
                                        MouseArea {
                                            id: delMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                Sfx.play("cancel");
                                                if (win.activeTab === 0) ClipboardVaultBackend.deleteItem(cardItem.modelData.id);
                                                else ClipboardVaultBackend.deleteMemo(cardItem.modelData.id);
                                            }
                                        }
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                anchors.rightMargin: 72
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.selectedIdx = cardItem.index
                                onClicked: {
                                    Sfx.play("confirm_1");
                                    if (win.activeTab === 0) {
                                        Shell.closeClipboard();
                                        ClipboardVaultBackend.pasteItem(cardItem.modelData.id, true);
                                    } else {
                                        ClipboardVaultBackend.copyMemo(cardItem.modelData.id);
                                        Shell.closeClipboard();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Bottom Keybind Footer
        Text {
            anchors.left: parent.left; anchors.leftMargin: 26
            anchors.bottom: parent.bottom; anchors.bottomMargin: 16
            text: win.activeTab === 0
                ? "[ENTER] PASTE   ·   [P] PIN   ·   [DEL] REMOVE   ·   [Q / E] MEMOS   ·   [ESC] CLOSE"
                : "[N] NEW MEMO   ·   [ENTER] COPY   ·   [DEL] DELETE   ·   [Q / E] CLIPBOARD   ·   [ESC] CLOSE"
            font.family: Dat.Colors.fontUI
            font.pixelSize: 11
            font.weight: Font.Black
            font.italic: true
            color: win.labelCream
        }
    }

    component TabBtn: Item {
        id: tb
        required property string keyTag
        required property string label
        required property bool active
        signal clicked()
        width: Math.max(134, tRow.implicitWidth + 28)
        height: 30

        Rectangle {
            anchors.fill: parent
            color: tb.active ? "#FFFFFF" : "#12030B"
            border.color: tb.active ? win.activeCyan : win.accentPink
            border.width: 1.5
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }

        Row {
            id: tRow
            anchors.centerIn: parent
            spacing: 6
            Rectangle {
                width: 18; height: 18; color: tb.active ? win.inkBlack : win.accentPink
                anchors.verticalCenter: parent.verticalCenter
                Text { anchors.centerIn: parent; text: tb.keyTag; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; color: "#FFFFFF" }
            }
            Text {
                text: tb.label
                font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Black; font.italic: true
                color: tb.active ? win.inkBlack : "#FFFFFF"
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        MouseArea {
            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: tb.clicked()
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        z: 30

        Keys.onPressed: event => {
            if (memoInput.activeFocus) return;
            var n = win.curList.length;

            if (event.key === Qt.Key_Escape) {
                Sfx.play("cancel");
                Shell.closeClipboard();
                event.accepted = true;
            } else if (event.key === Qt.Key_Q || event.key === Qt.Key_E) {
                win.switchTab(win.activeTab + 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                if (n > 0) win.selectedIdx = (win.selectedIdx + 1) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
                if (n > 0) win.selectedIdx = (win.selectedIdx - 1 + n) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (win.curEntry) {
                    Sfx.play("confirm_1");
                    if (win.activeTab === 0) {
                        Shell.closeClipboard();
                        ClipboardVaultBackend.pasteItem(win.curEntry.id, true);
                    } else {
                        ClipboardVaultBackend.copyMemo(win.curEntry.id);
                        Shell.closeClipboard();
                    }
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_P && win.activeTab === 0) {
                if (win.curEntry) {
                    Sfx.play("toggle");
                    ClipboardVaultBackend.togglePin(win.curEntry.id);
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Delete) {
                if (win.curEntry) {
                    Sfx.play("cancel");
                    if (win.activeTab === 0) ClipboardVaultBackend.deleteItem(win.curEntry.id);
                    else ClipboardVaultBackend.deleteMemo(win.curEntry.id);
                    if (win.selectedIdx >= n - 1 && win.selectedIdx > 0) win.selectedIdx -= 1;
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_X && win.activeTab === 0) {
                Sfx.play("error");
                ClipboardVaultBackend.clearUnpinned();
                event.accepted = true;
            } else if (event.key === Qt.Key_N) {
                if (win.activeTab !== 1) win.switchTab(1);
                memoInput.forceActiveFocus();
                event.accepted = true;
            }
        }
    }
}

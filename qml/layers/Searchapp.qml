import QtQuick
import QtQuick.Controls
import QtQuick.Shapes
import "../data" as Dat
import "../widgets" as Wid

// Phase B UI #2: Alt+Space Universal Search / P3R Camp Item Launcher
// - Full-screen transparent canvas (height - 2px so Wallpaper Engine NEVER pauses!)
// - Distinct Geometric Planes (NOT an all-screen pink wash — desktop stays visible outside!):
//     1. Left Bright-Pink Table Plane (Q/E 5-tab P3R Item Table)
//     2. Diagonal Divider Line (morphed from Alt+Q SEES circle/ribbon sweep)
//     3. Right Charcoal-Grey Vector Plane + Kotone Glass Shards
// - Opens in Keyboard-Only Browse Mode (Q/E tabs, Arrows/WASD list, P pin, Enter launch, / or Tab search)
Window {
    id: win

    title: "P3R Kotone — Search"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.searchAppOpen
    property bool allowAutoClose: false
    property bool searchMode: false
    property int activeTab: 1 // 0=Pinned, 1=Apps, 2=Frequent, 3=Files, 4=Settings
    property var instantItems: []
    property var fileItems: []
    property var combinedItems: []
    property bool searchingFiles: false
    property real morphProgress: 0.0
    property real tabSlideDir: 1.0

    readonly property var tabTitles: ["Pinned", "Apps", "Frequent", "Files", "Settings"]

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color tablePink: Dat.Colors.brightPink
    readonly property color charcoalPlane: isDh ? "#F0101A17" : "#F01E1B24"
    readonly property color activeCyan: isDh ? "#4ADE80" : "#00F0FF"
    readonly property color inkBlack: "#11040B"
    readonly property color pillDark: isDh ? "#081C15" : "#18040E"

    function rebuildCombined() {
        var out = [];
        if (!searchMode) {
            out = UniversalSearch.itemsForTab(activeTab);
        } else {
            var webTail = [];
            for (var i = 0; i < instantItems.length; i++) {
                var it = instantItems[i];
                if (it.id && it.id.indexOf("web:") === 0) webTail.push(it);
                else out.push(it);
            }
            for (var j = 0; j < fileItems.length; j++) out.push(fileItems[j]);
            for (var k = 0; k < webTail.length; k++) out.push(webTail[k]);
        }
        combinedItems = out;
        if (appList) {
            if (out.length === 0) appList.currentIndex = -1;
            else if (appList.currentIndex < 0 || appList.currentIndex >= out.length) appList.currentIndex = 0;
        }
    }

    function refreshList() {
        if (!searchMode) {
            searchingFiles = false;
            fileDebounce.stop();
            rebuildCombined();
            if (appList && combinedItems.length > 0 && appList.currentIndex < 0) appList.currentIndex = 0;
            return;
        }
        var q = searchInput ? searchInput.text : "";
        instantItems = UniversalSearch.instantSearch(q);
        fileItems = [];
        rebuildCombined();
        if (appList && combinedItems.length > 0) appList.currentIndex = 0;
        if (q.trim().length >= 2) {
            searchingFiles = true;
            fileDebounce.restart();
        } else {
            searchingFiles = false;
            fileDebounce.stop();
        }
    }

    function switchTab(delta) {
        var next = (activeTab + delta + tabTitles.length) % tabTitles.length;
        if (next === activeTab) return;
        tabSlideDir = delta >= 0 ? 1.0 : -1.0;
        activeTab = next;
        searchMode = false;
        searchInput.text = "";
        Sfx.play("cursor_menu");
        refreshList();
        if (appList && combinedItems.length > 0) appList.currentIndex = 0;
        tabSlideAnim.restart();
        keyScope.forceActiveFocus();
    }

    function enterSearchMode() {
        if (!searchMode) {
            searchMode = true;
            Sfx.play("confirm_1");
            refreshList();
        }
        searchInput.forceActiveFocus();
        searchInput.cursorPosition = searchInput.text.length;
    }

    function exitSearchMode() {
        searchMode = false;
        searchInput.text = "";
        Sfx.play("cancel");
        refreshList();
        keyScope.forceActiveFocus();
    }

    function togglePinCurrent() {
        if (!combinedItems || appList.currentIndex < 0 || appList.currentIndex >= combinedItems.length) return;
        var item = combinedItems[appList.currentIndex];
        if (!item || !item.id || item.id.indexOf("calc:") === 0 || item.id.indexOf("web:") === 0) return;
        UniversalSearch.togglePin(item);
        Sfx.play("confirm_1");
        var keepIdx = appList.currentIndex;
        refreshList();
        if (combinedItems.length > 0) {
            appList.currentIndex = Math.min(keepIdx, combinedItems.length - 1);
        }
    }

    function executeCurrent(revealFolder) {
        if (combinedItems.length > 0 && appList.currentIndex >= 0 && appList.currentIndex < combinedItems.length) {
            var item = combinedItems[appList.currentIndex];
            Sfx.play("confirm_2");
            Shell.closeSearchAppLaunched();
            UniversalSearch.execute(item.id, Boolean(revealFolder));
        }
    }

    function moveSelection(delta) {
        if (combinedItems.length === 0) return;
        var next = Math.max(0, Math.min(combinedItems.length - 1, appList.currentIndex + delta));
        if (next !== appList.currentIndex) {
            appList.currentIndex = next;
            appList.positionViewAtIndex(next, ListView.Contain);
            Sfx.play("cursor_menu");
        }
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        // Full-screen transparent canvas (height - 2px so Wallpaper Engine never pauses)
        win.x = geo.x;
        win.y = geo.y + 2;
        win.width = geo.width;
        win.height = geo.height - 2;

        allowAutoClose = false;
        var initQ = Shell.searchInitialQuery || "";
        Shell.clearSearchInitialQuery();

        if (initQ.length > 0) {
            searchMode = true;
            searchInput.text = initQ;
            searchInput.cursorPosition = initQ.length;
        } else {
            searchMode = false;
            searchInput.text = "";
            // Default to Pinned if user has pins, otherwise Apps
            var pinned = UniversalSearch.itemsForTab(0);
            activeTab = (pinned && pinned.length > 0) ? 0 : 1;
        }

        refreshList();
        morphProgress = 0.0;

        win.show();
        win.raise();
        WindowHelper.activateOverlay(win);
        Sfx.play("search_open");
        openAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
    }

    onIsOpenChanged: {
        if (isOpen) {
            openNow();
        } else {
            allowAutoClose = false;
            fileDebounce.stop();
            closeAnim.restart();
        }
    }

    onActiveChanged: {
        if (!active && isOpen && allowAutoClose) {
            Sfx.play("cancel");
            Shell.closeSearchApp();
        }
    }

    Connections {
        target: AppScanner
        function onAppsChanged() {
            if (win.isOpen) win.refreshList();
        }
    }

    Connections {
        target: UniversalSearch
        function onFileResultsReady(query, items) {
            if (!win.isOpen || !win.searchMode) return;
            if ((searchInput ? searchInput.text.trim() : "") !== query) return;
            win.searchingFiles = false;
            win.fileItems = items || [];
            win.rebuildCombined();
        }
    }

    Timer {
        id: fileDebounce
        interval: 135
        repeat: false
        onTriggered: {
            if (win.isOpen && win.searchMode && searchInput) {
                UniversalSearch.searchFilesAsync(searchInput.text);
            }
        }
    }

    Timer {
        id: focusTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (win.isOpen) {
                WindowHelper.activateOverlay(win);
                if (win.searchMode) {
                    searchInput.forceActiveFocus();
                    searchInput.cursorPosition = searchInput.text.length;
                } else {
                    keyScope.forceActiveFocus();
                }
            }
        }
    }

    Timer {
        id: graceTimer
        interval: 260
        repeat: false
        onTriggered: {
            if (win.isOpen) win.allowAutoClose = true;
        }
    }

    // Snappy P3R diagonal sweep -> splits into Left Pink Table + Diagonal Divider + Right Charcoal Kotone plane
    NumberAnimation {
        id: openAnim
        target: win
        property: "morphProgress"
        from: 0.0
        to: 1.0
        duration: 245
        easing.type: Easing.OutExpo
    }

    SequentialAnimation {
        id: closeAnim
        NumberAnimation {
            target: win
            property: "morphProgress"
            to: 0.0
            duration: 145
            easing.type: Easing.InCubic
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

    // Click transparent desktop outside the two planes to dismiss
    MouseArea {
        anchors.fill: parent
        z: 0
        onClicked: {
            Sfx.play("cancel");
            Shell.closeSearchApp();
        }
    }

    // =========================================================================
    // PLANE 1: LEFT BRIGHT-PINK P3R CAMP ITEM TABLE (ONLY left ~48% of screen!)
    // =========================================================================
    Item {
        id: leftPlane
        x: Math.round(win.width * 0.03)
        y: Math.round(win.height * 0.05)
        width: Math.min(Math.round(win.width * 0.45), 820)
        height: Math.round(win.height * 0.90)
        opacity: Math.min(1.0, win.morphProgress * 1.35)
        z: 3
        transform: Translate { x: (1.0 - win.morphProgress) * -120 }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (win.searchMode) searchInput.forceActiveFocus();
                else keyScope.forceActiveFocus();
            }
        }

        // Sharp Angled Bright-Pink Vector Table Backdrop (desktop stays visible outside!)
        Shape {
            anchors.fill: parent
            antialiasing: true
            vendorExtensionsEnabled: false

            // Hard dark-plum drop offset slab for crisp P3R separation
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: win.pillDark
                startX: 16; startY: 16
                PathLine { x: leftPlane.width + 8; y: 16 }
                PathLine { x: leftPlane.width - 54; y: leftPlane.height + 10 }
                PathLine { x: 8; y: leftPlane.height + 10 }
                PathLine { x: 16; y: 16 }
            }

            // Solid bright pink table polygon
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: win.tablePink
                startX: 6; startY: 0
                PathLine { x: leftPlane.width; y: 0 }
                PathLine { x: leftPlane.width - 62; y: leftPlane.height }
                PathLine { x: 0; y: leftPlane.height }
                PathLine { x: 6; y: 0 }
            }
        }

        // Top Pure-White P3R Header Band (< [Q]  Tab Title + Dots  [E] >)
        Item {
            id: headerBand
            x: 6
            y: 0
            width: leftPlane.width - 6
            height: 92
            z: 5

            Shape {
                anchors.fill: parent
                antialiasing: true
                vendorExtensionsEnabled: false
                ShapePath {
                    strokeWidth: 0
                    strokeColor: "transparent"
                    fillColor: "#FFFFFF"
                    startX: 0; startY: 0
                    PathLine { x: headerBand.width; y: 0 }
                    PathLine { x: headerBand.width - 6; y: headerBand.height }
                    PathLine { x: 0; y: headerBand.height - 6 }
                    PathLine { x: 0; y: 0 }
                }
            }

            // Faint oversized "ITEM" / "LAUNCH" watermark inside header band
            Text {
                x: 18
                y: -14
                text: win.searchMode ? "SEARCH" : "LAUNCH"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 64
                font.weight: Font.Black
                font.italic: true
                color: "#14000000"
            }

            // Centered < [Q]   Title + Dots   [E] >
            Row {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -2
                spacing: 16

                // Left Chevron + [Q] Keycap
                Row {
                    spacing: 6
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        text: "‹"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 28
                        font.weight: Font.Bold
                        color: win.activeCyan
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Wid.P3RKeycap {
                        keyText: "Q"
                        capSize: 30
                        anchors.verticalCenter: parent.verticalCenter
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.switchTab(-1)
                        }
                    }
                }

                // Active Tab Name + 5 Dot Indicators
                Column {
                    width: 220
                    spacing: 6
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: win.searchMode ? "Universal Search" : win.tabTitles[win.activeTab]
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 24
                        font.weight: Font.Bold
                        renderType: Text.NativeRendering
                        color: win.inkBlack
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 9
                        Repeater {
                            model: win.tabTitles.length
                            delegate: Rectangle {
                                required property int index
                                width: (!win.searchMode && win.activeTab === index) ? 10 : 7
                                height: width
                                radius: width * 0.5
                                color: (!win.searchMode && win.activeTab === index) ? win.tablePink : "#B4A8B0"
                                border.color: (!win.searchMode && win.activeTab === index) ? win.inkBlack : "transparent"
                                border.width: 1.5
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }
                    }
                }

                // [E] Keycap + Right Chevron
                Row {
                    spacing: 6
                    anchors.verticalCenter: parent.verticalCenter

                    Wid.P3RKeycap {
                        keyText: "E"
                        capSize: 30
                        anchors.verticalCenter: parent.verticalCenter
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.switchTab(1)
                        }
                    }
                    Text {
                        text: "›"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 28
                        font.weight: Font.Bold
                        color: win.activeCyan
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
            }
        }

        // Inline Search Bar (compact prompt in Browse Mode; active dark-plum input in Search Mode)
        Item {
            id: searchBarWrap
            x: 24
            y: headerBand.height + 10
            width: leftPlane.width - 64
            height: 40
            z: 5

            Rectangle {
                anchors.fill: parent
                color: win.searchMode ? win.pillDark : "#3618040E"
                border.color: win.searchMode ? win.activeCyan : "#55FFFFFF"
                border.width: win.searchMode ? 2 : 1
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10

                Wid.P3RKeycap {
                    keyText: "/"
                    capSize: 22
                    fontSize: 12
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !win.searchMode
                }

                Text {
                    text: "\ue721"
                    font.family: Dat.Colors.fontIcons
                    font.pixelSize: 15
                    color: win.searchMode ? win.activeCyan : "#FFFFFF"
                    anchors.verticalCenter: parent.verticalCenter
                }

                TextInput {
                    id: searchInput
                    width: parent.width - 54
                    height: parent.height
                    verticalAlignment: TextInput.AlignVCenter
                    color: "#FFFFFF"
                    selectionColor: win.activeCyan
                    selectedTextColor: win.inkBlack
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 15
                    font.weight: Font.Bold
                    clip: true

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: win.searchMode
                            ? "Type app, file, setting, math, URL, or > cmd..."
                            : "Press / or Tab to filter globally..."
                        color: win.searchMode ? "#88FFFFFF" : "#DDFFFFFF"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 13
                        font.italic: true
                        visible: searchInput.text === ""
                    }

                    onActiveFocusChanged: {
                        if (activeFocus && !win.searchMode) {
                            win.searchMode = true;
                            win.refreshList();
                        }
                    }

                    onTextChanged: {
                        if (win.searchMode) win.refreshList();
                    }

                    onAccepted: win.executeCurrent(false)

                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) {
                            win.exitSearchMode();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up) {
                            win.moveSelection(-1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Down) {
                            win.moveSelection(1);
                            event.accepted = true;
                        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) &&
                                   (event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier))) {
                            win.executeCurrent(true);
                            event.accepted = true;
                        }
                    }
                }
            }
        }

        // P3R Item Table List + Tilted Scrollbar
        Item {
            id: listRegion
            x: 16
            y: searchBarWrap.y + searchBarWrap.height + 10
            width: leftPlane.width - 68
            height: leftPlane.height - y - 128
            clip: true
            z: 4

            property real slideX: 0
            transform: Translate { x: listRegion.slideX }

            ParallelAnimation {
                id: tabSlideAnim
                NumberAnimation { target: listRegion; property: "slideX"; from: win.tabSlideDir * 36; to: 0; duration: 165; easing.type: Easing.OutExpo }
                NumberAnimation { target: listRegion; property: "opacity"; from: 0.35; to: 1.0; duration: 135; easing.type: Easing.OutQuad }
            }

            ListView {
                id: appList
                anchors.fill: parent
                anchors.rightMargin: 22
                clip: true
                currentIndex: 0
                spacing: 3
                boundsBehavior: Flickable.StopAtBounds
                model: win.combinedItems

                delegate: Item {
                    id: rowDel
                    required property var modelData
                    required property int index

                    width: appList.width
                    height: 48
                    property bool isActive: appList.currentIndex === index

                    // Crisp White + Electric Cyan Top-Edge Active Highlight Bar (matching item inspiration.png!)
                    Rectangle {
                        anchors.fill: parent
                        color: "#FFFFFF"
                        visible: rowDel.isActive

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 4
                            color: win.activeCyan
                        }
                    }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12

                        // Skewed App Icon Badge
                        Item {
                            width: 34
                            height: parent.height

                            Rectangle {
                                anchors.centerIn: parent
                                width: 32
                                height: 32
                                color: rowDel.isActive ? win.pillDark : "#3818040E"
                                border.color: rowDel.isActive ? win.activeCyan : "#55FFFFFF"
                                border.width: 1

                                Image {
                                    id: appIco
                                    anchors.fill: parent
                                    anchors.margins: 3
                                    source: (rowDel.modelData.hasIcon && rowDel.modelData.iconId)
                                        ? ("image://appicon/" + rowDel.modelData.iconId)
                                        : ""
                                    sourceSize.width: 40
                                    sourceSize.height: 40
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    visible: status === Image.Ready && implicitWidth > 2
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: rowDel.modelData.glyph
                                        ? rowDel.modelData.glyph
                                        : (rowDel.modelData.name ? rowDel.modelData.name.charAt(0).toUpperCase() : "?")
                                    font.family: rowDel.modelData.glyph ? Dat.Colors.fontIcons : Dat.Colors.fontUI
                                    font.pixelSize: 16
                                    font.bold: !rowDel.modelData.glyph
                                    color: "#FFFFFF"
                                    visible: !appIco.visible
                                }
                            }
                        }

                        // Item Title
                        Text {
                            width: parent.width - 134
                            anchors.verticalCenter: parent.verticalCenter
                            text: (rowDel.modelData.pinned ? "★ " : "") + (rowDel.modelData.name || "")
                            font.family: Dat.Colors.fontDialogue
                            font.pixelSize: 20
                            font.weight: rowDel.isActive ? Font.Bold : Font.DemiBold
                            elide: Text.ElideRight
                            renderType: Text.NativeRendering
                            color: rowDel.isActive ? win.inkBlack : "#FFFFFF"
                        }

                        // Right-Side Black Pill Badge (Launch Count / Category, matching × 2 pills in item inspiration.png!)
                        Rectangle {
                            width: 68
                            height: 26
                            radius: 13
                            color: "#0D0409"
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                anchors.centerIn: parent
                                text: rowDel.modelData.badge || rowDel.modelData.category || "APP"
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 12
                                font.weight: Font.Black
                                color: "#FFFFFF"
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: {
                            if (appList.currentIndex !== rowDel.index) {
                                appList.currentIndex = rowDel.index;
                                Sfx.play("cursor_menu");
                            }
                        }
                        onClicked: mouse => {
                            appList.currentIndex = rowDel.index;
                            win.executeCurrent(Boolean(mouse.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)));
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: win.activeTab === 0 && !win.searchMode
                        ? "No pinned items yet — press P on any app to pin it!"
                        : (AppScanner.scanning ? "Scanning installed apps..." : "No matching items")
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 18
                    font.italic: true
                    color: "#FFFFFF"
                    visible: win.combinedItems.length === 0
                }
            }

            // Tilted P3R Scrollbar along the right edge of the item table (matching item inspiration.png!)
            Item {
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                width: 10
                rotation: 5

                Rectangle {
                    anchors.fill: parent
                    color: "#0D0409"
                    border.color: "#FFFFFF"
                    border.width: 1
                }

                Rectangle {
                    x: 2
                    width: parent.width - 4
                    height: Math.max(26, parent.height * (appList.height / Math.max(appList.height, appList.contentHeight)))
                    y: (parent.height - height) * (appList.contentY / Math.max(1, appList.contentHeight - appList.height))
                    color: "#FFFFFF"
                }
            }
        }

        // Bottom Info Pill + Selected Item Details + Skewed Prompt + Guide Bar
        Item {
            id: bottomInfoArea
            x: 20
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12
            width: leftPlane.width - 84
            height: 108
            z: 5

            // Info Pill + Selected Subtitle/Path
            Row {
                x: 6
                y: 4
                width: parent.width - 12
                spacing: 10

                Rectangle {
                    width: 44
                    height: 20
                    radius: 10
                    color: "transparent"
                    border.color: "#FCE9A8"
                    border.width: 1.5
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: "Info"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: "#FCE9A8"
                    }
                }

                Text {
                    width: parent.width - 56
                    text: (win.combinedItems && appList.currentIndex >= 0 && appList.currentIndex < win.combinedItems.length)
                        ? (win.combinedItems[appList.currentIndex].subtitle || win.combinedItems[appList.currentIndex].name || "")
                        : "Use Q/E to switch tabs or press / to search globally."
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 16
                    elide: Text.ElideMiddle
                    renderType: Text.NativeRendering
                    color: "#FFFFFF"
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // Skewed Prompt ("Which app do you want to launch?")
            Text {
                anchors.right: parent.right
                y: 34
                text: "Which app do you want to launch?"
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 21
                font.weight: Font.Bold
                font.italic: true
                style: Text.Outline
                styleColor: win.pillDark
                renderType: Text.NativeRendering
                color: "#FFFFFF"
            }

            // Thin Guide Rule
            Row {
                anchors.right: parent.right
                y: 62
                spacing: 8

                Text {
                    text: "Guide"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 11
                    font.weight: Font.Black
                    color: "#FFFFFF"
                    style: Text.Outline
                    styleColor: win.pillDark
                }
                Rectangle {
                    width: 280
                    height: 1.5
                    color: "#CCFFFFFF"
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            // P3R Keycap Guide Prompts
            Row {
                anchors.right: parent.right
                y: 78
                spacing: 12

                Row {
                    spacing: 4
                    Wid.P3RKeycap { keyText: "P"; capSize: 20; fontSize: 11 }
                    Text { text: "Pin"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; font.italic: true; color: "#FFFFFF"; style: Text.Outline; styleColor: win.pillDark; anchors.verticalCenter: parent.verticalCenter }
                }
                Row {
                    spacing: 4
                    Wid.P3RKeycap { keyText: "/"; capSize: 20; fontSize: 11 }
                    Text { text: "Search"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; font.italic: true; color: "#FFFFFF"; style: Text.Outline; styleColor: win.pillDark; anchors.verticalCenter: parent.verticalCenter }
                }
                Row {
                    spacing: 4
                    Wid.P3RKeycap { keyText: "↵"; capSize: 20; fontSize: 12 }
                    Text { text: "Launch"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; font.italic: true; color: "#FFFFFF"; style: Text.Outline; styleColor: win.pillDark; anchors.verticalCenter: parent.verticalCenter }
                }
                Row {
                    spacing: 4
                    Wid.P3RKeycap { keyText: "ESC"; capSize: 20; fontSize: 9 }
                    Text { text: "Close"; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Bold; font.italic: true; color: "#FFFFFF"; style: Text.Outline; styleColor: win.pillDark; anchors.verticalCenter: parent.verticalCenter }
                }
            }
        }
    }

    // =========================================================================
    // PLANE 2: DIAGONAL DIVIDER LINE (Morphed from Alt+Q SEES Circle & Ribbon!)
    // =========================================================================
    Item {
        id: dividerPlane
        anchors.fill: parent
        z: 4
        opacity: win.morphProgress

        Shape {
            anchors.fill: parent
            antialiasing: true
            vendorExtensionsEnabled: false

            // Primary crisp white diagonal slash between Left Pink Table and Right Charcoal Plane
            ShapePath {
                strokeWidth: 7
                strokeColor: "#FFFFFF"
                fillColor: "transparent"
                startX: win.width * 0.525
                startY: win.height * (0.04 + (1.0 - win.morphProgress) * 0.42)
                PathLine {
                    x: win.width * 0.465
                    y: win.height * (0.96 - (1.0 - win.morphProgress) * 0.42)
                }
            }

            // Secondary bright-pink parallel accent rail
            ShapePath {
                strokeWidth: 4
                strokeColor: win.tablePink
                fillColor: "transparent"
                startX: win.width * 0.533
                startY: win.height * (0.08 + (1.0 - win.morphProgress) * 0.40)
                PathLine {
                    x: win.width * 0.473
                    y: win.height * (0.92 - (1.0 - win.morphProgress) * 0.40)
                }
            }
        }
    }

    // =========================================================================
    // PLANE 3: RIGHT CHARCOAL-GREY VECTOR PLANE + KOTONE GLASS SHARDS
    // =========================================================================
    Item {
        id: rightPlane
        x: Math.round(win.width * 0.49)
        y: Math.round(win.height * 0.14)
        width: Math.round(win.width * 0.48)
        height: Math.round(win.height * 0.74)
        opacity: Math.min(1.0, win.morphProgress * 1.35)
        z: 3
        transform: Translate { x: (1.0 - win.morphProgress) * 140 }

        // Bold Charcoal-Grey Diagonal Vector Plane (desktop stays visible above/below!)
        Shape {
            anchors.fill: parent
            antialiasing: true
            vendorExtensionsEnabled: false

            // Crisp bright-pink accent offset under the charcoal plane
            ShapePath {
                strokeWidth: 0
                strokeColor: "transparent"
                fillColor: win.tablePink
                startX: 52; startY: 14
                PathLine { x: rightPlane.width + 6; y: 14 }
                PathLine { x: rightPlane.width - 10; y: rightPlane.height + 12 }
                PathLine { x: 4; y: rightPlane.height + 12 }
                PathLine { x: 52; y: 14 }
            }

            // Main charcoal-grey diagonal vector polygon
            ShapePath {
                strokeWidth: 2
                strokeColor: "#FFFFFF"
                fillColor: win.charcoalPlane
                startX: 44; startY: 0
                PathLine { x: rightPlane.width; y: 0 }
                PathLine { x: rightPlane.width - 16; y: rightPlane.height }
                PathLine { x: 0; y: rightPlane.height }
                PathLine { x: 44; y: 0 }
            }
        }

        // Dynamic Selected Item Header Slash on upper-left of Charcoal Plane (Glass Shard.png style!)
        Item {
            x: 56
            y: 34
            width: rightPlane.width * 0.52
            height: 150
            z: 5

            // Angled white data banner behind active item name
            Rectangle {
                x: -8
                y: 44
                width: parent.width + 12
                height: 46
                color: "#FFFFFF"
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.18, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 3
                    color: win.activeCyan
                }
            }

            Text {
                x: 4
                y: 12
                text: (win.searchMode ? "SEARCH" : win.tabTitles[win.activeTab].toUpperCase()) + "  ·  " + win.combinedItems.length
                font.family: Dat.Colors.fontUI
                font.pixelSize: 13
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: 1.4
                color: win.activeCyan
            }

            Text {
                x: 8
                y: 52
                width: parent.width - 12
                text: (win.combinedItems && appList.currentIndex >= 0 && appList.currentIndex < win.combinedItems.length)
                    ? (win.combinedItems[appList.currentIndex].name || "")
                    : "KOTONE SHELL"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 22
                font.weight: Font.Black
                font.italic: true
                elide: Text.ElideRight
                color: win.inkBlack
            }

            Text {
                x: 6
                y: 102
                width: parent.width - 20
                text: (win.combinedItems && appList.currentIndex >= 0 && appList.currentIndex < win.combinedItems.length)
                    ? (win.combinedItems[appList.currentIndex].category || "APP") +
                      (win.combinedItems[appList.currentIndex].pinned ? "  ·  PINNED ★" : "")
                    : "S.E.E.S. LAUNCHER"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 13
                font.weight: Font.Bold
                font.italic: true
                color: "#DDD4DC"
            }
        }

        // Kotone Winking Portrait + Floating Translucent Glass Shards!
        Wid.KotoneGlassShards {
            anchors.fill: parent
            active: win.visible && win.isOpen
            z: 4
        }
    }

    // =========================================================================
    // KEYBOARD-ONLY BROWSE CONTROLLER
    // =========================================================================
    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        z: 20

        Keys.onPressed: event => {
            if (win.searchMode) return;

            if (event.key === Qt.Key_Escape || event.key === Qt.Key_C) {
                Sfx.play("cancel");
                Shell.closeSearchApp();
                event.accepted = true;
            } else if (event.key === Qt.Key_Q || event.key === Qt.Key_Left || event.key === Qt.Key_A) {
                win.switchTab(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_E || event.key === Qt.Key_Right || event.key === Qt.Key_D) {
                win.switchTab(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
                win.moveSelection(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                win.moveSelection(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_PageUp) {
                win.moveSelection(-6);
                event.accepted = true;
            } else if (event.key === Qt.Key_PageDown) {
                win.moveSelection(6);
                event.accepted = true;
            } else if (event.key === Qt.Key_P) {
                win.togglePinCurrent();
                event.accepted = true;
            } else if (event.key === Qt.Key_Slash || event.key === Qt.Key_Tab || event.key === Qt.Key_F) {
                win.enterSearchMode();
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                win.executeCurrent(Boolean(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)));
                event.accepted = true;
            }
        }
    }
}

import QtQuick
import QtQuick.Controls
import "../data" as Dat

// Phase 4B: Authentic FeMC Reloaded Universal Windows Search
// - Uses pre-baked 2x HiDPI ATLUS PLG_UI_GenericSelect SELECT word-art, FeMC pink/cream paint splatters,
//   FeMC T_UI_GenericSelect_texture gradient bar, and exact FeMC Config.json plum/pink tonal ramp
// - Zero runtime Canvas overhead, non-fullscreen (Wallpaper Engine never pauses), Kotone stays bottom-right!
Window {
    id: win

    title: "P3R Kotone — Search"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.searchAppOpen
    property bool allowAutoClose: false
    property var instantItems: []
    property var fileItems: []
    property var combinedItems: []
    property bool searchingFiles: false

    signal closedCompletely()

    readonly property string themeSuffix: Dat.Colors.darkHour ? "dh" : "pink"
    readonly property color inkPrimary: Dat.Colors.darkHour ? "#F0FCF6" : "#FCF0F4"
    readonly property color inkSub: Dat.Colors.darkHour ? "#75E6B8" : "#D48AA8"
    readonly property color pillBg: Dat.Colors.darkHour ? "#ECFDF5" : "#FFF1F8"
    readonly property color inkDark: Dat.Colors.darkHour ? "#0A261D" : "#220015"
    readonly property color inkAccent: Dat.Colors.darkHour ? "#1DB978" : "#E5467D"
    readonly property color inputBg: Dat.Colors.darkHour ? "#CC09221A" : "#CC18020F"
    readonly property color tileBg: Dat.Colors.darkHour ? "#123529" : "#34061C"

    function rebuildCombined() {
        var out = [];
        var webTail = [];
        for (var i = 0; i < instantItems.length; i++) {
            var it = instantItems[i];
            if (it.id && it.id.indexOf("web:") === 0) {
                webTail.push(it);
            } else {
                out.push(it);
            }
        }
        for (var j = 0; j < fileItems.length; j++) {
            out.push(fileItems[j]);
        }
        for (var k = 0; k < webTail.length; k++) {
            out.push(webTail[k]);
        }
        combinedItems = out;
        if (appList) {
            if (out.length === 0) appList.currentIndex = -1;
            else if (appList.currentIndex < 0 || appList.currentIndex >= out.length) appList.currentIndex = 0;
        }
    }

    function refreshSearch() {
        var q = searchInput ? searchInput.text : "";
        instantItems = UniversalSearch.instantSearch(q);
        fileItems = [];
        rebuildCombined();
        if (appList && combinedItems.length > 0) {
            appList.currentIndex = 0;
        }
        if (q.trim().length >= 2) {
            searchingFiles = true;
            fileDebounce.restart();
        } else {
            searchingFiles = false;
            fileDebounce.stop();
        }
    }

    function executeCurrent(revealFolder) {
        if (combinedItems.length > 0 && appList.currentIndex >= 0 && appList.currentIndex < combinedItems.length) {
            var item = combinedItems[appList.currentIndex];
            Sfx.play("confirm_1");
            Shell.closeSearchAppLaunched();
            UniversalSearch.execute(item.id, Boolean(revealFolder));
        }
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        // Tight non-fullscreen window on the left (Wallpaper Engine never pauses; Kotone stays bottom-right!)
        var winW = 556;
        var winH = Math.min(geo.height - 44, 764);
        win.x = geo.x + 22;
        win.y = geo.y + Math.round((geo.height - winH) * 0.5);
        win.width = winW;
        win.height = winH;

        allowAutoClose = false;
        var initQ = Shell.searchInitialQuery || "";
        Shell.clearSearchInitialQuery();
        searchInput.text = initQ;
        searchInput.cursorPosition = initQ.length;
        refreshSearch();

        panelSlide.x = -540;
        panelSlide.opacity = 0.0;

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
            Sfx.play("search_close");
            closeAnim.restart();
        }
    }

    onActiveChanged: {
        if (!active && isOpen && allowAutoClose) {
            Shell.closeSearchApp();
        }
    }

    Connections {
        target: AppScanner
        function onAppsChanged() {
            if (win.isOpen) win.refreshSearch();
        }
    }

    Connections {
        target: UniversalSearch
        function onFileResultsReady(query, items) {
            if (!win.isOpen) return;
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
            if (win.isOpen && searchInput) {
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
                searchInput.forceActiveFocus();
                searchInput.cursorPosition = searchInput.text.length;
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

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: panelSlide; property: "x"; from: -540; to: 0; duration: 205; easing.type: Easing.OutExpo }
        NumberAnimation { target: panelSlide; property: "opacity"; from: 0.0; to: 1.0; duration: 145; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: panelSlide; property: "x"; to: -540; duration: 130; easing.type: Easing.InCubic }
            NumberAnimation { target: panelSlide; property: "opacity"; to: 0.0; duration: 115 }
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

    Item {
        id: panelSlide
        anchors.fill: parent
        x: -540

        MouseArea {
            anchors.fill: parent
            onClicked: searchInput.forceActiveFocus()
        }

        // 1. Pre-baked 2x HiDPI ATLUS Angled Plum Panel (clean — no redundant bottom SELECT!)
        Image {
            id: bgPanel
            anchors.fill: parent
            source: AssetsBaseUrl + "search/search_panel_" + win.themeSuffix + ".png"
            fillMode: Image.Stretch
            smooth: true
            mipmap: true
            cache: false
        }

        // 1b. Live 60fps Dual-Layered P3R Liquid Wave Drift along the bottom interior (0% CPU/GPU when closed!)
        Item {
            id: waveClip
            x: 24
            y: parent.height - 148
            width: parent.width - 54
            height: 132
            clip: true
            z: 2
            transform: Matrix4x4 {
                matrix: Qt.matrix4x4(1, -0.025, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }

            // Back slower wave ribbon (drifts right)
            Item {
                id: waveBack
                y: 8
                width: 1024
                height: 124
                opacity: 0.72
                property real shiftX: 0
                transform: Translate { x: waveBack.shiftX }

                NumberAnimation on shiftX {
                    running: win.visible && win.isOpen
                    from: -512
                    to: 0
                    duration: 5400
                    loops: Animation.Infinite
                }

                Image {
                    x: 0; width: 512; height: 124
                    source: AssetsBaseUrl + "search/wave_ribbon_" + win.themeSuffix + ".png"
                    fillMode: Image.Stretch; smooth: true; cache: false
                }
                Image {
                    x: 512; width: 512; height: 124
                    source: AssetsBaseUrl + "search/wave_ribbon_" + win.themeSuffix + ".png"
                    fillMode: Image.Stretch; smooth: true; cache: false
                }
            }

            // Front slightly faster counter-drifting wave ribbon (drifts left)
            Item {
                id: waveFront
                y: 26
                width: 1024
                height: 112
                opacity: 0.92
                property real shiftX: 0
                transform: Translate { x: waveFront.shiftX }

                NumberAnimation on shiftX {
                    running: win.visible && win.isOpen
                    from: 0
                    to: -512
                    duration: 3800
                    loops: Animation.Infinite
                }

                Image {
                    x: 0; width: 512; height: 112
                    source: AssetsBaseUrl + "search/wave_ribbon_" + win.themeSuffix + ".png"
                    fillMode: Image.Stretch; smooth: true; cache: false
                }
                Image {
                    x: 512; width: 512; height: 112
                    source: AssetsBaseUrl + "search/wave_ribbon_" + win.themeSuffix + ".png"
                    fillMode: Image.Stretch; smooth: true; cache: false
                }
            }
        }

        // 2. Official ATLUS PLG_UI_GenericSelect [4]+[5] "SELECT" Word-Art breaking out top-left!
        Image {
            id: selectHeader
            x: 18
            y: 4
            width: 230
            height: 56
            source: AssetsBaseUrl + "search/search_header_" + win.themeSuffix + ".png"
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            cache: false
            z: 5
        }

        // 3. Sleek Skewed Content Column (matches the exact trapezoid slope of search_panel!)
        Item {
            id: contentArea
            x: 34
            y: 62
            width: parent.width - 68
            height: parent.height - 84
            clip: true
            z: 3

            // Integrated P3R Search Bar (deep tinted plum + FeMC gradient bar underline!)
            Item {
                id: inputWrap
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 12
                anchors.rightMargin: 14
                height: 46

                Rectangle {
                    anchors.fill: parent
                    color: win.inputBg
                    antialiasing: true
                }

                // FeMC's real T_UI_GenericSelect_texture pink/magenta gradient bar along the bottom!
                Image {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 3
                    source: AssetsBaseUrl + "search/select_bar_" + win.themeSuffix + ".png"
                    fillMode: Image.Stretch
                    smooth: true
                    cache: false
                }

                Text {
                    id: searchGlyph
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\ue721"
                    font.family: Dat.Colors.fontIcons
                    font.pixelSize: 16
                    color: win.inkAccent
                }

                TextInput {
                    id: searchInput
                    anchors.left: searchGlyph.right
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: 10
                    anchors.rightMargin: 12
                    color: win.inkPrimary
                    selectionColor: win.inkAccent
                    selectedTextColor: win.inkDark
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    clip: true

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "Search apps, files, settings, math..."
                        color: "#77FCF0F4"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 14
                        font.italic: true
                        visible: searchInput.text === ""
                    }

                    onTextChanged: win.refreshSearch()
                    onAccepted: win.executeCurrent(false)

                    Keys.onEscapePressed: Shell.closeSearchApp()
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                            if (event.modifiers & Qt.ControlModifier) {
                                win.executeCurrent(true);
                                event.accepted = true;
                            }
                        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                            if (win.combinedItems.length > 0) {
                                appList.currentIndex = Math.max(0, appList.currentIndex - 1);
                                appList.positionViewAtIndex(appList.currentIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                            if (win.combinedItems.length > 0) {
                                appList.currentIndex = Math.min(win.combinedItems.length - 1, appList.currentIndex + 1);
                                appList.positionViewAtIndex(appList.currentIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        } else if (event.key === Qt.Key_PageUp) {
                            if (win.combinedItems.length > 0) {
                                appList.currentIndex = Math.max(0, appList.currentIndex - 6);
                                appList.positionViewAtIndex(appList.currentIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        } else if (event.key === Qt.Key_PageDown) {
                            if (win.combinedItems.length > 0) {
                                appList.currentIndex = Math.min(win.combinedItems.length - 1, appList.currentIndex + 6);
                                appList.positionViewAtIndex(appList.currentIndex, ListView.Contain);
                            }
                            event.accepted = true;
                        }
                    }
                }
            }

            // Results List — pure inversion selection with FeMC's real gradient bar top stripe!
            ListView {
                id: appList
                anchors.top: inputWrap.bottom
                anchors.topMargin: 10
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 8
                anchors.rightMargin: 10
                clip: true
                currentIndex: 0
                spacing: 2
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 80
                model: win.combinedItems

                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 4
                    contentItem: Rectangle {
                        implicitWidth: 4
                        color: win.inkAccent
                        radius: 2
                    }
                }

                delegate: Item {
                    id: delegateRoot
                    required property var modelData
                    required property int index

                    width: appList.width - 8
                    height: 60
                    property bool isActive: appList.currentIndex === index
                    property string cat: modelData.category || "APP"
                    property color catColor: {
                        if (cat === "CALC") return "#F5D822";
                        if (cat === "SYS") return Dat.Colors.darkHour ? "#64FFBE" : "#FF85B3";
                        if (cat === "WEB") return Dat.Colors.darkHour ? "#1DB978" : "#FF5895";
                        if (cat === "FILE" || cat === "DIR") return "#E6B3FF";
                        return win.inkAccent;
                    }

                    // Inverted blush-white selection pill with FeMC's real gradient bar top stripe!
                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        antialiasing: true
                        color: win.pillBg
                        clip: true
                        opacity: delegateRoot.isActive ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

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

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 12

                        // Icon Tile (tinted plum instead of neutral gray)
                        Item {
                            width: 38
                            height: parent.height

                            Rectangle {
                                anchors.centerIn: parent
                                width: 38
                                height: 38
                                radius: 3
                                antialiasing: true
                                color: delegateRoot.isActive ? win.inkAccent : win.tileBg
                                border.color: delegateRoot.isActive ? win.inkDark : "#38FA508B"
                                border.width: 1

                                Image {
                                    id: appIconImg
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    source: (delegateRoot.modelData.hasIcon && delegateRoot.modelData.iconId)
                                        ? ("image://appicon/" + delegateRoot.modelData.iconId)
                                        : ""
                                    sourceSize.width: 48
                                    sourceSize.height: 48
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    visible: status === Image.Ready && implicitWidth > 2
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: delegateRoot.modelData.glyph
                                        ? delegateRoot.modelData.glyph
                                        : (delegateRoot.modelData.name ? delegateRoot.modelData.name.charAt(0).toUpperCase() : "?")
                                    font.family: delegateRoot.modelData.glyph ? Dat.Colors.fontIcons : Dat.Colors.fontUI
                                    font.pixelSize: delegateRoot.modelData.glyph ? 18 : 18
                                    font.bold: !delegateRoot.modelData.glyph
                                    color: "#FFFFFF"
                                    visible: !appIconImg.visible
                                }
                            }
                        }

                        // Name + Subtitle
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1
                            width: parent.width - 104

                            Text {
                                text: delegateRoot.modelData.name || ""
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 15
                                font.weight: Font.Bold
                                font.italic: delegateRoot.isActive
                                elide: Text.ElideRight
                                width: parent.width
                                color: delegateRoot.isActive ? win.inkDark : win.inkPrimary
                            }

                            Text {
                                text: delegateRoot.modelData.subtitle || ""
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                                width: parent.width
                                color: delegateRoot.isActive ? win.inkAccent : win.inkSub
                            }
                        }

                        // Clean Category Tag (same tonal ramp)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: delegateRoot.cat
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.italic: true
                            color: delegateRoot.isActive ? win.inkAccent : delegateRoot.catColor
                            opacity: delegateRoot.isActive ? 1.0 : 0.72
                            width: 36
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    // Subtle rose hairline divider between unselected rows
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        height: 1
                        color: win.inkAccent
                        opacity: delegateRoot.isActive ? 0.0 : 0.14
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: appList.currentIndex = delegateRoot.index
                        onClicked: mouse => {
                            appList.currentIndex = delegateRoot.index;
                            win.executeCurrent(Boolean(mouse.modifiers & Qt.ControlModifier));
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: AppScanner.scanning ? "Indexing..." : "No matches"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 16
                    font.italic: true
                    color: win.inkSub
                    visible: win.combinedItems.length === 0
                }
            }
        }
    }
}

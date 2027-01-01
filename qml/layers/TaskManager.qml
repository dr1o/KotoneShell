import QtQuick
import "../data" as Dat

// Fuuka's System Analysis Task Manager (Alt+X, Tier 2 On-Demand Loader, 0 MB idle!)
// - Authentic 2-Polarity P3R Diagonal Split:
//     * Left Deep Plum: Live searchable, sortable Process List (Q/E sort, Up/Down/Wheel scroll)
//     * Right Stark White: Live CPU / RAM / RTX 4050 GPU Gauges + Fuuka Navigator + Sharp Action Blades
Window {
    id: win

    title: "P3R Kotone — System Analysis"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.taskManagerOpen
    property bool allowAutoClose: false
    property int selectedIdx: 0

    readonly property var procList: TaskManagerBackend.processes
    readonly property var curProc: (procList && procList.length > selectedIdx) ? procList[selectedIdx] : null

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property string themeSuffix: isDh ? "dh" : "pink"
    readonly property color bgDark: isDh ? "#E6061C14" : "#E6200617"
    readonly property color leftPlane: isDh ? "#FA0A2B1F" : "#FA2B0519"
    readonly property color accentPink: isDh ? "#10B981" : "#E5467D"
    readonly property color activeCyan: isDh ? "#4ADE80" : "#5CF2FF"
    readonly property color spYellow: "#FFE94A"
    readonly property color inkBlack: "#12040B"
    readonly property color labelCream: isDh ? "#D1FAE5" : "#FCE9A8"

    function ensureVisible() {
        var rowTop = selectedIdx * 46;
        var rowBot = rowTop + 46;
        if (rowTop < procFlick.contentY) {
            procFlick.contentY = Math.max(0, rowTop - 8);
        } else if (rowBot > procFlick.contentY + procFlick.height) {
            procFlick.contentY = Math.min(Math.max(0, procFlick.contentHeight - procFlick.height), rowBot - procFlick.height + 12);
        }
    }

    onSelectedIdxChanged: {
        if (win.visible && win.isOpen) {
            Sfx.play("cursor_menu");
            ensureVisible();
        }
    }

    function cycleSort(delta) {
        var modes = ["ram", "cpu", "name"];
        var idx = modes.indexOf(TaskManagerBackend.sortMode);
        if (idx < 0) idx = 0;
        Sfx.play("toggle");
        TaskManagerBackend.setSortMode(modes[(idx + delta + modes.length) % modes.length]);
        selectedIdx = 0;
        procFlick.contentY = 0;
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x;
        win.y = geo.y;
        win.width = geo.width;
        win.height = geo.height;

        allowAutoClose = false;
        selectedIdx = 0;
        filterInput.text = "";
        TaskManagerBackend.setFilterText("");
        procFlick.contentY = 0;
        panelWrap.slideX = -52;
        panelWrap.opacity = 0.0;

        win.show();
        win.raise();
        Sfx.play("config_open");
        TaskManagerBackend.setActive(true);
        openAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
    }

    onIsOpenChanged: {
        if (isOpen) openNow();
        else {
            allowAutoClose = false;
            TaskManagerBackend.setActive(false);
            closeAnim.restart();
        }
    }

    onActiveChanged: {
        if (!active && isOpen && allowAutoClose) {
            Shell.closeTaskManager();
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
        NumberAnimation { target: panelWrap; property: "slideX"; to: 0; duration: 210; easing.type: Easing.OutExpo }
        NumberAnimation { target: panelWrap; property: "opacity"; to: 1.0; duration: 150; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: panelWrap; property: "slideX"; to: -42; duration: 130; easing.type: Easing.InCubic }
            NumberAnimation { target: panelWrap; property: "opacity"; to: 0.0; duration: 110 }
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
        id: panelWrap
        anchors.fill: parent
        opacity: 0.0
        property real slideX: -52
        transform: Translate { x: panelWrap.slideX }

        Rectangle {
            anchors.fill: parent
            color: win.bgDark
        }

        // Dramatic P3R 2-Polarity Diagonal Split
        Canvas {
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                var bodyH = height - 98;

                ctx.fillStyle = win.leftPlane;
                ctx.beginPath();
                ctx.moveTo(0, 0);
                ctx.lineTo(width * 0.57, 0);
                ctx.lineTo(width * 0.49, bodyH);
                ctx.lineTo(0, bodyH);
                ctx.closePath();
                ctx.fill();

                ctx.fillStyle = win.accentPink;
                ctx.beginPath();
                ctx.moveTo(width * 0.57, 0);
                ctx.lineTo(width * 0.578, 0);
                ctx.lineTo(width * 0.498, bodyH);
                ctx.lineTo(width * 0.49, bodyH);
                ctx.closePath();
                ctx.fill();

                ctx.fillStyle = "#FFFFFF";
                ctx.beginPath();
                ctx.moveTo(width * 0.578, 0);
                ctx.lineTo(width, 0);
                ctx.lineTo(width, bodyH);
                ctx.lineTo(width * 0.498, bodyH);
                ctx.closePath();
                ctx.fill();
            }
        }

        // ── LEFT PANE: Process Scan & Filter ──
        Item {
            x: 0
            y: 22
            width: Math.round(win.width * 0.51)
            height: win.height - 128

            // Header + Q/E Sort Pills
            Row {
                x: 36
                y: 4
                spacing: 12

                Text {
                    text: "SYSTEM ANALYSIS"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 26
                    font.weight: Font.Black
                    font.italic: true
                    font.letterSpacing: 1.4
                    color: "#FFFFFF"
                    anchors.verticalCenter: parent.verticalCenter
                }

                SortPill { label: "RAM"; active: TaskManagerBackend.sortMode === "ram"; onClicked: { Sfx.play("toggle"); TaskManagerBackend.setSortMode("ram"); win.selectedIdx = 0; } }
                SortPill { label: "CPU"; active: TaskManagerBackend.sortMode === "cpu"; onClicked: { Sfx.play("toggle"); TaskManagerBackend.setSortMode("cpu"); win.selectedIdx = 0; } }
                SortPill { label: "NAME"; active: TaskManagerBackend.sortMode === "name"; onClicked: { Sfx.play("toggle"); TaskManagerBackend.setSortMode("name"); win.selectedIdx = 0; } }
            }

            // Sharp Skewed Filter Bar
            Item {
                x: 36
                y: 48
                width: Math.round(win.width * 0.44)
                height: 36

                Rectangle {
                    anchors.fill: parent
                    color: "#16030D"
                    border.color: filterInput.activeFocus ? win.activeCyan : win.accentPink
                    border.width: 1.5
                    transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.14, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                }

                TextInput {
                    id: filterInput
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    verticalAlignment: Text.AlignVCenter
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 17
                    color: "#FFFFFF"
                    selectionColor: win.accentPink
                    onTextChanged: {
                        TaskManagerBackend.setFilterText(text);
                        win.selectedIdx = 0;
                        procFlick.contentY = 0;
                    }
                    Keys.onEscapePressed: {
                        if (text !== "") {
                            text = "";
                        } else {
                            keyScope.forceActiveFocus();
                        }
                    }
                    Keys.onReturnPressed: keyScope.forceActiveFocus()
                    Keys.onDownPressed: keyScope.forceActiveFocus()
                }

                Text {
                    visible: filterInput.text === "" && !filterInput.activeFocus
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Press / to filter processes..."
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 16
                    color: "#88FCE9A8"
                }
            }

            // Column Labels
            Row {
                x: 38
                y: 92
                width: Math.round(win.width * 0.435)
                Text { width: parent.width - 178; text: "PROCESS"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; color: win.labelCream }
                Text { width: 70; horizontalAlignment: Text.AlignRight; text: "CPU"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; color: win.activeCyan }
                Text { width: 108; horizontalAlignment: Text.AlignRight; text: "MEMORY"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; color: win.spYellow }
            }

            // Scrollable Process List
            Flickable {
                id: procFlick
                x: 0
                y: 114
                width: parent.width
                height: parent.height - 120
                contentWidth: width
                contentHeight: procCol.implicitHeight + 16
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Behavior on contentY { NumberAnimation { duration: 110; easing.type: Easing.OutExpo } }

                WheelHandler {
                    onWheel: event => {
                        var maxY = Math.max(0, procFlick.contentHeight - procFlick.height);
                        procFlick.contentY = Math.max(0, Math.min(maxY, procFlick.contentY - event.angleDelta.y * 0.75));
                    }
                }

                // 2-Layer Moving Selection Bar: Fast White Front Bar + Lagging Electric-Cyan Trail Bar!
                Item {
                    id: tmBarTrack
                    visible: win.procList.length > 0
                    x: 0; y: 0
                    width: Math.round(win.width * 0.475)
                    height: procCol.implicitHeight + 16
                    z: 0

                    readonly property real targetY: win.selectedIdx * 46 + 1
                    property real frontY: targetY
                    Behavior on frontY { NumberAnimation { duration: Dat.Motion.ms(95); easing.type: Easing.OutQuint } }
                    property real lagY: targetY
                    Behavior on lagY { NumberAnimation { duration: Dat.Motion.ms(225); easing.type: Easing.OutCubic } }

                    Rectangle {
                        readonly property real topE: Math.min(tmBarTrack.frontY, tmBarTrack.lagY) - 5
                        readonly property real botE: Math.max(tmBarTrack.frontY + 42, tmBarTrack.lagY + 42)
                        x: 0
                        y: Math.round(topE)
                        width: parent.width
                        height: Math.max(42, Math.round(botE - topE))
                        color: win.activeCyan
                    }

                    Rectangle {
                        x: 0
                        y: Math.round(tmBarTrack.frontY)
                        width: parent.width
                        height: 42
                        color: "#FFFFFF"
                    }
                }

                Column {
                    id: procCol
                    width: parent.width
                    spacing: 4
                    z: 1

                    Repeater {
                        model: win.procList
                        delegate: Item {
                            id: pRow
                            required property var modelData
                            required property int index
                            width: procCol.width
                            height: 42
                            property bool isSel: win.selectedIdx === index

                            Row {
                                x: 38
                                width: Math.round(win.width * 0.435)
                                height: parent.height

                                Text {
                                    width: parent.width - 178
                                    text: pRow.modelData.name
                                    font.family: Dat.Colors.fontDialogue
                                    font.pixelSize: 19
                                    font.weight: pRow.isSel ? Font.DemiBold : Font.Normal
                                    renderType: Text.NativeRendering
                                    elide: Text.ElideRight
                                    color: pRow.isSel ? win.inkBlack : "#FFFFFF"
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    width: 70
                                    horizontalAlignment: Text.AlignRight
                                    text: pRow.modelData.cpu.toFixed(1) + "%"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 13
                                    font.weight: Font.Black
                                    font.italic: true
                                    color: pRow.isSel ? win.accentPink : win.activeCyan
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                Text {
                                    width: 108
                                    horizontalAlignment: Text.AlignRight
                                    text: pRow.modelData.ramMb.toFixed(0) + " MB"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 13
                                    font.weight: Font.Black
                                    font.italic: true
                                    color: pRow.isSel ? win.inkBlack : win.labelCream
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: win.selectedIdx = pRow.index
                                onClicked: win.selectedIdx = pRow.index
                            }
                        }
                    }
                }
            }
        }

        // ── RIGHT PANE: Live Hardware Vitals + Selected Process Actions + Fuuka ──
        Column {
            x: Math.round(win.width * 0.578)
            y: 24
            width: Math.round(win.width * 0.385)
            spacing: 14

            // Live CPU / RAM / RTX 4050 Gauges
            VitalGauge {
                width: parent.width
                title: "CPU UTILIZATION"
                valueText: TaskManagerBackend.cpuPercent + "%"
                fillPct: TaskManagerBackend.cpuPercent / 100.0
                barColor: win.activeCyan
                trackColor: "#0F56A8"
            }

            VitalGauge {
                width: parent.width
                title: "MEMORY (RAM)"
                valueText: TaskManagerBackend.ramPercent + "%  ·  " + TaskManagerBackend.ramText
                fillPct: TaskManagerBackend.ramPercent / 100.0
                barColor: win.spYellow
                trackColor: "#7C5F10"
            }

            VitalGauge {
                visible: TaskManagerBackend.hasGpu
                width: parent.width
                title: TaskManagerBackend.gpuName.toUpperCase() + "  ·  " + TaskManagerBackend.gpuTemp + "°C"
                valueText: TaskManagerBackend.gpuUtil + "%  ·  " + TaskManagerBackend.gpuVramText
                fillPct: Math.min(1.0, Math.max(TaskManagerBackend.gpuUtil / 100.0, TaskManagerBackend.gpuTemp / 100.0))
                barColor: TaskManagerBackend.gpuTemp >= 82 ? "#FF2052" : win.accentPink
                trackColor: "#3D1226"
            }

            // Selected Process Info Card
            Item {
                width: parent.width
                height: 68

                Rectangle {
                    anchors.fill: parent
                    color: "#F4F0F3"
                    border.color: win.accentPink
                    border.width: 1.5
                }

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: win.curProc ? (win.curProc.name + "  (PID " + win.curProc.pid + ")") : "No process selected"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 14
                        font.weight: Font.Black
                        font.italic: true
                        color: win.inkBlack
                    }

                    Text {
                        width: parent.width
                        elide: Text.ElideMiddle
                        text: TaskManagerBackend.statusMsg !== ""
                            ? TaskManagerBackend.statusMsg
                            : (win.curProc && win.curProc.exePath !== "" ? win.curProc.exePath : ("Active processes: " + TaskManagerBackend.processCount + "  ·  Uptime " + TaskManagerBackend.uptimeText))
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 14
                        renderType: Text.NativeRendering
                        color: "#523645"
                    }
                }
            }

            // Skewed Action Blades (2 x 2)
            Grid {
                width: parent.width
                columns: 2
                columnSpacing: 14
                rowSpacing: 10

                TmBlade {
                    width: (parent.width - 14) * 0.5
                    label: "END TASK"
                    glyph: "\ue711"
                    danger: true
                    onTriggered: {
                        if (win.curProc) {
                            Sfx.play("error");
                            TaskManagerBackend.endTask(win.curProc.pid);
                        }
                    }
                }

                TmBlade {
                    width: (parent.width - 14) * 0.5
                    label: "FILE LOCATION"
                    glyph: "\ue8b7"
                    danger: false
                    onTriggered: {
                        if (win.curProc) {
                            Sfx.play("confirm_1");
                            TaskManagerBackend.openFileLocation(win.curProc.exePath);
                        }
                    }
                }

                TmBlade {
                    width: (parent.width - 14) * 0.5
                    label: "RESTART EXPLORER"
                    glyph: "\ue72c"
                    danger: false
                    onTriggered: {
                        Sfx.play("toggle");
                        TaskManagerBackend.restartExplorer();
                    }
                }

                TmBlade {
                    width: (parent.width - 14) * 0.5
                    label: "REFRESH"
                    glyph: "\ue777"
                    danger: false
                    onTriggered: {
                        Sfx.play("toggle");
                        TaskManagerBackend.refresh();
                    }
                }
            }

            // Fuuka Navigator Analysis Readout at Bottom-Right
            Item {
                width: parent.width
                height: 128
                clip: true

                Image {
                    x: -6; y: 0
                    width: 136; height: 136
                    source: Qt.resolvedUrl("../../assets/dialogue/fuuka_e1_" + Dat.Colors.themeSuffix + ".png")
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                }

                Column {
                    x: 136; y: 26
                    width: parent.width - 142
                    spacing: 6

                    Item {
                        width: 168; height: 22
                        Rectangle {
                            anchors.fill: parent
                            color: win.accentPink
                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        }
                        Text {
                            anchors.centerIn: parent
                            text: "FUUKA · ANALYSIS"
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 11
                            font.weight: Font.Black
                            font.italic: true
                            color: "#FFFFFF"
                        }
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: TaskManagerBackend.gpuTemp >= 82
                            ? ("Whoa! GPU is running hot at " + TaskManagerBackend.gpuTemp + "°C — watch those thermals!")
                            : (TaskManagerBackend.ramPercent >= 85
                                ? "Memory usage is getting pretty high! Want to clear out heavy apps?"
                                : ("All systems scanned! " + TaskManagerBackend.processCount + " processes active, uptime " + TaskManagerBackend.uptimeText + "."))
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 16
                        renderType: Text.NativeRendering
                        color: win.inkBlack
                    }
                }
            }
        }

        // Pure-White P3R Bottom Footer Band
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 98
            color: "#FFFFFF"

            Text {
                x: 28
                anchors.verticalCenter: parent.verticalCenter
                text: "ANALYSIS"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 78
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: -2
                color: "#E4E0E6"
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 38
                anchors.verticalCenter: parent.verticalCenter
                text: "[Q / E] SORT   ·   [/] FILTER   ·   [DEL] END TASK   ·   [ESC] CLOSE"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 13
                font.weight: Font.Black
                font.italic: true
                color: win.inkBlack
            }
        }
    }

    component SortPill: Item {
        id: sp
        required property string label
        required property bool active
        signal clicked()
        width: 68; height: 28
        anchors.verticalCenter: parent.verticalCenter

        Rectangle {
            anchors.fill: parent
            color: sp.active ? "#FFFFFF" : "#18040E"
            border.color: sp.active ? win.activeCyan : win.accentPink
            border.width: 1.5
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }
        Text {
            anchors.centerIn: parent
            text: sp.label
            font.family: Dat.Colors.fontUI
            font.pixelSize: 12
            font.weight: Font.Black
            font.italic: true
            color: sp.active ? win.inkBlack : "#FFFFFF"
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sp.clicked()
        }
    }

    component VitalGauge: Column {
        id: vg
        required property string title
        required property string valueText
        required property real fillPct
        required property color barColor
        required property color trackColor
        spacing: 5

        Row {
            width: parent.width
            Text { width: parent.width * 0.55; text: vg.title; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Black; font.italic: true; color: win.inkBlack }
            Text { width: parent.width * 0.45; horizontalAlignment: Text.AlignRight; text: vg.valueText; font.family: Dat.Colors.fontUI; font.pixelSize: 13; font.weight: Font.Black; font.italic: true; color: win.accentPink }
        }

        Item {
            width: parent.width
            height: 14
            Rectangle {
                anchors.fill: parent
                color: vg.trackColor
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }
            Rectangle {
                width: Math.max(6, Math.round(parent.width * Math.max(0, Math.min(1, vg.fillPct))))
                height: parent.height
                color: vg.barColor
                Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }
        }
    }

    component TmBlade: Item {
        id: tb
        required property string label
        required property string glyph
        required property bool danger
        signal triggered()
        height: 38
        property real shift: tbMa.containsMouse ? 5 : 0
        Behavior on shift { NumberAnimation { duration: 110; easing.type: Easing.OutExpo } }

        Item {
            x: tb.shift
            width: parent.width; height: parent.height
            Rectangle {
                x: -4; y: 4; width: parent.width; height: parent.height - 2
                color: tb.danger ? "#FF6B8B" : win.accentPink
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }
            Rectangle {
                width: parent.width; height: parent.height - 2
                color: tbMa.containsMouse ? (tb.danger ? "#E11D48" : win.accentPink) : (tb.danger ? "#9F1239" : win.inkBlack)
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.20, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
            }
            Row {
                anchors.centerIn: parent
                spacing: 8
                Text { text: tb.glyph; font.family: Dat.Colors.fontIcons; font.pixelSize: 13; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter }
                Text { text: tb.label; font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.weight: Font.Black; font.italic: true; color: "#FFFFFF"; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea {
                id: tbMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tb.triggered()
            }
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        z: 30

        Keys.onPressed: event => {
            if (filterInput.activeFocus) return;
            var n = win.procList.length;
            if (event.key === Qt.Key_Escape) {
                Sfx.play("cancel");
                Shell.closeTaskManager();
                event.accepted = true;
            } else if (event.key === Qt.Key_Slash) {
                filterInput.forceActiveFocus();
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                if (n > 0) win.selectedIdx = (win.selectedIdx + 1) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
                if (n > 0) win.selectedIdx = (win.selectedIdx - 1 + n) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_Q) {
                win.cycleSort(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_E) {
                win.cycleSort(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_R) {
                Sfx.play("toggle");
                TaskManagerBackend.refresh();
                event.accepted = true;
            } else if (event.key === Qt.Key_Delete) {
                if (win.curProc) {
                    Sfx.play("error");
                    TaskManagerBackend.endTask(win.curProc.pid);
                }
                event.accepted = true;
            }
        }
    }
}

import QtQuick
import QtQuick.Controls
import "../data" as Dat

// Phase 5E: Authentic FeMC Persona 3 Reload Full Monthly Calendar
// - Triggered by pressing Enter inside the 4-stage diagonal Calendar (Alt+C -> Enter)
// - Giant swept rose-pink arc over crisp white canvas, oversized tilted month number,
//   Q/E month switching, real astronomical moon circles, yellow top-right TASKS wedge,
//   and persistent local day plans (calendar_notes.json) in official ATLUS Amrys font!
Window {
    id: win

    title: "P3R Kotone — Monthly Calendar"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.monthlyCalendarOpen
    property int viewYear: new Date().getFullYear()
    property int viewMonth: new Date().getMonth() // 0..11
    property int selectedDay: new Date().getDate()
    property int firstDowOfMonth: new Date(viewYear, viewMonth, 1).getDay()
    property var gridCells: []
    property int notesVersion: 0
    property int monthSlideDir: 1

    readonly property int selectedCellIdx: firstDowOfMonth + selectedDay - 1
    readonly property int selectedCol: selectedCellIdx % 7
    readonly property int selectedRow: Math.floor(selectedCellIdx / 7)

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color canvasWhite: isDh ? "#F2FFF8" : "#FFFFFF"
    readonly property color arcTop: isDh ? "#A7F3D0" : "#FFD5E7"
    readonly property color arcMid: isDh ? "#10B981" : "#FF5A9A"
    readonly property color arcBot: isDh ? "#047857" : "#D91B62"
    readonly property color heroInk: isDh ? "#06291D" : "#260516"
    readonly property color pillPink: isDh ? "#34D399" : "#FF82B2"
    readonly property color triAccent: isDh ? "#4ADE80" : "#C96BFF"
    readonly property color yellowWedge: "#FFF033"
    readonly property color sunRed: "#FF1E3C"
    readonly property color satCyan: "#00F0FF"

    readonly property string selectedDateKey: {
        var m = (viewMonth + 1).toString().padStart(2, "0");
        var d = selectedDay.toString().padStart(2, "0");
        return viewYear + "-" + m + "-" + d;
    }

    readonly property string selectedDateLabel: {
        var dt = new Date(viewYear, viewMonth, selectedDay);
        var wds = ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"];
        return (viewMonth + 1) + "/" + selectedDay + " (" + wds[dt.getDay()] + ")";
    }

    readonly property int selectedWeekday: new Date(viewYear, viewMonth, selectedDay).getDay()

    readonly property var selectedNotes: {
        var _bump = notesVersion;
        var map = CalendarNotes.allNotes;
        return (map && map[selectedDateKey]) ? map[selectedDateKey] : [];
    }

    readonly property int prevMonthNum: viewMonth === 0 ? 12 : viewMonth
    readonly property int nextMonthNum: viewMonth === 11 ? 1 : (viewMonth + 2)

    Connections {
        target: CalendarNotes
        function onNotesChanged() {
            win.notesVersion += 1;
            win.rebuildGrid();
        }
    }

    function rebuildGrid() {
        var now = new Date();
        var todayY = now.getFullYear();
        var todayM = now.getMonth();
        var todayD = now.getDate();

        var firstDow = new Date(viewYear, viewMonth, 1).getDay(); // 0=Sun..6=Sat
        firstDowOfMonth = firstDow;
        var daysInMonth = new Date(viewYear, viewMonth + 1, 0).getDate();
        if (selectedDay > daysInMonth) selectedDay = daysInMonth;

        var notesMap = CalendarNotes.allNotes || {};
        var cells = [];
        for (var i = 0; i < 42; i++) {
            var dayNum = i - firstDow + 1;
            if (dayNum < 1 || dayNum > daysInMonth) {
                cells.push({
                    day: 0,
                    dow: i % 7,
                    dateKey: "",
                    isToday: false,
                    isPast: false,
                    moonKind: 0, // 0=none, 1=quarter/new, 2=full
                    hasNote: false
                });
            } else {
                var dt = new Date(viewYear, viewMonth, dayNum);
                var mStr = (viewMonth + 1).toString().padStart(2, "0");
                var dStr = dayNum.toString().padStart(2, "0");
                var key = viewYear + "-" + mStr + "-" + dStr;

                var isToday = (viewYear === todayY && viewMonth === todayM && dayNum === todayD);
                var isPast = (viewYear < todayY) || (viewYear === todayY && viewMonth < todayM)
                    || (viewYear === todayY && viewMonth === todayM && dayNum < todayD);

                // Astronomical lunar phase markers (Full Moon = glowing green-gold orb!)
                var age = Dat.Time.synodicAge(dt);
                var moonKind = 0;
                if (Math.abs(age - 14.77) < 0.52) moonKind = 2;
                else if (age < 0.55 || age > 28.98 || Math.abs(age - 7.38) < 0.50 || Math.abs(age - 22.15) < 0.50) moonKind = 1;

                cells.push({
                    day: dayNum,
                    dow: i % 7,
                    dateKey: key,
                    isToday: isToday,
                    isPast: isPast,
                    moonKind: moonKind,
                    hasNote: Boolean(notesMap[key] && notesMap[key].length > 0)
                });
            }
        }
        gridCells = cells;
    }

    function shiftMonth(delta) {
        monthSlideDir = delta >= 0 ? 1 : -1;
        var m = viewMonth + delta;
        var y = viewYear;
        if (m < 0) { m = 11; y -= 1; }
        else if (m > 11) { m = 0; y += 1; }
        viewYear = y;
        viewMonth = m;
        var maxD = new Date(viewYear, viewMonth + 1, 0).getDate();
        if (selectedDay > maxD) selectedDay = maxD;
        rebuildGrid();
        Sfx.play("cursor_shop");
        monthSlideAnim.restart();
    }

    function shiftDay(delta) {
        var dt = new Date(viewYear, viewMonth, selectedDay + delta);
        var monthChanged = (dt.getMonth() !== viewMonth || dt.getFullYear() !== viewYear);
        if (monthChanged) {
            monthSlideDir = delta >= 0 ? 1 : -1;
        }
        viewYear = dt.getFullYear();
        viewMonth = dt.getMonth();
        selectedDay = dt.getDate();
        Sfx.play("calendar_day");
        triPopAnim.restart();
        if (monthChanged) {
            rebuildGrid();
            monthSlideAnim.restart();
        }
    }

    function jumpToDateKey(dateKey) {
        var parts = dateKey.split("-");
        if (parts.length !== 3) return;
        viewYear = parseInt(parts[0], 10);
        viewMonth = parseInt(parts[1], 10) - 1;
        selectedDay = parseInt(parts[2], 10);
        rebuildGrid();
        triPopAnim.restart();
        monthSlideAnim.restart();
    }

    function jumpToday() {
        var now = new Date();
        viewYear = now.getFullYear();
        viewMonth = now.getMonth();
        selectedDay = now.getDate();
        rebuildGrid();
        triPopAnim.restart();
        monthSlideAnim.restart();
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x;
        win.y = geo.y;
        win.width = geo.width;
        win.height = geo.height;

        var now = new Date();
        viewYear = now.getFullYear();
        viewMonth = now.getMonth();
        selectedDay = now.getDate();
        rebuildGrid();

        rootWrap.slideX = -48;
        rootWrap.opacity = 0.0;
        closeAnim.stop();
        win.show();
        win.raise();
        openAnim.restart();
        focusTimer.restart();
    }

    onIsOpenChanged: {
        if (isOpen) openNow();
        else {
            openAnim.stop();
            closeAnim.restart();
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

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: rootWrap; property: "slideX"; to: 0; duration: 240; easing.type: Easing.OutExpo }
        NumberAnimation { target: rootWrap; property: "opacity"; to: 1.0; duration: 180; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: rootWrap; property: "slideX"; to: 42; duration: 150; easing.type: Easing.InCubic }
            NumberAnimation { target: rootWrap; property: "opacity"; to: 0.0; duration: 130 }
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

    // Directional Month-Switch Interpolation (big month number + grid slide smoothly on Q/E!)
    ParallelAnimation {
        id: monthSlideAnim
        NumberAnimation { target: bigMonthTxt; property: "slideX"; from: win.monthSlideDir * 68; to: 0; duration: 220; easing.type: Easing.OutExpo }
        NumberAnimation { target: bigMonthTxt; property: "opacity"; from: 0.25; to: 1.0; duration: 170; easing.type: Easing.OutQuad }
        NumberAnimation { target: bigMonthTxt; property: "scale"; from: 0.90; to: 1.0; duration: 210; easing.type: Easing.OutBack }
        NumberAnimation { target: gridSlide; property: "slideX"; from: win.monthSlideDir * 52; to: 0; duration: 225; easing.type: Easing.OutExpo }
        NumberAnimation { target: gridSlide; property: "opacity"; from: 0.30; to: 1.0; duration: 175; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: triPopAnim
        NumberAnimation { target: floatingSelTri; property: "scale"; from: 0.84; to: 1.0; duration: 165; easing.type: Easing.OutBack }
    }

    Item {
        id: rootWrap
        anchors.fill: parent
        opacity: 0.0
        property real slideX: -48
        transform: Translate { x: rootWrap.slideX }

        // 1. Pure Crisp White Right-Hand Canvas
        Rectangle {
            anchors.fill: parent
            color: win.canvasWhite
        }

        // 2. Giant Swept FeMC Rose-Pink Circular Arc covering the left ~68% of the screen!
        Rectangle {
            id: pinkArc
            width: Math.round(win.height * 1.92)
            height: width
            radius: width * 0.5
            x: Math.round(win.width * 0.70) - width
            y: Math.round(win.height * 0.08) - Math.round(height * 0.44)
            antialiasing: true
            gradient: Gradient {
                GradientStop { position: 0.0; color: win.arcTop }
                GradientStop { position: 0.42; color: win.arcMid }
                GradientStop { position: 1.0; color: win.arcBot }
            }
        }

        // 2b. Top-Left P3R Rising Translucent Bubbles (pure GPU circles, 0% idle when closed!)
        Item {
            id: bubbleZone
            x: 0
            y: 0
            width: Math.round(win.width * 0.42)
            height: Math.round(win.height * 0.44)
            clip: true

            Repeater {
                model: [
                    { bx: 0.06, sz: 44, dur: 5200, op: 0.24, sway: 14 },
                    { bx: 0.14, sz: 22, dur: 3800, op: 0.34, sway: -10 },
                    { bx: 0.21, sz: 62, dur: 6600, op: 0.18, sway: 18 },
                    { bx: 0.30, sz: 18, dur: 3400, op: 0.38, sway: -12 },
                    { bx: 0.38, sz: 34, dur: 4700, op: 0.26, sway: 12 },
                    { bx: 0.48, sz: 52, dur: 5900, op: 0.20, sway: -16 },
                    { bx: 0.57, sz: 26, dur: 4100, op: 0.32, sway: 10 },
                    { bx: 0.66, sz: 16, dur: 3200, op: 0.36, sway: -9 },
                    { bx: 0.74, sz: 40, dur: 5500, op: 0.22, sway: 14 },
                    { bx: 0.10, sz: 28, dur: 4500, op: 0.28, sway: -11 },
                    { bx: 0.26, sz: 14, dur: 3100, op: 0.40, sway: 8 },
                    { bx: 0.43, sz: 20, dur: 3900, op: 0.30, sway: -10 }
                ]
                delegate: Rectangle {
                    required property var modelData
                    required property int index

                    width: modelData.sz
                    height: modelData.sz
                    radius: modelData.sz * 0.5
                    color: "#22FFFFFF"
                    border.color: "#AAFFFFFF"
                    border.width: modelData.sz > 36 ? 2 : 1.5
                    antialiasing: true
                    opacity: modelData.op

                    property real riseY: bubbleZone.height + modelData.sz
                    property real swayX: 0
                    x: Math.round(bubbleZone.width * modelData.bx) + swayX
                    y: riseY

                    // Inner specular highlight dot
                    Rectangle {
                        x: parent.width * 0.22
                        y: parent.height * 0.20
                        width: Math.max(4, parent.width * 0.22)
                        height: width
                        radius: width * 0.5
                        color: "#88FFFFFF"
                        antialiasing: true
                    }

                    NumberAnimation on riseY {
                        running: win.visible && win.isOpen
                        from: bubbleZone.height + modelData.sz + (index * 28)
                        to: -modelData.sz - 20
                        duration: modelData.dur
                        loops: Animation.Infinite
                    }

                    SequentialAnimation on swayX {
                        running: win.visible && win.isOpen
                        loops: Animation.Infinite
                        NumberAnimation { to: modelData.sway; duration: Math.round(modelData.dur * 0.5); easing.type: Easing.InOutSine }
                        NumberAnimation { to: -modelData.sway; duration: Math.round(modelData.dur * 0.5); easing.type: Easing.InOutSine }
                    }
                }
            }
        }

        // Subtle geometric triangle shards on the white lower-right corner (exact FeMC screenshot motif!)
        Canvas {
            anchors.fill: parent
            opacity: 0.14
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.fillStyle = win.isDh ? "#34D399" : "#FF82B2";
                var pts = [
                    [0.64, 0.78, 0.70, 0.72, 0.69, 0.84],
                    [0.72, 0.86, 0.79, 0.79, 0.82, 0.91],
                    [0.83, 0.73, 0.89, 0.68, 0.90, 0.78],
                    [0.57, 0.90, 0.63, 0.85, 0.65, 0.96]
                ];
                for (var i = 0; i < pts.length; i++) {
                    var p = pts[i];
                    ctx.beginPath();
                    ctx.moveTo(width * p[0], height * p[1]);
                    ctx.lineTo(width * p[2], height * p[3]);
                    ctx.lineTo(width * p[4], height * p[5]);
                    ctx.closePath();
                    ctx.fill();
                }
            }
        }

        // 3. Top-Left Oversized "CALENDAR" + Year
        Item {
            x: -6
            y: 6
            width: 420
            height: 92

            Text {
                text: "CALENDAR"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 66
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: -2
                color: "#FFFFFF"
                opacity: 0.92
            }
            Text {
                x: 204
                y: 60
                text: win.viewYear.toString()
                font.family: Dat.Colors.fontUI
                font.pixelSize: 22
                font.weight: Font.ExtraBold
                font.italic: true
                font.letterSpacing: 3
                color: "#FFFFFF"
                opacity: 0.88
            }
        }

        // 4. Giant Tilted Month Number + Q/E Switchers
        Item {
            id: monthHeader
            x: Math.round(win.width * 0.06)
            y: 0
            width: Math.round(win.width * 0.56)
            height: Math.round(win.height * 0.25)

            // Previous Month (Q)
            Row {
                anchors.right: bigMonthTxt.left
                anchors.rightMargin: 28
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 24
                spacing: 12

                Text {
                    text: win.prevMonthNum.toString()
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 68
                    font.weight: Font.Black
                    font.italic: true
                    color: win.heroInk
                    opacity: 0.85
                    anchors.verticalCenter: parent.verticalCenter
                }

                Rectangle {
                    width: 34; height: 34; radius: 4
                    color: prevMoMa.containsMouse ? win.heroInk : "#FFFFFF"
                    border.color: win.heroInk
                    border.width: 2
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: "Q"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 18
                        font.weight: Font.Black
                        color: prevMoMa.containsMouse ? "#FFFFFF" : win.heroInk
                    }
                    MouseArea {
                        id: prevMoMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.shiftMonth(-1)
                    }
                }
            }

            // Massive Tilted Active Month Number
            Text {
                id: bigMonthTxt
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: -20
                y: -34
                property real slideX: 0
                text: (win.viewMonth + 1).toString()
                font.family: Dat.Colors.fontUI
                font.pixelSize: Math.min(220, Math.round(win.height * 0.27))
                font.weight: Font.Black
                font.italic: true
                color: win.heroInk
                transform: [
                    Translate { x: bigMonthTxt.slideX },
                    Rotation { angle: -5 }
                ]
            }

            // Next Month (E)
            Row {
                anchors.left: bigMonthTxt.right
                anchors.leftMargin: 22
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 24
                spacing: 12

                Rectangle {
                    width: 34; height: 34; radius: 4
                    color: nextMoMa.containsMouse ? win.heroInk : "#FFFFFF"
                    border.color: win.heroInk
                    border.width: 2
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: "E"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 18
                        font.weight: Font.Black
                        color: nextMoMa.containsMouse ? "#FFFFFF" : win.heroInk
                    }
                    MouseArea {
                        id: nextMoMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.shiftMonth(1)
                    }
                }

                Text {
                    text: win.nextMonthNum.toString()
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 68
                    font.weight: Font.Black
                    font.italic: true
                    color: win.heroInk
                    opacity: 0.85
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        // 5. Full 7-Column Monthly Grid inside the Pink Arc
        Item {
            id: gridContainer
            x: Math.round(win.width * 0.065)
            y: Math.round(win.height * 0.255)
            width: Math.round(win.width * 0.45)
            height: Math.round(win.height * 0.62)

            property real cellW: width / 7
            property real cellH: (height - 46) / 6

            // Weekday Header Row (SUN red, MON-FRI white, SAT cyan, smoothly gliding active weekday badge!)
            Item {
                id: dowRow
                width: parent.width
                height: 36

                // Smoothly gliding slanted dark-plum badge behind active weekday
                Rectangle {
                    id: dowGlideBadge
                    x: win.selectedWeekday * gridContainer.cellW + 4
                    y: 4
                    width: gridContainer.cellW - 8
                    height: 28
                    color: win.heroInk
                    antialiasing: true
                    Behavior on x { NumberAnimation { duration: 170; easing.type: Easing.OutExpo } }
                    transform: Matrix4x4 {
                        matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
                    }
                }

                Row {
                    anchors.fill: parent
                    Repeater {
                        model: ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"]
                        delegate: Item {
                            required property string modelData
                            required property int index
                            width: gridContainer.cellW
                            height: 36
                            property bool isSelDow: win.selectedWeekday === index

                            Text {
                                anchors.centerIn: parent
                                text: modelData
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 18
                                font.weight: Font.Black
                                color: parent.isSelDow
                                    ? "#FFFFFF"
                                    : (index === 0 ? win.sunRed : (index === 6 ? win.satCyan : "#FFFFFF"))
                                Behavior on color { ColorAnimation { duration: 120 } }
                            }
                        }
                    }
                }
            }

            // 6x7 Day Cells Grid + Smoothly Gliding Sharp Angled Selected-Day Triangle!
            Item {
                id: gridSlide
                y: 44
                width: parent.width
                height: parent.height - 44
                property real slideX: 0
                transform: Translate { x: gridSlide.slideX }

                // Single gliding P3R triangle cursor interpolating smoothly between selected dates!
                Canvas {
                    id: floatingSelTri
                    x: win.selectedCol * gridContainer.cellW
                    y: win.selectedRow * gridContainer.cellH
                    width: gridContainer.cellW
                    height: gridContainer.cellH
                    z: 1
                    Behavior on x { NumberAnimation { duration: 175; easing.type: Easing.OutExpo } }
                    Behavior on y { NumberAnimation { duration: 175; easing.type: Easing.OutExpo } }
                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.fillStyle = win.triAccent;
                        ctx.beginPath();
                        ctx.moveTo(width * 0.54, height * 0.08);
                        ctx.lineTo(width * 0.92, height * 0.76);
                        ctx.lineTo(width * 0.10, height * 0.88);
                        ctx.closePath();
                        ctx.fill();
                    }
                }

                Grid {
                    anchors.fill: parent
                    columns: 7
                    z: 2

                    Repeater {
                        model: win.gridCells
                        delegate: Item {
                            id: dayCell
                            required property var modelData
                            width: gridContainer.cellW
                            height: gridContainer.cellH
                            property bool isValid: modelData.day > 0
                            property bool isSelected: isValid && modelData.day === win.selectedDay

                            // Lunar Phase Circle (translucent on Quarter/New, glowing yellow-green orb on Full Moon!)
                            Rectangle {
                                visible: dayCell.isValid && dayCell.modelData.moonKind > 0
                                anchors.centerIn: parent
                                width: Math.min(parent.width, parent.height) * 0.72
                                height: width
                                radius: width * 0.5
                                color: dayCell.modelData.moonKind === 2 ? "#AA98D828" : "#30FFFFFF"
                                border.color: dayCell.modelData.moonKind === 2 ? "#E8FF4D" : "#55FFFFFF"
                                border.width: dayCell.modelData.moonKind === 2 ? 2 : 1.5
                                antialiasing: true
                            }

                            // Tiny "TODAY" badge above today's number
                            Text {
                                visible: dayCell.isValid && dayCell.modelData.isToday
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 2
                                text: "TODAY"
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 10
                                font.weight: Font.Black
                                font.letterSpacing: 0.6
                                color: "#FFFFFF"
                            }

                            // Day Number
                            Text {
                                visible: dayCell.isValid
                                anchors.centerIn: parent
                                text: dayCell.modelData.day.toString()
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: Math.min(34, Math.round(gridContainer.cellH * 0.44))
                                font.weight: Font.ExtraBold
                                font.italic: true
                                opacity: (!dayCell.isSelected && dayCell.modelData.isPast) ? 0.52 : 1.0
                                color: dayCell.isSelected
                                    ? win.heroInk
                                    : (dayCell.modelData.dow === 0
                                        ? win.sunRed
                                        : (dayCell.modelData.dow === 6 ? win.satCyan : "#FFFFFF"))
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }

                            // White Event Dot underneath any day with saved notes/plans!
                            Rectangle {
                                visible: dayCell.isValid && dayCell.modelData.hasNote
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 6
                                width: 7
                                height: 7
                                radius: 3.5
                                color: "#FFFFFF"
                                antialiasing: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: dayCell.isValid
                                cursorShape: dayCell.isValid ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    win.selectedDay = dayCell.modelData.day;
                                    triPopAnim.restart();
                                    keyScope.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }
        }

        // 6. Top-Right Yellow Diagonal Wedge ("TASKS" — exact P3R Part-Time JOBS aesthetic!)
        Canvas {
            anchors.top: parent.top
            anchors.right: parent.right
            width: Math.round(win.width * 0.36)
            height: 124
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                ctx.fillStyle = win.yellowWedge;
                ctx.beginPath();
                ctx.moveTo(0, 0);
                ctx.lineTo(width, 0);
                ctx.lineTo(width, height);
                ctx.lineTo(width * 0.24, height * 0.72);
                ctx.closePath();
                ctx.fill();
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.top: parent.top
                anchors.topMargin: -4
                spacing: 8

                Text {
                    text: "Upcoming"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 15
                    font.weight: Font.Black
                    color: win.heroInk
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: 4
                }

                Text {
                    text: "TASKS"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 78
                    font.weight: Font.Black
                    font.italic: true
                    font.letterSpacing: -3
                    color: win.heroInk
                }
            }
        }

        // 7. Stacked Upcoming Task Cards under the Yellow Wedge
        Column {
            anchors.right: parent.right
            anchors.rightMargin: 20
            y: 120
            width: Math.round(win.width * 0.27)
            spacing: 8

            Repeater {
                model: CalendarNotes.upcomingPlans
                delegate: Item {
                    id: taskCard
                    required property var modelData
                    width: parent.width
                    height: 54

                    Rectangle {
                        anchors.fill: parent
                        color: taskMa.containsMouse ? win.arcBot : win.heroInk
                        border.color: win.pillPink
                        border.width: taskMa.containsMouse ? 2 : 0
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 12

                        Rectangle {
                            width: 52
                            height: 24
                            color: win.pillPink
                            anchors.verticalCenter: parent.verticalCenter

                            Text {
                                anchors.centerIn: parent
                                text: taskCard.modelData.shortDate
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 12
                                font.weight: Font.Black
                                color: win.heroInk
                            }
                        }

                        Text {
                            width: parent.width - 70
                            anchors.verticalCenter: parent.verticalCenter
                            text: taskCard.modelData.text
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 15
                            font.weight: Font.Bold
                            font.italic: true
                            elide: Text.ElideRight
                            color: "#FFFFFF"
                        }
                    }

                    MouseArea {
                        id: taskMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.jumpToDateKey(taskCard.modelData.dateKey)
                    }
                }
            }

            Text {
                visible: CalendarNotes.upcomingPlans.length === 0
                text: "No upcoming tasks yet"
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 15
                color: "#9A8F95"
                renderType: Text.NativeRendering
            }
        }

        // 8. Middle-Right Selected Date Pill + Day Plans List + Quick Add Input
        Column {
            x: Math.round(win.width * 0.65)
            y: Math.round(win.height * 0.50)
            width: Math.round(win.width * 0.31)
            spacing: 12

            // Pink Date Pill ("12/27 (Su)")
            Rectangle {
                width: 180
                height: 32
                color: win.pillPink

                Text {
                    anchors.centerIn: parent
                    text: win.selectedDateLabel
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    renderType: Text.NativeRendering
                    color: win.heroInk
                }
            }

            // Empty State ("• Nothing in particular" — exact P3R line!)
            Text {
                visible: win.selectedNotes.length === 0
                text: "•  Nothing in particular"
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 21
                renderType: Text.NativeRendering
                color: "#9C9499"
            }

            // Saved Notes for Selected Day
            Repeater {
                model: win.selectedNotes
                delegate: Item {
                    required property string modelData
                    required property int index
                    width: parent.width
                    height: 30

                    Text {
                        anchors.left: parent.left
                        anchors.right: delNoteBtn.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: "•  " + modelData
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 21
                        renderType: Text.NativeRendering
                        elide: Text.ElideRight
                        color: win.heroInk
                    }

                    Rectangle {
                        id: delNoteBtn
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24; height: 24; radius: 3
                        color: delMa.containsMouse ? win.sunRed : "#18000000"

                        Text {
                            anchors.centerIn: parent
                            text: "\ue8bb"
                            font.family: Dat.Colors.fontIcons
                            font.pixelSize: 9
                            color: delMa.containsMouse ? "#FFFFFF" : win.heroInk
                        }

                        MouseArea {
                            id: delMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: CalendarNotes.removeNote(win.selectedDateKey, index)
                        }
                    }
                }
            }

            // Clean Inline Add-Plan Input
            Rectangle {
                width: parent.width
                height: 38
                color: "#12260516"
                border.color: noteInput.activeFocus ? win.arcMid : "#33260516"
                border.width: noteInput.activeFocus ? 2 : 1

                TextInput {
                    id: noteInput
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 44
                    verticalAlignment: Text.AlignVCenter
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 17
                    renderType: Text.NativeRendering
                    color: win.heroInk
                    selectionColor: win.pillPink

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "Add a plan for " + win.selectedDateLabel + "..."
                        font: noteInput.font
                        color: "#88260516"
                        visible: noteInput.text === "" && !noteInput.activeFocus
                    }

                    Keys.onReturnPressed: {
                        if (noteInput.text.trim() !== "") {
                            CalendarNotes.addNote(win.selectedDateKey, noteInput.text);
                            noteInput.text = "";
                        }
                        keyScope.forceActiveFocus();
                    }
                    Keys.onEscapePressed: {
                        noteInput.text = "";
                        keyScope.forceActiveFocus();
                    }
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.rightMargin: 4
                    width: 30; height: 30
                    color: addNoteMa.containsMouse ? win.arcBot : win.heroInk

                    Text {
                        anchors.centerIn: parent
                        text: "+"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 18
                        font.weight: Font.Black
                        color: "#FFFFFF"
                    }

                    MouseArea {
                        id: addNoteMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (noteInput.text.trim() !== "") {
                                CalendarNotes.addNote(win.selectedDateKey, noteInput.text);
                                noteInput.text = "";
                            } else {
                                noteInput.forceActiveFocus();
                            }
                        }
                    }
                }
            }
        }

        // Keyboard Controller (Q/E months, Arrows days, Space today, Esc back to 4-stage Calendar!)
        FocusScope {
            id: keyScope
            anchors.fill: parent
            focus: true
            z: 30

            Keys.onPressed: event => {
                if (noteInput.activeFocus) return;
                if (event.key === Qt.Key_Escape) {
                    Sfx.play("cancel");
                    Shell.closeMonthlyCalendar();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Q) {
                    win.shiftMonth(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_E) {
                    win.shiftMonth(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Left) {
                    win.shiftDay(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Right) {
                    win.shiftDay(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up) {
                    win.shiftDay(-7);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down) {
                    win.shiftDay(7);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Home) {
                    win.jumpToday();
                    event.accepted = true;
                }
            }
        }
    }
}

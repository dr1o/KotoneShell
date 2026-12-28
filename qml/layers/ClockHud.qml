import QtQuick
import "../data" as Dat

// Phase 5: On-Demand Top-Left Official ATLUS P3R Clock HUD
// - Powered by real ATLUS T_UI_Field_Day_00 sprites (30 glowing 3D moons, WEEKDAY/WEEKEND/DARKHOUR, triangle)
//   and native D3D11 underwater wave + S-wave letter-refraction shader (clock_wave.frag.qsb)
// - Lazy-loaded ONLY while summoned (Alt+Q with Kotone, or Alt+T 4s click-through quick-peek); 0 MB idle!
Window {
    id: win

    title: "P3R Kotone — Clock HUD"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool | Qt.WindowDoesNotAcceptFocus
    color: "transparent"
    visible: false

    width: 472
    height: 152

    property bool kotoneMode: Shell.dialogueHubOpen && Shell.dialogueSubMode === "" && !Shell.calendarOpen
    property bool peekMode: Shell.clockPeekOpen && !kotoneMode
    property bool shouldShow: kotoneMode || Shell.clockPeekOpen

    signal closedCompletely()

    // Live 24-hour clock refreshed every 1s while visible
    property var clockNow: new Date()
    readonly property string timeStr: {
        var h = clockNow.getHours().toString().padStart(2, "0");
        var m = clockNow.getMinutes().toString().padStart(2, "0");
        return h + ":" + m;
    }
    readonly property string dateSlash: (clockNow.getMonth() + 1) + "/" + clockNow.getDate()
    readonly property string dayShort: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][clockNow.getDay()]
    readonly property bool isWeekend: clockNow.getDay() === 0 || clockNow.getDay() === 6
    readonly property string timeOfDayLabel: {
        if (Dat.Colors.darkHour) return "Dark Hour";
        var h = clockNow.getHours();
        if (h < 6) return "Late Night";
        if (h < 9) return "Early Morning";
        if (h < 12) return "Morning";
        if (h < 14) return "Lunch Time";
        if (h < 16) return "Afternoon";
        if (h < 18) return "After School";
        if (h < 22) return "Evening";
        return "Late Night";
    }
    readonly property int moonIndex: {
        var age = Dat.Time.synodicAge(clockNow);
        var idx = Math.floor((age / Dat.Time.synodicMonth) * 30.0) % 30;
        return Math.max(0, Math.min(29, idx));
    }
    readonly property string moonFile: {
        var s = moonIndex < 10 ? ("0" + moonIndex) : ("" + moonIndex);
        return AssetsBaseUrl + "hud/moon_" + s + ".png";
    }
    readonly property string wordFile: {
        if (Dat.Colors.darkHour) return AssetsBaseUrl + "hud/word_darkhour.png";
        return AssetsBaseUrl + (isWeekend ? "hud/word_weekend.png" : "hud/word_weekday.png");
    }
    readonly property string triFile: AssetsBaseUrl + (Dat.Colors.darkHour ? "hud/triangle_dh.png" : "hud/triangle_pink.png")

    // Exact FeMC Reloaded Config.json sub-label tint vs Dark Hour neon lime
    readonly property color subTextCol: Dat.Colors.darkHour ? "#5CFF4D" : "#FFD6AE"
    readonly property color subOutlineCol: Dat.Colors.darkHour ? "#06260A" : "#3E0822"

    Timer {
        id: raiseTimer
        interval: 65
        repeat: false
        onTriggered: {
            if (win.visible && win.shouldShow) {
                if (win.peekMode) WindowHelper.showPassiveOsd(win);
                else WindowHelper.raiseInteractiveNoFocus(win);
            }
        }
    }

    Connections {
        target: Shell
        function onDialogueActivated() {
            if (win.visible && win.shouldShow) {
                if (win.peekMode) WindowHelper.showPassiveOsd(win);
                else WindowHelper.raiseInteractiveNoFocus(win);
            }
        }
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x + 16;
        win.y = geo.y + 12;
        win.clockNow = new Date();

        hudRoot.slideX = -(win.width + 32);

        closeAnim.stop();
        win.show();
        if (win.peekMode) {
            // 100% click-through over any fullscreen app or game!
            WindowHelper.showPassiveOsd(win);
            Sfx.play("peek_hud");
            peekAutoHide.restart();
        } else {
            WindowHelper.raiseInteractiveNoFocus(win);
            peekAutoHide.stop();
        }
        raiseTimer.restart();
        openAnim.restart();
    }

    onShouldShowChanged: {
        if (shouldShow) {
            openNow();
        } else {
            peekAutoHide.stop();
            openAnim.stop();
            closeAnim.restart();
        }
    }

    onPeekModeChanged: {
        if (win.visible && win.shouldShow) {
            if (peekMode) {
                WindowHelper.showPassiveOsd(win);
                peekAutoHide.restart();
            } else {
                peekAutoHide.stop();
            }
        }
    }

    Timer {
        id: clockTick
        interval: 1000
        repeat: true
        running: win.visible && win.shouldShow
        onTriggered: win.clockNow = new Date()
    }

    Timer {
        id: peekAutoHide
        interval: 4000
        repeat: false
        onTriggered: {
            if (Shell.clockPeekOpen) {
                Shell.closeClockPeek();
            }
        }
    }

    NumberAnimation {
        id: openAnim
        target: hudRoot
        property: "slideX"
        to: 0
        duration: Dat.Motion.ms(220)
        easing.type: Easing.OutQuint
    }

    SequentialAnimation {
        id: closeAnim
        NumberAnimation {
            target: hudRoot
            property: "slideX"
            to: -(win.width + 32)
            duration: Dat.Motion.exitMs(200)
            easing.type: Easing.InCubic
        }
        ScriptAction {
            script: {
                if (!win.shouldShow) {
                    win.hide();
                    win.closedCompletely();
                }
            }
        }
    }

    Item {
        id: hudRoot
        anchors.fill: parent
        property real slideX: -(win.width + 32)
        transform: Translate { x: hudRoot.slideX }

        // Hidden source texture for official ATLUS WEEKDAY / WEEKEND / DARKHOUR word-art
        Image {
            id: wordSource
            width: 472
            height: 120
            source: win.wordFile
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: false
            layer.enabled: true
            layer.smooth: true
        }

        // Native D3D11 Underwater Wave + Horizontal S-Wave Letter-Refraction Shader!
        ShaderEffect {
            id: waveShader
            anchors.fill: parent
            property variant uWordTex: wordSource
            property real uTime: 0.0
            property real uDarkHour: Dat.Colors.darkHour ? 1.0 : 0.0

            Behavior on uDarkHour {
                NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
            }

            // Strictly gated on win.visible for DWM alpha safety & 0% idle GPU!
            NumberAnimation on uTime {
                running: win.visible && win.shouldShow
                from: 0.0
                to: 62.831853
                duration: 62832
                loops: Animation.Infinite
            }

            fragmentShader: "../shaders/clock_wave.frag.qsb"
        }

        // Foreground Hero Layer: Big 24h Clock + Official ▼ Day + Glowing 3D Moon + Date/Phase
        Row {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -4
            spacing: 14
            z: 5

            // Left: Big 24h Hero Clock + Sub-line ("12/27 · Evening")
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: -6

                Row {
                    spacing: 8

                    // Crisp 24-hour hero clock ("19:26") with subtle drop shadow
                    Item {
                        width: clockTxt.implicitWidth
                        height: clockTxt.implicitHeight

                        Text {
                            x: 2; y: 2
                            text: win.timeStr
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 52
                            font.weight: Font.ExtraBold
                            color: "#8818020F"
                        }
                        Text {
                            id: clockTxt
                            text: win.timeStr
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 52
                            font.weight: Font.ExtraBold
                            color: "#FFFFFF"
                        }
                    }

                    // Official ATLUS downward ▼ triangle with weekday breaking slightly past left edge ("Thu"/"Sun")
                    Item {
                        width: 68
                        height: 46
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 2

                        Image {
                            anchors.fill: parent
                            source: win.triFile
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 7
                            anchors.top: parent.top
                            anchors.topMargin: 2
                            text: win.dayShort
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 23
                            font.weight: Font.ExtraBold
                            font.letterSpacing: -0.6
                            color: "#FFFFFF"
                        }
                    }
                }

                // Clean sub-line ("12/27  ·  Evening" or "12/27  ·  Dark Hour") with authentic dark outline!
                Item {
                    width: subTxt.implicitWidth + 4
                    height: subTxt.implicitHeight + 2
                    anchors.horizontalCenter: parent.horizontalCenter

                    Text {
                        id: subTxt
                        anchors.centerIn: parent
                        text: win.dateSlash + "   " + win.timeOfDayLabel
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 21
                        font.weight: Font.Bold
                        color: win.subTextCol
                        style: Text.Outline
                        styleColor: win.subOutlineCol
                    }
                }
            }

            // Right: Official ATLUS Glowing 3D Moon (1 of 30 real lunar phases!)
            Image {
                width: 82
                height: 82
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2
                source: win.moonFile
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
            }
        }

        // Clickable ONLY when summoned alongside Kotone -> opens your 4-Stage Calendar!
        MouseArea {
            anchors.fill: parent
            enabled: win.kotoneMode
            cursorShape: win.kotoneMode ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: Shell.openCalendarFromDialogue()
        }
    }
}

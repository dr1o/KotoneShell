import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import "../data" as Dat
import "../widgets" as Wid

// Phase B UI #1: Authentic FeMC Reloaded Dialogue Hub + Kinetic SEES Pinwheel Backdrop
// - Full non-fullscreen transparent canvas (height - 2px so Wallpaper Engine NEVER pauses)
// - Behind Fuuka, Kotone & choice box: solid bright pink diagonal ribbon + opposing spikes + S.E.E.S. circle
// - Compact 4-item Root Dialogue Tree -> clean sub-menus (fixes bottom clipping completely!)
// - Global Unified SFX Standard: cursor_menu (Sys_Cursor), confirm_1 (ok_1), confirm_2 (ok_2), cancel (error)
Window {
    id: win

    title: "P3R Kotone — Dialogue Hub"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.dialogueHubOpen
    property string subMode: Shell.dialogueSubMode
    property bool allowAutoClose: false
    property string menuPage: "root" // "root" | "system" | "schedule" | "power"
    property int currentIndex: 0
    property int savedRootIndex: 0
    property int eyeFrame: 1 // 1=open, 2=half, 3=closed

    signal closedCompletely()

    property int lineSeed: 0

    function pickLine(arr) {
        if (!arr || arr.length === 0) return "";
        return arr[win.lineSeed % arr.length];
    }

    readonly property var rootChoices: [
        {
            id: "search",
            label: "Search & Launch",
            prompt: win.pickLine([
                "Looking for an app, file, or command, Kotone? Let's open the launcher!",
                "Full system scan is ready! Tell me what you need and I'll lock right onto it!",
                "Need to launch something? You can also just start typing anytime!"
            ])
        },
        {
            id: "system",
            label: "System & Tools",
            prompt: win.pickLine([
                "Configs, Network, System Analysis, and Clipboard — all your S.E.E.S. utilities are right here!",
                "Need to adjust audio, display, Wi-Fi, or inspect processes? Let's dive into System & Tools!",
                "All system terminals are online, Kotone. Which tool do you want to open?"
            ])
        },
        {
            id: "schedule",
            label: "Schedule & Mail",
            prompt: Notifications.unreadCount > 0
                ? win.pickLine([
                    "Heads up, Kotone — you've got " + Notifications.unreadCount + " unread notifications waiting, plus your calendar!",
                    "Incoming transmissions! Check your Mail (" + Notifications.unreadCount + " unread) or review the Full Moon calendar!"
                ])
                : win.pickLine([
                    "All quiet on the comms channel! Want to check your Mail inbox or the Calendar?",
                    "Let's keep an eye on your notifications and how close we are to the next Full Moon!"
                ])
        },
        {
            id: "power",
            label: "Power Options",
            prompt: win.pickLine([
                "Getting ready to call it a night, Kotone? You worked really hard today!",
                "Wrapping up for now? Sleep, Restart, Shut Down, or Lock Screen — just say the word!",
                "Taking a breather? Let me know how you'd like to power down the terminal."
            ])
        }
    ]

    readonly property var systemChoices: [
        {
            id: "audio",
            label: "Configs",
            prompt: "Adjust volume, per-app mixer, 144 Hz refresh rate, power mode, Dark Hour schedule, and keybinds!"
        },
        {
            id: "network",
            label: "Network & Bluetooth",
            prompt: "I'm picking up strong wireless signals nearby! Let's check Wi-Fi, Bluetooth, LAN, or Cloudflare WARP."
        },
        {
            id: "taskman",
            label: "System Analysis",
            prompt: "Running a deep scan on CPU, RAM, and GPU! Let's inspect active processes."
        },
        {
            id: "clipboard",
            label: "Clipboard & Memos",
            prompt: "Opening your Clipboard Vault & Quick Memos — everything you copied is neatly organized!"
        }
    ]

    readonly property var scheduleChoices: [
        {
            id: "mail",
            label: Notifications.unreadCount > 0
                ? ("Check Mail (" + Notifications.unreadCount + ")")
                : "Check Mail & Notifications",
            prompt: Notifications.unreadCount > 0
                ? ("You've got " + Notifications.unreadCount + " unread messages waiting in your inbox, Kotone!")
                : "All quiet on the comms channel — your inbox is totally clear right now!"
        },
        {
            id: "calendar",
            label: "Check the Calendar",
            prompt: "Let's check the calendar and your daily notes! Gotta keep an eye on the next Full Moon."
        }
    ]

    readonly property var powerChoices: [
        { id: "sleep",    label: "Sleep",       prompt: "Rest up for a bit! I'll keep everything tucked away until you're back." },
        { id: "restart",  label: "Restart",     prompt: "Got it! A quick reboot should have everything running fresh again." },
        { id: "shutdown", label: "Shut Down",   prompt: "Alright! Goodnight, Kotone — I'll shut everything down nice and safely." },
        { id: "lock",     label: "Lock Screen", prompt: "Locking the terminal down! Nobody's getting past me while you're away." }
    ]

    readonly property var activeChoices: {
        if (menuPage === "system") return systemChoices;
        if (menuPage === "schedule") return scheduleChoices;
        if (menuPage === "power") return powerChoices;
        return rootChoices;
    }

    readonly property string activePrompt: {
        if (subMode === "search") return "Go ahead and browse or search — I'll stay right here!";
        if (subMode === "audio") return "Adjusting your configs? Take your time!";
        var list = activeChoices;
        if (currentIndex >= 0 && currentIndex < list.length) {
            return list[currentIndex].prompt;
        }
        return Dat.Time.phaseName === "DARK HOUR"
            ? "The Dark Hour is here... What's our next move?"
            : "What should we do next?";
    }

    // Exact FeMC Reloaded Config.json text palette (+ hue-rotated Dark Hour Emerald twin)
    readonly property string themeSuffix: Dat.Colors.darkHour ? "dh" : "pink"
    readonly property color speakerInk: Dat.Colors.darkHour ? "#A6D4C2" : "#D6BE9C"
    readonly property color bodyInk: Dat.Colors.darkHour ? "#B4CFC4" : "#C9B3BD"
    readonly property color choiceInk: Dat.Colors.darkHour ? "#F0FCF6" : "#FCF0F4"
    readonly property color pillBg: Dat.Colors.darkHour ? "#ECFDF5" : "#FFF1F8"
    readonly property color pillTopStripe: Dat.Colors.darkHour ? "#1DB978" : "#FA508B"
    readonly property color pillTextSelected: Dat.Colors.darkHour ? "#0E7A4E" : "#FF5895"

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        // Non-fullscreen by 2px so Wallpaper Engine NEVER pauses while ribbon spans bottom-left -> top-right!
        win.x = geo.x;
        win.y = geo.y + 2;
        win.width = geo.width;
        win.height = geo.height - 2;

        allowAutoClose = false;
        menuPage = "root";
        currentIndex = 0;
        savedRootIndex = 0;
        eyeFrame = 1;
        lineSeed = (lineSeed + 1) % 12;

        fuukaGroup.slideX = -(fuukaGroup.width + 60);
        kotoneGroup.slideX = kotoneGroup.width + 80;
        dialogueBar.slideY = dialogueBar.height + 120;
        choiceWrap.slideY = Math.max(win.height * 0.72, 620);

        win.show();
        win.raise();
        Sfx.play("hub_open");
        seesBackdrop.playOpen();
        openAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
        blinkSchedule.interval = 2800 + Math.floor(Math.random() * 1800);
        blinkSchedule.restart();
    }

    function stepChoice(delta) {
        var n = win.activeChoices.length;
        if (n <= 0) return;
        win.currentIndex = (win.currentIndex + delta + n) % n;
        Sfx.play("cursor_menu");
        if (delta > 0) seesBackdrop.spinRight();
        else seesBackdrop.spinLeft();
    }

    function goBack() {
        if (menuPage !== "root") {
            Sfx.play("cancel");
            seesBackdrop.spinLeft();
            menuPage = "root";
            currentIndex = savedRootIndex;
            choiceSwapAnim.restart();
        } else {
            Sfx.play("cancel");
            Shell.closeDialogueHub();
        }
    }

    function activateChoice(idx) {
        var list = activeChoices;
        if (idx < 0 || idx >= list.length) return;
        var item = list[idx];

        if (menuPage === "root") {
            savedRootIndex = idx;
            if (item.id === "search") {
                Sfx.play("confirm_2");
                seesBackdrop.spinRight();
                Shell.openSearchFromDialogue("");
            } else if (item.id === "system" || item.id === "schedule" || item.id === "power") {
                Sfx.play("confirm_1");
                seesBackdrop.spinRight();
                menuPage = item.id;
                currentIndex = 0;
                choiceSwapAnim.restart();
            }
            return;
        }

        if (menuPage === "system") {
            Sfx.play("confirm_2");
            seesBackdrop.spinRight();
            if (item.id === "audio") Shell.openAudioDisplayFromDialogue();
            else if (item.id === "network") Shell.openNetworkFromDialogue();
            else if (item.id === "taskman") Shell.openTaskManagerFromDialogue();
            else if (item.id === "clipboard") Shell.openClipboardFromDialogue();
        } else if (menuPage === "schedule") {
            Sfx.play("confirm_2");
            seesBackdrop.spinRight();
            if (item.id === "mail") Shell.openMailFromDialogue();
            else if (item.id === "calendar") Shell.openCalendarFromDialogue();
        } else if (menuPage === "power") {
            Sfx.play("confirm_2");
            Shell.closeDialogueHub();
            AudioBackend.powerAction(item.id);
        }
    }

    onIsOpenChanged: {
        if (isOpen) {
            openNow();
        } else {
            allowAutoClose = false;
            blinkSchedule.stop();
            blinkSeq.stop();
            seesBackdrop.playClose();
            closeAnim.restart();
        }
    }

    onSubModeChanged: {
        if (subMode === "" && isOpen) {
            allowAutoClose = false;
            seesBackdrop.playOpen();
            choiceSwapAnim.restart();
            focusTimer.restart();
            graceTimer.restart();
        }
    }

    onActiveChanged: {
        if (active && isOpen && subMode === "") {
            Shell.notifyDialogueActivated();
        }
        if (!active && isOpen && allowAutoClose && subMode === "" && !Shell.mediaBladeHovered && !Shell.deviceDockHovered && !Shell.windowsDockHovered) {
            Sfx.play("cancel");
            Shell.closeDialogueHub();
        }
    }

    Timer {
        id: focusTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (win.isOpen && win.subMode === "") {
                WindowHelper.activateOverlay(win);
                keyScope.forceActiveFocus();
                Shell.notifyDialogueActivated();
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

    // Natural P3R eye-blinking cycle (E1 -> E2 -> E3 -> E2 -> E1)
    Timer {
        id: blinkSchedule
        interval: 3400
        repeat: false
        onTriggered: {
            if (win.isOpen) blinkSeq.restart();
        }
    }

    SequentialAnimation {
        id: blinkSeq
        ScriptAction { script: win.eyeFrame = 2 }
        PauseAnimation { duration: 50 }
        ScriptAction { script: win.eyeFrame = 3 }
        PauseAnimation { duration: 75 }
        ScriptAction { script: win.eyeFrame = 2 }
        PauseAnimation { duration: 50 }
        ScriptAction {
            script: {
                win.eyeFrame = 1;
                if (win.isOpen) {
                    blinkSchedule.interval = 2600 + Math.floor(Math.random() * 2800);
                    blinkSchedule.restart();
                }
            }
        }
    }

    // Pure edge-to-edge OutQuint slides (ZERO opacity fades, punchy & smooth, 1.6x Motion speed!)
    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: fuukaGroup; property: "slideX"; to: 0; duration: Dat.Motion.ms(230); easing.type: Easing.OutQuint }
        NumberAnimation { target: kotoneGroup; property: "slideX"; to: 0; duration: Dat.Motion.ms(230); easing.type: Easing.OutQuint }
        NumberAnimation { target: dialogueBar; property: "slideY"; to: 0; duration: Dat.Motion.ms(215); easing.type: Easing.OutQuint }
        NumberAnimation { target: choiceWrap; property: "slideY"; to: 0; duration: Dat.Motion.ms(240); easing.type: Easing.OutQuint }
    }

    NumberAnimation {
        id: choiceSwapAnim
        target: choiceWrap
        property: "slideY"
        from: 26
        to: 0
        duration: Dat.Motion.ms(145)
        easing.type: Easing.OutQuint
    }

    // Reverse exit off exact edges (~30% faster than entrance); hides ONLY after everything is off-screen!
    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: fuukaGroup; property: "slideX"; to: -(fuukaGroup.width + 60); duration: Dat.Motion.exitMs(210); easing.type: Easing.InCubic }
            NumberAnimation { target: kotoneGroup; property: "slideX"; to: kotoneGroup.width + 80; duration: Dat.Motion.exitMs(210); easing.type: Easing.InCubic }
            NumberAnimation { target: dialogueBar; property: "slideY"; to: dialogueBar.height + 120; duration: Dat.Motion.exitMs(200); easing.type: Easing.InCubic }
            NumberAnimation { target: choiceWrap; property: "slideY"; to: Math.max(win.height * 0.72, 620); duration: Dat.Motion.exitMs(215); easing.type: Easing.InCubic }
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

    // Transparent click-to-dismiss background (no dark fullscreen scrim!)
    MouseArea {
        anchors.fill: parent
        z: 0
        onClicked: {
            Sfx.play("cancel");
            Shell.closeDialogueHub();
        }
    }

    // ── Kinetic SEES Diagonal Ribbon + Pinwheel Circle Backdrop (BEHIND Fuuka, Kotone & Choice Box!) ──
    Wid.SeesBackdrop {
        id: seesBackdrop
        anchors.fill: parent
        z: 1
        visible: win.subMode === ""
        active: win.visible && win.isOpen && win.subMode === ""
        circleCenterX: Math.round(win.width * 0.56)
        circleCenterY: Math.round(win.height * 0.48)
        circleRadius: Math.min(168, Math.round(win.height * 0.165))
        ribbonThickness: Math.round(circleRadius * 1.12)
        ribbonAngleDeg: -31
    }

    // ── Bottom-Left Official ATLUS Fuuka Yamagishi (SEES Combat Uniform + Headset Navigator!) ──
    Item {
        id: fuukaGroup
        visible: win.subMode === ""
        readonly property real spriteH: Math.min(Math.round(win.height * 0.44), 430)
        width: Math.round(spriteH * 1.016)
        height: spriteH
        anchors.left: parent.left
        anchors.leftMargin: -16
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -8
        z: 5

        property real slideX: -68
        transform: Translate { x: fuukaGroup.slideX }

        Image {
            anchors.fill: parent
            source: AssetsBaseUrl + "dialogue/fuuka_e" + win.eyeFrame + "_" + win.themeSuffix + ".png"
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            cache: true
            layer.enabled: true
            layer.effect: MultiEffect {
                brightness: -0.22
                saturation: -0.18
            }
        }
    }

    // ── Bottom-Right P5X Kotone Bustup (hides when Search takes over the full-screen Glass Shard plane!) ──
    Item {
        id: kotoneGroup
        visible: win.subMode !== "search"
        readonly property real spriteH: Math.min(Math.round(win.height * 0.58), 580)
        readonly property real spriteW: Math.round(spriteH * (485.0 / 620.0))
        width: spriteW
        height: spriteH
        anchors.right: parent.right
        anchors.rightMargin: -44
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -28
        z: 4

        property real slideX: 72
        transform: Translate { x: kotoneGroup.slideX }

        Image {
            anchors.fill: parent
            anchors.leftMargin: -11
            anchors.rightMargin: 11
            anchors.topMargin: -4
            anchors.bottomMargin: 4
            source: AssetsBaseUrl + "kotone_p5x/" + (Dat.Colors.darkHour ? "kotone_p5x_rim_dh.png" : "kotone_p5x_rim_pink.png")
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            cache: true
        }

        Image {
            anchors.fill: parent
            source: AssetsBaseUrl + "kotone_p5x/kotone_p5x_e" + win.eyeFrame + ".png"
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            cache: true
        }
    }

    // ── Bottom Official ATLUS PLG Dialogue Box ──
    Item {
        id: dialogueBar
        visible: win.subMode === ""
        width: Math.min(Math.round(win.width * 0.56), 860)
        height: Math.round(width * (440.0 / 1960.0))
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: Math.round(win.width * 0.015)
        z: 3

        property real slideY: 44
        transform: Translate { y: dialogueBar.slideY }

        MouseArea {
            anchors.fill: parent
            onClicked: keyScope.forceActiveFocus()
        }

        Image {
            anchors.fill: parent
            source: AssetsBaseUrl + "dialogue/dialogue_box_" + win.themeSuffix + ".png"
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            cache: true
            layer.enabled: true
            layer.effect: MultiEffect {
                brightness: -0.14
                saturation: -0.12
            }
        }

        // Official ATLUS Asymmetric Speaker Nameplate
        Item {
            x: -14
            y: -42
            width: 310
            height: 88
            z: 2

            Image {
                anchors.fill: parent
                source: AssetsBaseUrl + "dialogue/nameplate_" + win.themeSuffix + ".png"
                fillMode: Image.PreserveAspectFit
                smooth: true
                mipmap: true
                cache: true
            }

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 82
                anchors.top: parent.top
                anchors.topMargin: 25
                text: "Fuuka Yamagishi"
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 19
                font.weight: Font.DemiBold
                renderType: Text.NativeRendering
                color: win.speakerInk
            }
        }

        Text {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.leftMargin: 64
            anchors.rightMargin: 146
            anchors.topMargin: 26
            anchors.bottomMargin: 24
            text: win.activePrompt
            font.family: Dat.Colors.fontDialogue
            font.pixelSize: 24
            font.weight: Font.DemiBold
            renderType: Text.NativeRendering
            color: win.bodyInk
            wrapMode: Text.WordWrap
            verticalAlignment: Text.AlignVCenter
        }

        Image {
            id: chevron
            anchors.right: parent.right
            anchors.rightMargin: 56
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 32
            width: 28
            height: 14
            source: AssetsBaseUrl + "dialogue/chevron.png"
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            cache: false

            property real bobY: 0
            transform: Translate { y: chevron.bobY }

            SequentialAnimation on bobY {
                running: win.visible && win.isOpen
                loops: Animation.Infinite
                NumberAnimation { to: 5; duration: 520; easing.type: Easing.InOutSine }
                NumberAnimation { to: 0; duration: 520; easing.type: Easing.InOutSine }
            }
        }
    }

    // ── Floating Compact Official ATLUS PLG Choice Box (max 4 items — zero clipping!) ──
    Item {
        id: choiceWrap
        visible: win.subMode === ""
        width: 480
        height: Math.max(220, win.activeChoices.length * 46 + 106)
        anchors.right: kotoneGroup.left
        anchors.rightMargin: -48
        anchors.bottom: dialogueBar.top
        anchors.bottomMargin: -28
        z: 6

        property real slideY: 22
        transform: Translate { y: choiceWrap.slideY }

        MouseArea {
            anchors.fill: parent
            onClicked: keyScope.forceActiveFocus()
        }

        Image {
            anchors.fill: parent
            source: AssetsBaseUrl + "dialogue/choice_box_" + win.themeSuffix + ".png"
            fillMode: Image.Stretch
            smooth: true
            mipmap: true
            cache: false
        }

        // Sub-menu breadcrumb tag when inside a branch
        Row {
            visible: win.menuPage !== "root"
            x: 62
            y: 16
            spacing: 6
            z: 3

            Wid.P3RKeycap {
                keyText: "ESC"
                capSize: 20
                fontSize: 10
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: win.menuPage === "system" ? "SYSTEM & TOOLS"
                    : (win.menuPage === "schedule" ? "SCHEDULE & MAIL" : "POWER OPTIONS")
                font.family: Dat.Colors.fontUI
                font.pixelSize: 11
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: 1.0
                color: Dat.Colors.brightPinkLight
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Column {
            id: choiceCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 58
            anchors.rightMargin: 76
            anchors.topMargin: 44
            spacing: 5

            Repeater {
                model: win.activeChoices
                delegate: Item {
                    id: optRow
                    required property var modelData
                    required property int index

                    width: choiceCol.width
                    height: 41
                    property bool isSelected: win.currentIndex === index

                    Rectangle {
                        anchors.fill: parent
                        radius: 2
                        antialiasing: true
                        color: win.pillBg
                        clip: true
                        opacity: optRow.isSelected ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 85; easing.type: Easing.OutQuad } }

                        Rectangle {
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 4
                            color: win.pillTopStripe
                        }

                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 2
                            color: "#22000000"
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: optRow.isSelected ? 1 : 0
                        width: parent.width - 20
                        horizontalAlignment: Text.AlignHCenter
                        text: optRow.modelData.label
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: optRow.isSelected ? 19 : 18
                        font.weight: optRow.isSelected ? Font.Bold : Font.DemiBold
                        font.italic: true
                        elide: Text.ElideRight
                        color: optRow.isSelected ? win.pillTextSelected : win.choiceInk
                        Behavior on color { ColorAnimation { duration: 80 } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: {
                            if (win.currentIndex !== optRow.index) {
                                var dir = optRow.index > win.currentIndex ? 1 : -1;
                                win.currentIndex = optRow.index;
                                Sfx.play("cursor_menu");
                                if (dir > 0) seesBackdrop.spinRight();
                                else seesBackdrop.spinLeft();
                            }
                        }
                        onClicked: win.activateChoice(optRow.index)
                    }
                }
            }
        }
    }

    // ── Keyboard Controller (Arrows/WASD + Enter + Esc/C + Instant Type-to-Search Handoff) ──
    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        z: 20

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape || event.key === Qt.Key_C || (event.key === Qt.Key_Backspace && win.menuPage !== "root")) {
                win.goBack();
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W || event.key === Qt.Key_Backtab) {
                win.stepChoice(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S || event.key === Qt.Key_Tab) {
                win.stepChoice(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                win.activateChoice(win.currentIndex);
                event.accepted = true;
            } else if (
                win.menuPage === "root"
                && event.text
                && event.text.length === 1
                && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                && /^[a-zA-Z0-9(=]$/.test(event.text)
            ) {
                Sfx.play("confirm_2");
                Shell.openSearchFromDialogue(event.text);
                event.accepted = true;
            }
        }
    }
}

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import "../data" as Dat

// Phase 4A: 100% Authentic FeMC Reloaded Dialogue Hub
// - Uses exact ATLUS PLG_UI_Message_00 vector meshes pre-rendered at 2x HiDPI with exact FeMC Config.json colors
// - Official ATLUS T_UI_Message_texture.png ("T A L K") & chevron ([2]) + FeMC p5x Kotone with E1/E2/E3 blinking
// - Tight bottom-docked transparent window (NEVER pauses Wallpaper Engine, zero runtime Canvas overhead)
Window {
    id: win

    title: "P3R Kotone — Dialogue Hub"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.dialogueHubOpen
    property string subMode: Shell.dialogueSubMode
    property bool allowAutoClose: false
    property string menuPage: "main" // "main" | "power"
    property int currentIndex: 0
    property int eyeFrame: 1 // 1=open, 2=half, 3=closed

    signal closedCompletely()

    property int lineSeed: 0

    function pickLine(arr) {
        if (!arr || arr.length === 0) return "";
        return arr[win.lineSeed % arr.length];
    }

    readonly property var mainChoices: [
        {
            id: "search",
            label: "Search apps, files & web",
            prompt: win.pickLine([
                "Looking for something, Kotone? Just start typing — I'll track it down right away!",
                "Full system scan is ready! Tell me the app or file and I'll lock right onto it!",
                "Need me to find something? Go ahead and type, I've got your back!"
            ])
        },
        {
            id: "audio",
            label: "Configs",
            prompt: win.pickLine([
                "Want to tweak the system configs? Volume, 144 Hz, power mode — it's all right here!",
                "Opening the Configs terminal! Let's get your audio and display dialed in just right.",
                "I've got all your system controls lined up in Configs. Take your time adjusting things!"
            ])
        },
        {
            id: "taskman",
            label: "System Analysis",
            prompt: win.pickLine([
                "Running a deep scan on CPU, RAM, and your RTX 4050! Want to inspect running processes?",
                "Let's check what's using your system resources — I've got full telemetry ready!",
                "Opening System Analysis! Tell me if any rogue process needs to be shut down."
            ])
        },
        {
            id: "network",
            label: "Network & Bluetooth",
            prompt: win.pickLine([
                "I'm picking up strong wireless signals nearby! Want to check Wi-Fi, Bluetooth, or WARP?",
                "Calibrating the comms link... Ready! Let's inspect your wireless and LAN connections.",
                "All frequencies are clear! Shall we check Wi-Fi, Bluetooth, or your WARP tunnel?"
            ])
        },
        {
            id: "mail",
            label: Notifications.unreadCount > 0
                ? ("Check Mail (" + Notifications.unreadCount + ")")
                : "Check Mail & Notifications",
            prompt: Notifications.unreadCount > 0
                ? win.pickLine([
                    "Ooh, you've got " + Notifications.unreadCount + " new messages waiting, Kotone! Want to read them?",
                    "Incoming transmissions! There are " + Notifications.unreadCount + " unread notifications in your inbox!",
                    "Heads up, Kotone — " + Notifications.unreadCount + " unread notifications just came through!"
                ])
                : win.pickLine([
                    "All quiet on the comms channel — your inbox is totally clear right now!",
                    "No new messages yet! I'll let you know the second anything pops up."
                ])
        },
        {
            id: "calendar",
            label: "Check the Calendar",
            prompt: win.pickLine([
                "Let's check the calendar! Gotta keep an eye on how close we are to the next Full Moon.",
                "Want to look over your schedule and notes? I'll pull up the calendar right away!",
                "Checking the date and moon phase? Here, let's take a look together!"
            ])
        },
        {
            id: "power",
            label: "Shut down options",
            prompt: win.pickLine([
                "Getting ready to call it a night, Kotone? You worked really hard today!",
                "Oh, wrapping up for now? Just say the word and I'll power everything down safely.",
                "Taking a breather? Let me know if you want to sleep, lock, or shut down!"
            ])
        }
    ]

    readonly property var powerChoices: [
        { id: "shutdown", label: "Let's call it quits.",    prompt: "Alright! Goodnight, Kotone — I'll shut everything down nice and safely." },
        { id: "restart",  label: "Let's start fresh.",      prompt: "Got it! A quick reboot should have everything running fresh again." },
        { id: "sleep",    label: "Take a quick break.",     prompt: "Rest up for a bit! I'll keep everything tucked away until you're back." },
        { id: "lock",     label: "Lock up for now.",        prompt: "Locking the terminal down! Nobody's getting past me while you're away." },
        { id: "back",     label: "We're not done here.",    prompt: "Phew, still got more to do! Alright, what's our next move, leader?" }
    ]

    readonly property var activeChoices: menuPage === "power" ? powerChoices : mainChoices
    readonly property string activePrompt: {
        if (subMode === "search") {
            return "Go ahead and type — I'll stay right here while you look!";
        }
        if (subMode === "audio") {
            return "Adjusting your volume, brightness, or devices? Take your time!";
        }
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
        // Bottom-docked non-fullscreen overlay so Wallpaper Engine NEVER pauses & zero DWM flash!
        var overlayH = Math.min(Math.round(geo.height * 0.72), 620);
        win.x = geo.x;
        win.width = geo.width;
        win.height = overlayH;
        win.y = geo.y + geo.height - overlayH;

        allowAutoClose = false;
        menuPage = "main";
        currentIndex = 0;
        eyeFrame = 1;
        lineSeed = (lineSeed + 1) % 12;

        fuukaGroup.slideX = -68;
        fuukaGroup.opacity = 0.0;
        kotoneGroup.slideX = 72;
        kotoneGroup.opacity = 0.0;
        dialogueBar.slideY = 44;
        dialogueBar.opacity = 0.0;
        choiceWrap.slideY = 22;
        choiceWrap.opacity = 0.0;

        win.show();
        win.raise();
        Sfx.play("hub_open");
        openAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
        blinkSchedule.interval = 2800 + Math.floor(Math.random() * 1800);
        blinkSchedule.restart();
    }

    function activateChoice(idx) {
        var list = activeChoices;
        if (idx < 0 || idx >= list.length) return;
        var item = list[idx];

        if (menuPage === "main") {
            Sfx.play("confirm_special");
            if (item.id === "search") {
                Shell.openSearchFromDialogue("");
            } else if (item.id === "audio") {
                Shell.openAudioDisplayFromDialogue();
            } else if (item.id === "taskman") {
                Shell.openTaskManagerFromDialogue();
            } else if (item.id === "network") {
                Shell.openNetworkFromDialogue();
            } else if (item.id === "mail") {
                Shell.openMailFromDialogue();
            } else if (item.id === "calendar") {
                Shell.openCalendarFromDialogue();
            } else if (item.id === "power") {
                menuPage = "power";
                currentIndex = 0;
                choiceSwapAnim.restart();
            }
        } else {
            if (item.id === "back") {
                Sfx.play("cancel");
                menuPage = "main";
                currentIndex = 4;
                choiceSwapAnim.restart();
            } else {
                Sfx.play("confirm_special");
                Shell.closeDialogueHub();
                AudioBackend.powerAction(item.id);
            }
        }
    }

    onCurrentIndexChanged: {
        if (win.visible && win.isOpen && win.subMode === "") {
            Sfx.play("cursor_dialogue");
        }
    }

    onIsOpenChanged: {
        if (isOpen) {
            openNow();
        } else {
            allowAutoClose = false;
            blinkSchedule.stop();
            blinkSeq.stop();
            Sfx.play("hub_close");
            closeAnim.restart();
        }
    }

    onSubModeChanged: {
        if (subMode === "" && isOpen) {
            // Sub-panel closed — smoothly re-focus Kotone & bring choice box back!
            allowAutoClose = false;
            choiceSwapAnim.restart();
            focusTimer.restart();
            graceTimer.restart();
        }
    }

    onActiveChanged: {
        if (active && isOpen && subMode === "") {
            Shell.notifyDialogueActivated();
        }
        // Don't dismiss Kotone while Search/Audio is open or while clicking sibling docks!
        if (!active && isOpen && allowAutoClose && subMode === "" && !Shell.mediaBladeHovered && !Shell.deviceDockHovered && !Shell.windowsDockHovered) {
            Shell.closeDialogueHub();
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

    // Fast asymmetric P3R whip-in
    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: fuukaGroup; property: "slideX"; to: 0; duration: 210; easing.type: Easing.OutExpo }
        NumberAnimation { target: fuukaGroup; property: "opacity"; to: 1.0; duration: 150; easing.type: Easing.OutQuad }
        NumberAnimation { target: kotoneGroup; property: "slideX"; to: 0; duration: 210; easing.type: Easing.OutExpo }
        NumberAnimation { target: kotoneGroup; property: "opacity"; to: 1.0; duration: 150; easing.type: Easing.OutQuad }
        NumberAnimation { target: dialogueBar; property: "slideY"; to: 0; duration: 190; easing.type: Easing.OutExpo }
        NumberAnimation { target: dialogueBar; property: "opacity"; to: 1.0; duration: 150; easing.type: Easing.OutQuad }
        NumberAnimation { target: choiceWrap; property: "slideY"; to: 0; duration: 220; easing.type: Easing.OutExpo }
        NumberAnimation { target: choiceWrap; property: "opacity"; to: 1.0; duration: 160; easing.type: Easing.OutQuad }
    }

    ParallelAnimation {
        id: choiceSwapAnim
        NumberAnimation { target: choiceWrap; property: "slideY"; from: 12; to: 0; duration: 135; easing.type: Easing.OutExpo }
        NumberAnimation { target: choiceWrap; property: "opacity"; from: 0.4; to: 1.0; duration: 115; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: fuukaGroup; property: "slideX"; to: -66; duration: 125; easing.type: Easing.InCubic }
            NumberAnimation { target: fuukaGroup; property: "opacity"; to: 0.0; duration: 105 }
            NumberAnimation { target: kotoneGroup; property: "slideX"; to: 70; duration: 125; easing.type: Easing.InCubic }
            NumberAnimation { target: kotoneGroup; property: "opacity"; to: 0.0; duration: 105 }
            NumberAnimation { target: dialogueBar; property: "slideY"; to: 44; duration: 125; easing.type: Easing.InCubic }
            NumberAnimation { target: dialogueBar; property: "opacity"; to: 0.0; duration: 105 }
            NumberAnimation { target: choiceWrap; property: "opacity"; to: 0.0; duration: 95 }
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
        onClicked: Shell.closeDialogueHub()
    }

    // ── Bottom-Left Official ATLUS Fuuka Yamagishi (SEES Combat Uniform + Headset Navigator!) ──
    Item {
        id: fuukaGroup
        visible: win.subMode === ""
        readonly property real spriteH: Math.min(Math.round(win.height * 0.72), 430)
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
                // Authentic P3R choice-turn dim: subtly mutes Fuuka so Kotone + Choice Box pop!
                brightness: -0.22
                saturation: -0.18
            }
        }
    }

    // ── Bottom-Right P5X Kotone Bustup (native-res crisp <=580px, flush to bottom-right edge!) ──
    Item {
        id: kotoneGroup
        readonly property real spriteH: Math.min(Math.round(win.height * 0.96), 580)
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

    // ── Bottom Official ATLUS PLG Dialogue Box ([9] + [10] + [5] + [7] + [2]) ──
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

        // Exact 192-vertex ATLUS barrel-curved dialogue box (subtly muted while Kotone's choices are active!)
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

        // Official ATLUS Asymmetric Speaker Nameplate ([5] + [7] + T_UI_Message_texture.png "T A L K")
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

        // Clean Dialogue Line (FeMC MsgSimpleUnselectedTextColor #FCF0F4, Official ATLUS Amrys-Medium)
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

        // Official ATLUS PLG [2] Advance Chevron (gated on win.visible for DWM alpha safety)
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

    // ── Floating Official ATLUS PLG Choice Box (hides cleanly while Search/Audio is open beside Kotone) ──
    Item {
        id: choiceWrap
        visible: win.subMode === ""
        width: 500
        height: Math.max(250, win.activeChoices.length * 44 + 104)
        anchors.right: kotoneGroup.left
        anchors.rightMargin: -52
        anchors.bottom: dialogueBar.top
        anchors.bottomMargin: -42
        z: 6

        property real slideY: 22
        transform: Translate { y: choiceWrap.slideY }

        MouseArea {
            anchors.fill: parent
            onClicked: keyScope.forceActiveFocus()
        }

        // Exact 5-corner ATLUS pentagon choice box + sharp speech tail + FeMC Config.json colors!
        Image {
            anchors.fill: parent
            source: AssetsBaseUrl + "dialogue/choice_box_" + win.themeSuffix + ".png"
            fillMode: Image.Stretch
            smooth: true
            mipmap: true
            cache: false
        }

        Column {
            id: choiceCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 58
            anchors.rightMargin: 78
            anchors.topMargin: 44
            spacing: 4

            Repeater {
                model: win.activeChoices
                delegate: Item {
                    id: optRow
                    required property var modelData
                    required property int index

                    width: choiceCol.width
                    height: 40
                    property bool isSelected: win.currentIndex === index

                    // Exact in-game rounded blush-white pill with bright pink top accent stripe
                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        antialiasing: true
                        color: win.pillBg
                        clip: true
                        opacity: optRow.isSelected ? 1.0 : 0.0
                        Behavior on opacity { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }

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
                        Behavior on color { ColorAnimation { duration: 85 } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: win.currentIndex = optRow.index
                        onClicked: win.activateChoice(optRow.index)
                    }
                }
            }
        }
    }

    // ── Keyboard Controller (Arrows + Enter + Esc + Instant Type-to-Search Handoff) ──
    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        z: 20

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (win.menuPage === "power") {
                    win.menuPage = "main";
                    win.currentIndex = 3;
                    choiceSwapAnim.restart();
                } else {
                    Shell.closeDialogueHub();
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Backspace && win.menuPage === "power") {
                win.menuPage = "main";
                win.currentIndex = 3;
                choiceSwapAnim.restart();
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
                var n = win.activeChoices.length;
                win.currentIndex = (win.currentIndex - 1 + n) % n;
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                var m = win.activeChoices.length;
                win.currentIndex = (win.currentIndex + 1) % m;
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                win.activateChoice(win.currentIndex);
                event.accepted = true;
            } else if (
                win.menuPage === "main"
                && event.text
                && event.text.length === 1
                && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))
                && /^[a-zA-Z0-9(=]$/.test(event.text)
            ) {
                Shell.openSearchFromDialogue(event.text);
                event.accepted = true;
            }
        }
    }
}

import QtQuick
import QtQuick.Controls
import "../data" as Dat
import "../widgets" as Wid

// Phase 5F: Authentic FeMC Persona 3 Reload Full CONFIG Screen
// - Giant angled rose-plum diagonal plane over dark translucent backdrop
// - Top-left "Info" badge + live contextual description in official ATLUS Amrys font
// - Full-width white active-row bar with electric cyan top glow
// - Exact P3R ON/OFF pill switches, coral/white sliders, & < Value > pill selectors
// - Pure-white bottom footer band with oversized light-gray CONFIG typography
Window {
    id: win

    title: "P3R Kotone — CONFIG"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    property bool isOpen: Shell.audioDisplayOpen
    property bool allowAutoClose: false

    property int volLevel: OsdMonitor.volume
    property bool isMuted: OsdMonitor.muted
    property int brightLevel: OsdMonitor.brightness
    property bool hasBrightness: true
    property var outputDevices: []
    property var inputDevices: []
    property var appSessions: []

    property int activeTab: 0 // 0=Audio & Mixer, 1=Display & MSI, 2=Shell & Keys, 3=Windows Links
    property int activeRow: 0
    property int lastCycleDir: 1
    property string recordingAction: ""
    property string statusHint: ""

    readonly property var tabNames: ["AUDIO & MIXER", "DISPLAY & MSI", "SHELL & KEYS", "WINDOWS LINKS"]

    function switchTab(idx) {
        var next = (idx + tabNames.length) % tabNames.length;
        if (next === activeTab) return;
        Sfx.play("toggle");
        activeTab = next;
        activeRow = 0;
        recordingAction = "";
        statusHint = "";
        listFlick.contentY = 0;
        tabSlideAnim.restart();
    }

    signal closedCompletely()

    readonly property bool isDh: Dat.Colors.darkHour
    readonly property color bgDark: isDh ? "#E0071B14" : "#E0260B22"
    readonly property color planeFill: isDh ? "#D8164A38" : "#D89A567E"
    readonly property color pillDark: isDh ? "#081C15" : "#1C0512"
    readonly property color sliderCoral: isDh ? "#34D399" : "#F27E74"
    readonly property color activeCyan: isDh ? "#4ADE80" : "#5CF2FF"
    readonly property color labelCream: isDh ? "#D1FAE5" : "#FCE9A8"
    readonly property color footerText: "#DBD8DF"
    readonly property color inkBlack: "#11040B"

    readonly property var settingRows: {
        if (win.activeTab === 0) {
            var rows = [
                { id: "volume", label: "Master Volume", kind: "slider", info: "Adjust system master speaker and headphone volume." },
                { id: "mute",   label: "Mute Audio",    kind: "toggle", info: "Silence or restore all system audio output immediately." }
            ];
            if (win.appSessions && win.appSessions.length > 0) {
                for (var i = 0; i < win.appSessions.length; i++) {
                    var s = win.appSessions[i];
                    rows.push({
                        id: "app_vol",
                        pid: s.pid,
                        appIdx: i,
                        label: (s.muted ? "🔇 " : "") + "Mixer · " + s.name,
                        kind: "slider",
                        info: "Per-app volume for " + s.name + " (" + s.volume + "%). Left/Right or drag; Enter mutes."
                    });
                }
            }
            rows.push(
                { id: "output", label: "Audio Output",     kind: "cycle",  info: "Switch the default Windows playback speaker or headphones." },
                { id: "input",  label: "Audio Input",      kind: "cycle",  info: "Switch the default Windows microphone input device." },
                { id: "sfx",    label: "UI Sound Effects", kind: "toggle", info: "Play official Persona 3 Reload UI clicks, confirms, and slash sounds." }
            );
            return rows;
        }
        if (win.activeTab === 1) {
            return [
                { id: "brightness", label: "Display Brightness", kind: "slider", info: "Adjust built-in laptop display backlight brightness." },
                { id: "hz",         label: "Refresh Rate",       kind: "cycle",  info: "Switch laptop panel refresh rate (144 Hz smooth gaming / 60 Hz battery saver)." },
                { id: "autohz",     label: "Auto-Hz on Battery", kind: "toggle", info: "Automatically drop to 60 Hz when unplugged and restore 144 Hz on AC power." },
                { id: "powermode",  label: "Power Mode",         kind: "cycle",  info: "Switch Windows 11 performance overlay (Power Saver / Balanced / Best Performance)." },
                { id: "theme",      label: "Theme Mode",         kind: "cycle",  info: "Choose Scheduled Dark Hour, always Kotone Pink, or always Dark Hour." },
                { id: "dh_start",   label: "Dark Hour Start",    kind: "cycle",  info: "Hour when Dark Hour Emerald automatically activates (Scheduled mode)." },
                { id: "dh_end",     label: "Dark Hour End",      kind: "cycle",  info: "Hour when Kotone Pink automatically returns (Scheduled mode)." }
            ];
        }
        if (win.activeTab === 2) {
            return [
                { id: "taskbar",     label: "Hide Windows Taskbar",  kind: "toggle",  info: "Hide the native Windows taskbar completely (auto-restores if you quit)." },
                { id: "winkey",      label: "Replace Windows Key",   kind: "toggle",  info: "Tap solo Windows key to summon Kotone instead of the Start Menu." },
                { id: "alttab",      label: "P3R Alt+Tab Switcher",  kind: "toggle",  info: "Use the FeMC Shop-style Alt+Tab & Win+Tab window switcher across Windows." },
                { id: "callouts",     label: "Fuuka Live Callouts",   kind: "toggle",  info: "Show Fuuka SEES Navigator pop-ins for low battery, power, snips, & Walkman." },
                { id: "fuuka_vibe",   label: "Fuuka Vibe",            kind: "cycle",   info: "Switch Fuuka's personality between S.E.E.S. Navigator and Social Link Rank 10." },
                { id: "fuuka_engine", label: "Fuuka AI Engine",       kind: "cycle",   info: "Switch Fuuka's AI backend between Local Qwen 3.5 (offline) and Cloud NanoGPT." },
                { id: "fuuka_voice",  label: "Fuuka Voice Clips",     kind: "toggle",  info: "Play Fuuka's voice clips when Tartarus callouts and alerts appear." },
                { id: "wipespeed",    label: "Diagonal Slash Speed",  kind: "slider",  info: "Duration of the P5X diagonal slash wipe (lower = faster, higher = slower)." },
                { id: "kb_dialogue", label: "Kotone Hub Keybind",    kind: "keybind", action: "dialogue", info: "Click and press a modifier + key to summon Kotone's Hub." },
                { id: "kb_search",   label: "Universal Search Key",  kind: "keybind", action: "search",   info: "Click and press a modifier + key to open Universal Search." },
                { id: "kb_calendar", label: "Calendar Keybind",      kind: "keybind", action: "calendar", info: "Click and press a modifier + key to open the P3R Calendar." },
                { id: "kb_clock",    label: "Clock Quick-Peek Key",  kind: "keybind", action: "clock",    info: "Click and press a modifier + key for the 4s click-through Clock HUD." },
                { id: "kb_media",    label: "Media Blade Keybind",   kind: "keybind", action: "media",    info: "Click and press a modifier + key to summon the standalone Media Blade." },
                { id: "kb_reset",    label: "Default Keybinds",      kind: "action",  info: "Restore all global keybinds back to Alt+Q / Space / C / T / M." }
            ];
        }
        return [
            { id: "uri_update",  label: "Windows Update",      kind: "action", uri: "ms-settings:windowsupdate",   info: "Open native Windows Update settings." },
            { id: "uri_apps",    label: "Installed Apps",      kind: "action", uri: "ms-settings:appsfeatures",    info: "Manage or uninstall installed Windows applications." },
            { id: "uri_storage", label: "Storage & Disk",      kind: "action", uri: "ms-settings:storagesense",    info: "Inspect disk usage and Storage Sense." },
            { id: "uri_default", label: "Default Apps",        kind: "action", uri: "ms-settings:defaultapps",     info: "Configure default browser, media, and file associations." },
            { id: "uri_bt",      label: "Bluetooth & Devices", kind: "action", uri: "ms-settings:bluetooth",       info: "Pair new Bluetooth mice, headsets, or controllers." },
            { id: "uri_display", label: "Display & Scaling",   kind: "action", uri: "ms-settings:display",         info: "Configure multi-monitor arrangement and DPI scaling." },
            { id: "uri_about",   label: "System & About PC",   kind: "action", uri: "ms-settings:about",           info: "View MSI Thin 15 specs, Windows build, and device name." }
        ];
    }

    readonly property string activeInfoText: {
        if (statusHint !== "") return statusHint;
        if (activeRow >= 0 && activeRow < settingRows.length) {
            return settingRows[activeRow].info;
        }
        return "Adjust audio, display, theme schedule, and keybinds.";
    }

    function activeDeviceName(list, fallback) {
        if (!list || list.length === 0) return fallback;
        for (var i = 0; i < list.length; i++) {
            if (list[i].active) return list[i].name;
        }
        return list[0].name;
    }

    function cycleDevice(list, delta) {
        if (!list || list.length <= 1) return;
        var idx = 0;
        for (var i = 0; i < list.length; i++) {
            if (list[i].active) { idx = i; break; }
        }
        var nextIdx = (idx + delta + list.length) % list.length;
        AudioBackend.setDefaultAudioDevice(list[nextIdx].id);
    }

    function cycleTheme(delta) {
        var modes = ["schedule", "pink", "darkhour"];
        var idx = modes.indexOf(Shell.themeMode);
        if (idx < 0) idx = 0;
        Shell.setThemeMode(modes[(idx + delta + modes.length) % modes.length]);
    }

    function themeDisplayName() {
        if (Shell.themeMode === "pink") return "Kotone Pink";
        if (Shell.themeMode === "darkhour") return "Dark Hour";
        return "Scheduled";
    }

    function formatHour(h) {
        return h.toString().padStart(2, "0") + ":00";
    }

    onActiveRowChanged: {
        if (win.visible && win.isOpen) {
            Sfx.play("cursor_menu");
        }
    }

    function adjustCurrentRow(delta) {
        if (activeRow < 0 || activeRow >= settingRows.length) return;
        win.lastCycleDir = delta >= 0 ? 1 : -1;
        var r = settingRows[activeRow];
        if (r.id === "volume") {
            var nv = Math.max(0, Math.min(100, win.volLevel + delta * 5));
            win.volLevel = nv;
            Sfx.play("slider");
            AudioBackend.setVolume(nv);
        } else if (r.id === "app_vol") {
            var list = win.appSessions.slice();
            var idx = r.appIdx;
            if (idx >= 0 && idx < list.length) {
                var cur = list[idx];
                var av = Math.max(0, Math.min(100, cur.volume + delta * 5));
                list[idx] = { pid: cur.pid, name: cur.name, volume: av, muted: av > 0 ? false : cur.muted };
                win.appSessions = list;
                Sfx.play("slider");
                AudioBackend.setAppVolume(cur.pid, av);
            }
        } else if (r.id === "brightness") {
            var nb = Math.max(0, Math.min(100, win.brightLevel + delta * 5));
            win.brightLevel = nb;
            Sfx.play("slider");
            AudioBackend.setBrightness(nb);
        } else if (r.id === "hz") {
            Sfx.play("toggle");
            HardwareControl.cycleRefreshRate(delta);
        } else if (r.id === "autohz") {
            Sfx.play("toggle");
            HardwareControl.setAutoHzOnBattery(!HardwareControl.autoHzOnBattery);
        } else if (r.id === "powermode") {
            Sfx.play("toggle");
            HardwareControl.cyclePowerMode(delta);
        } else if (r.id === "mute") {
            Sfx.play("toggle");
            AudioBackend.toggleMute();
        } else if (r.id === "output") {
            Sfx.play("toggle");
            cycleDevice(win.outputDevices, delta);
        } else if (r.id === "input") {
            Sfx.play("toggle");
            cycleDevice(win.inputDevices, delta);
        } else if (r.id === "theme") {
            Sfx.play("toggle");
            cycleTheme(delta);
        } else if (r.id === "dh_start") {
            Sfx.play("toggle");
            Shell.setDarkHourSchedule((Shell.darkHourStart + delta + 24) % 24, Shell.darkHourEnd);
        } else if (r.id === "dh_end") {
            Sfx.play("toggle");
            Shell.setDarkHourSchedule(Shell.darkHourStart, (Shell.darkHourEnd + delta + 24) % 24);
        } else if (r.id === "winkey") {
            Sfx.play("toggle");
            Shell.setWinKeyHookEnabled(!Shell.winKeyHookEnabled);
        } else if (r.id === "alttab") {
            Sfx.play("toggle");
            Shell.setCustomAltTabEnabled(!Shell.customAltTabEnabled);
        } else if (r.id === "taskbar") {
            Sfx.play("toggle");
            Shell.setHideTaskbarEnabled(!Shell.hideTaskbarEnabled);
        } else if (r.id === "callouts") {
            Sfx.play("confirm_1");
            Shell.setFuukaCalloutsEnabled(!Shell.fuukaCalloutsEnabled);
        } else if (r.id === "fuuka_vibe") {
            Sfx.play("confirm_1");
            FuukaBrain.toggleVibe();
        } else if (r.id === "fuuka_engine") {
            Sfx.play("confirm_1");
            FuukaBrain.toggleProvider();
        } else if (r.id === "fuuka_voice") {
            Sfx.play("confirm_1");
            FuukaBrain.voiceEnabled = !FuukaBrain.voiceEnabled;
        } else if (r.id === "sfx") {
            Shell.setSfxEnabled(!Shell.sfxEnabled);
            Sfx.play("toggle");
        } else if (r.id === "wipespeed") {
            Sfx.play("slider");
            Shell.setWipeDurationMs(Shell.wipeDurationMs + delta * 30);
        }
    }

    function formatQtKey(event) {
        var k = event.key;
        if (k === Qt.Key_Control || k === Qt.Key_Shift || k === Qt.Key_Alt || k === Qt.Key_Meta) {
            return "";
        }
        var parts = [];
        if (event.modifiers & Qt.ControlModifier) parts.push("Ctrl");
        if (event.modifiers & Qt.AltModifier) parts.push("Alt");
        if (event.modifiers & Qt.ShiftModifier) parts.push("Shift");
        if (event.modifiers & Qt.MetaModifier) parts.push("Win");

        var keyName = "";
        if (k >= Qt.Key_A && k <= Qt.Key_Z) keyName = String.fromCharCode(k);
        else if (k >= Qt.Key_0 && k <= Qt.Key_9) keyName = String.fromCharCode(k);
        else if (k >= Qt.Key_F1 && k <= Qt.Key_F12) keyName = "F" + (k - Qt.Key_F1 + 1);
        else if (k === Qt.Key_Space) keyName = "Space";
        else if (k === Qt.Key_Tab) keyName = "Tab";
        else if (k === Qt.Key_QuoteLeft) keyName = "`";
        else return "";

        if (parts.length === 0 && !(k >= Qt.Key_F1 && k <= Qt.Key_F12)) return "";
        parts.push(keyName);
        return parts.join("+");
    }

    function openNow() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x;
        win.y = geo.y;
        win.width = geo.width;
        win.height = geo.height;

        allowAutoClose = false;
        recordingAction = "";
        statusHint = "";
        activeRow = 0;
        volLevel = OsdMonitor.volume;
        isMuted = OsdMonitor.muted;
        brightLevel = OsdMonitor.brightness;

        panelWrap.slideX = -46;
        panelWrap.opacity = 0.0;

        win.show();
        win.raise();
        Sfx.play("config_open");
        AudioBackend.requestSnapshot();
        HardwareControl.refresh();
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
            Shell.closeAudioDisplay();
        }
    }

    Connections {
        target: AudioBackend
        function onSnapshotReady(snap) {
            win.volLevel = snap.volume;
            win.isMuted = snap.muted;
            win.brightLevel = snap.brightness;
            win.hasBrightness = snap.hasBrightness;
            win.outputDevices = snap.outputs || [];
            win.inputDevices = snap.inputs || [];
            win.appSessions = snap.appSessions || [];
        }
    }

    Connections {
        target: OsdMonitor
        function onVolumeChanged() {
            win.volLevel = OsdMonitor.volume;
            win.isMuted = OsdMonitor.muted;
        }
        function onBrightnessChanged() {
            win.brightLevel = OsdMonitor.brightness;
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
        onTriggered: {
            if (win.isOpen) win.allowAutoClose = true;
        }
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation { target: panelWrap; property: "slideX"; to: 0; duration: 220; easing.type: Easing.OutExpo }
        NumberAnimation { target: panelWrap; property: "opacity"; to: 1.0; duration: 155; easing.type: Easing.OutQuad }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: panelWrap; property: "slideX"; to: -38; duration: 135; easing.type: Easing.InCubic }
            NumberAnimation { target: panelWrap; property: "opacity"; to: 0.0; duration: 115 }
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
        property real slideX: -46
        transform: Translate { x: panelWrap.slideX }

        // 1. Dark Translucent Backdrop (desktop faintly breathes behind just like P3R classroom!)
        Rectangle {
            anchors.fill: parent
            color: win.bgDark
        }

        // 2. Giant Angled Rose-Plum Diagonal Plane (exact FeMC CONFIG geometry!)
        Canvas {
            id: diagPlane
            anchors.fill: parent
            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                var bodyH = height - 140;
                ctx.fillStyle = win.planeFill;
                ctx.beginPath();
                ctx.moveTo(0, 0);
                ctx.lineTo(width * 0.56, 0);
                ctx.lineTo(width * 0.90, bodyH * 0.80);
                ctx.lineTo(width * 0.82, bodyH);
                ctx.lineTo(0, bodyH);
                ctx.closePath();
                ctx.fill();
            }
        }

        // 3. Top-Left "Info" Capsule + Contextual Description (exact P3R Amrys font!)
        Row {
            x: Math.round(win.width * 0.08)
            y: 36
            spacing: 12

            Rectangle {
                width: 44; height: 20; radius: 10
                color: "transparent"
                border.color: win.labelCream
                border.width: 1.5
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "Info"
                    font.family: Dat.Colors.fontUI
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    color: win.labelCream
                }
            }

            Text {
                text: win.activeInfoText
                font.family: Dat.Colors.fontDialogue
                font.pixelSize: 22
                renderType: Text.NativeRendering
                color: win.labelCream
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        // 3b. Skewed P3R Category Tabs (Authentic P3RKeycap [Q] ... [E])
        Row {
            x: Math.round(win.width * 0.08)
            y: 78
            spacing: 10
            z: 5

            Wid.P3RKeycap {
                keyText: "Q"
                capSize: 28
                anchors.verticalCenter: parent.verticalCenter
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.switchTab(win.activeTab - 1)
                }
            }

            Repeater {
                model: win.tabNames
                delegate: Item {
                    required property string modelData
                    required property int index
                    width: Math.max(122, tabLbl.implicitWidth + 28)
                    height: 30

                    Rectangle {
                        anchors.fill: parent
                        color: win.activeTab === index ? "#FFFFFF" : win.pillDark
                        border.color: win.activeTab === index ? win.activeCyan : "transparent"
                        border.width: 2
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                    }

                    Text {
                        id: tabLbl
                        anchors.centerIn: parent
                        text: modelData
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 12
                        font.weight: Font.Black
                        font.italic: true
                        color: win.activeTab === index ? win.inkBlack : "#FFFFFF"
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.switchTab(index)
                    }
                }
            }

            Wid.P3RKeycap {
                keyText: "E"
                capSize: 28
                anchors.verticalCenter: parent.verticalCenter
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.switchTab(win.activeTab + 1)
                }
            }
        }

        // 4. Scrollable Settings List with Full-Width Cyan-Topped White Active Bar!
        Flickable {
            id: listFlick
            x: 0
            y: 124
            width: Math.round(win.width * 0.72)
            height: win.height - 276
            property real tabSlideX: 0
            transform: Translate { x: listFlick.tabSlideX }

            ParallelAnimation {
                id: tabSlideAnim
                NumberAnimation { target: listFlick; property: "tabSlideX"; from: -28; to: 0; duration: 170; easing.type: Easing.OutExpo }
                NumberAnimation { target: listFlick; property: "opacity"; from: 0.3; to: 1.0; duration: 150; easing.type: Easing.OutQuad }
            }

            WheelHandler {
                onWheel: event => {
                    var maxY = Math.max(0, listFlick.contentHeight - listFlick.height);
                    listFlick.contentY = Math.max(0, Math.min(maxY, listFlick.contentY - event.angleDelta.y * 0.75));
                }
            }
            contentWidth: width
            contentHeight: rowsCol.implicitHeight + 24
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            // Left Vertical Black Scroll Rail + White Thumb (exact P3R detail!)
            Rectangle {
                x: 34
                y: listFlick.contentY + 60
                width: 8
                height: Math.min(200, listFlick.height * 0.45)
                radius: 4
                color: "#0D0409"
                z: 10

                Rectangle {
                    x: 2
                    width: 4
                    height: Math.max(24, parent.height * (listFlick.height / Math.max(listFlick.height, listFlick.contentHeight)))
                    y: (parent.height - height) * (listFlick.contentY / Math.max(1, listFlick.contentHeight - listFlick.height))
                    radius: 2
                    color: "#FFFFFF"
                }
            }

            // 2-Layer Moving Selection Bar: Fast Pure-White Front Bar + Lagging Electric-Cyan Trail Bar!
            Item {
                id: configBarTrack
                x: 0; y: 0
                width: Math.round(win.width * 0.60)
                height: rowsCol.implicitHeight + 16
                z: 0

                readonly property real targetY: win.activeRow * 56 + 1
                property real frontY: targetY
                Behavior on frontY { NumberAnimation { duration: Dat.Motion.ms(95); easing.type: Easing.OutQuint } }
                property real lagY: targetY
                Behavior on lagY { NumberAnimation { duration: Dat.Motion.ms(225); easing.type: Easing.OutCubic } }

                // Layer 1 (Behind): Lagging Electric-Cyan Trail Bar stretching across stepped rows!
                Rectangle {
                    readonly property real topE: Math.min(configBarTrack.frontY, configBarTrack.lagY) - 6
                    readonly property real botE: Math.max(configBarTrack.frontY + 50, configBarTrack.lagY + 50)
                    x: 0
                    y: Math.round(topE)
                    width: parent.width
                    height: Math.max(50, Math.round(botE - topE))
                    radius: 6
                    color: win.activeCyan
                    antialiasing: true
                }

                // Layer 2 (Front): Fast Pure-White Active-Row Bar
                Rectangle {
                    id: glidingActiveBar
                    x: 0
                    y: Math.round(configBarTrack.frontY)
                    width: parent.width
                    height: 50
                    radius: 6
                    color: "#FFFFFF"
                    antialiasing: true
                }
            }

            Column {
                id: rowsCol
                width: parent.width
                spacing: 4
                z: 1

                Repeater {
                    model: win.settingRows
                    delegate: Item {
                        id: rowItem
                        required property var modelData
                        required property int index

                        width: rowsCol.width
                        height: 52
                        property bool isSel: win.activeRow === index
                        property bool isRecordingThis: modelData.kind === "keybind" && win.recordingAction === modelData.action

                        // Setting Label (right-aligned column like in-game CONFIG!)
                        Text {
                            x: 64
                            width: Math.round(win.width * 0.24)
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            text: rowItem.modelData.label
                            font.family: Dat.Colors.fontDialogue
                            font.pixelSize: 23
                            font.weight: rowItem.isSel ? Font.DemiBold : Font.Normal
                            renderType: Text.NativeRendering
                            color: rowItem.isSel ? win.inkBlack : win.labelCream
                        }

                        // Right-Side Control Pill (x = 32% of screen width, width = 260px)
                        Item {
                            id: ctrlBox
                            x: 64 + Math.round(win.width * 0.24) + 28
                            width: 276
                            height: 36
                            anchors.verticalCenter: parent.verticalCenter

                            // A) P3R CORAL/WHITE SLIDER (Volume / Brightness)
                            Rectangle {
                                visible: rowItem.modelData.kind === "slider"
                                anchors.fill: parent
                                radius: 18
                                color: win.pillDark
                                antialiasing: true

                                property real normVal: {
                                    if (rowItem.modelData.id === "volume") return win.volLevel / 100.0;
                                    if (rowItem.modelData.id === "app_vol") {
                                        var idx = rowItem.modelData.appIdx;
                                        return (win.appSessions && idx < win.appSessions.length) ? (win.appSessions[idx].volume / 100.0) : 0.5;
                                    }
                                    if (rowItem.modelData.id === "brightness") return win.brightLevel / 100.0;
                                    return Math.max(0, Math.min(1, (Shell.wipeDurationMs - 120) / 680.0));
                                }

                                // Unfilled Coral Bar
                                Rectangle {
                                    x: 24
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 48
                                    height: 8
                                    radius: 4
                                    color: win.sliderCoral
                                }

                                // Filled White Left Bar (smoothly interpolated!)
                                Rectangle {
                                    x: 24
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.round((parent.width - 48) * parent.normVal)
                                    height: 8
                                    radius: 4
                                    color: "#FFFFFF"
                                    Behavior on width { NumberAnimation { duration: 110; easing.type: Easing.OutExpo } }
                                }

                                // P3R Ringed White Thumb (smoothly interpolated!)
                                Rectangle {
                                    x: 24 + Math.round((parent.width - 48) * parent.normVal) - 11
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 22; height: 22; radius: 11
                                    color: "transparent"
                                    border.color: win.sliderCoral
                                    border.width: 2.5
                                    antialiasing: true
                                    Behavior on x { NumberAnimation { duration: 110; easing.type: Easing.OutExpo } }

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 12; height: 12; radius: 6
                                        color: "#FFFFFF"
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    function applyX(mx) {
                                        var norm = Math.max(0, Math.min(1, (mx - 24) / (parent.width - 48)));
                                        win.activeRow = rowItem.index;
                                        if (rowItem.modelData.id === "volume") {
                                            var pct = Math.round(norm * 100);
                                            win.volLevel = pct;
                                            Sfx.play("slider");
                                            AudioBackend.setVolume(pct);
                                        } else if (rowItem.modelData.id === "app_vol") {
                                            var apct = Math.round(norm * 100);
                                            var idx = rowItem.modelData.appIdx;
                                            var list = win.appSessions.slice();
                                            if (idx >= 0 && idx < list.length) {
                                                var cur = list[idx];
                                                list[idx] = { pid: cur.pid, name: cur.name, volume: apct, muted: apct > 0 ? false : cur.muted };
                                                win.appSessions = list;
                                                Sfx.play("slider");
                                                AudioBackend.setAppVolume(cur.pid, apct);
                                            }
                                        } else if (rowItem.modelData.id === "brightness") {
                                            var bpct = Math.round(norm * 100);
                                            win.brightLevel = bpct;
                                            Sfx.play("slider");
                                            AudioBackend.setBrightness(bpct);
                                        } else {
                                            var ms = Math.round((120 + norm * 680) / 10) * 10;
                                            Sfx.play("slider");
                                            Shell.setWipeDurationMs(ms);
                                        }
                                    }
                                    onPressed: mouse => applyX(mouse.x)
                                    onPositionChanged: mouse => { if (pressed) applyX(mouse.x); }
                                }
                            }

                            // B) P3R ON / OFF PILL SWITCH
                            Rectangle {
                                visible: rowItem.modelData.kind === "toggle"
                                anchors.fill: parent
                                radius: 18
                                color: win.pillDark
                                border.color: rowItem.isSel ? win.pillDark : "transparent"
                                border.width: 1
                                antialiasing: true

                                property bool isOn: {
                                    if (rowItem.modelData.id === "mute") return win.isMuted;
                                    if (rowItem.modelData.id === "autohz") return HardwareControl.autoHzOnBattery;
                                    if (rowItem.modelData.id === "winkey") return Shell.winKeyHookEnabled;
                                    if (rowItem.modelData.id === "alttab") return Shell.customAltTabEnabled;
                                    if (rowItem.modelData.id === "taskbar") return Shell.hideTaskbarEnabled;
                                    if (rowItem.modelData.id === "callouts") return Shell.fuukaCalloutsEnabled;
                                    if (rowItem.modelData.id === "fuuka_voice") return FuukaBrain.voiceEnabled;
                                    if (rowItem.modelData.id === "sfx") return Shell.sfxEnabled;
                                    return false;
                                }

                                // Sliding White Pill Half
                                Rectangle {
                                    x: parent.isOn ? 2 : (parent.width * 0.5)
                                    y: 2
                                    width: parent.width * 0.5 - 2
                                    height: parent.height - 4
                                    radius: 16
                                    color: "#FFFFFF"
                                    antialiasing: true
                                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutExpo } }
                                }

                                Text {
                                    x: 0; width: parent.width * 0.5; height: parent.height
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: "ON"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 17
                                    font.weight: Font.Bold
                                    font.italic: true
                                    color: parent.isOn ? win.inkBlack : win.sliderCoral
                                }

                                Text {
                                    x: parent.width * 0.5; width: parent.width * 0.5; height: parent.height
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    text: "OFF"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 17
                                    font.weight: Font.Bold
                                    font.italic: true
                                    color: !parent.isOn ? win.inkBlack : win.sliderCoral
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        win.activeRow = rowItem.index;
                                        win.adjustCurrentRow(1);
                                    }
                                }
                            }

                            // C) P3R < VALUE > SELECTOR PILL (horizontal slide for text, vertical per-digit reels for clock!)
                            Rectangle {
                                id: cyclePill
                                visible: rowItem.modelData.kind === "cycle"
                                anchors.fill: parent
                                radius: 18
                                color: win.pillDark
                                clip: true
                                antialiasing: true

                                property bool isClockRow: rowItem.modelData.id === "dh_start" || rowItem.modelData.id === "dh_end"
                                property int clockHour: rowItem.modelData.id === "dh_start" ? Shell.darkHourStart : Shell.darkHourEnd
                                property string valLabel: {
                                    var id = rowItem.modelData.id;
                                    if (id === "hz") return HardwareControl.refreshRate + " Hz";
                                    if (id === "powermode") {
                                        if (HardwareControl.powerMode === "performance") return "Best Performance";
                                        if (HardwareControl.powerMode === "saver") return "Power Saver";
                                        return "Balanced";
                                    }
                                    if (id === "output") return win.activeDeviceName(win.outputDevices, "Default Output");
                                    if (id === "input") return win.activeDeviceName(win.inputDevices, "Default Mic");
                                    if (id === "theme") return win.themeDisplayName();
                                    if (id === "fuuka_vibe") return FuukaBrain.vibe === "rank10" ? "SOCIAL LINK RANK 10" : "SEES NAVIGATOR";
                                    if (id === "fuuka_engine") return FuukaBrain.provider === "nanogpt" ? "CLOUD (NANOGPT)" : "LOCAL (QWEN 3.5)";
                                    return "";
                                }

                                onValLabelChanged: {
                                    if (!isClockRow && win.visible) {
                                        textSlideAnim.restart();
                                    }
                                }

                                Text {
                                    visible: rowItem.isSel
                                    anchors.left: parent.left
                                    anchors.leftMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "<"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 18
                                    font.bold: true
                                    color: "#FFFFFF"
                                    z: 2
                                }

                                // 1) Horizontal Left/Right Interpolating Text (Audio Output / Input / Theme Mode)
                                Item {
                                    visible: !cyclePill.isClockRow
                                    anchors.centerIn: parent
                                    width: parent.width - 56
                                    height: parent.height
                                    clip: true

                                    Text {
                                        id: cycleTxt
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        text: cyclePill.valLabel
                                        font.family: Dat.Colors.fontDialogue
                                        font.pixelSize: 17
                                        renderType: Text.NativeRendering
                                        elide: Text.ElideRight
                                        color: "#FFFFFF"
                                        property real slideX: 0
                                        transform: Translate { x: cycleTxt.slideX }

                                        ParallelAnimation {
                                            id: textSlideAnim
                                            NumberAnimation { target: cycleTxt; property: "slideX"; from: win.lastCycleDir * 44; to: 0; duration: 175; easing.type: Easing.OutExpo }
                                            NumberAnimation { target: cycleTxt; property: "opacity"; from: 0.25; to: 1.0; duration: 145; easing.type: Easing.OutQuad }
                                        }
                                    }
                                }

                                // 2) Vertical Per-Digit Rolling Reels for Clock Hours (18:00 / 06:00)
                                Row {
                                    visible: cyclePill.isClockRow
                                    anchors.centerIn: parent
                                    spacing: 1

                                    property string hStr: cyclePill.clockHour.toString().padStart(2, "0")

                                    RollingDigit { anchors.verticalCenter: parent.verticalCenter; digit: parent.hStr.charAt(0); dir: win.lastCycleDir; enabledAnim: win.visible }
                                    RollingDigit { anchors.verticalCenter: parent.verticalCenter; digit: parent.hStr.charAt(1); dir: win.lastCycleDir; enabledAnim: win.visible }
                                    Text {
                                        text: ":"
                                        font.family: Dat.Colors.fontDialogue
                                        font.pixelSize: 18
                                        renderType: Text.NativeRendering
                                        color: "#FFFFFF"
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: "00"
                                        font.family: Dat.Colors.fontDialogue
                                        font.pixelSize: 18
                                        renderType: Text.NativeRendering
                                        color: "#FFFFFF"
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                Text {
                                    visible: rowItem.isSel
                                    anchors.right: parent.right
                                    anchors.rightMargin: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: ">"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 18
                                    font.bold: true
                                    color: "#FFFFFF"
                                    z: 2
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mouse => {
                                        win.activeRow = rowItem.index;
                                        win.adjustCurrentRow(mouse.x < parent.width * 0.45 ? -1 : 1);
                                    }
                                }
                            }

                            // D) KEYBIND RECORDER PILL
                            Rectangle {
                                visible: rowItem.modelData.kind === "keybind"
                                anchors.fill: parent
                                radius: 18
                                color: rowItem.isRecordingThis ? win.activeCyan : win.pillDark
                                antialiasing: true

                                Text {
                                    anchors.centerIn: parent
                                    text: rowItem.isRecordingThis
                                        ? "Press keys..."
                                        : ((Shell.hotkeys && Shell.hotkeys[rowItem.modelData.action]) || "")
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 16
                                    font.weight: Font.Bold
                                    font.italic: rowItem.isRecordingThis
                                    color: rowItem.isRecordingThis ? win.inkBlack : "#FFFFFF"
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        win.activeRow = rowItem.index;
                                        if (rowItem.isRecordingThis) {
                                            win.recordingAction = "";
                                            win.statusHint = "";
                                        } else {
                                            win.recordingAction = rowItem.modelData.action;
                                            win.statusHint = "Press a modifier + key (e.g. Alt+Q, Ctrl+Space, or F1-F12). Esc cancels.";
                                        }
                                        keyScope.forceActiveFocus();
                                    }
                                }
                            }

                            // E) ACTION PILL (Windows Settings Deep-Link OR Reset Defaults)
                            Rectangle {
                                visible: rowItem.modelData.kind === "action"
                                anchors.fill: parent
                                radius: 18
                                color: win.pillDark
                                antialiasing: true

                                Text {
                                    anchors.centerIn: parent
                                    text: rowItem.modelData.uri ? "Open Settings  →" : "Restore Defaults"
                                    font.family: Dat.Colors.fontUI
                                    font.pixelSize: 15
                                    font.weight: Font.Bold
                                    font.italic: true
                                    color: rowItem.modelData.uri ? "#FFFFFF" : win.sliderCoral
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        win.activeRow = rowItem.index;
                                        win.recordingAction = "";
                                        if (rowItem.modelData.uri) {
                                            Sfx.play("confirm_1");
                                            Shell.closeAudioDisplay();
                                            Shell.closeDialogueHub();
                                            NetworkBackend.openWindowsSettings(rowItem.modelData.uri);
                                        } else {
                                            Sfx.play("confirm_2");
                                            Shell.resetHotkeys();
                                            win.statusHint = "Keybinds restored to defaults!";
                                        }
                                    }
                                }
                            }
                        }

                        // Numeric readout beside slider (e.g. "80%" or "390ms")
                        Text {
                            visible: rowItem.modelData.kind === "slider"
                            x: ctrlBox.x + ctrlBox.width + 14
                            anchors.verticalCenter: parent.verticalCenter
                            text: rowItem.modelData.id === "wipespeed"
                                ? (Shell.wipeDurationMs + "ms")
                                : ((rowItem.modelData.id === "volume" ? win.volLevel : win.brightLevel) + "%")
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 16
                            font.weight: Font.Bold
                            font.italic: true
                            color: rowItem.isSel ? win.inkBlack : win.labelCream
                        }

                        MouseArea {
                            anchors.fill: parent
                            z: -1
                            hoverEnabled: true
                            onEntered: {
                                win.activeRow = rowItem.index;
                                if (win.recordingAction === "") win.statusHint = "";
                            }
                        }
                    }
                }
            }
        }

        // 5. Pure-White Bottom Footer Band with Oversized Italic "CONFIG" Watermark + Authentic P3R Guide Bar!
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 140
            color: "#FFFFFF"
            clip: true

            // Oversized 228px bold-italic CONFIG watermark bleeding slightly past top & bottom edges (configs in game.png!)
            Text {
                x: -18
                y: -58
                text: "CONFIG"
                font.family: Dat.Colors.fontUI
                font.pixelSize: 228
                font.weight: Font.Black
                font.italic: true
                font.letterSpacing: -8
                color: win.footerText
            }

            // Bottom-Right Authentic P3R Guide Assembly
            Column {
                anchors.right: parent.right
                anchors.rightMargin: 40
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Text {
                    anchors.right: parent.right
                    text: "Which do you want to change?"
                    font.family: Dat.Colors.fontDialogue
                    font.pixelSize: 24
                    font.weight: Font.Bold
                    font.italic: true
                    style: Text.Outline
                    styleColor: win.pillDark
                    renderType: Text.NativeRendering
                    color: "#FFFFFF"
                }

                // Guide ─── rule
                Row {
                    anchors.right: parent.right
                    spacing: 8

                    Text {
                        text: "Guide"
                        font.family: Dat.Colors.fontUI
                        font.pixelSize: 12
                        font.weight: Font.Black
                        color: "#FFFFFF"
                        style: Text.Outline
                        styleColor: win.pillDark
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Rectangle {
                        width: 440
                        height: 2
                        color: "#B4AAB0"
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                // P3R Keycap Prompts: [A][D] Change · [Q][E] Tab · [C] Close · [H] Default Settings
                Row {
                    anchors.right: parent.right
                    spacing: 16

                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "A"; capSize: 24; fontSize: 13 }
                        Wid.P3RKeycap { keyText: "D"; capSize: 24; fontSize: 13 }
                        Text {
                            text: "Change"
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 15
                            font.weight: Font.Black
                            font.italic: true
                            color: "#FFFFFF"
                            style: Text.Outline
                            styleColor: win.pillDark
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "Q"; capSize: 24; fontSize: 13 }
                        Wid.P3RKeycap { keyText: "E"; capSize: 24; fontSize: 13 }
                        Text {
                            text: "Tab"
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 15
                            font.weight: Font.Black
                            font.italic: true
                            color: "#FFFFFF"
                            style: Text.Outline
                            styleColor: win.pillDark
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "C"; capSize: 24; fontSize: 13 }
                        Text {
                            text: "Close"
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 15
                            font.weight: Font.Black
                            font.italic: true
                            color: "#FFFFFF"
                            style: Text.Outline
                            styleColor: win.pillDark
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    Row {
                        spacing: 4
                        Wid.P3RKeycap { keyText: "H"; capSize: 24; fontSize: 13 }
                        Text {
                            text: "Default Settings"
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 15
                            font.weight: Font.Black
                            font.italic: true
                            color: "#FFFFFF"
                            style: Text.Outline
                            styleColor: win.pillDark
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: keyScope.forceActiveFocus()
            }
        }
    }

    component RollingDigit: Item {
        id: rd
        required property string digit
        required property int dir
        required property bool enabledAnim
        width: 10
        height: 28
        clip: true

        onDigitChanged: {
            if (enabledAnim) rollAnim.restart();
        }

        Text {
            id: dTxt
            anchors.centerIn: parent
            text: rd.digit
            font.family: Dat.Colors.fontDialogue
            font.pixelSize: 18
            renderType: Text.NativeRendering
            color: "#FFFFFF"
            property real slideY: 0
            transform: Translate { y: dTxt.slideY }

            ParallelAnimation {
                id: rollAnim
                NumberAnimation { target: dTxt; property: "slideY"; from: rd.dir * 20; to: 0; duration: 165; easing.type: Easing.OutExpo }
                NumberAnimation { target: dTxt; property: "opacity"; from: 0.2; to: 1.0; duration: 135; easing.type: Easing.OutQuad }
            }
        }
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        z: 30

        Keys.onPressed: event => {
            if (win.recordingAction !== "") {
                if (event.key === Qt.Key_Escape) {
                    win.recordingAction = "";
                    win.statusHint = "";
                    event.accepted = true;
                    return;
                }
                var combo = win.formatQtKey(event);
                if (combo !== "") {
                    var ok = Shell.setHotkey(win.recordingAction, combo);
                    Sfx.play(ok ? "confirm_2" : "error");
                    win.recordingAction = "";
                    win.statusHint = ok ? ("Bound to " + combo + "!") : "Use Alt/Ctrl/Shift + key or F1-F12.";
                }
                event.accepted = true;
                return;
            }

            if (event.key === Qt.Key_Escape || event.key === Qt.Key_C) {
                Sfx.play("cancel");
                Shell.closeAudioDisplay();
                event.accepted = true;
            } else if (event.key === Qt.Key_H) {
                Sfx.play("confirm_2");
                Shell.resetHotkeys();
                Shell.setThemeMode("schedule");
                Shell.setWipeDurationMs(390);
                win.statusHint = "Restored default settings & keybinds!";
                event.accepted = true;
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                win.activeRow = (win.activeRow + 1) % win.settingRows.length;
                win.statusHint = "";
                var targetY = win.activeRow * 56;
                if (targetY > listFlick.contentY + listFlick.height - 80) {
                    listFlick.contentY = Math.min(listFlick.contentHeight - listFlick.height, targetY - listFlick.height + 100);
                } else if (win.activeRow === 0) {
                    listFlick.contentY = 0;
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
                win.activeRow = (win.activeRow - 1 + win.settingRows.length) % win.settingRows.length;
                win.statusHint = "";
                var upY = win.activeRow * 56;
                if (upY < listFlick.contentY) {
                    listFlick.contentY = Math.max(0, upY - 12);
                } else if (win.activeRow === win.settingRows.length - 1) {
                    listFlick.contentY = Math.max(0, listFlick.contentHeight - listFlick.height);
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
                win.adjustCurrentRow(-1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_D) {
                win.adjustCurrentRow(1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Q) {
                win.switchTab(win.activeTab - 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_E) {
                win.switchTab(win.activeTab + 1);
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                var r = win.settingRows[win.activeRow];
                if (r.id === "app_vol") {
                    Sfx.play("toggle");
                    AudioBackend.toggleAppMute(r.pid);
                } else if (r.kind === "toggle" || r.kind === "cycle") {
                    win.adjustCurrentRow(1);
                } else if (r.kind === "keybind") {
                    win.recordingAction = r.action;
                    win.statusHint = "Press a modifier + key (e.g. Alt+Q, Ctrl+Space, or F1-F12). Esc cancels.";
                } else if (r.kind === "action") {
                    if (r.uri) {
                        Sfx.play("confirm_1");
                        Shell.closeAudioDisplay();
                        Shell.closeDialogueHub();
                        NetworkBackend.openWindowsSettings(r.uri);
                    } else {
                        Shell.resetHotkeys();
                        win.statusHint = "Keybinds restored to defaults!";
                    }
                }
                event.accepted = true;
            }
        }
    }
}

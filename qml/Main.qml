import QtQuick
import "./data" as Dat
import "./layers" as Lay

// 2-Tier Hybrid Performance Host:
// - TIER 1 (Hot & Ready, <12ms instant open, 0.0% idle CPU/GPU):
//     DialogueHub (Win/Alt+Q), Searchapp (Alt+Space), AltTabSwitcher (Alt+Tab),
//     WindowWipe (P5X Diagonal Slash), WalkmanPlayer (Alt+M), ActiveWindowsDock
// - TIER 2 (Cold On-Demand Loader, 0 MB RAM/VRAM idle):
//     AudioDisplay (CONFIG), Calendar (Alt+C), MonthlyCalendar, ClockHud (Alt+T), WalkmanDeviceDock
QtObject {
    id: shellRoot

    property bool _syncDarkHour: {
        Dat.Colors.darkHour = Shell.darkHourMode;
        return Shell.darkHourMode;
    }

    property bool _syncMakoto: {
        Dat.Colors.makoto = Shell.makotoMode;
        return Shell.makotoMode;
    }

    // Tier 2 keep-alive flags (only active during open/close animations)
    property bool _calendarKeepAlive: false
    property bool _monthlyCalendarKeepAlive: false
    property bool _audioKeepAlive: false
    property bool _networkKeepAlive: false
    property bool _mailKeepAlive: false
    property bool _taskManagerKeepAlive: false
    property bool _clipboardKeepAlive: false
    property bool _calloutKeepAlive: false
    property bool _snipKeepAlive: false
    property bool _clockKeepAlive: false
    property bool _batteryKeepAlive: false
    property bool _deviceDockKeepAlive: false

    // Predictive Lifecycle State Machine (0 MB idle; async pre-warm on dwell; deferred teardown!)
    property string _warmModalSlot: ""
    property string _pendingWarmSlot: ""

    readonly property bool _anyOverlayOpen:
        Shell.dialogueHubOpen || Shell.searchAppOpen || Shell.altTabOpen ||
        Shell.calendarOpen || Shell.monthlyCalendarOpen || Shell.audioDisplayOpen ||
        Shell.networkPanelOpen || Shell.mailOverlayOpen || Shell.taskManagerOpen ||
        Shell.clipboardOpen || Shell.snipOpen || Shell.clockPeekOpen || Shell.mediaPeekOpen

    readonly property bool _clockShouldShow:
        (Shell.dialogueHubOpen && Shell.dialogueSubMode === "" && !Shell.calendarOpen && !Shell.monthlyCalendarOpen)
        || Shell.clockPeekOpen

    // Sony Walkman USB/MTP hardware dock temporarily disabled (MediaPlayer blade remains active!)
    readonly property bool _deviceDockShouldShow: false

    // Raw predicted next Tier-2 modal based on live UI context
    readonly property string _desiredWarmSlot: {
        if (Shell.calendarOpen && !Shell.monthlyCalendarOpen) return "monthly_calendar";
        if (Shell.dialogueHubOpen && !Shell.searchAppOpen && Shell.dialogueSubMode === "") {
            var tgt = hubSearchStageLayer ? hubSearchStageLayer.predictedTarget : "";
            if (tgt === "audio" || tgt === "network" || tgt === "taskman" ||
                tgt === "clipboard" || tgt === "mail" || tgt === "calendar") {
                return tgt;
            }
        }
        return "";
    }

    on_AnyOverlayOpenChanged: {
        if (_anyOverlayOpen) {
            _reclaimTimer.stop();
            _warmReleaseTimer.stop();
        } else {
            _predictDwellTimer.stop();
            _warmReleaseTimer.restart();
            _reclaimTimer.restart();
        }
    }

    on_DesiredWarmSlotChanged: {
        _predictDwellTimer.stop();
        if (_desiredWarmSlot === "") {
            // Defer unloading speculative warm slots until after any active animation settles!
            if (_warmModalSlot !== "") _warmReleaseTimer.restart();
            return;
        }
        _warmReleaseTimer.stop();
        _pendingWarmSlot = _desiredWarmSlot;
        _predictDwellTimer.interval = (_desiredWarmSlot === "monthly_calendar") ? 450 : 185;
        _predictDwellTimer.restart();
    }

    // Wait for a brief hover/focus dwell (185ms) or intro settle (450ms) so fast scrolling triggers zero loads!
    property Timer _predictDwellTimer: Timer {
        interval: 185
        repeat: false
        onTriggered: {
            if (shellRoot._desiredWarmSlot === shellRoot._pendingWarmSlot && shellRoot._pendingWarmSlot !== "") {
                shellRoot._warmModalSlot = shellRoot._pendingWarmSlot;
            }
        }
    }

    // Deferred teardown: only drop unused speculative loaders after exit animations finish!
    property Timer _warmReleaseTimer: Timer {
        interval: 380
        repeat: false
        onTriggered: {
            if (shellRoot._desiredWarmSlot === "") {
                shellRoot._warmModalSlot = "";
            }
        }
    }

    on_ClockShouldShowChanged: {
        if (_clockShouldShow) {
            _clockKeepAlive = true;
            _batteryKeepAlive = true;
            if (clockLoader.item) clockLoader.item.openNow();
            if (batteryLoader.item) batteryLoader.item.openNow();
        }
    }

    on_DeviceDockShouldShowChanged: {
        if (_deviceDockShouldShow) {
            _deviceDockKeepAlive = true;
            if (deviceDockLoader.item) deviceDockLoader.item.openNow();
        }
    }

    property Connections _shellHooks: Connections {
        target: Shell

        function onCalendarOpenChanged() {
            if (Shell.calendarOpen) {
                shellRoot._calendarKeepAlive = true;
                if (calendarLoader.item) calendarLoader.item.beginOpen();
            }
        }

        function onMonthlyCalendarOpenChanged() {
            if (Shell.monthlyCalendarOpen) {
                shellRoot._monthlyCalendarKeepAlive = true;
                if (monthlyCalendarLoader.item) monthlyCalendarLoader.item.openNow();
            }
        }

        function onDialogueHubOpenChanged() {
            if (Shell.dialogueHubOpen) {
                ActiveWindows.refresh();
            }
        }

        function onAudioDisplayOpenChanged() {
            if (Shell.audioDisplayOpen) {
                shellRoot._audioKeepAlive = true;
                if (audioDisplayLoader.item) audioDisplayLoader.item.openNow();
            }
        }

        function onNetworkPanelOpenChanged() {
            if (Shell.networkPanelOpen) {
                shellRoot._networkKeepAlive = true;
                if (networkLoader.item) networkLoader.item.openNow();
            }
        }

        function onMailOverlayOpenChanged() {
            if (Shell.mailOverlayOpen) {
                shellRoot._mailKeepAlive = true;
                if (mailLoader.item) mailLoader.item.openNow();
            }
        }

        function onSnipOpenChanged() {
            if (Shell.snipOpen) {
                shellRoot._snipKeepAlive = true;
                if (snipLoader.item) snipLoader.item.openNow();
            }
        }

        function onTaskManagerOpenChanged() {
            if (Shell.taskManagerOpen) {
                shellRoot._taskManagerKeepAlive = true;
                if (taskManagerLoader.item) taskManagerLoader.item.openNow();
            }
        }

        function onClipboardOpenChanged() {
            if (Shell.clipboardOpen) {
                shellRoot._clipboardKeepAlive = true;
                if (clipboardLoader.item) clipboardLoader.item.openNow();
            }
        }

        function onCalloutTriggered() {
            shellRoot._calloutKeepAlive = true;
            if (calloutLoader.item) calloutLoader.item.showCallout();
        }
    }

    // Strictly guarded memory reclaim: NEVER page out or GC mid-session while ANY overlay is active!
    property Timer _reclaimTimer: Timer {
        interval: 480
        repeat: false
        onTriggered: {
            if (!shellRoot._anyOverlayOpen) {
                MemoryHelper.reclaimIdleMemory();
            }
        }
    }

    // =========================================================================
    // TIER 1 — HOT & INSTANT (<12ms, hidden at 0.0% idle CPU/GPU)
    // =========================================================================

    // Unified Bidirectional Alt+Q Hub <-> Alt+Space Search Launcher Stage (true shape morph both ways!)
    property var hubSearchStageLayer: Lay.HubSearchStage {
        onClosedCompletely: {
            if (!Shell.dialogueHubOpen && !Shell.searchAppOpen) {
                shellRoot._reclaimTimer.restart();
            }
        }
    }

    property var altTabLayer: Lay.AltTabSwitcher {
        onClosedCompletely: {
            if (!Shell.altTabOpen) shellRoot._reclaimTimer.restart();
        }
    }

    property var walkmanLayer: Lay.WalkmanPlayer {
        onClosedCompletely: shellRoot._reclaimTimer.restart()
    }

    property var activeWindowsLayer: Lay.ActiveWindowsDock {
        onClosedCompletely: shellRoot._reclaimTimer.restart()
    }

    property var windowWipeLayer: Lay.WindowWipe {
        onFinished: shellRoot._reclaimTimer.restart()
    }

    property Connections _wipeHook: Connections {
        target: ActiveWindows
        function onWipeRequested(hwnd, gx, gy, gw, gh, hasCap, seq, reverse, chainHwnd) {
            shellRoot.windowWipeLayer.startWipe(hwnd, gx, gy, gw, gh, hasCap, seq, reverse, chainHwnd);
        }
    }

    property var systemOsdLayer: Lay.SystemOsd {}
    property var mailBadgeLayer: Lay.MailBadge {}
    property var bottomEdgeLayer: Lay.BottomEdgeTrigger {}

    // =========================================================================
    // TIER 2 — COLD ON-DEMAND LOADERS (0 MB RAM/VRAM when closed)
    // =========================================================================

    // 1. 4-Stage P3R Kotone Calendar (Alt+C)
    property Loader calendarLoader: Loader {
        id: calendarLoader
        active: Shell.calendarOpen || shellRoot._calendarKeepAlive || shellRoot._warmModalSlot === "calendar"
        asynchronous: !(Shell.calendarOpen || shellRoot._calendarKeepAlive)
        source: "./layers/Calendar.qml"
        onLoaded: {
            if (Shell.calendarOpen && item) item.beginOpen();
        }
    }
    property Connections _calUnloadConn: Connections {
        target: calendarLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!Shell.calendarOpen) {
                shellRoot._calendarKeepAlive = false;
                shellRoot._reclaimTimer.restart();
                Shell.onModalClosedCompletely();
            }
        }
    }

    // 2. Full FeMC Monthly Calendar (Alt+C -> Enter, predictively pre-warmed async while viewing Calendar!)
    property Loader monthlyCalendarLoader: Loader {
        id: monthlyCalendarLoader
        active: Shell.monthlyCalendarOpen || shellRoot._monthlyCalendarKeepAlive || shellRoot._warmModalSlot === "monthly_calendar"
        asynchronous: !(Shell.monthlyCalendarOpen || shellRoot._monthlyCalendarKeepAlive)
        source: "./layers/MonthlyCalendar.qml"
        onLoaded: {
            if (Shell.monthlyCalendarOpen && item) item.openNow();
        }
    }
    property Connections _monthlyCalUnloadConn: Connections {
        target: monthlyCalendarLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!Shell.monthlyCalendarOpen) {
                shellRoot._monthlyCalendarKeepAlive = false;
                shellRoot._reclaimTimer.restart();
                Shell.onModalClosedCompletely();
            }
        }
    }

    // 3. Full FeMC CONFIG Screen (predictively pre-warmed async on dwell in System & Tools)
    property Loader audioDisplayLoader: Loader {
        id: audioDisplayLoader
        active: Shell.audioDisplayOpen || shellRoot._audioKeepAlive || shellRoot._warmModalSlot === "audio"
        asynchronous: !(Shell.audioDisplayOpen || shellRoot._audioKeepAlive)
        source: "./layers/AudioDisplay.qml"
        onLoaded: {
            if (Shell.audioDisplayOpen && item) item.openNow();
        }
    }
    property Connections _audioUnloadConn: Connections {
        target: audioDisplayLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!Shell.audioDisplayOpen) {
                shellRoot._audioKeepAlive = false;
                shellRoot._reclaimTimer.restart();
                Shell.onModalClosedCompletely();
            }
        }
    }

    // 4. Fuuka's Network & Bluetooth Wireless Scan Panel (Cold On-Demand, 0 MB idle!)
    property Loader networkLoader: Loader {
        id: networkLoader
        active: Shell.networkPanelOpen || shellRoot._networkKeepAlive || shellRoot._warmModalSlot === "network"
        asynchronous: !(Shell.networkPanelOpen || shellRoot._networkKeepAlive)
        source: "./layers/NetworkPanel.qml"
        onLoaded: {
            if (Shell.networkPanelOpen && item) item.openNow();
        }
    }
    property Connections _networkUnloadConn: Connections {
        target: networkLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!Shell.networkPanelOpen) {
                Qt.callLater(function() {
                    if (!Shell.networkPanelOpen) {
                        shellRoot._networkKeepAlive = false;
                        shellRoot._reclaimTimer.restart();
                        Shell.onModalClosedCompletely();
                    }
                });
            }
        }
    }

    // 4b. P3R FeMC "MAIL / TODAY'S New Message" Notification Inbox (Alt+N / Top-Right Badge)
    property Loader mailLoader: Loader {
        id: mailLoader
        active: Shell.mailOverlayOpen || shellRoot._mailKeepAlive || shellRoot._warmModalSlot === "mail"
        asynchronous: !(Shell.mailOverlayOpen || shellRoot._mailKeepAlive)
        source: "./layers/MailOverlay.qml"
        onLoaded: {
            if (Shell.mailOverlayOpen && item) item.openNow();
        }
    }
    property Connections _mailUnloadConn: Connections {
        target: mailLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!Shell.mailOverlayOpen) {
                Qt.callLater(function() {
                    if (!Shell.mailOverlayOpen) {
                        shellRoot._mailKeepAlive = false;
                        shellRoot._reclaimTimer.restart();
                        Shell.onModalClosedCompletely();
                    }
                });
            }
        }
    }

    // 4c. Native P3R Kotone Snipping Tool (Alt+S / PrintScreen, Tier 2 On-Demand, 0 MB idle!)
    property Loader snipLoader: Loader {
        id: snipLoader
        active: Shell.snipOpen || shellRoot._snipKeepAlive
        source: "./layers/SnipOverlay.qml"
        onLoaded: {
            if (Shell.snipOpen && item) item.openNow();
        }
    }
    property Connections _snipUnloadConn: Connections {
        target: snipLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!Shell.snipOpen) {
                Qt.callLater(function() {
                    if (!Shell.snipOpen) {
                        shellRoot._snipKeepAlive = false;
                        shellRoot._reclaimTimer.restart();
                    }
                });
            }
        }
    }

    // 4d. Fuuka's System Analysis Task Manager (Alt+X, Tier 2 On-Demand, 0 MB idle!)
    property Loader taskManagerLoader: Loader {
        id: taskManagerLoader
        active: Shell.taskManagerOpen || shellRoot._taskManagerKeepAlive || shellRoot._warmModalSlot === "taskman"
        asynchronous: !(Shell.taskManagerOpen || shellRoot._taskManagerKeepAlive)
        source: "./layers/TaskManager.qml"
        onLoaded: {
            if (Shell.taskManagerOpen && item) item.openNow();
        }
    }
    property Connections _tmUnloadConn: Connections {
        target: taskManagerLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!Shell.taskManagerOpen) {
                Qt.callLater(function() {
                    if (!Shell.taskManagerOpen) {
                        shellRoot._taskManagerKeepAlive = false;
                        shellRoot._reclaimTimer.restart();
                        Shell.onModalClosedCompletely();
                    }
                });
            }
        }
    }

    // 4d-2. P3R Clipboard Vault & Quick Memos (Alt+V, Tier 2 On-Demand, 0 MB idle!)
    property Loader clipboardLoader: Loader {
        id: clipboardLoader
        active: Shell.clipboardOpen || shellRoot._clipboardKeepAlive || shellRoot._warmModalSlot === "clipboard"
        asynchronous: !(Shell.clipboardOpen || shellRoot._clipboardKeepAlive)
        source: "./layers/ClipboardVault.qml"
        onLoaded: {
            if (Shell.clipboardOpen && item) item.openNow();
        }
    }
    property Connections _clipUnloadConn: Connections {
        target: clipboardLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!Shell.clipboardOpen) {
                Qt.callLater(function() {
                    if (!Shell.clipboardOpen) {
                        shellRoot._clipboardKeepAlive = false;
                        shellRoot._reclaimTimer.restart();
                        Shell.onModalClosedCompletely();
                    }
                });
            }
        }
    }

    // 4e. Fuuka Live Navigator Callouts (Tier 2 On-Demand, 0 MB idle!)
    property Loader calloutLoader: Loader {
        id: calloutLoader
        active: shellRoot._calloutKeepAlive
        source: "./layers/FuukaCallout.qml"
        onLoaded: {
            if (shellRoot._calloutKeepAlive && item) item.showCallout();
        }
    }
    property Connections _calloutUnloadConn: Connections {
        target: calloutLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            Qt.callLater(function() {
                shellRoot._calloutKeepAlive = false;
                shellRoot._reclaimTimer.restart();
            });
        }
    }

    // 5. On-Demand Top-Left ATLUS Clock HUD (kept warm hidden across active Alt+Q Hub sessions for 0ms return; 0 MB idle!)
    property Loader clockLoader: Loader {
        id: clockLoader
        active: shellRoot._clockShouldShow || shellRoot._clockKeepAlive || Shell.dialogueHubOpen
        source: "./layers/ClockHud.qml"
        onLoaded: {
            if (shellRoot._clockShouldShow && item) item.openNow();
        }
    }
    property Connections _clockUnloadConn: Connections {
        target: clockLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!shellRoot._clockShouldShow) {
                shellRoot._clockKeepAlive = false;
                if (!shellRoot._anyOverlayOpen) shellRoot._reclaimTimer.restart();
            }
        }
    }

    // 5b. On-Demand P3R Party Battery HUD (kept warm hidden across active Alt+Q Hub sessions for 0ms return; 0 MB idle!)
    property Loader batteryLoader: Loader {
        id: batteryLoader
        active: shellRoot._clockShouldShow || shellRoot._batteryKeepAlive || Shell.dialogueHubOpen
        source: "./layers/PartyBatteryHud.qml"
        onLoaded: {
            if (shellRoot._clockShouldShow && item) item.openNow();
        }
    }
    property Connections _batteryUnloadConn: Connections {
        target: batteryLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!shellRoot._clockShouldShow) {
                Qt.callLater(function() {
                    if (!shellRoot._clockShouldShow) {
                        shellRoot._batteryKeepAlive = false;
                        if (!shellRoot._anyOverlayOpen) shellRoot._reclaimTimer.restart();
                    }
                });
            }
        }
    }

    // 6. On-Demand Sony Walkman NWZ-B173F Hardware Dock (ONLY when plugged in!)
    property Loader deviceDockLoader: Loader {
        id: deviceDockLoader
        active: shellRoot._deviceDockShouldShow || shellRoot._deviceDockKeepAlive
        source: "./layers/WalkmanDeviceDock.qml"
        onLoaded: {
            if (shellRoot._deviceDockShouldShow && item) item.openNow();
        }
    }
    property Connections _deviceDockUnloadConn: Connections {
        target: deviceDockLoader.item
        ignoreUnknownSignals: true
        function onClosedCompletely() {
            if (!shellRoot._deviceDockShouldShow) {
                shellRoot._deviceDockKeepAlive = false;
                shellRoot._reclaimTimer.restart();
            }
        }
    }
}

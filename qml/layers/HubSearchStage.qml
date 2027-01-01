import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Shapes
import "../data" as Dat
import "../widgets" as Wid

// Unified Bidirectional Tier-1 Stage: UI #1 (Alt+Q Hub) <-> UI #2 (Alt+Space Search Launcher)
// - Top-to-bottom bright-pink Diagonal App Highway (Pinned Apps at top -> Active Tab items below, ZERO empty pink void!)
// - Authentic 2-Layer P3R Moving Selection Bar: Fast Front White Bar + Lagging Electric-Cyan Trail Bar stretching across rows!
// - Pure 2-Color White <-> Pink Pixel-Exact Polarity Inversion inside the moving White Bar!
// - Strictly Staged Choreography: Stage transforms FIRST -> Apps whip down along the -62 deg highway SECOND (and retract FIRST on Esc!)
Window {
    id: win

    title: "P3R Kotone — Hub & Launcher Stage"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.Tool
    color: "transparent"
    visible: false

    // Live controller bindings
    property bool hubOpen: Shell.dialogueHubOpen
    property bool searchOpen: Shell.searchAppOpen
    property string subMode: Shell.dialogueSubMode
    property bool allowAutoClose: false

    // Master staged animation coordinates (ZERO opacity fades!)
    property real morphT: 0.0         // 0.0 = Alt+Q Hub, 1.0 = Search stage transformed
    property real hubEnterT: 0.0      // 0 = Hub elements off-edge, 1 = resting
    property real searchPanelT: 0.0   // 0 = Right Kotone plane & bottom Info off-edge, 1 = resting
    property real appsSlideT: 0.0     // 0 = Apps retracted off top of diagonal highway, 1 = seated!

    // ── UI #1 Hub State ──
    property string menuPage: "root"
    property int currentIndex: 0
    property int savedRootIndex: 0
    property int eyeFrame: 1
    property int lineSeed: 0

    // ── UI #2 Search State ──
    property bool searchMode: false
    property int activeTab: 0         // 0=Apps (backend 1), 1=Frequent (2), 2=Files (3), 3=Settings (4)
    property var instantItems: []
    property var fileItems: []
    property var mainItems: []
    property int pinnedCount: 0
    property int mainIndex: 0
    property int scrollTop: 0
    property bool searchingFiles: false

    // Top-to-Bottom Diagonal Highway Layout Constants
    readonly property real highwayCenterX: stageBackdrop.searchHighwayCenterX
    readonly property real highwayCenterY: stageBackdrop.searchHighwayCenterY
    readonly property real diagonalSlope: 0.5317 // cot(62 deg)
    readonly property real listTopY: Math.round(height * 0.16)
    readonly property real rowStep: 62
    readonly property real rowWidth: 424
    readonly property real barHeight: 66
    readonly property int visibleSlots: Math.max(5, Math.floor((height - listTopY - 110) / rowStep))
    property bool scrollAnimEnabled: true
    property bool bladeHoldVisible: false
    property bool rightPanelPrewarmed: false
    property bool rightPanelKeepWarm: false
    property bool quitAfterClose: false
    property real searchMouseX: 0.0
    property real searchMouseY: 0.0

    // Context prediction signal for Main.qml's Predictive Lifecycle Manager
    readonly property string predictedTarget: {
        if (!hubOpen || searchOpen || subMode !== "") return "";
        var list = activeChoices;
        if (currentIndex < 0 || currentIndex >= list.length) return "";
        var id = list[currentIndex].id;
        if (id === "search" || id === "audio" || id === "network" || id === "taskman" ||
            id === "clipboard" || id === "mail" || id === "calendar") {
            return id;
        }
        return "";
    }

    onPredictedTargetChanged: {
        if (predictedTarget === "search") {
            prewarmSearchPanelTimer.restart();
        } else {
            prewarmSearchPanelTimer.stop();
        }
    }

    Timer {
        id: prewarmSearchPanelTimer
        interval: 390
        repeat: false
        onTriggered: {
            if (win.hubOpen && !win.searchOpen && win.subMode === "" && win.predictedTarget === "search") {
                win.rightPanelPrewarmed = true;
            }
        }
    }

    // Smooth GPU scroll & 2-Layer Moving Active Bar physics (binding NEVER broken by JS assignment!)
    property real scrollOffset: scrollTop
    Behavior on scrollOffset {
        enabled: win.scrollAnimEnabled
        NumberAnimation { duration: Dat.Motion.ms(145); easing.type: Easing.OutQuint }
    }

    readonly property real targetBarY: listTopY + (mainIndex - scrollTop) * rowStep - barHeight * 0.5
    readonly property real activeRowCenterX: highwayCenterX - ((targetBarY + barHeight * 0.5) - highwayCenterY) * diagonalSlope

    // Layer 1 (Front): Fast Pure-White Bar snapping cleanly to selected row
    property real whiteBarY: targetBarY
    Behavior on whiteBarY {
        NumberAnimation { duration: Dat.Motion.ms(105); easing.type: Easing.OutQuint }
    }

    // Layer 2 (Behind): Lagging Electric-Cyan Trail Bar stretching across previous row(s) as you move!
    property real lagBarY: targetBarY
    Behavior on lagBarY {
        NumberAnimation { duration: Dat.Motion.ms(245); easing.type: Easing.OutCubic }
    }

    readonly property var tabTitles: ["APPS", "FREQUENT", "FILES", "SETTINGS"]
    readonly property bool isDh: Dat.Colors.darkHour
    readonly property bool isMakoto: Dat.Colors.makoto
    readonly property string themeSuffix: Dat.Colors.themeSuffix
    readonly property string heroName: isMakoto ? "Makoto" : "Kotone"

    // Shared Hub Text Palette (Kotone Pink / Makoto Electric Blue / Dark Hour Emerald)
    readonly property color speakerInk: isDh ? "#A6D4C2" : (isMakoto ? "#9CC8FF" : "#D6BE9C")
    readonly property color bodyInk: isDh ? "#B4CFC4" : (isMakoto ? "#B8CBE0" : "#C9B3BD")
    readonly property color choiceInk: isDh ? "#F0FCF6" : (isMakoto ? "#EEF6FF" : "#FCF0F4")
    readonly property color pillBg: isDh ? "#ECFDF5" : (isMakoto ? "#EEF6FF" : "#FFF1F8")
    readonly property color pillTopStripe: isDh ? "#1DB978" : (isMakoto ? "#1488FF" : "#FA508B")
    readonly property color pillTextSelected: isDh ? "#0E7A4E" : (isMakoto ? "#0B66E0" : "#FF5895")

    // Dynamic Tab-Synced 2-Color Polarity (smoothly interpolates across Q/E tabs & morphs back to Pink on Esc!)
    readonly property color pinkFace: stageBackdrop.curAccentCol
    readonly property color pinkSlab: stageBackdrop.curSlabCol
    readonly property color cyanTrail: isDh ? "#4ADE80" : "#00D8FF"
    readonly property color pureWhite: "#FFFFFF"

    readonly property var activeItem: {
        if (mainItems && mainIndex >= 0 && mainIndex < mainItems.length) {
            return mainItems[mainIndex];
        }
        return null;
    }

    signal closedCompletely()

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
        { id: "audio",     label: "Configs",              prompt: "Adjust volume, per-app mixer, 144 Hz refresh rate, power mode, Dark Hour schedule, and keybinds!" },
        { id: "network",   label: "Network & Bluetooth",  prompt: "I'm picking up strong wireless signals nearby! Let's check Wi-Fi, Bluetooth, LAN, or Cloudflare WARP." },
        { id: "taskman",   label: "System Analysis",      prompt: "Running a deep scan on CPU, RAM, and GPU! Let's inspect active processes." },
        { id: "clipboard", label: "Clipboard & Memos",    prompt: "Opening your Clipboard Vault & Quick Memos — everything you copied is neatly organized!" }
    ]

    readonly property var scheduleChoices: [
        { id: "ask_fuuka", label: "Ask Fuuka", prompt: "Want to chat, Kotone? I can check your status, run a scan, or just hang out!" },
        {
            id: "mail",
            label: Notifications.unreadCount > 0 ? ("Check Mail (" + Notifications.unreadCount + ")") : "Check Mail & Notifications",
            prompt: Notifications.unreadCount > 0
                ? ("You've got " + Notifications.unreadCount + " unread messages waiting in your inbox, Kotone!")
                : "All quiet on the comms channel — your inbox is totally clear right now!"
        },
        { id: "calendar", label: "Check the Calendar", prompt: "Let's check the calendar and your daily notes! Gotta keep an eye on the next Full Moon." }
    ]

    readonly property var powerChoices: [
        { id: "exit_shell", label: "Exit KotoneShell", prompt: "Signing off for now, Kotone! I'll restore your Windows taskbar and power down the S.E.E.S. overlay cleanly." },
        { id: "sleep",      label: "Sleep",            prompt: "Rest up for a bit! I'll keep everything tucked away until you're back." },
        { id: "restart",    label: "Restart",          prompt: "Got it! A quick reboot should have everything running fresh again." },
        { id: "shutdown",   label: "Shut Down",        prompt: "Alright! Goodnight, Kotone — I'll shut everything down nice and safely." },
        { id: "lock",       label: "Lock Screen",      prompt: "Locking the terminal down! Nobody's getting past me while you're away." }
    ]

    readonly property bool socialLinkActive: Boolean(FuukaBrain.dialogueActive)

    readonly property int fuukaExpressionFrame: {
        if (!socialLinkActive) return win.eyeFrame;
        var mood = (FuukaBrain.dialogueMood || "").toLowerCase();
        if (mood === "happy" || mood === "flustered") return 1;
        if (mood === "serious" || mood === "sleepy") return 2;
        if (mood === "worried" || mood === "urgent") return 3;
        return 1;
    }

    readonly property var activeChoices: {
        if (socialLinkActive) {
            if (FuukaBrain.busy) {
                return [{ id: "_sl_busy", label: "Fuuka is thinking...", slIndex: -1 }];
            }
            var raw = FuukaBrain.dialogueChoices;
            if (raw && raw.length > 0) {
                var mapped = [];
                for (var i = 0; i < raw.length; i++) {
                    var act = raw[i].action || "";
                    mapped.push({
                        id: "sl_choice_" + i,
                        label: raw[i].text || ("Option " + (i + 1)),
                        action: act,
                        badge: win.fuukaActionBadge(act),
                        slIndex: i
                    });
                }
                return mapped;
            }
            return [{ id: "_sl_back", label: "Return to Menu", slIndex: -2 }];
        }
        if (menuPage === "system") return systemChoices;
        if (menuPage === "schedule") return scheduleChoices;
        if (menuPage === "power") return powerChoices;
        return rootChoices;
    }

    readonly property string activePrompt: {
        if (socialLinkActive) {
            if (FuukaBrain.busy) {
                return FuukaBrain.statusText !== "" ? FuukaBrain.statusText : "Just a moment, Kotone — I'm scanning my notes...";
            }
            if (FuukaBrain.lastError !== "") {
                return FuukaBrain.lastError;
            }
            if (FuukaBrain.dialogueLine !== "") {
                return FuukaBrain.dialogueLine;
            }
            return "I'm listening, Kotone! What's on your mind?";
        }
        var list = activeChoices;
        if (currentIndex >= 0 && currentIndex < list.length) return list[currentIndex].prompt;
        return Dat.Time.phaseName === "DARK HOUR" ? "The Dark Hour is here... What's our next move?" : "What should we do next?";
    }

    function startFuukaSocialLink() {
        Sfx.play("confirm_2");
        stageBackdrop.spinRight();
        currentIndex = 0;
        FuukaBrain.startSocialLink("");
        choiceSwapAnim.restart();
    }

    function fuukaActionBadge(action) {
        var act = (action || "").trim().toLowerCase();
        if (act === "" || act === "reply_banter") return "";
        if (act === "open_mail") return "→ MAIL";
        if (act === "open_calendar") return "→ CALENDAR";
        if (act === "open_configs") return "→ CONFIGS";
        if (act === "open_network") return "→ NETWORK";
        if (act === "open_analysis") return "→ ANALYSIS";
        if (act === "open_clipboard") return "→ CLIPBOARD";
        if (act === "open_search") return "→ SEARCH";
        if (act === "oracle_scan") return "→ ORACLE";
        if (act === "close") return "→ CLOSE";
        return "→ " + act.toUpperCase();
    }

    function routeFuukaAction(action) {
        var act = (action || "").trim();
        if (act === "") return;
        if (FuukaBrain.dialogueActive) FuukaBrain.resetDialogue();
        if (act === "open_mail") Shell.openMailFromDialogue();
        else if (act === "open_calendar") Shell.openCalendarFromDialogue();
        else if (act === "open_configs") Shell.openAudioDisplayFromDialogue();
        else if (act === "open_network") Shell.openNetworkFromDialogue();
        else if (act === "open_analysis") Shell.openTaskManagerFromDialogue();
        else if (act === "open_clipboard") Shell.openClipboardFromDialogue();
        else if (act === "open_search") Shell.openSearchFromDialogue("");
        else if (act === "oracle_scan") {
            if (typeof Shell.toggleSnip === "function") Shell.toggleSnip();
            else Shell.openSnip();
        } else if (act === "close") {
            Shell.closeDialogueHub();
        }
    }

    // =========================================================================
    // TOP-TO-BOTTOM UNIFIED HIGHWAY DATA (Pinned at Top -> Active Tab Below!)
    // =========================================================================
    function syncScrollWindow() {
        var maxTop = Math.max(0, mainItems.length - visibleSlots);
        if (mainIndex < scrollTop + 1) {
            scrollTop = Math.max(0, mainIndex - 1);
        } else if (mainIndex > scrollTop + visibleSlots - 2) {
            scrollTop = Math.min(maxTop, mainIndex - (visibleSlots - 2));
        }
        if (scrollTop > maxTop) scrollTop = maxTop;
    }

    function rebuildMainItems(resetSelection) {
        var out = [];
        var pCount = 0;
        if (!searchMode) {
            var pins = UniversalSearch.itemsForTab(0) || [];
            for (var p = 0; p < pins.length; p++) {
                var pm = Object.assign({}, pins[p]);
                pm.badge = "★ PIN";
                pm.pinned = true;
                out.push(pm);
            }
            pCount = pins.length;

            // Backend tabs: 1=Apps, 2=Frequent, 3=Files, 4=Settings
            var tabList = UniversalSearch.itemsForTab(activeTab + 1) || [];
            for (var t = 0; t < tabList.length; t++) {
                out.push(tabList[t]);
            }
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

        pinnedCount = pCount;
        mainItems = out;

        if (resetSelection) {
            scrollAnimEnabled = false;
            mainIndex = 0;
            scrollTop = 0;
            scrollAnimEnabled = true;
        } else {
            if (out.length === 0) mainIndex = 0;
            else if (mainIndex >= out.length) mainIndex = out.length - 1;
            syncScrollWindow();
        }
    }

    function refreshSearchLists(resetSelection) {
        if (!searchMode) {
            searchingFiles = false;
            fileDebounce.stop();
            rebuildMainItems(Boolean(resetSelection));
            return;
        }
        var q = searchInput ? searchInput.text : "";
        instantItems = UniversalSearch.instantSearch(q);
        fileItems = [];
        rebuildMainItems(true);
        if (q.trim().length >= 2) {
            searchingFiles = true;
            fileDebounce.restart();
        } else {
            searchingFiles = false;
            fileDebounce.stop();
        }
    }

    function prepareSearchState() {
        var initQ = Shell.searchInitialQuery || "";
        Shell.clearSearchInitialQuery();
        stageBackdrop.tabColorAnimEnabled = false;
        if (initQ.length > 0) {
            searchMode = true;
            searchInput.text = initQ;
            searchInput.cursorPosition = initQ.length;
        } else {
            searchMode = false;
            searchInput.text = "";
            activeTab = 0;
        }
        stageBackdrop.resetTabInstant();
        if (rightCharcoalPanel.item) rightCharcoalPanel.item.snapTabLineup(activeTab);
        refreshSearchLists(true);
    }

    function switchSearchTab(delta) {
        var next = (activeTab + delta + tabTitles.length) % tabTitles.length;
        if (next === activeTab && !searchMode) return;
        activeTab = next;
        searchMode = false;
        searchInput.text = "";
        stageBackdrop.triggerTabWipe(delta);
        if (rightCharcoalPanel.item) rightCharcoalPanel.item.triggerTabFlip(activeTab, delta);
        Sfx.play("cursor_menu");
        refreshSearchLists(true);
        keyScope.forceActiveFocus();
    }

    function enterSearchMode() {
        if (!searchMode) {
            searchMode = true;
            Sfx.play("confirm_1");
            refreshSearchLists(true);
        }
        searchInput.forceActiveFocus();
        searchInput.cursorPosition = searchInput.text.length;
    }

    function exitSearchMode() {
        searchMode = false;
        searchInput.text = "";
        Sfx.play("cancel");
        refreshSearchLists(true);
        keyScope.forceActiveFocus();
    }

    function moveSearchSelection(delta) {
        if (!mainItems || mainItems.length === 0) return;
        var len = mainItems.length;
        var next = (mainIndex + delta + len) % len;
        if (next !== mainIndex) {
            mainIndex = next;
            syncScrollWindow();
            Sfx.play("cursor_menu");
        }
    }

    function togglePinActive() {
        var item = activeItem;
        if (!item || !item.id || item.id.indexOf("calc:") === 0 || item.id.indexOf("web:") === 0) return;
        UniversalSearch.togglePin(item);
        Sfx.play("confirm_1");
        refreshSearchLists(false);
    }

    function executeActiveSearch(revealFolder) {
        var item = activeItem;
        if (!item || !item.id) return;
        Sfx.play("confirm_2");
        Shell.closeSearchAppLaunched();
        UniversalSearch.execute(item.id, Boolean(revealFolder));
    }

    // =========================================================================
    // HUB NAVIGATION
    // =========================================================================
    function stepHubChoice(delta) {
        var n = activeChoices.length;
        if (n <= 0) return;
        currentIndex = (currentIndex + delta + n) % n;
        Sfx.play("cursor_menu");
        if (delta > 0) stageBackdrop.spinRight();
        else stageBackdrop.spinLeft();
    }

    function hubGoBack() {
        if (win.socialLinkActive) {
            Sfx.play("cancel");
            stageBackdrop.spinLeft();
            FuukaBrain.resetDialogue();
            currentIndex = 0;
            choiceSwapAnim.restart();
            return;
        }
        if (menuPage !== "root") {
            Sfx.play("cancel");
            stageBackdrop.spinLeft();
            menuPage = "root";
            currentIndex = savedRootIndex;
            choiceSwapAnim.restart();
        } else {
            Sfx.play("cancel");
            Shell.closeDialogueHub();
        }
    }

    function activateHubChoice(idx) {
        var list = activeChoices;
        if (idx < 0 || idx >= list.length) return;
        var item = list[idx];

        if (win.socialLinkActive) {
            if (FuukaBrain.busy || item.id === "_sl_busy") return;
            if (item.id === "_sl_back") {
                hubGoBack();
                return;
            }
            Sfx.play("confirm_1");
            stageBackdrop.spinRight();
            FuukaBrain.pickChoice(item.slIndex);
            return;
        }

        if (menuPage === "root") {
            savedRootIndex = idx;
            if (item.id === "search") {
                Sfx.play("confirm_2");
                Shell.openSearchFromDialogue("");
            } else if (item.id === "system" || item.id === "schedule" || item.id === "power") {
                Sfx.play("confirm_1");
                stageBackdrop.spinRight();
                menuPage = item.id;
                currentIndex = 0;
                choiceSwapAnim.restart();
            }
            return;
        }

        if (menuPage === "system") {
            Sfx.play("confirm_2");
            stageBackdrop.spinRight();
            if (item.id === "audio") Shell.openAudioDisplayFromDialogue();
            else if (item.id === "network") Shell.openNetworkFromDialogue();
            else if (item.id === "taskman") Shell.openTaskManagerFromDialogue();
            else if (item.id === "clipboard") Shell.openClipboardFromDialogue();
        } else if (menuPage === "schedule") {
            if (item.id === "ask_fuuka") {
                startFuukaSocialLink();
                return;
            }
            Sfx.play("confirm_2");
            stageBackdrop.spinRight();
            if (item.id === "mail") Shell.openMailFromDialogue();
            else if (item.id === "calendar") Shell.openCalendarFromDialogue();
        } else if (menuPage === "power") {
            Sfx.play("confirm_2");
            if (item.id === "exit_shell") {
                win.quitAfterClose = true;
                Shell.closeDialogueHub();
            } else {
                Shell.closeDialogueHub();
                AudioBackend.powerAction(item.id);
            }
        }
    }

    // =========================================================================
    // UNIFIED BIDIRECTIONAL STAGE LIFECYCLE
    // =========================================================================
    function syncGeometry() {
        var geo = WindowHelper.activeScreenGeometry();
        win.x = geo.x;
        win.y = geo.y + 2;
        win.width = geo.width;
        win.height = geo.height - 2;
    }

    function stopAllStageAnims() {
        bladeHoldTimer.stop();
        bladeHoldVisible = false;
        openHubAnim.stop();
        morphToSearchAnim.stop();
        morphBackToHubAnim.stop();
        openSearchDirectAnim.stop();
        closeHubAnim.stop();
        closeSearchAnim.stop();
    }

    function openHubDirect() {
        syncGeometry();
        stopAllStageAnims();
        if (FuukaBrain.dialogueActive) FuukaBrain.resetDialogue();
        allowAutoClose = false;
        menuPage = "root";
        currentIndex = 0;
        savedRootIndex = 0;
        eyeFrame = 1;
        lineSeed = (lineSeed + 1) % 12;

        morphT = 0.0;
        hubEnterT = 0.0;
        searchPanelT = 0.0;
        appsSlideT = 0.0;

        win.show();
        win.raise();
        Sfx.play("hub_open");
        if (Dat.Motion.canConsumeCircle("alttab")) {
            stageBackdrop.playOpenHubFromAltTab(
                Dat.Motion.circleHandoffX,
                Dat.Motion.circleHandoffY,
                Dat.Motion.circleHandoffR,
                Dat.Motion.circleHandoffInnerAngle,
                Dat.Motion.circleHandoffRingAngle
            );
            Dat.Motion.clearCircleHandoff();
        } else {
            stageBackdrop.playOpenHub();
        }
        openHubAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
        blinkSchedule.interval = 2800 + Math.floor(Math.random() * 1800);
        blinkSchedule.restart();
    }

    function openSearchDirect() {
        syncGeometry();
        stopAllStageAnims();
        prewarmSearchPanelTimer.stop();
        rightPanelKeepWarm = true;
        allowAutoClose = false;
        blinkSchedule.stop();
        blinkSeq.stop();
        prepareSearchState();

        morphT = 1.0;
        hubEnterT = 0.0;
        searchPanelT = 0.0;
        appsSlideT = 0.0;

        win.show();
        win.raise();
        WindowHelper.activateOverlay(win);
        Sfx.play("search_open");
        stageBackdrop.playOpenSearchDirect();
        openSearchDirectAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
    }

    function morphHubToSearch() {
        stopAllStageAnims();
        prewarmSearchPanelTimer.stop();
        rightPanelKeepWarm = true;
        allowAutoClose = false;
        blinkSchedule.stop();
        blinkSeq.stop();
        prepareSearchState();

        appsSlideT = 0.0;
        Sfx.play("search_open");
        morphToSearchAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
    }

    function morphSearchBackToHub() {
        stopAllStageAnims();
        prewarmSearchPanelTimer.stop();
        // Keep rightCharcoalPanel warm off-screen across the entire reverse morph
        // so zero FBO/texture teardown ever stalls Frame 0 of morphT -> 0!
        rightPanelKeepWarm = true;
        allowAutoClose = false;
        fileDebounce.stop();
        searchMode = false;
        searchInput.text = "";

        morphBackToHubAnim.restart();
        focusTimer.restart();
        graceTimer.restart();
        blinkSchedule.interval = 2800 + Math.floor(Math.random() * 1800);
        blinkSchedule.restart();
    }

    onHubOpenChanged: {
        if (hubOpen && !searchOpen) {
            if (!win.visible) openHubDirect();
            else if (morphT > 0.05) morphSearchBackToHub();
            else openHubDirect();
        } else if (!hubOpen && !searchOpen) {
            if (FuukaBrain.dialogueActive) FuukaBrain.resetDialogue();
            allowAutoClose = false;
            blinkSchedule.stop();
            blinkSeq.stop();
            fileDebounce.stop();
            stopAllStageAnims();
            if (morphT >= 0.5) {
                closeSearchAnim.restart();
            } else {
                stageBackdrop.stashCircleForHandoff();
                stageBackdrop.playCloseHub(Shell.altTabOpen);
                closeHubAnim.restart();
            }
        }
    }

    onSearchOpenChanged: {
        if (searchOpen) {
            if (hubOpen && win.visible) morphHubToSearch();
            else openSearchDirect();
        } else {
            fileDebounce.stop();
            if (hubOpen) {
                morphSearchBackToHub();
            } else if (win.visible) {
                allowAutoClose = false;
                stopAllStageAnims();
                closeSearchAnim.restart();
            }
        }
    }

    onSubModeChanged: {
        if (subMode === "" && hubOpen && !searchOpen && morphT < 0.05) {
            allowAutoClose = false;
            choiceSwapAnim.restart();
            focusTimer.restart();
            graceTimer.restart();
        }
    }

    onActiveChanged: {
        if (active && hubOpen && !searchOpen && subMode === "") {
            Shell.notifyDialogueActivated();
        }
        if (!active && allowAutoClose) {
            if (searchOpen) {
                Sfx.play("cancel");
                Shell.closeSearchApp();
            } else if (hubOpen && subMode === "" && !Shell.mediaBladeHovered && !Shell.deviceDockHovered && !Shell.windowsDockHovered) {
                Sfx.play("cancel");
                Shell.closeDialogueHub();
            }
        }
    }

    Connections {
        target: AppScanner
        function onAppsChanged() {
            if (win.searchOpen) win.refreshSearchLists(false);
        }
    }

    Connections {
        target: UniversalSearch
        function onFileResultsReady(query, items) {
            if (!win.searchOpen || !win.searchMode) return;
            if ((searchInput ? searchInput.text.trim() : "") !== query) return;
            win.searchingFiles = false;
            win.fileItems = items || [];
            win.rebuildMainItems(true);
        }
    }

    Connections {
        target: FuukaBrain
        function onDialogueActionRequested(action) {
            win.routeFuukaAction(action);
        }
        function onDialogueUpdated() {
            if (win.hubOpen && !win.searchOpen) {
                win.currentIndex = 0;
                choiceSwapAnim.restart();
            }
        }
    }

    Timer {
        id: fileDebounce
        interval: 135
        repeat: false
        onTriggered: {
            if (win.searchOpen && win.searchMode && searchInput) {
                UniversalSearch.searchFilesAsync(searchInput.text);
            }
        }
    }

    Timer {
        id: focusTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (win.searchOpen) {
                WindowHelper.activateOverlay(win);
                if (win.searchMode) {
                    searchInput.forceActiveFocus();
                    searchInput.cursorPosition = searchInput.text.length;
                } else {
                    keyScope.forceActiveFocus();
                }
            } else if (win.hubOpen && win.subMode === "") {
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
            if (win.hubOpen || win.searchOpen) win.allowAutoClose = true;
        }
    }

    Timer {
        id: blinkSchedule
        interval: 3400
        repeat: false
        onTriggered: {
            if (win.hubOpen && !win.searchOpen) blinkSeq.restart();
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
                if (win.hubOpen && !win.searchOpen) {
                    blinkSchedule.interval = 2600 + Math.floor(Math.random() * 2800);
                    blinkSchedule.restart();
                }
            }
        }
    }

    // =========================================================================
    // STRICTLY STAGED PURE-GPU CHOREOGRAPHY (ZERO DISJOINTMENT, ZERO LAG!)
    // =========================================================================
    NumberAnimation {
        id: openHubAnim
        target: win; property: "hubEnterT"; from: 0.0; to: 1.0
        duration: Dat.Motion.ms(230); easing.type: Easing.OutQuint
    }

    // Direct Alt+Space Open: Stage planes lock in FIRST -> Apps whip cleanly down the pink highway SECOND!
    ParallelAnimation {
        id: openSearchDirectAnim
        NumberAnimation { target: win; property: "searchPanelT"; from: 0.0; to: 1.0; duration: Dat.Motion.ms(225); easing.type: Easing.OutQuint }
        SequentialAnimation {
            PauseAnimation { duration: Dat.Motion.ms(145) }
            NumberAnimation { target: win; property: "appsSlideT"; from: 0.0; to: 1.0; duration: Dat.Motion.ms(205); easing.type: Easing.OutQuint }
        }
    }

    // UI #1 -> UI #2 Forward Morph:
    // Stage 1: Hub clears & bright-pink highway finishes transforming + White Bar unrolls
    // Stage 2: Apps whip cleanly down along the -62 deg highway ONLY after the table is ready!
    ParallelAnimation {
        id: morphToSearchAnim
        NumberAnimation { target: win; property: "hubEnterT"; to: 0.0; duration: Dat.Motion.exitMs(160); easing.type: Easing.InCubic }
        NumberAnimation { target: win; property: "morphT"; to: 1.0; duration: Dat.Motion.ms(250); easing.type: Easing.OutQuint }
        SequentialAnimation {
            PauseAnimation { duration: Dat.Motion.ms(60) }
            NumberAnimation { target: win; property: "searchPanelT"; to: 1.0; duration: Dat.Motion.ms(210); easing.type: Easing.OutQuint }
        }
        SequentialAnimation {
            PauseAnimation { duration: Dat.Motion.ms(195) }
            NumberAnimation { target: win; property: "appsSlideT"; to: 1.0; duration: Dat.Motion.ms(200); easing.type: Easing.OutQuint }
        }
    }

    Timer {
        id: bladeHoldTimer
        interval: 75
        repeat: false
        onTriggered: win.bladeHoldVisible = false
    }

    // UI #2 -> UI #1 Reverse Morph (Zero Lag, Zero Double-Kotone, Zero 1-Frame Blade Blink!):
    // Stage 1: Apps retract up off the highway AND right Kotone plane + bottom Info clear off-edge FIRST!
    // Stage 2: Wake ClockHud/PartyBatteryHud/ActiveWindowsDock immediately as highway/circle/blade morph back in ONE synced beat!
    SequentialAnimation {
        id: morphBackToHubAnim
        ParallelAnimation {
            NumberAnimation { target: win; property: "appsSlideT"; to: 0.0; duration: Dat.Motion.exitMs(135); easing.type: Easing.InCubic }
            NumberAnimation { target: win; property: "searchPanelT"; to: 0.0; duration: Dat.Motion.exitMs(145); easing.type: Easing.InCubic }
        }
        ScriptAction {
            script: {
                if (win.hubOpen && !win.searchOpen) {
                    win.bladeHoldVisible = true;
                }
            }
        }
        ParallelAnimation {
            NumberAnimation { target: win; property: "morphT"; to: 0.0; duration: Dat.Motion.ms(235); easing.type: Easing.OutQuint }
            SequentialAnimation {
                PauseAnimation { duration: Dat.Motion.ms(30) }
                NumberAnimation { target: win; property: "hubEnterT"; to: 1.0; duration: Dat.Motion.ms(215); easing.type: Easing.OutQuint }
            }
            // Stagger sibling HUD win.show() 80ms after morphT launches so Frame 0 of the reverse morph
            // has 100% exclusive main-thread & GPU priority (and renders in parallel on threaded D3D11)!
            SequentialAnimation {
                PauseAnimation { duration: 80 }
                ScriptAction {
                    script: {
                        if (win.hubOpen && !win.searchOpen) {
                            Shell.onModalClosedCompletely();
                        }
                    }
                }
            }
        }
        ScriptAction {
            script: {
                if (win.hubOpen && !win.searchOpen) {
                    // Hold morphingSearchBlade visible for 75ms while WalkmanPlayer paints & raises on top!
                    bladeHoldTimer.restart();
                    WindowHelper.activateOverlay(win);
                    keyScope.forceActiveFocus();
                    Shell.notifyDialogueActivated();
                } else {
                    win.bladeHoldVisible = false;
                }
            }
        }
    }

    // Full Hub Close
    SequentialAnimation {
        id: closeHubAnim
        NumberAnimation { target: win; property: "hubEnterT"; to: 0.0; duration: Dat.Motion.exitMs(200); easing.type: Easing.InCubic }
        ScriptAction {
            script: {
                if (!win.hubOpen && !win.searchOpen) {
                    prewarmSearchPanelTimer.stop();
                    win.rightPanelPrewarmed = false;
                    win.rightPanelKeepWarm = false;
                    win.hide();
                    win.closedCompletely();
                    if (win.quitAfterClose) {
                        win.quitAfterClose = false;
                        Shell.requestQuit();
                    }
                }
            }
        }
    }

    // Full Direct Search Close: Apps retract off top FIRST -> Highway & Panels retract off edges SECOND!
    SequentialAnimation {
        id: closeSearchAnim
        NumberAnimation { target: win; property: "appsSlideT"; to: 0.0; duration: Dat.Motion.exitMs(130); easing.type: Easing.InCubic }
        ScriptAction { script: stageBackdrop.playCloseSearchDirect() }
        NumberAnimation { target: win; property: "searchPanelT"; to: 0.0; duration: Dat.Motion.exitMs(195); easing.type: Easing.InCubic }
        ScriptAction {
            script: {
                if (!win.hubOpen && !win.searchOpen) {
                    prewarmSearchPanelTimer.stop();
                    win.rightPanelPrewarmed = false;
                    win.rightPanelKeepWarm = false;
                    win.hide();
                    win.closedCompletely();
                    if (win.quitAfterClose) {
                        win.quitAfterClose = false;
                        Shell.requestQuit();
                    }
                    Shell.onModalClosedCompletely();
                }
            }
        }
    }

    NumberAnimation {
        id: choiceSwapAnim
        target: choiceWrap; property: "swapOffsetY"; from: 26; to: 0
        duration: Dat.Motion.ms(145); easing.type: Easing.OutQuint
    }

    MouseArea {
        anchors.fill: parent
        z: 0
        onClicked: {
            Sfx.play("cancel");
            if (win.searchOpen) Shell.closeSearchApp();
            else Shell.closeDialogueHub();
        }
    }

    // =========================================================================
    // LAYER 1: SHARED BIDIRECTIONAL MORPHING STAGE BACKDROP
    // =========================================================================
    Wid.SeesBackdrop {
        id: stageBackdrop
        anchors.fill: parent
        z: 1
        visible: win.subMode === "" || win.subMode === "search" || win.searchOpen
        active: win.visible && (win.hubOpen || win.searchOpen)
        morphT: win.morphT
        searchTabIndex: win.activeTab
        targetBarCenterX: win.activeRowCenterX
        targetBarCenterY: win.whiteBarY + win.barHeight * 0.5
        hubCircleX: Math.round(win.width * 0.56)
        hubCircleY: Math.round(win.height * 0.48)
        circleRadius: Math.min(168, Math.round(win.height * 0.165))
        hubRibbonThickness: Math.round(circleRadius * 1.12)
        hubRibbonAngle: -31
    }

    // =========================================================================
    // LAYER 2: UI #1 ALT+Q HUB CONTENT
    // =========================================================================
    Item {
        id: hubLayer
        anchors.fill: parent
        z: 5
        visible: win.hubEnterT > 0.002 && (win.subMode === "" || win.subMode === "search")

        Item {
            id: fuukaGroup
            readonly property real spriteH: Math.min(Math.round(win.height * 0.44), 430)
            width: Math.round(spriteH * 1.016); height: spriteH
            anchors.left: parent.left; anchors.leftMargin: -16
            anchors.bottom: parent.bottom; anchors.bottomMargin: -8
            z: 5
            transform: Translate { x: -(1.0 - win.hubEnterT) * (fuukaGroup.width + 60) }

            Image {
                anchors.fill: parent
                source: AssetsBaseUrl + "dialogue/fuuka_e" + win.fuukaExpressionFrame + "_" + win.themeSuffix + ".png"
                fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; cache: true
                layer.enabled: true
                layer.effect: MultiEffect { brightness: -0.22; saturation: -0.18 }
            }
        }

        Item {
            id: kotoneGroup
            readonly property real spriteH: Math.min(Math.round(win.height * 0.58), 580)
            readonly property real spriteW: Math.round(spriteH * (485.0 / 620.0))
            width: spriteW; height: spriteH
            anchors.right: parent.right; anchors.rightMargin: -44
            anchors.bottom: parent.bottom; anchors.bottomMargin: -28
            z: 4
            transform: Translate { x: (1.0 - win.hubEnterT) * (kotoneGroup.width + 80) }

            Image {
                anchors.fill: parent
                anchors.leftMargin: -11; anchors.rightMargin: 11; anchors.topMargin: -4; anchors.bottomMargin: 4
                source: win.isMakoto
                    ? (AssetsBaseUrl + "makoto/" + (Dat.Colors.darkHour ? "makoto_rim_dh.png" : "makoto_rim_blue.png"))
                    : (AssetsBaseUrl + "kotone_p5x/" + (Dat.Colors.darkHour ? "kotone_p5x_rim_dh.png" : "kotone_p5x_rim_pink.png"))
                fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; cache: true
            }
            Image {
                anchors.fill: parent
                source: win.isMakoto
                    ? (AssetsBaseUrl + "makoto/makoto_e" + win.eyeFrame + ".png")
                    : (AssetsBaseUrl + "kotone_p5x/kotone_p5x_e" + win.eyeFrame + ".png")
                fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; cache: true
            }
        }

        Item {
            id: dialogueBar
            width: Math.min(Math.round(win.width * 0.56), 860)
            height: Math.round(width * (440.0 / 1960.0))
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: Math.round(win.width * 0.015)
            z: 3
            transform: Translate { y: (1.0 - win.hubEnterT) * (dialogueBar.height + 120) }

            MouseArea { anchors.fill: parent; onClicked: keyScope.forceActiveFocus() }

            Image {
                anchors.fill: parent
                source: AssetsBaseUrl + "dialogue/dialogue_box_" + win.themeSuffix + ".png"
                fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; cache: true
                layer.enabled: true
                layer.effect: MultiEffect { brightness: -0.14; saturation: -0.12 }
            }

            Item {
                x: -14; y: -42; width: 310; height: 88; z: 2
                Image {
                    anchors.fill: parent
                    source: AssetsBaseUrl + "dialogue/nameplate_" + win.themeSuffix + ".png"
                    fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; cache: true
                }
                Text {
                    anchors.left: parent.left; anchors.leftMargin: 82; anchors.top: parent.top; anchors.topMargin: 25
                    text: "Fuuka Yamagishi"
                    font.family: Dat.Colors.fontDialogue; font.pixelSize: 19; font.weight: Font.DemiBold
                    renderType: Text.NativeRendering; color: win.speakerInk
                }
            }

            Text {
                anchors.fill: parent
                anchors.leftMargin: 64; anchors.rightMargin: 146; anchors.topMargin: 24; anchors.bottomMargin: 22
                text: win.activePrompt
                font.family: Dat.Colors.fontDialogue; font.pixelSize: 23; font.weight: Font.DemiBold
                fontSizeMode: Text.Fit; minimumPixelSize: 16
                renderType: Text.NativeRendering; color: win.bodyInk
                wrapMode: Text.WordWrap; elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
            }

            Rectangle {
                id: slThinkingPill
                visible: win.socialLinkActive && FuukaBrain.busy
                anchors.right: parent.right; anchors.rightMargin: 42
                anchors.bottom: parent.bottom; anchors.bottomMargin: 24
                height: 24; width: slThinkingRow.implicitWidth + 18; radius: 2
                color: win.pinkFace
                Row {
                    id: slThinkingRow
                    anchors.centerIn: parent; spacing: 6
                    Rectangle {
                        width: 7; height: 7; radius: 4; color: win.pureWhite
                        anchors.verticalCenter: parent.verticalCenter
                        SequentialAnimation on opacity {
                            running: slThinkingPill.visible
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.25; duration: 420; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1.0; duration: 420; easing.type: Easing.InOutSine }
                        }
                    }
                    Text {
                        text: FuukaBrain.provider === "nanogpt" ? "CLOUD" : "QWEN"
                        font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; font.italic: true; font.letterSpacing: 1.0
                        color: win.pureWhite
                    }
                }
            }

            Image {
                id: chevron
                visible: !(win.socialLinkActive && FuukaBrain.busy)
                anchors.right: parent.right; anchors.rightMargin: 56; anchors.bottom: parent.bottom; anchors.bottomMargin: 32
                width: 28; height: 14
                source: AssetsBaseUrl + "dialogue/chevron.png"
                fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; cache: true
                property real bobY: 0
                transform: Translate { y: chevron.bobY }
                SequentialAnimation on bobY {
                    running: win.visible && win.hubOpen && !win.searchOpen && chevron.visible
                    loops: Animation.Infinite
                    NumberAnimation { to: 5; duration: 520; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 0; duration: 520; easing.type: Easing.InOutSine }
                }
            }
        }

        Item {
            id: choiceWrap
            readonly property int rowH: (win.socialLinkActive && !FuukaBrain.busy) ? 58 : 41
            readonly property int rowStep: rowH + 5
            width: win.socialLinkActive ? Math.min(Math.round(win.width * 0.46), 660) : 480
            height: Math.max(220, win.activeChoices.length * rowStep + 106)
            Behavior on width { NumberAnimation { duration: Dat.Motion.ms(160); easing.type: Easing.OutQuint } }
            anchors.right: kotoneGroup.left; anchors.rightMargin: -48
            anchors.bottom: dialogueBar.top; anchors.bottomMargin: -28
            z: 6
            property real swapOffsetY: 0
            transform: Translate { y: (1.0 - win.hubEnterT) * Math.max(win.height * 0.72, 620) + choiceWrap.swapOffsetY }

            MouseArea { anchors.fill: parent; onClicked: keyScope.forceActiveFocus() }

            Image {
                anchors.fill: parent
                source: AssetsBaseUrl + "dialogue/choice_box_" + win.themeSuffix + ".png"
                fillMode: Image.Stretch; smooth: true; mipmap: true; cache: true
            }

            Row {
                visible: win.socialLinkActive || win.menuPage !== "root"
                x: 62; y: 16; spacing: 6; z: 3
                Wid.P3RKeycap { keyText: "ESC"; capSize: 20; fontSize: 10; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    text: win.socialLinkActive
                        ? (FuukaBrain.busy
                            ? "SOCIAL LINK · THINKING..."
                            : ("SOCIAL LINK · " + (FuukaBrain.vibe === "rank10" ? "RANK 10" : "NAVIGATOR")))
                        : (win.menuPage === "system" ? "SYSTEM & TOOLS" : (win.menuPage === "schedule" ? "SCHEDULE & MAIL" : "POWER OPTIONS"))
                    font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; font.italic: true; font.letterSpacing: 1.0
                    color: Dat.Colors.brightPinkLight; anchors.verticalCenter: parent.verticalCenter
                }
            }

            // 2-Layer Moving Selection Bar inside Alt+Q Choice Box (Fast Front Blush-White + Lagging Pink/Dark-Hour Trail!)
            Item {
                id: hubChoiceBarWrap
                visible: !(win.socialLinkActive && FuukaBrain.busy)
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.leftMargin: 58; anchors.rightMargin: 76; anchors.topMargin: 44
                height: Math.max(choiceWrap.rowH, win.activeChoices.length * choiceWrap.rowStep - 5)
                z: 1

                readonly property real targetY: win.currentIndex * choiceWrap.rowStep
                property real frontY: targetY
                Behavior on frontY { NumberAnimation { duration: Dat.Motion.ms(90); easing.type: Easing.OutQuint } }
                property real lagY: targetY
                Behavior on lagY { NumberAnimation { duration: Dat.Motion.ms(215); easing.type: Easing.OutCubic } }

                // Layer 1 (Behind): Lagging Kotone-Pink / Dark-Hour Trail Bar stretching across stepped rows!
                Rectangle {
                    readonly property real topE: Math.min(hubChoiceBarWrap.frontY, hubChoiceBarWrap.lagY) - 4
                    readonly property real botE: Math.max(hubChoiceBarWrap.frontY + choiceWrap.rowH, hubChoiceBarWrap.lagY + choiceWrap.rowH)
                    x: 0
                    y: Math.round(topE)
                    width: parent.width
                    height: Math.max(choiceWrap.rowH, Math.round(botE - topE))
                    radius: 2
                    color: win.pillTopStripe
                    antialiasing: true
                }

                // Layer 2 (Front): Fast Pure Blush-White Active Choice Pill (clean single 4px top lip at rest!)
                Rectangle {
                    x: 0
                    y: Math.round(hubChoiceBarWrap.frontY)
                    width: parent.width
                    height: choiceWrap.rowH
                    radius: 2
                    color: win.pillBg
                    clip: true
                    antialiasing: true

                    Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 2; color: "#22000000" }
                }
            }

            Column {
                id: choiceCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
                anchors.leftMargin: 58; anchors.rightMargin: 76; anchors.topMargin: 44
                spacing: 5
                z: 2

                Repeater {
                    model: win.activeChoices
                    delegate: Item {
                        id: optRow
                        required property var modelData
                        required property int index
                        width: choiceCol.width; height: choiceWrap.rowH
                        property bool isSelected: win.currentIndex === index && !(win.socialLinkActive && FuukaBrain.busy)
                        readonly property string badgeText: optRow.modelData.badge || ""
                        readonly property bool hasBadge: win.socialLinkActive && badgeText !== ""

                        Text {
                            visible: !win.socialLinkActive || FuukaBrain.busy
                            anchors.centerIn: parent; anchors.verticalCenterOffset: optRow.isSelected ? 1 : 0
                            width: parent.width - 20; horizontalAlignment: Text.AlignHCenter
                            text: optRow.modelData.label
                            font.family: Dat.Colors.fontUI; font.pixelSize: optRow.isSelected ? 19 : 18
                            font.weight: optRow.isSelected ? Font.Bold : Font.DemiBold; font.italic: true
                            elide: Text.ElideRight
                            color: optRow.isSelected ? win.pillTextSelected : win.choiceInk
                            Behavior on color { ColorAnimation { duration: 80 } }
                        }

                        Text {
                            visible: win.socialLinkActive && !FuukaBrain.busy
                            anchors.left: parent.left; anchors.leftMargin: 14
                            anchors.right: optRow.hasBadge ? actionBadgePill.left : parent.right
                            anchors.rightMargin: optRow.hasBadge ? 10 : 14
                            anchors.top: parent.top; anchors.topMargin: 4
                            anchors.bottom: parent.bottom; anchors.bottomMargin: 4
                            verticalAlignment: Text.AlignVCenter
                            horizontalAlignment: optRow.hasBadge ? Text.AlignLeft : Text.AlignHCenter
                            text: optRow.modelData.label
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: optRow.isSelected ? 16 : 15
                            font.weight: optRow.isSelected ? Font.Bold : Font.DemiBold
                            font.italic: true
                            fontSizeMode: Text.Fit
                            minimumPixelSize: 12
                            lineHeight: 1.08
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            color: optRow.isSelected ? win.pillTextSelected : win.choiceInk
                            Behavior on color { ColorAnimation { duration: 80 } }
                        }

                        Rectangle {
                            id: actionBadgePill
                            visible: optRow.hasBadge && !FuukaBrain.busy
                            anchors.right: parent.right; anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: actionBadgeText.implicitWidth + 14
                            height: 22
                            radius: 2
                            color: optRow.isSelected ? win.pinkFace : "#38FFFFFF"
                            Text {
                                id: actionBadgeText
                                anchors.centerIn: parent
                                text: optRow.badgeText
                                font.family: Dat.Colors.fontUI
                                font.pixelSize: 10
                                font.weight: Font.Black
                                font.italic: true
                                font.letterSpacing: 0.6
                                color: win.pureWhite
                            }
                        }

                        MouseArea {
                            anchors.fill: parent; hoverEnabled: true
                            cursorShape: (win.socialLinkActive && FuukaBrain.busy) ? Qt.ArrowCursor : Qt.PointingHandCursor
                            onEntered: {
                                if (win.socialLinkActive && FuukaBrain.busy) return;
                                if (win.currentIndex !== optRow.index) {
                                    var dir = optRow.index > win.currentIndex ? 1 : -1;
                                    win.currentIndex = optRow.index;
                                    Sfx.play("cursor_menu");
                                    if (dir > 0) stageBackdrop.spinRight();
                                    else stageBackdrop.spinLeft();
                                }
                            }
                            onClicked: win.activateHubChoice(optRow.index)
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // TOP-TO-BOTTOM DIAGONAL APP LIST (Strictly slides along -62 deg highway!)
    // - Pass 1 (inverted: false): Pure White text & White pill badges on Bright-Pink Highway
    // - Pass 2 (inverted: true):  Bright-Pink text & Pink pill badges clipped inside Moving White Bar!
    // =========================================================================
    component DiagonalAppSlots: Item {
        id: slotsRoot
        property bool inverted: false

        // Slide strictly along the -62 deg highway axis from TOP-RIGHT off-screen!
        readonly property real slideDist: (1.0 - win.appsSlideT) * (win.height + 160)
        transform: Translate {
            x: slotsRoot.slideDist * win.diagonalSlope
            y: -slotsRoot.slideDist
        }

        Repeater {
            model: (win.searchOpen || win.appsSlideT > 0.002) ? 16 : 0 // 0 delegates when Search is closed/idle!
            delegate: Item {
                id: slotItem
                required property int index

                readonly property int baseTop: Math.floor(win.scrollOffset)
                readonly property int itemIdx: baseTop + (index - 2)
                readonly property bool valid: win.mainItems && itemIdx >= 0 && itemIdx < win.mainItems.length
                readonly property var dataObj: valid ? win.mainItems[itemIdx] : null

                readonly property real rowCenterY: win.listTopY + (itemIdx - win.scrollOffset) * win.rowStep
                readonly property real rowCenterX: win.highwayCenterX - (rowCenterY - win.highwayCenterY) * win.diagonalSlope

                visible: valid && rowCenterY > -70 && rowCenterY < win.height + 70
                x: Math.round(rowCenterX - win.rowWidth * 0.5)
                y: Math.round(rowCenterY - 26)
                width: win.rowWidth
                height: 52

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    Rectangle {
                        width: 36; height: 36
                        anchors.verticalCenter: parent.verticalCenter
                        color: slotsRoot.inverted ? win.pinkFace : win.pureWhite

                        Image {
                            id: icoImg
                            anchors.fill: parent
                            anchors.margins: 3
                            source: (slotItem.dataObj && slotItem.dataObj.hasIcon && slotItem.dataObj.iconId)
                                ? ("image://appicon/" + slotItem.dataObj.iconId)
                                : ""
                            sourceSize.width: 40; sourceSize.height: 40
                            fillMode: Image.PreserveAspectFit; smooth: true
                            visible: status === Image.Ready && implicitWidth > 2
                        }

                        Text {
                            anchors.centerIn: parent
                            text: slotItem.dataObj
                                ? (slotItem.dataObj.glyph || (slotItem.dataObj.name ? slotItem.dataObj.name.charAt(0).toUpperCase() : "?"))
                                : ""
                            font.family: (slotItem.dataObj && slotItem.dataObj.glyph) ? Dat.Colors.fontIcons : Dat.Colors.fontUI
                            font.pixelSize: 16
                            font.bold: !(slotItem.dataObj && slotItem.dataObj.glyph)
                            color: slotsRoot.inverted ? win.pureWhite : win.pinkFace
                            visible: !icoImg.visible
                        }
                    }

                    Text {
                        width: parent.width - 134
                        anchors.verticalCenter: parent.verticalCenter
                        text: slotItem.dataObj
                            ? ((slotItem.dataObj.pinned ? "★ " : "") + (slotItem.dataObj.name || ""))
                            : ""
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: slotsRoot.inverted ? 22 : 20
                        font.weight: Font.Bold
                        font.italic: slotsRoot.inverted
                        elide: Text.ElideRight
                        renderType: Text.NativeRendering
                        color: slotsRoot.inverted ? win.pinkFace : win.pureWhite
                    }

                    Item {
                        width: 68; height: 24
                        anchors.verticalCenter: parent.verticalCenter

                        Rectangle {
                            anchors.fill: parent
                            color: slotsRoot.inverted ? win.pinkFace : win.pureWhite
                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.22, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: slotItem.dataObj ? (slotItem.dataObj.badge || slotItem.dataObj.category || "APP") : ""
                            font.family: Dat.Colors.fontUI
                            font.pixelSize: 11
                            font.weight: Font.Black
                            font.italic: true
                            color: slotsRoot.inverted ? win.pureWhite : win.pinkFace
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: !slotsRoot.inverted
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => {
                        if (win.mainIndex !== slotItem.itemIdx) {
                            win.mainIndex = slotItem.itemIdx;
                            win.syncScrollWindow();
                            Sfx.play("cursor_menu");
                        } else {
                            win.executeActiveSearch(Boolean(mouse.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)));
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // LAYER 3: WALKMAN BLADE <-> TOP-LEFT [Q] APPS [E] + SEARCH BLADE
    // =========================================================================
    Item {
        id: morphingSearchBlade
        readonly property real walkmanY: Math.round(win.height * 0.45) + 10
        readonly property real searchTopY: 14
        readonly property real curW: stageBackdrop.directSearchMode ? 378 : (422 + (378 - 422) * win.morphT)
        readonly property real curH: stageBackdrop.directSearchMode ? 104 : (108 + (104 - 108) * win.morphT)

        visible: stageBackdrop.directSearchMode ? (win.searchPanelT > 0.002) : (win.morphT > 0.002 || win.bladeHoldVisible)
        x: -12
        y: stageBackdrop.directSearchMode ? searchTopY : Math.round(walkmanY + (searchTopY - walkmanY) * win.morphT)
        width: curW
        height: curH
        z: 10
        transform: Translate {
            x: stageBackdrop.directSearchMode ? (-(1.0 - win.searchPanelT) * (morphingSearchBlade.width + 48)) : 0
        }

        Rectangle {
            x: -6; y: 10
            width: parent.width; height: parent.height
            color: win.pinkSlab; antialiasing: true
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }

        Rectangle {
            anchors.fill: parent
            antialiasing: true
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: stageBackdrop.curFaceTop }
                GradientStop { position: 1.0; color: stageBackdrop.curFaceBot }
            }
            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -0.16, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
        }

        Column {
            visible: stageBackdrop.directSearchMode || win.morphT > 0.35
            anchors.fill: parent
            anchors.leftMargin: 26; anchors.rightMargin: 28; anchors.topMargin: 10
            spacing: 8

            Item {
                width: parent.width; height: 34

                Wid.P3RKeycap {
                    keyText: "Q"; capSize: 26; inverted: true
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.switchSearchTab(-1) }
                }

                Column {
                    anchors.centerIn: parent; spacing: 4
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: win.searchMode ? "SEARCH" : win.tabTitles[win.activeTab]
                        font.family: Dat.Colors.fontUI; font.pixelSize: 18; font.weight: Font.Black; font.italic: true; font.letterSpacing: 1.5
                        color: win.pureWhite
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                        Repeater {
                            model: win.tabTitles.length
                            delegate: Rectangle {
                                required property int index
                                width: (!win.searchMode && win.activeTab === index) ? 16 : 6; height: 4
                                color: (!win.searchMode && win.activeTab === index) ? win.pureWhite : "#66FFFFFF"
                            }
                        }
                    }
                }

                Wid.P3RKeycap {
                    keyText: "E"; capSize: 26; inverted: true
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.switchSearchTab(1) }
                }
            }

            Rectangle {
                width: parent.width; height: 36
                color: win.searchMode ? win.pureWhite : "#36FFFFFF"

                Row {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8

                    Wid.P3RKeycap {
                        keyText: "/"; capSize: 20; fontSize: 11; inverted: true
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !win.searchMode
                    }
                    Text {
                        text: "\ue721"; font.family: Dat.Colors.fontIcons; font.pixelSize: 14
                        color: win.searchMode ? win.pinkFace : win.pureWhite
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    TextInput {
                        id: searchInput
                        width: parent.width - 46; height: parent.height
                        verticalAlignment: TextInput.AlignVCenter
                        color: win.searchMode ? win.pinkFace : win.pureWhite
                        selectionColor: win.pinkFace; selectedTextColor: win.pureWhite
                        font.family: Dat.Colors.fontUI; font.pixelSize: 14; font.weight: Font.Bold
                        clip: true

                        Text {
                            anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                            text: win.searchMode ? "Type app, file, math, URL, > cmd..." : "Press / or Tab to search..."
                            color: win.searchMode ? Qt.rgba(win.pinkFace.r, win.pinkFace.g, win.pinkFace.b, 0.62) : "#EEFFFFFF"
                            font.family: Dat.Colors.fontUI; font.pixelSize: 12; font.italic: true
                            visible: searchInput.text === ""
                        }

                        onActiveFocusChanged: {
                            if (activeFocus && !win.searchMode) {
                                win.searchMode = true;
                                win.refreshSearchLists(true);
                            }
                        }
                        onTextChanged: { if (win.searchMode) win.refreshSearchLists(true); }
                        onAccepted: win.executeActiveSearch(false)

                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) { win.exitSearchMode(); event.accepted = true; }
                            else if (event.key === Qt.Key_Up) { win.moveSearchSelection(-1); event.accepted = true; }
                            else if (event.key === Qt.Key_Down) { win.moveSearchSelection(1); event.accepted = true; }
                            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) &&
                                     (event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier))) {
                                win.executeActiveSearch(true); event.accepted = true;
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // LAYER 4: UI #2 DIAGONAL HIGHWAY + MOVING 2-LAYER WHITE/CYAN BAR + BOTTOM INFO
    // =========================================================================
    Item {
        id: searchLayer
        anchors.fill: parent
        z: 8
        visible: win.searchPanelT > 0.002 || win.appsSlideT > 0.002 || stageBackdrop.whiteBarExpandT > 0.002

        HoverHandler {
            enabled: win.searchOpen
            onPointChanged: {
                if (win.width > 0 && win.height > 0) {
                    win.searchMouseX = ((point.position.x / win.width) - 0.5) * 2.0;
                    win.searchMouseY = ((point.position.y / win.height) - 0.5) * 2.0;
                }
            }
        }

        Item {
            x: 0; y: 0
            width: stageBackdrop.searchDividerX
            height: win.height
            z: 1
            WheelHandler {
                onWheel: event => {
                    if (event.angleDelta.y > 0) win.moveSearchSelection(-1);
                    else if (event.angleDelta.y < 0) win.moveSearchSelection(1);
                }
            }
        }

        // 4A. MOVING LAYER 1 (BEHIND): LAGGING ELECTRIC-CYAN TRAIL BAR!
        //     Stretches across previously highlighted row(s) as you move Up/Down, settling to a crisp 7px cyan top lip!
        Item {
            id: cyanTrailBar
            readonly property real fullW: stageBackdrop.searchDividerX + 6
            readonly property real barT: stageBackdrop.directSearchMode ? 1.0 : stageBackdrop.whiteBarExpandT
            readonly property real curLeft: win.activeRowCenterX * (1.0 - barT)
            readonly property real curRight: win.activeRowCenterX + (fullW - win.activeRowCenterX) * barT

            readonly property real topEdge: Math.min(win.whiteBarY, win.lagBarY) - 7
            readonly property real botEdge: Math.max(win.whiteBarY + win.barHeight, win.lagBarY + win.barHeight)

            x: Math.round(curLeft)
            y: Math.round(topEdge)
            width: Math.max(0, Math.round(curRight - curLeft))
            height: Math.max(win.barHeight, Math.round(botEdge - topEdge))
            z: 2
            visible: stageBackdrop.directSearchMode ? (win.searchPanelT > 0.002) : (stageBackdrop.whiteBarExpandT > 0.01)
            transform: Translate {
                x: stageBackdrop.directSearchMode ? (-(1.0 - win.searchPanelT) * (cyanTrailBar.fullW + 40)) : 0
            }

            Rectangle {
                anchors.fill: parent
                color: win.cyanTrail
            }
        }

        // 4B. PASS 1 DIAGONAL APP LIST (Pure White on Bright-Pink Highway — sits above Cyan Trail so cyan trails BEHIND text!)
        Item {
            anchors.fill: parent
            z: 4
            visible: win.appsSlideT > 0.002

            DiagonalAppSlots {
                anchors.fill: parent
                inverted: false
            }

            Text {
                visible: win.mainItems.length === 0
                x: win.highwayCenterX - 180
                y: win.highwayCenterY - 20
                width: 360
                horizontalAlignment: Text.AlignHCenter
                text: AppScanner.scanning ? "Indexing installed apps..." : "No matching items"
                font.family: Dat.Colors.fontDialogue; font.pixelSize: 20; font.italic: true
                color: win.pureWhite
            }
        }

        // 4C. MOVING LAYER 2 (FRONT): FAST PURE-WHITE ACTIVE BAR + PIXEL-EXACT PINK-ON-WHITE INVERSION!
        Item {
            id: whiteActiveBar
            readonly property real fullW: stageBackdrop.searchDividerX + 6
            readonly property real barT: stageBackdrop.directSearchMode ? 1.0 : stageBackdrop.whiteBarExpandT
            readonly property real curLeft: win.activeRowCenterX * (1.0 - barT)
            readonly property real curRight: win.activeRowCenterX + (fullW - win.activeRowCenterX) * barT

            x: Math.round(curLeft)
            y: Math.round(win.whiteBarY)
            width: Math.max(0, Math.round(curRight - curLeft))
            height: win.barHeight
            clip: true
            z: 6
            visible: stageBackdrop.directSearchMode ? (win.searchPanelT > 0.002) : (stageBackdrop.whiteBarExpandT > 0.01)
            transform: Translate {
                x: stageBackdrop.directSearchMode ? (-(1.0 - win.searchPanelT) * (whiteActiveBar.fullW + 40)) : 0
            }

            Rectangle {
                anchors.fill: parent
                color: win.pureWhite
            }

            // PASS 2: Pixel-exact Pink-on-White inverted list clipped strictly to the moving White Bar!
            DiagonalAppSlots {
                x: -whiteActiveBar.x
                y: -whiteActiveBar.y
                width: win.width
                height: win.height
                inverted: true
                visible: win.appsSlideT > 0.002
            }
        }

        // 4D. SLEEK BOTTOM-LEFT P3R INFO & KEYCAP GUIDE BAR (Never collides with moving White Bar!)
        Item {
            id: bottomInfoStrip
            x: 0
            y: win.height - 56
            width: stageBackdrop.searchDividerX + 6
            height: 44
            z: 7
            visible: win.searchPanelT > 0.002
            transform: Translate { y: (1.0 - win.searchPanelT) * 80 }

            // 2-Layer skewed P3R white/pink Info strip
            Rectangle {
                x: -14; y: 5; width: parent.width + 20; height: parent.height
                color: win.pinkSlab
            }
            Rectangle {
                anchors.fill: parent
                color: win.pureWhite
            }

            Row {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 14

                // Info Capsule + Active Path/Subtitle
                Row {
                    width: parent.width - 280
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        width: 40; height: 20; radius: 10
                        color: win.pinkFace
                        anchors.verticalCenter: parent.verticalCenter
                        Text { anchors.centerIn: parent; text: "Info"; font.family: Dat.Colors.fontUI; font.pixelSize: 10; font.weight: Font.Black; color: win.pureWhite }
                    }

                    Text {
                        width: parent.width - 48
                        text: win.activeItem
                            ? (win.activeItem.subtitle || win.activeItem.name || "")
                            : "Use Q/E to switch tabs or press / to filter."
                        font.family: Dat.Colors.fontDialogue
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        elide: Text.ElideMiddle
                        renderType: Text.NativeRendering
                        color: win.pinkFace
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                // Pure Pink/White Keycap Prompts
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 12

                    Row {
                        spacing: 4
                        Rectangle { width: 20; height: 18; color: win.pinkFace; Text { anchors.centerIn: parent; text: "P"; font.family: Dat.Colors.fontUI; font.pixelSize: 10; font.weight: Font.Black; color: win.pureWhite } }
                        Text { text: "Pin"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; font.italic: true; color: win.pinkFace; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Row {
                        spacing: 4
                        Rectangle { width: 20; height: 18; color: win.pinkFace; Text { anchors.centerIn: parent; text: "/"; font.family: Dat.Colors.fontUI; font.pixelSize: 10; font.weight: Font.Black; color: win.pureWhite } }
                        Text { text: "Find"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; font.italic: true; color: win.pinkFace; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Row {
                        spacing: 4
                        Rectangle { width: 22; height: 18; color: win.pinkFace; Text { anchors.centerIn: parent; text: "↵"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; color: win.pureWhite } }
                        Text { text: "Open"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; font.italic: true; color: win.pinkFace; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Row {
                        spacing: 4
                        Rectangle { width: 28; height: 18; color: win.pinkFace; Text { anchors.centerIn: parent; text: "ESC"; font.family: Dat.Colors.fontUI; font.pixelSize: 9; font.weight: Font.Black; color: win.pureWhite } }
                        Text { text: "Back"; font.family: Dat.Colors.fontUI; font.pixelSize: 11; font.weight: Font.Black; font.italic: true; color: win.pinkFace; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
            }
        }

        // 4E. RIGHT SLATE-GRAY PLANE + KOTONE GLASS SHARDS (Predictively pre-warmed async in Alt+Q,
        //     kept warm off-screen across reverse morph, unloaded to 0 MB idle on full stage close!)
        Loader {
            id: rightCharcoalPanel
            readonly property bool needVisible: win.searchOpen || win.searchPanelT > 0.002
            active: needVisible || win.rightPanelPrewarmed || win.rightPanelKeepWarm
            asynchronous: !needVisible
            visible: needVisible
            x: stageBackdrop.searchDividerX - 18
            y: 0
            width: win.width - x + 2
            height: win.height
            z: 8
            transform: Translate { x: (1.0 - win.searchPanelT) * (rightCharcoalPanel.width + 48) }
            onLoaded: {
                if (item) item.snapTabLineup(win.activeTab);
            }
            sourceComponent: Component {
                Wid.KotoneGlassShards {
                    anchors.fill: parent
                    active: win.visible && win.searchOpen
                    activeTab: win.activeTab
                    mouseNormX: win.searchMouseX
                    mouseNormY: win.searchMouseY
                    accentSlab: win.pinkSlab
                    accentBright: win.pinkFace
                    headerTag: (win.searchMode ? "SEARCH" : win.tabTitles[win.activeTab]) + "  ·  " + win.mainItems.length
                    activeItemName: win.activeItem ? (win.activeItem.name || "KOTONE SHELL") : "KOTONE SHELL"
                    activeItemMeta: win.activeItem
                        ? ((win.activeItem.category || "APP") + (win.activeItem.pinned ? "  ·  PINNED ★" : "") +
                           (win.activeItem.subtitle ? ("  ·  " + win.activeItem.subtitle) : ""))
                        : "S.E.E.S. LAUNCHER"
                }
            }
        }
    }

    // =========================================================================
    // UNIFIED KEYBOARD CONTROLLER
    // =========================================================================
    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true
        z: 30

        Keys.onPressed: event => {
            if (win.searchOpen) {
                if (win.searchMode) return;

                if (event.key === Qt.Key_Escape || event.key === Qt.Key_C) {
                    Sfx.play("cancel");
                    Shell.closeSearchApp();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Q || event.key === Qt.Key_Left || event.key === Qt.Key_A) {
                    win.switchSearchTab(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_E || event.key === Qt.Key_Right || event.key === Qt.Key_D) {
                    win.switchSearchTab(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W) {
                    win.moveSearchSelection(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
                    win.moveSearchSelection(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_PageUp) {
                    win.moveSearchSelection(-6);
                    event.accepted = true;
                } else if (event.key === Qt.Key_PageDown) {
                    win.moveSearchSelection(6);
                    event.accepted = true;
                } else if (event.key === Qt.Key_P) {
                    win.togglePinActive();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Slash || event.key === Qt.Key_Tab) {
                    win.enterSearchMode();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    win.executeActiveSearch(Boolean(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)));
                    event.accepted = true;
                }
                return;
            }

            if (win.hubOpen && win.subMode === "") {
                if (event.key === Qt.Key_Escape || event.key === Qt.Key_C || (event.key === Qt.Key_Backspace && win.menuPage !== "root")) {
                    win.hubGoBack();
                    event.accepted = true;
                } else if (event.key === Qt.Key_F && !win.socialLinkActive && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
                    win.startFuukaSocialLink();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W || event.key === Qt.Key_Backtab) {
                    win.stepHubChoice(-1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S || event.key === Qt.Key_Tab) {
                    win.stepHubChoice(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    win.activateHubChoice(win.currentIndex);
                    event.accepted = true;
                } else if (
                    !win.socialLinkActive
                    && win.menuPage === "root"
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
}

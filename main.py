"""
P3R Kotone Shell — Windows 11 Qt6 QML Daemon.
Single lightweight tray host managing:
  - Solo Windows-key tap + Alt+Q -> P5X Kotone Dialogue Start Hub
  - Alt+Space / type-to-search  -> 1-to-1 Universal Windows Search
  - Alt+C                        -> 4-Stage P3R Kotone Calendar
  - Audio & Display Config       -> Live Volume, Brightness, Output & Input Switcher
  - Passive Tactical OSDs        -> Click-through Core Audio & WMI Brightness gauges
  - Wallpaper Chameleon Sync     -> Live Kotone Pink <-> Dark Hour Emerald
"""
from __future__ import annotations

import logging
import os
import sys
from pathlib import Path

from PySide6.QtCore import QPoint, Qt, QTimer, QUrl, QtMsgType, qInstallMessageHandler
from PySide6.QtGui import (
    QAction,
    QActionGroup,
    QColor,
    QFontDatabase,
    QIcon,
    QPainter,
    QPixmap,
    QPolygon,
    QSurfaceFormat,
)
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtWidgets import QApplication, QMenu, QSystemTrayIcon

from backend.app_scanner import AppScanner, WindowsIconProvider
from backend.audio_display import AudioDisplayBackend
from backend.battery_party import BatteryPartyBackend
from backend.controller import ShellController
from backend.hardware_control import HardwareControlBackend
from backend.hotkeys import GlobalHotkeyManager, MOD_ALT, MOD_CONTROL, VK_C, VK_M, VK_Q, VK_SPACE, VK_T
from backend.ipc import ShellIpcServer, send_ipc_command
from backend.media_player import MediaPlayerBackend
from backend.memory import MemoryHelper
from backend.active_windows import ActiveWindowsBackend, WipeCaptureProvider
from backend.calendar_notes import CalendarNotesBackend
from backend.clipboard_vault import ClipboardImageProvider, ClipboardVaultBackend
from backend.network_backend import NetworkBackend
from backend.notifications import NotificationsBackend
from backend.osd_monitor import OsdMonitor
from backend.sfx import SfxBackend
from backend.snipper import SnipBackend, SnipImageProvider
from backend.task_manager import TaskManagerBackend
from backend.taskbar import TaskbarManager
from backend.universal_search import UniversalSearch
from backend.walkman_device import WalkmanDeviceBackend
from backend.window_events import WindowEventWatcher
from backend.window_helper import WindowHelper
from backend.winkey_hook import SoloWinKeyHook

ROOT = Path(__file__).resolve().parent
LOG_PATH = ROOT / "kotone_shell.log"

logging.basicConfig(
    filename=str(LOG_PATH),
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
)
log = logging.getLogger("kotone_shell")


def _log_unhandled(exc_type, exc_val, exc_tb) -> None:
    log.critical("Unhandled exception", exc_info=(exc_type, exc_val, exc_tb))


sys.excepthook = _log_unhandled


def _make_kotone_tray_icon() -> QIcon:
    """Draws a crisp 32x32 Kotone Pink P3R slanted diamond icon for the system tray."""
    pm = QPixmap(32, 32)
    pm.fill(Qt.GlobalColor.transparent)
    p = QPainter(pm)
    p.setRenderHint(QPainter.RenderHint.Antialiasing, True)

    p.setPen(Qt.PenStyle.NoPen)
    p.setBrush(QColor("#0D0D11"))
    p.drawPolygon(QPolygon([QPoint(6, 2), QPoint(30, 2), QPoint(26, 30), QPoint(2, 30)]))

    p.setBrush(QColor("#FF4D88"))
    p.drawPolygon(QPolygon([QPoint(9, 5), QPoint(27, 5), QPoint(23, 27), QPoint(5, 27)]))

    p.setBrush(QColor("#FFFFFF"))
    p.drawPolygon(QPolygon([QPoint(12, 11), QPoint(24, 11), QPoint(22, 16), QPoint(10, 16)]))
    p.drawPolygon(QPolygon([QPoint(10, 19), QPoint(19, 19), QPoint(17, 23), QPoint(8, 23)]))
    p.end()
    return QIcon(pm)


def main() -> int:
    if "--replace" in sys.argv:
        send_ipc_command("quit")
        import time
        time.sleep(0.35)
    else:
        if send_ipc_command("toggle dialogue", timeout_ms=250):
            return 0

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    os.environ.setdefault("QSG_RENDER_LOOP", "threaded")
    os.environ.setdefault("QSG_RHI_BACKEND", "d3d11")

    # Hardware 4x MSAA on all Qt6 D3D11 windows so skewed borders & polygons are razor-smooth
    fmt = QSurfaceFormat.defaultFormat()
    fmt.setSamples(4)
    QSurfaceFormat.setDefaultFormat(fmt)

    QApplication.setHighDpiScaleFactorRoundingPolicy(
        Qt.HighDpiScaleFactorRoundingPolicy.PassThrough
    )

    app = QApplication(sys.argv)
    app.setApplicationName("P3R Kotone Shell")
    app.setQuitOnLastWindowClosed(False)

    # Load unified P3R geometric sans font family (Plus Jakarta Sans)
    fonts_dir = ROOT / "assets" / "fonts"
    if fonts_dir.exists():
        for font_file in sorted(fonts_dir.glob("*.ttf")):
            QFontDatabase.addApplicationFont(str(font_file))
        for font_file in sorted(fonts_dir.glob("*.otf")):
            QFontDatabase.addApplicationFont(str(font_file))

    def _qt_msg_handler(mode, ctx, msg):
        if mode in (QtMsgType.QtWarningMsg, QtMsgType.QtCriticalMsg, QtMsgType.QtFatalMsg):
            log.warning("Qt: %s", msg)
        else:
            log.info("Qt: %s", msg)

    qInstallMessageHandler(_qt_msg_handler)

    controller = ShellController()
    icon_provider = WindowsIconProvider()
    wipe_provider = WipeCaptureProvider()
    snip_provider = SnipImageProvider()
    clip_provider = ClipboardImageProvider()
    scanner = AppScanner(icon_provider)
    universal_search = UniversalSearch(scanner, icon_provider)
    audio_display = AudioDisplayBackend()
    media_player = MediaPlayerBackend()
    walkman_device = WalkmanDeviceBackend()
    battery_party = BatteryPartyBackend(walkman_device)
    active_windows = ActiveWindowsBackend(icon_provider, wipe_provider)
    calendar_notes = CalendarNotesBackend()
    network_backend = NetworkBackend()
    notifications_backend = NotificationsBackend()
    snip_backend = SnipBackend(snip_provider)
    clipboard_vault = ClipboardVaultBackend(clip_provider)
    task_manager = TaskManagerBackend()
    sfx_backend = SfxBackend(controller.sfxEnabled)
    win_helper = WindowHelper()
    osd_monitor = OsdMonitor()
    hardware_control = HardwareControlBackend(app)
    controller.set_fullscreen_guard(hardware_control.isFullscreenGameActive)
    win_events = WindowEventWatcher(fullscreen_guard=hardware_control.isFullscreenGameActive)
    winkey_hook = SoloWinKeyHook()
    taskbar_mgr = TaskbarManager()

    win_events.windowMinimized.connect(active_windows.triggerMinimizeWipe)
    win_events.windowMaximized.connect(active_windows.triggerMaximizeWipe)
    win_events.windowUnmaximized.connect(active_windows.triggerUnmaximizeWipe)
    win_events.windowMoveEnded.connect(active_windows.triggerWindowBoundsWipe)
    win_events.windowFocusSwitched.connect(active_windows.triggerFocusSwitchWipe)
    active_windows.wipeRequested.connect(lambda *_: win_events.suppress_briefly(0.75))

    def _toggle_dialogue_with_capture() -> None:
        if not controller.dialogueHubOpen:
            active_windows.captureForegroundBeforeShell()
        controller.toggleDialogueHub()

    def _on_alttab_step(delta: int) -> None:
        if not controller.altTabOpen:
            active_windows.captureForegroundBeforeShell()
            active_windows.refresh()
        count = len(active_windows.windows)
        if count > 0:
            controller.stepAltTab(delta, count)

    def _on_alttab_commit() -> None:
        if not controller.altTabOpen:
            return
        idx = controller.altTabIndex
        wins = active_windows.windows
        controller.closeAltTab()
        if 0 <= idx < len(wins):
            active_windows.switchWithWipe(int(wins[idx]["hwnd"]))

    def _on_alttab_cancel() -> None:
        controller.closeAltTab()

    controller.osdPreviewRequested.connect(osd_monitor.triggerPreview)
    winkey_hook.soloWinPressed.connect(_toggle_dialogue_with_capture)
    winkey_hook.altTabStep.connect(_on_alttab_step)
    winkey_hook.altTabCommit.connect(_on_alttab_commit)
    winkey_hook.altTabCancel.connect(_on_alttab_cancel)

    engine = QQmlApplicationEngine()
    engine.addImportPath(str(ROOT / "qml"))
    engine.addImageProvider("appicon", icon_provider)
    engine.addImageProvider("wipecap", wipe_provider)
    engine.addImageProvider("snip", snip_provider)
    engine.addImageProvider("clipimg", clip_provider)

    mem_helper = MemoryHelper(engine, icon_provider)

    ctx = engine.rootContext()
    ctx.setContextProperty("Shell", controller)
    ctx.setContextProperty("AppScanner", scanner)
    ctx.setContextProperty("UniversalSearch", universal_search)
    ctx.setContextProperty("AudioBackend", audio_display)
    ctx.setContextProperty("MediaBackend", media_player)
    ctx.setContextProperty("WalkmanDevice", walkman_device)
    ctx.setContextProperty("BatteryParty", battery_party)
    ctx.setContextProperty("ActiveWindows", active_windows)
    ctx.setContextProperty("CalendarNotes", calendar_notes)
    ctx.setContextProperty("NetworkBackend", network_backend)
    ctx.setContextProperty("Notifications", notifications_backend)
    ctx.setContextProperty("SnipBackend", snip_backend)
    ctx.setContextProperty("ClipboardVaultBackend", clipboard_vault)
    ctx.setContextProperty("TaskManagerBackend", task_manager)
    ctx.setContextProperty("HardwareControl", hardware_control)
    ctx.setContextProperty("Sfx", sfx_backend)
    ctx.setContextProperty("WindowHelper", win_helper)
    ctx.setContextProperty("OsdMonitor", osd_monitor)
    ctx.setContextProperty("MemoryHelper", mem_helper)
    # Optional user-drawn PNG overrides for Dialogue Hub (drop into assets/dialogue/)
    dlg_override_dir = ROOT / "assets" / "dialogue"
    dlg_override_dir.mkdir(parents=True, exist_ok=True)
    dialogue_overrides = {
        "dialogueBox": QUrl.fromLocalFile(str(dlg_override_dir / "dialogue_box.png")).toString()
        if (dlg_override_dir / "dialogue_box.png").exists() else "",
        "choiceBox": QUrl.fromLocalFile(str(dlg_override_dir / "choice_box.png")).toString()
        if (dlg_override_dir / "choice_box.png").exists() else "",
        "nameplate": QUrl.fromLocalFile(str(dlg_override_dir / "nameplate.png")).toString()
        if (dlg_override_dir / "nameplate.png").exists() else "",
    }
    ctx.setContextProperty("DialogueOverrides", dialogue_overrides)
    ctx.setContextProperty("AssetsBaseUrl", QUrl.fromLocalFile(str(ROOT / "assets") + "/").toString())

    main_qml = ROOT / "qml" / "Main.qml"
    engine.load(QUrl.fromLocalFile(str(main_qml)))
    if not engine.rootObjects():
        log.error("Failed to load %s", main_qml)
        return 1

    # Start zero-polling Windows watchers (WallpaperSync removed in favor of configurable Dark Hour Schedule!)
    osd_monitor.start()
    win_events.start()

    # Global Hotkeys (loaded from settings.json & live-rebindable from CONFIG!)
    hotkeys = GlobalHotkeyManager(app)

    def _apply_hotkeys() -> None:
        hotkeys.clear_bindings()
        hk = controller.hotkeys
        res = {
            "dialogue": hotkeys.register_combo("toggle_dialogue", hk.get("dialogue", "Alt+Q")),
            "search": hotkeys.register_combo("toggle_searchapp", hk.get("search", "Alt+Space")),
            "search_fb": hotkeys.register("toggle_searchapp_fallback", MOD_CONTROL | MOD_ALT, VK_SPACE),
            "calendar": hotkeys.register_combo("toggle_calendar", hk.get("calendar", "Alt+C")),
            "clock": hotkeys.register_combo("toggle_clock", hk.get("clock", "Alt+T")),
            "media": hotkeys.register_combo("toggle_media", hk.get("media", "Alt+M")),
            "mail": hotkeys.register_combo("toggle_mail", hk.get("mail", "Alt+N")),
            "snip": hotkeys.register_combo("open_snip", hk.get("snip", "Alt+S")),
            "snip_prtsc": hotkeys.register("open_snip_prtsc", 0, 0x2C),
            "taskman": hotkeys.register_combo("toggle_taskman", hk.get("taskman", "Alt+A")),
            "taskman_fb": hotkeys.register_combo("toggle_taskman_fb", "Ctrl+Alt+X"),
            "clipboard": hotkeys.register_combo("toggle_clipboard", hk.get("clipboard", "Alt+V")),
        }
        log.info(
            "Hotkeys registered: dialogue(%s)=%s, search(%s)=%s, calendar(%s)=%s, clock(%s)=%s, media(%s)=%s",
            hk.get("dialogue"), res["dialogue"],
            hk.get("search"), res["search"],
            hk.get("calendar"), res["calendar"],
            hk.get("clock"), res["clock"],
            hk.get("media"), res["media"],
        )

    _apply_hotkeys()
    controller.hotkeysChanged.connect(_apply_hotkeys)

    def _trigger_snip() -> None:
        if controller.snipOpen:
            controller.closeSnip()
            return
        snip_backend.captureScreen()
        controller.openSnip()

    def _on_hotkey(name: str) -> None:
        if name in ("toggle_searchapp", "toggle_searchapp_fallback"):
            controller.toggleSearchApp()
        elif name == "toggle_calendar":
            controller.toggleCalendar()
        elif name == "toggle_dialogue":
            _toggle_dialogue_with_capture()
        elif name == "toggle_clock":
            controller.toggleClockPeek()
        elif name == "toggle_media":
            controller.toggleMediaPeek()
        elif name == "toggle_mail":
            controller.toggleMailOverlay()
        elif name in ("open_snip", "open_snip_prtsc"):
            _trigger_snip()
        elif name in ("toggle_taskman", "toggle_taskman_fb"):
            controller.toggleTaskManager()
        elif name == "toggle_clipboard":
            controller.toggleClipboard()

    hotkeys.triggered.connect(_on_hotkey)
    winkey_hook.snipRequested.connect(_trigger_snip)

    # Local IPC Server
    ipc = ShellIpcServer()
    ipc.commandReceived.connect(controller.handleCommand)

    # System Tray Icon & Menu
    tray = QSystemTrayIcon(_make_kotone_tray_icon(), app)
    tray.setToolTip("P3R Kotone Shell — Alt+Q: Kotone | Alt+T: Clock | Alt+Space: Search | Alt+C: Calendar")

    menu = QMenu()
    act_hub = QAction("Kotone Dialogue Hub  (Alt+Q)", menu)
    act_hub.triggered.connect(controller.toggleDialogueHub)
    menu.addAction(act_hub)

    act_clock = QAction("Quick-Peek Clock  (Alt+T)", menu)
    act_clock.triggered.connect(controller.toggleClockPeek)
    menu.addAction(act_clock)

    act_media = QAction("Kotone Walkman  (Alt+M)", menu)
    act_media.triggered.connect(controller.toggleMediaPeek)
    menu.addAction(act_media)

    act_launch = QAction("Universal Search  (Alt+Space)", menu)
    act_launch.triggered.connect(controller.toggleSearchApp)
    menu.addAction(act_launch)

    act_audio = QAction("Audio & Display Settings", menu)
    act_audio.triggered.connect(controller.toggleAudioDisplay)
    menu.addAction(act_audio)

    act_cal = QAction("P3R Calendar  (Alt+C)", menu)
    act_cal.triggered.connect(controller.toggleCalendar)
    menu.addAction(act_cal)

    act_mail = QAction("Mail & Notifications  (Alt+N)", menu)
    act_mail.triggered.connect(controller.toggleMailOverlay)
    menu.addAction(act_mail)

    act_snip = QAction("P3R Kotone Snip  (Alt+S / PrtSc)", menu)
    act_snip.triggered.connect(_trigger_snip)
    menu.addAction(act_snip)

    act_tm = QAction("Fuuka System Analysis  (Alt+A)", menu)
    act_tm.triggered.connect(controller.toggleTaskManager)
    menu.addAction(act_tm)

    act_clip = QAction("Clipboard Vault & Memos  (Alt+V)", menu)
    act_clip.triggered.connect(controller.toggleClipboard)
    menu.addAction(act_clip)

    menu.addSeparator()
    act_winkey = QAction("Replace Windows Key", menu)
    act_winkey.setCheckable(True)
    act_winkey.setChecked(controller.winKeyHookEnabled)

    act_alttab = QAction("P3R Shop Alt+Tab Switcher", menu)
    act_alttab.setCheckable(True)
    act_alttab.setChecked(controller.customAltTabEnabled)

    act_sfx = QAction("UI Sound Effects", menu)
    act_sfx.setCheckable(True)
    act_sfx.setChecked(controller.sfxEnabled)

    act_taskbar = QAction("Hide Windows Taskbar", menu)
    act_taskbar.setCheckable(True)
    act_taskbar.setChecked(controller.hideTaskbarEnabled)

    def _sync_keyboard_hooks() -> None:
        act_winkey.setChecked(controller.winKeyHookEnabled)
        act_alttab.setChecked(controller.customAltTabEnabled)
        winkey_hook.configure(controller.winKeyHookEnabled, controller.customAltTabEnabled)

    def _sync_sfx() -> None:
        act_sfx.setChecked(controller.sfxEnabled)
        sfx_backend.set_enabled(controller.sfxEnabled)

    def _sync_taskbar() -> None:
        act_taskbar.setChecked(controller.hideTaskbarEnabled)
        taskbar_mgr.set_hidden(controller.hideTaskbarEnabled)

    controller.winKeyHookChanged.connect(_sync_keyboard_hooks)
    controller.customAltTabChanged.connect(_sync_keyboard_hooks)
    controller.sfxEnabledChanged.connect(_sync_sfx)
    controller.hideTaskbarChanged.connect(_sync_taskbar)
    act_winkey.triggered.connect(lambda checked: controller.setWinKeyHookEnabled(checked))
    act_alttab.triggered.connect(lambda checked: controller.setCustomAltTabEnabled(checked))
    act_sfx.triggered.connect(lambda checked: controller.setSfxEnabled(checked))
    act_taskbar.triggered.connect(lambda checked: controller.setHideTaskbarEnabled(checked))
    _sync_keyboard_hooks()
    _sync_sfx()
    _sync_taskbar()
    menu.addAction(act_winkey)
    menu.addAction(act_alttab)
    menu.addAction(act_sfx)
    menu.addAction(act_taskbar)

    theme_menu = menu.addMenu("Theme Mode")
    theme_group = QActionGroup(theme_menu)
    theme_group.setExclusive(True)

    act_sched = QAction("Scheduled Dark Hour", theme_group)
    act_sched.setCheckable(True)
    act_sched.setChecked(controller.themeMode == "schedule")
    act_sched.triggered.connect(lambda: controller.setThemeMode("schedule"))
    theme_menu.addAction(act_sched)

    act_pink = QAction("Force Kotone Pink", theme_group)
    act_pink.setCheckable(True)
    act_pink.setChecked(controller.themeMode == "pink")
    act_pink.triggered.connect(lambda: controller.setThemeMode("pink"))
    theme_menu.addAction(act_pink)

    act_dh = QAction("Force Dark Hour Emerald", theme_group)
    act_dh.setCheckable(True)
    act_dh.setChecked(controller.themeMode == "darkhour")
    act_dh.triggered.connect(lambda: controller.setThemeMode("darkhour"))
    theme_menu.addAction(act_dh)

    def _sync_theme_checks() -> None:
        m = controller.themeMode
        act_sched.setChecked(m == "schedule")
        act_pink.setChecked(m == "pink")
        act_dh.setChecked(m == "darkhour")

    controller.themeModeChanged.connect(_sync_theme_checks)

    act_rescan = QAction("Rescan Windows Apps", menu)
    act_rescan.triggered.connect(scanner.refresh)
    menu.addAction(act_rescan)

    menu.addSeparator()
    act_quit = QAction("Quit P3R Kotone Shell", menu)
    act_quit.triggered.connect(controller.requestQuit)
    menu.addAction(act_quit)

    tray.setContextMenu(menu)
    tray.activated.connect(
        lambda reason: controller.toggleDialogueHub()
        if reason == QSystemTrayIcon.ActivationReason.Trigger
        else None
    )
    tray.show()

    def _cleanup_and_quit() -> None:
        log.info("Shutting down P3R Kotone Shell")
        taskbar_mgr.restore()
        hardware_control.stop()
        winkey_hook.stop()
        win_events.stop()
        osd_monitor.stop()
        tray.hide()
        hotkeys.unregister_all()
        ipc.close()
        app.quit()

    controller.quitRequested.connect(_cleanup_and_quit)

    if "--open" in sys.argv:
        QTimer.singleShot(250, controller.openDialogueHub)

    # Wire event-driven Fuuka Live Navigator Callouts (0% idle CPU, silenced during fullscreen games!)
    def _safe_callout(title: str, msg: str, level: str = "normal") -> None:
        if level != "critical" and hardware_control.isFullscreenGameActive():
            return
        controller.triggerFuukaCallout(title, msg, level)

    hardware_control.powerEventNotice.connect(_safe_callout)
    snip_backend.snipSaved.connect(
        lambda _p: _safe_callout("FUUKA · CAPTURE", "Got it! Screenshot copied to clipboard and saved!", "normal")
    )
    _walkman_prev = {"connected": walkman_device.connected}

    def _on_walkman_callout() -> None:
        now_c = walkman_device.connected
        if now_c and not _walkman_prev["connected"]:
            _safe_callout("FUUKA · WALKMAN", "Oh! Your Sony Walkman is connected — ready to transfer tracks!", "normal")
        _walkman_prev["connected"] = now_c

    walkman_device.deviceChanged.connect(_on_walkman_callout)

    QTimer.singleShot(1500, mem_helper.reclaimIdleMemory)

    log.info("P3R Kotone Shell started cleanly (PID=%d)", os.getpid())
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())

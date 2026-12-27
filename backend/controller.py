"""
Central QML-exposed state controller for P3R Kotone Shell.
Coordinates mutual exclusion between lazy-loaded modals:
  - DialogueHub (Win key / Alt+Q)
  - Universal Search (Alt+Space / typing inside DialogueHub)
  - Calendar (Alt+C)
  - Audio & Display Config (from DialogueHub / IPC)
"""
from __future__ import annotations

from datetime import datetime
from PySide6.QtCore import Property, QObject, QTimer, Signal, Slot

from backend.hotkeys import parse_hotkey
from backend.settings import DEFAULT_HOTKEYS, is_hour_in_range, load_settings, save_settings


class ShellController(QObject):
    searchAppOpenChanged = Signal()
    searchInitialQueryChanged = Signal()
    calendarOpenChanged = Signal()
    monthlyCalendarOpenChanged = Signal()
    dialogueHubOpenChanged = Signal()
    dialogueSubModeChanged = Signal()
    audioDisplayOpenChanged = Signal()
    networkPanelOpenChanged = Signal()
    mailOverlayOpenChanged = Signal()
    taskManagerOpenChanged = Signal()
    clipboardOpenChanged = Signal()
    snipOpenChanged = Signal()
    fuukaCalloutsChanged = Signal()
    calloutTriggered = Signal()
    clockPeekOpenChanged = Signal()
    mediaPeekOpenChanged = Signal()
    mediaBladeHoveredChanged = Signal()
    deviceDockHoveredChanged = Signal()
    windowsDockHoveredChanged = Signal()
    dialogueActivated = Signal()
    darkHourModeChanged = Signal()
    themeModeChanged = Signal()
    darkHourScheduleChanged = Signal()
    winKeyHookChanged = Signal()
    customAltTabChanged = Signal()
    wipeDurationMsChanged = Signal()
    sfxEnabledChanged = Signal()
    hideTaskbarChanged = Signal()
    altTabOpenChanged = Signal()
    altTabIndexChanged = Signal()
    altTabFromBottomChanged = Signal()
    hotkeysChanged = Signal()
    osdPreviewRequested = Signal(str, int, bool)
    quitRequested = Signal()

    def __init__(self) -> None:
        super().__init__()
        cfg = load_settings()
        self._search_app_open = False
        self._search_initial_query = ""
        self._calendar_open = False
        self._monthly_calendar_open = False
        self._dialogue_hub_open = False
        self._dialogue_sub_mode = ""  # "" | "search" | "audio" | "network"
        self._audio_display_open = False
        self._network_panel_open = False
        self._mail_overlay_open = False
        self._task_manager_open = False
        self._clipboard_open = False
        self._snip_open = False
        self._fuuka_callouts = bool(cfg.get("fuukaCallouts", True))
        self._callout_title = "FUUKA · NAVIGATOR"
        self._callout_message = ""
        self._callout_level = "normal"
        self._warned_bat_20 = False
        self._warned_bat_10 = False
        self._warned_bat_full = False
        self._last_gpu_warn_ts = 0.0
        self._last_gpu_crit_ts = 0.0
        self._session_minutes = 0
        self._last_hour_notified = datetime.now().hour
        self._fullscreen_guard = None
        self._clock_peek_open = False
        self._media_peek_open = False
        self._media_blade_hovered = False
        self._device_dock_hovered = False
        self._windows_dock_hovered = False
        self._theme_mode = cfg["themeMode"]  # "schedule" | "pink" | "darkhour"
        self._dark_hour_start = cfg["darkHourStart"]
        self._dark_hour_end = cfg["darkHourEnd"]
        self._dark_hour_mode = self._compute_dark_hour()
        self._win_key_hook = bool(cfg["replaceWinKey"])
        self._custom_alt_tab = bool(cfg["customAltTab"])
        self._wipe_duration_ms = int(cfg["wipeDurationMs"])
        self._sfx_enabled = bool(cfg["sfxEnabled"])
        self._hide_taskbar = bool(cfg["hideTaskbar"])
        self._alt_tab_open = False
        self._alt_tab_index = 0
        self._alt_tab_from_bottom = False
        self._hotkeys = dict(cfg["hotkeys"])
        self._return_to_dialogue = False

        # Lightweight 60-second schedule check (0.0% CPU, replaces WallpaperSync!)
        self._schedule_timer = QTimer(self)
        self._schedule_timer.setInterval(60000)
        self._schedule_timer.timeout.connect(self._evaluate_schedule)
        self._schedule_timer.start()

    def _compute_dark_hour(self) -> bool:
        if self._theme_mode == "darkhour":
            return True
        if self._theme_mode == "pink":
            return False
        return is_hour_in_range(datetime.now().hour, self._dark_hour_start, self._dark_hour_end)

    def set_fullscreen_guard(self, guard_fn) -> None:
        self._fullscreen_guard = guard_fn

    def _is_fullscreen_game(self) -> bool:
        try:
            return bool(self._fullscreen_guard and self._fullscreen_guard())
        except Exception:
            return False

    def _evaluate_schedule(self) -> None:
        if self._theme_mode == "schedule":
            prev_dh = self._dark_hour_mode
            now_dh = self._compute_dark_hour()
            if now_dh != prev_dh:
                self.darkHourMode = now_dh
                if not self._is_fullscreen_game():
                    if now_dh:
                        self.triggerFuukaCallout(
                            "FUUKA · DARK HOUR",
                            "The Dark Hour has arrived... Stay sharp out there, Kotone!",
                            "normal",
                        )
                    else:
                        self.triggerFuukaCallout(
                            "FUUKA · MORNING",
                            "The Dark Hour is over — good morning, Kotone!",
                            "normal",
                        )
        self._check_battery_warnings()
        self._check_time_and_screentime()
        self._check_gpu_thermals_async()

    def _check_battery_warnings(self) -> None:
        if not self._fuuka_callouts:
            return
        try:
            import psutil
            b = psutil.sensors_battery()
            if b is None:
                return
            pct = int(round(b.percent))
            if b.power_plugged:
                self._warned_bat_20 = False
                self._warned_bat_10 = False
                if pct >= 100 and not self._warned_bat_full:
                    self._warned_bat_full = True
                    if not self._is_fullscreen_game():
                        self.triggerFuukaCallout(
                            "FUUKA · BATTERY FULL",
                            "Battery's at 100%, Kotone! You can unplug whenever you're ready.",
                            "normal",
                        )
                elif pct < 96:
                    self._warned_bat_full = False
                return

            self._warned_bat_full = False
            if pct <= 10 and not self._warned_bat_10:
                self._warned_bat_10 = True
                self._warned_bat_20 = True
                self.triggerFuukaCallout(
                    "CRITICAL · BATTERY",
                    f"Careful, Kotone! Power is critical at {pct}%! Let's plug in right now!",
                    "critical",
                )
            elif pct <= 20 and not self._warned_bat_20:
                self._warned_bat_20 = True
                self.triggerFuukaCallout(
                    "ALERT · LOW BATTERY",
                    f"Kotone! Your battery is down to {pct}% — better find an outlet soon!",
                    "warn",
                )
        except Exception:
            pass

    def _check_time_and_screentime(self) -> None:
        if not self._fuuka_callouts:
            return
        self._session_minutes += 1
        now = datetime.now()

        # Every 90 minutes of continuous screen time -> gentle eye/water break reminder
        if self._session_minutes > 0 and self._session_minutes % 90 == 0 and not self._is_fullscreen_game():
            hrs = self._session_minutes // 60
            mins = self._session_minutes % 60
            span = f"{hrs}h {mins:02d}m" if hrs > 0 else f"{mins}m"
            self.triggerFuukaCallout(
                "FUUKA · BREAK CHECK",
                f"You've been at it for {span} straight, Kotone! Stretch your eyes and grab some water!",
                "normal",
            )
            return

        # Top-of-the-hour time check (especially helpful late at night!)
        if now.hour != self._last_hour_notified:
            self._last_hour_notified = now.hour
            if not self._is_fullscreen_game():
                h12 = now.hour % 12 or 12
                ampm = "AM" if now.hour < 12 else "PM"
                if 1 <= now.hour <= 4:
                    self.triggerFuukaCallout(
                        "FUUKA · LATE NIGHT",
                        f"It's already {h12}:00 {ampm}... Don't push yourself too hard tonight, Kotone!",
                        "warn",
                    )
                elif now.hour == 0:
                    self.triggerFuukaCallout(
                        "FUUKA · MIDNIGHT",
                        "It's midnight, Kotone! Another day has rolled over.",
                        "normal",
                    )

    def _check_gpu_thermals_async(self) -> None:
        if not self._fuuka_callouts:
            return
        import subprocess
        import threading
        import time

        def _worker() -> None:
            try:
                res = subprocess.run(
                    ["nvidia-smi", "--query-gpu=temperature.gpu", "--format=csv,noheader,nounits"],
                    capture_output=True,
                    text=True,
                    timeout=1.5,
                    creationflags=0x08000000,
                )
                raw = (res.stdout or "").strip().splitlines()
                if not raw:
                    return
                temp = int(round(float(raw[0].strip())))
                now_ts = time.monotonic()
                if temp >= 90 and (now_ts - self._last_gpu_crit_ts > 240):
                    self._last_gpu_crit_ts = now_ts
                    self._last_gpu_warn_ts = now_ts
                    # Critical thermal alert ALWAYS fires even during fullscreen games!
                    QTimer.singleShot(
                        0,
                        lambda t=temp: self.triggerFuukaCallout(
                            "DANGER · OVERHEAT",
                            f"GPU hit {t}°C! Crank Cooler Boost / Max Fan NOW before it thermal-reboots!",
                            "critical",
                        ),
                    )
                elif temp >= 82 and (now_ts - self._last_gpu_warn_ts > 300):
                    self._last_gpu_warn_ts = now_ts
                    QTimer.singleShot(
                        0,
                        lambda t=temp: self.triggerFuukaCallout(
                            "ALERT · GPU TEMP",
                            f"Whoa, Kotone! Your RTX 4050 is hitting {t}°C — might want to turn up the fan!",
                            "warn",
                        ),
                    )
            except Exception:
                pass

        threading.Thread(target=_worker, daemon=True).start()

    def _close_all_modals(self, except_name: str = "") -> None:
        if except_name != "searchapp" and self._search_app_open:
            self._search_app_open = False
            self.searchAppOpenChanged.emit()
        if except_name != "calendar" and self._calendar_open:
            self._calendar_open = False
            self.calendarOpenChanged.emit()
        if except_name != "monthly_calendar" and self._monthly_calendar_open:
            self._monthly_calendar_open = False
            self.monthlyCalendarOpenChanged.emit()
        if except_name != "dialogue" and self._dialogue_hub_open:
            self._dialogue_hub_open = False
            self.dialogueHubOpenChanged.emit()
        if except_name != "audio" and self._audio_display_open:
            self._audio_display_open = False
            self.audioDisplayOpenChanged.emit()
        if except_name != "network" and self._network_panel_open:
            self._network_panel_open = False
            self.networkPanelOpenChanged.emit()
        if except_name != "mail" and self._mail_overlay_open:
            self._mail_overlay_open = False
            self.mailOverlayOpenChanged.emit()
        if except_name != "taskmanager" and self._task_manager_open:
            self._task_manager_open = False
            self.taskManagerOpenChanged.emit()
        if except_name != "clipboard" and self._clipboard_open:
            self._clipboard_open = False
            self.clipboardOpenChanged.emit()
        if except_name != "snip" and self._snip_open:
            self._snip_open = False
            self.snipOpenChanged.emit()

    # ── Search ──
    @Property(bool, notify=searchAppOpenChanged)
    def searchAppOpen(self) -> bool:
        return self._search_app_open

    @searchAppOpen.setter
    def searchAppOpen(self, value: bool) -> None:
        val = bool(value)
        if val:
            if self._dialogue_sub_mode == "search":
                # Keep Kotone on-screen alongside Search!
                if self._calendar_open:
                    self._calendar_open = False
                    self.calendarOpenChanged.emit()
                if self._audio_display_open:
                    self._audio_display_open = False
                    self.audioDisplayOpenChanged.emit()
            else:
                self._close_all_modals(except_name="searchapp")
        if self._search_app_open != val:
            self._search_app_open = val
            self.searchAppOpenChanged.emit()

    @Property(str, notify=searchInitialQueryChanged)
    def searchInitialQuery(self) -> str:
        return self._search_initial_query

    @Property(str, notify=dialogueSubModeChanged)
    def dialogueSubMode(self) -> str:
        return self._dialogue_sub_mode

    def _set_dialogue_sub_mode(self, mode: str) -> None:
        if self._dialogue_sub_mode != mode:
            self._dialogue_sub_mode = mode
            self.dialogueSubModeChanged.emit()

    @Slot(str)
    def openSearchWithQuery(self, text: str = "") -> None:
        self._return_to_dialogue = False
        self._set_dialogue_sub_mode("")
        self._search_initial_query = text or ""
        self.searchInitialQueryChanged.emit()
        self.searchAppOpen = True

    @Slot(str)
    def openSearchFromDialogue(self, text: str = "") -> None:
        # Keep Kotone right there in the bottom-right while Search opens on the left!
        self._return_to_dialogue = False
        self._set_dialogue_sub_mode("search")
        self._search_initial_query = text or ""
        self.searchInitialQueryChanged.emit()
        self.searchAppOpen = True

    @Slot()
    def openCalendarFromDialogue(self) -> None:
        self._set_dialogue_sub_mode("")
        self._return_to_dialogue = True
        self.calendarOpen = True

    @Slot()
    def openAudioDisplayFromDialogue(self) -> None:
        # Keep Kotone right there in the bottom-right while Audio & Display opens!
        self._return_to_dialogue = False
        self._set_dialogue_sub_mode("audio")
        self.audioDisplayOpen = True

    @Slot()
    def openNetworkFromDialogue(self) -> None:
        # Keep Kotone right there in the bottom-right while Fuuka's Network panel opens!
        self._return_to_dialogue = False
        self._set_dialogue_sub_mode("network")
        self.networkPanelOpen = True

    @Slot()
    def closeSearchAppLaunched(self) -> None:
        """Close Search (and Kotone companion) after launching an app/file/setting."""
        self._return_to_dialogue = False
        self._set_dialogue_sub_mode("")
        self.searchAppOpen = False
        if self._dialogue_hub_open:
            self.dialogueHubOpen = False

    @Slot()
    def onModalClosedCompletely(self) -> None:
        """Called by Main.qml once a sub-modal finishes its exit animation."""
        if (
            self._dialogue_sub_mode != ""
            and not self._search_app_open
            and not self._audio_display_open
            and not self._network_panel_open
        ):
            self._set_dialogue_sub_mode("")
            return
        if (
            self._return_to_dialogue
            and not self._search_app_open
            and not self._calendar_open
            and not self._monthly_calendar_open
            and not self._audio_display_open
            and not self._network_panel_open
            and not self._dialogue_hub_open
        ):
            self._return_to_dialogue = False
            self.dialogueHubOpen = True

    @Slot()
    def clearSearchInitialQuery(self) -> None:
        if self._search_initial_query:
            self._search_initial_query = ""
            self.searchInitialQueryChanged.emit()

    # ── Calendar ──
    @Property(bool, notify=calendarOpenChanged)
    def calendarOpen(self) -> bool:
        return self._calendar_open

    @calendarOpen.setter
    def calendarOpen(self, value: bool) -> None:
        val = bool(value)
        if val:
            self._close_all_modals(except_name="calendar")
        if self._calendar_open != val:
            self._calendar_open = val
            self.calendarOpenChanged.emit()

    # ── Kotone Dialogue Start Hub ──
    @Property(bool, notify=dialogueHubOpenChanged)
    def dialogueHubOpen(self) -> bool:
        return self._dialogue_hub_open

    @dialogueHubOpen.setter
    def dialogueHubOpen(self, value: bool) -> None:
        val = bool(value)
        if val:
            self._close_all_modals(except_name="dialogue")
        if self._dialogue_hub_open != val:
            self._dialogue_hub_open = val
            self.dialogueHubOpenChanged.emit()

    # ── Audio & Display Config Screen ──
    @Property(bool, notify=audioDisplayOpenChanged)
    def audioDisplayOpen(self) -> bool:
        return self._audio_display_open

    @audioDisplayOpen.setter
    def audioDisplayOpen(self, value: bool) -> None:
        val = bool(value)
        if val:
            if self._dialogue_sub_mode == "audio":
                # Keep Kotone on-screen alongside Audio & Display!
                if self._calendar_open:
                    self._calendar_open = False
                    self.calendarOpenChanged.emit()
                if self._search_app_open:
                    self._search_app_open = False
                    self.searchAppOpenChanged.emit()
            else:
                self._close_all_modals(except_name="audio")
        if self._audio_display_open != val:
            self._audio_display_open = val
            self.audioDisplayOpenChanged.emit()

    # ── Quick-Peek Clock (Alt+T) ──
    @Property(bool, notify=clockPeekOpenChanged)
    def clockPeekOpen(self) -> bool:
        return self._clock_peek_open

    @clockPeekOpen.setter
    def clockPeekOpen(self, value: bool) -> None:
        val = bool(value)
        if self._clock_peek_open != val:
            self._clock_peek_open = val
            self.clockPeekOpenChanged.emit()

    @Slot()
    def toggleClockPeek(self) -> None:
        self.clockPeekOpen = not self._clock_peek_open

    @Slot()
    def closeClockPeek(self) -> None:
        self.clockPeekOpen = False

    # ── Independent Walkman MP3 Player Quick-Summon (Alt+M) ──
    @Property(bool, notify=mediaPeekOpenChanged)
    def mediaPeekOpen(self) -> bool:
        return self._media_peek_open

    @mediaPeekOpen.setter
    def mediaPeekOpen(self, value: bool) -> None:
        val = bool(value)
        if self._media_peek_open != val:
            self._media_peek_open = val
            self.mediaPeekOpenChanged.emit()

    @Slot()
    def toggleMediaPeek(self) -> None:
        self.mediaPeekOpen = not self._media_peek_open

    @Slot()
    def closeMediaPeek(self) -> None:
        self.mediaPeekOpen = False

    @Property(bool, notify=mediaBladeHoveredChanged)
    def mediaBladeHovered(self) -> bool:
        return self._media_blade_hovered

    @Slot(bool)
    def setMediaBladeHovered(self, hovered: bool) -> None:
        val = bool(hovered)
        if self._media_blade_hovered != val:
            self._media_blade_hovered = val
            self.mediaBladeHoveredChanged.emit()

    @Property(bool, notify=deviceDockHoveredChanged)
    def deviceDockHovered(self) -> bool:
        return self._device_dock_hovered

    @Slot(bool)
    def setDeviceDockHovered(self, hovered: bool) -> None:
        val = bool(hovered)
        if self._device_dock_hovered != val:
            self._device_dock_hovered = val
            self.deviceDockHoveredChanged.emit()

    @Property(bool, notify=windowsDockHoveredChanged)
    def windowsDockHovered(self) -> bool:
        return self._windows_dock_hovered

    @Slot(bool)
    def setWindowsDockHovered(self, hovered: bool) -> None:
        val = bool(hovered)
        if self._windows_dock_hovered != val:
            self._windows_dock_hovered = val
            self.windowsDockHoveredChanged.emit()

    @Property(bool, notify=monthlyCalendarOpenChanged)
    def monthlyCalendarOpen(self) -> bool:
        return self._monthly_calendar_open

    @Slot()
    def openMonthlyCalendarFromCalendar(self) -> None:
        if self._calendar_open:
            self._calendar_open = False
            self.calendarOpenChanged.emit()
        if not self._monthly_calendar_open:
            self._monthly_calendar_open = True
            self.monthlyCalendarOpenChanged.emit()

    @Slot()
    def closeMonthlyCalendar(self) -> None:
        if self._monthly_calendar_open:
            self._monthly_calendar_open = False
            self.monthlyCalendarOpenChanged.emit()

    @Slot()
    def notifyDialogueActivated(self) -> None:
        self.dialogueActivated.emit()

    # ── Theme & Configurable Dark Hour Schedule ──
    @Property(bool, notify=darkHourModeChanged)
    def darkHourMode(self) -> bool:
        return self._dark_hour_mode

    @darkHourMode.setter
    def darkHourMode(self, value: bool) -> None:
        val = bool(value)
        if self._dark_hour_mode != val:
            self._dark_hour_mode = val
            self.darkHourModeChanged.emit()

    @Property(str, notify=themeModeChanged)
    def themeMode(self) -> str:
        return self._theme_mode

    @Property(int, notify=darkHourScheduleChanged)
    def darkHourStart(self) -> int:
        return self._dark_hour_start

    @Property(int, notify=darkHourScheduleChanged)
    def darkHourEnd(self) -> int:
        return self._dark_hour_end

    @Slot(str)
    def setThemeMode(self, mode: str) -> None:
        m = mode.strip().lower()
        if m == "auto":
            m = "schedule"
        if m not in ("schedule", "pink", "darkhour"):
            return
        if self._theme_mode != m:
            self._theme_mode = m
            self.themeModeChanged.emit()
        self.darkHourMode = self._compute_dark_hour()
        save_settings(self._theme_mode, self._dark_hour_start, self._dark_hour_end)

    @Slot(int, int)
    def setDarkHourSchedule(self, start_hour: int, end_hour: int) -> None:
        s = int(start_hour) % 24
        e = int(end_hour) % 24
        if self._dark_hour_start != s or self._dark_hour_end != e:
            self._dark_hour_start = s
            self._dark_hour_end = e
            self.darkHourScheduleChanged.emit()
        if self._theme_mode == "schedule":
            self.darkHourMode = self._compute_dark_hour()
        save_settings(self._theme_mode, self._dark_hour_start, self._dark_hour_end)

    @Property(bool, notify=winKeyHookChanged)
    def winKeyHookEnabled(self) -> bool:
        return self._win_key_hook

    @Slot(bool)
    def setWinKeyHookEnabled(self, enabled: bool) -> None:
        val = bool(enabled)
        if self._win_key_hook != val:
            self._win_key_hook = val
            save_settings(
                self._theme_mode,
                self._dark_hour_start,
                self._dark_hour_end,
                replace_win_key=self._win_key_hook,
                hotkeys=self._hotkeys,
                custom_alt_tab=self._custom_alt_tab,
            )
            self.winKeyHookChanged.emit()

    @Property(bool, notify=customAltTabChanged)
    def customAltTabEnabled(self) -> bool:
        return self._custom_alt_tab

    @Slot(bool)
    def setCustomAltTabEnabled(self, enabled: bool) -> None:
        val = bool(enabled)
        if self._custom_alt_tab != val:
            self._custom_alt_tab = val
            save_settings(
                self._theme_mode,
                self._dark_hour_start,
                self._dark_hour_end,
                replace_win_key=self._win_key_hook,
                hotkeys=self._hotkeys,
                custom_alt_tab=self._custom_alt_tab,
            )
            self.customAltTabChanged.emit()

    @Property(int, notify=wipeDurationMsChanged)
    def wipeDurationMs(self) -> int:
        return self._wipe_duration_ms

    @Slot(int)
    def setWipeDurationMs(self, ms: int) -> None:
        val = max(120, min(800, int(ms)))
        if self._wipe_duration_ms != val:
            self._wipe_duration_ms = val
            save_settings(
                self._theme_mode,
                self._dark_hour_start,
                self._dark_hour_end,
                replace_win_key=self._win_key_hook,
                hotkeys=self._hotkeys,
                custom_alt_tab=self._custom_alt_tab,
                wipe_duration_ms=self._wipe_duration_ms,
            )
            self.wipeDurationMsChanged.emit()

    @Property(bool, notify=sfxEnabledChanged)
    def sfxEnabled(self) -> bool:
        return self._sfx_enabled

    @Slot(bool)
    def setSfxEnabled(self, enabled: bool) -> None:
        val = bool(enabled)
        if self._sfx_enabled != val:
            self._sfx_enabled = val
            save_settings(
                self._theme_mode,
                self._dark_hour_start,
                self._dark_hour_end,
                replace_win_key=self._win_key_hook,
                hotkeys=self._hotkeys,
                custom_alt_tab=self._custom_alt_tab,
                wipe_duration_ms=self._wipe_duration_ms,
                sfx_enabled=self._sfx_enabled,
            )
            self.sfxEnabledChanged.emit()

    @Property(bool, notify=hideTaskbarChanged)
    def hideTaskbarEnabled(self) -> bool:
        return self._hide_taskbar

    @Slot(bool)
    def setHideTaskbarEnabled(self, enabled: bool) -> None:
        val = bool(enabled)
        if self._hide_taskbar != val:
            self._hide_taskbar = val
            save_settings(
                self._theme_mode,
                self._dark_hour_start,
                self._dark_hour_end,
                replace_win_key=self._win_key_hook,
                hotkeys=self._hotkeys,
                custom_alt_tab=self._custom_alt_tab,
                wipe_duration_ms=self._wipe_duration_ms,
                sfx_enabled=self._sfx_enabled,
                hide_taskbar=self._hide_taskbar,
            )
            self.hideTaskbarChanged.emit()

    @Property(bool, notify=altTabOpenChanged)
    def altTabOpen(self) -> bool:
        return self._alt_tab_open

    @Property(int, notify=altTabIndexChanged)
    def altTabIndex(self) -> int:
        return self._alt_tab_index

    @Slot(int)
    def setAltTabIndex(self, idx: int) -> None:
        if self._alt_tab_index != idx:
            self._alt_tab_index = idx
            self.altTabIndexChanged.emit()

    @Property(bool, notify=altTabFromBottomChanged)
    def altTabFromBottom(self) -> bool:
        return self._alt_tab_from_bottom

    @Slot(int, int)
    def stepAltTab(self, delta: int, count: int) -> None:
        if count <= 0:
            return
        if not self._alt_tab_open:
            if self._alt_tab_from_bottom:
                self._alt_tab_from_bottom = False
                self.altTabFromBottomChanged.emit()
            self._alt_tab_open = True
            self._alt_tab_index = (1 if delta > 0 else count - 1) % count
            self.altTabOpenChanged.emit()
            self.altTabIndexChanged.emit()
        else:
            self._alt_tab_index = (self._alt_tab_index + delta + count) % count
            self.altTabIndexChanged.emit()

    @Slot()
    def openAltTabFromBottom(self) -> None:
        if not self._alt_tab_from_bottom:
            self._alt_tab_from_bottom = True
            self.altTabFromBottomChanged.emit()
        if not self._alt_tab_open:
            self._alt_tab_index = 0
            self._alt_tab_open = True
            self.altTabIndexChanged.emit()
            self.altTabOpenChanged.emit()

    @Slot()
    def closeAltTab(self) -> None:
        if self._alt_tab_open:
            self._alt_tab_open = False
            self.altTabOpenChanged.emit()

    @Property("QVariantMap", notify=hotkeysChanged)
    def hotkeys(self) -> dict[str, str]:
        return dict(self._hotkeys)

    @Slot(str, str, result=bool)
    def setHotkey(self, action: str, combo: str) -> bool:
        if action not in DEFAULT_HOTKEYS:
            return False
        clean = combo.strip()
        if not parse_hotkey(clean):
            return False
        if self._hotkeys.get(action) != clean:
            self._hotkeys[action] = clean
            save_settings(
                self._theme_mode,
                self._dark_hour_start,
                self._dark_hour_end,
                replace_win_key=self._win_key_hook,
                hotkeys=self._hotkeys,
            )
            self.hotkeysChanged.emit()
        return True

    @Slot()
    def resetHotkeys(self) -> None:
        self._hotkeys = dict(DEFAULT_HOTKEYS)
        save_settings(
            self._theme_mode,
            self._dark_hour_start,
            self._dark_hour_end,
            replace_win_key=self._win_key_hook,
            hotkeys=self._hotkeys,
        )
        self.hotkeysChanged.emit()

    # ── Convenience Slots ──
    @Slot()
    def toggleSearchApp(self) -> None:
        if not self._search_app_open:
            self.openSearchWithQuery("")
        else:
            self.searchAppOpen = False

    @Slot()
    def openSearchApp(self) -> None:
        self.openSearchWithQuery("")

    @Slot()
    def closeSearchApp(self) -> None:
        self.searchAppOpen = False

    @Slot()
    def toggleCalendar(self) -> None:
        if not self._calendar_open:
            self._return_to_dialogue = False
        self.calendarOpen = not self._calendar_open

    @Slot()
    def openCalendar(self) -> None:
        self._return_to_dialogue = False
        self.calendarOpen = True

    @Slot()
    def closeCalendar(self) -> None:
        self.calendarOpen = False

    @Property(bool, notify=networkPanelOpenChanged)
    def networkPanelOpen(self) -> bool:
        return self._network_panel_open

    @networkPanelOpen.setter
    def networkPanelOpen(self, value: bool) -> None:
        val = bool(value)
        if val:
            if self._dialogue_sub_mode != "network":
                self._close_all_modals(except_name="network")
        if self._network_panel_open != val:
            self._network_panel_open = val
            self.networkPanelOpenChanged.emit()

    @Slot()
    def closeNetworkPanel(self) -> None:
        self.networkPanelOpen = False

    @Property(bool, notify=mailOverlayOpenChanged)
    def mailOverlayOpen(self) -> bool:
        return self._mail_overlay_open

    @mailOverlayOpen.setter
    def mailOverlayOpen(self, value: bool) -> None:
        val = bool(value)
        if val:
            self._close_all_modals(except_name="mail")
        if self._mail_overlay_open != val:
            self._mail_overlay_open = val
            self.mailOverlayOpenChanged.emit()

    @Slot()
    def openMailOverlay(self) -> None:
        self._return_to_dialogue = False
        self.mailOverlayOpen = True

    @Slot()
    def openMailFromDialogue(self) -> None:
        self._return_to_dialogue = True
        self._set_dialogue_sub_mode("")
        self.mailOverlayOpen = True

    @Slot()
    def closeMailOverlay(self) -> None:
        self.mailOverlayOpen = False

    @Slot()
    def toggleMailOverlay(self) -> None:
        if not self._mail_overlay_open:
            self._return_to_dialogue = False
        self.mailOverlayOpen = not self._mail_overlay_open

    @Property(bool, notify=fuukaCalloutsChanged)
    def fuukaCalloutsEnabled(self) -> bool:
        return self._fuuka_callouts

    @Slot(bool)
    def setFuukaCalloutsEnabled(self, enabled: bool) -> None:
        val = bool(enabled)
        if self._fuuka_callouts != val:
            self._fuuka_callouts = val
            save_settings(
                self._theme_mode,
                self._dark_hour_start,
                self._dark_hour_end,
                fuuka_callouts=self._fuuka_callouts,
            )
            self.fuukaCalloutsChanged.emit()

    @Property(str, notify=calloutTriggered)
    def calloutTitle(self) -> str:
        return self._callout_title

    @Property(str, notify=calloutTriggered)
    def calloutMessage(self) -> str:
        return self._callout_message

    @Property(str, notify=calloutTriggered)
    def calloutLevel(self) -> str:
        return self._callout_level

    @Slot(str, str, str)
    def triggerFuukaCallout(self, title: str, message: str, level: str = "normal") -> None:
        if not self._fuuka_callouts and level != "critical":
            return
        self._callout_title = title
        self._callout_message = message
        self._callout_level = level
        self.calloutTriggered.emit()

    @Property(bool, notify=taskManagerOpenChanged)
    def taskManagerOpen(self) -> bool:
        return self._task_manager_open

    @taskManagerOpen.setter
    def taskManagerOpen(self, value: bool) -> None:
        val = bool(value)
        if val:
            self._close_all_modals(except_name="taskmanager")
        if self._task_manager_open != val:
            self._task_manager_open = val
            self.taskManagerOpenChanged.emit()

    @Slot()
    def openTaskManager(self) -> None:
        self._return_to_dialogue = False
        self.taskManagerOpen = True

    @Slot()
    def openTaskManagerFromDialogue(self) -> None:
        self._return_to_dialogue = True
        self._set_dialogue_sub_mode("")
        self.taskManagerOpen = True

    @Slot()
    def closeTaskManager(self) -> None:
        self.taskManagerOpen = False

    @Slot()
    def toggleTaskManager(self) -> None:
        if not self._task_manager_open:
            self._return_to_dialogue = False
        self.taskManagerOpen = not self._task_manager_open

    @Property(bool, notify=clipboardOpenChanged)
    def clipboardOpen(self) -> bool:
        return self._clipboard_open

    @clipboardOpen.setter
    def clipboardOpen(self, value: bool) -> None:
        val = bool(value)
        if val:
            self._close_all_modals(except_name="clipboard")
        if self._clipboard_open != val:
            self._clipboard_open = val
            self.clipboardOpenChanged.emit()

    @Slot()
    def closeClipboard(self) -> None:
        self.clipboardOpen = False

    @Slot()
    def toggleClipboard(self) -> None:
        if not self._clipboard_open:
            self._return_to_dialogue = False
        self.clipboardOpen = not self._clipboard_open

    @Property(bool, notify=snipOpenChanged)
    def snipOpen(self) -> bool:
        return self._snip_open

    @snipOpen.setter
    def snipOpen(self, value: bool) -> None:
        val = bool(value)
        if val:
            self._close_all_modals(except_name="snip")
        if self._snip_open != val:
            self._snip_open = val
            self.snipOpenChanged.emit()

    @Slot()
    def openSnip(self) -> None:
        self._return_to_dialogue = False
        self.snipOpen = True

    @Slot()
    def closeSnip(self) -> None:
        self.snipOpen = False

    @Slot()
    def toggleDialogueHub(self) -> None:
        # If another shell modal (Search/Audio/Network/Mail/Calendar) is open when pressing Alt+Q, close everything cleanly!
        if self._search_app_open or self._audio_display_open or self._network_panel_open or self._mail_overlay_open or self._calendar_open or self._monthly_calendar_open:
            self._return_to_dialogue = False
            self._set_dialogue_sub_mode("")
            self._close_all_modals()
            return
        self.dialogueHubOpen = not self._dialogue_hub_open

    @Slot()
    def openDialogueHub(self) -> None:
        self._return_to_dialogue = False
        self._set_dialogue_sub_mode("")
        self.dialogueHubOpen = True

    @Slot()
    def closeDialogueHub(self) -> None:
        self._return_to_dialogue = False
        self._set_dialogue_sub_mode("")
        self.dialogueHubOpen = False

    @Slot()
    def toggleAudioDisplay(self) -> None:
        if not self._audio_display_open:
            self._return_to_dialogue = False
        self.audioDisplayOpen = not self._audio_display_open

    @Slot()
    def openAudioDisplay(self) -> None:
        self._return_to_dialogue = False
        self.audioDisplayOpen = True

    @Slot()
    def closeAudioDisplay(self) -> None:
        self.audioDisplayOpen = False

    @Slot()
    def toggleDarkHour(self) -> None:
        self.setThemeMode("pink" if self._dark_hour_mode else "darkhour")

    @Slot()
    def requestQuit(self) -> None:
        self.quitRequested.emit()

    @Slot(str)
    def handleCommand(self, command: str) -> None:
        parts = command.strip().lower().split()
        if not parts:
            return
        verb = parts[0]
        target = parts[1] if len(parts) > 1 else "dialogue"

        if verb == "quit":
            self.requestQuit()
            return
        if verb == "theme":
            self.setThemeMode(target)
            return
        if verb == "darkhour":
            if target in ("on", "true", "1"):
                self.setThemeMode("darkhour")
            elif target in ("off", "false", "0"):
                self.setThemeMode("pink")
            elif target == "auto":
                self.setThemeMode("auto")
            else:
                self.toggleDarkHour()
            return
        if verb == "osd":
            val = int(parts[2]) if len(parts) > 2 and parts[2].isdigit() else 75
            if target == "brightness":
                self.osdPreviewRequested.emit("brightness", val, False)
            elif target == "mute":
                self.osdPreviewRequested.emit("volume", val, True)
            else:
                self.osdPreviewRequested.emit("volume", val, False)
            return

        if target in ("searchapp", "launcher", "apps", "search"):
            if verb == "toggle":
                self.toggleSearchApp()
            elif verb == "open":
                self.openSearchApp()
            elif verb == "close":
                self.closeSearchApp()
        elif target in ("calendar", "cal"):
            if verb == "toggle":
                self.toggleCalendar()
            elif verb == "open":
                self.openCalendar()
            elif verb == "close":
                self.closeCalendar()
        elif target in ("dialogue", "hub", "start", "kotone"):
            if verb == "toggle":
                self.toggleDialogueHub()
            elif verb == "open":
                self.openDialogueHub()
            elif verb == "close":
                self.closeDialogueHub()
        elif target in ("audio", "display", "sound", "config"):
            if verb == "toggle":
                self.toggleAudioDisplay()
            elif verb == "open":
                self.openAudioDisplay()
            elif verb == "close":
                self.closeAudioDisplay()
        elif target in ("clock", "time", "hud"):
            if verb == "toggle":
                self.toggleClockPeek()
            elif verb == "open":
                self.clockPeekOpen = True
            elif verb == "close":
                self.closeClockPeek()
        elif target in ("media", "music", "walkman", "mp3", "player"):
            if verb == "toggle":
                self.toggleMediaPeek()
            elif verb == "open":
                self.mediaPeekOpen = True
            elif verb == "close":
                self.closeMediaPeek()

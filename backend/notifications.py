"""
Event-driven Windows 11 Notification Center backend via native WinRT UserNotificationListener.
Powers the P3R FeMC top-right pulsing MAIL badge and TODAY'S New Message inbox.
Zero idle CPU: listens to WinRT notification_changed events off the UI thread.
"""
from __future__ import annotations

import asyncio
import logging
import threading
from datetime import datetime
from PySide6.QtCore import Property, QObject, QTimer, Signal, Slot

log = logging.getLogger("kotone_shell.notifications")


class NotificationsBackend(QObject):
    notificationsChanged = Signal()
    newNotificationArrived = Signal()

    def __init__(self) -> None:
        super().__init__()
        self._items: list[dict] = []
        self._unread_count: int = 0
        self._last_max_id: int = 0
        self._listener = None
        self._ready = False
        self._refresh_lock = threading.Lock()
        self._busy = False

        # Debounce bursty WinRT events (e.g. 5 toasts arriving together)
        self._debounce = QTimer(self)
        self._debounce.setSingleShot(True)
        self._debounce.setInterval(220)
        self._debounce.timeout.connect(self.refresh)

        # Start listener & initial fetch off the UI thread
        threading.Thread(target=self._init_listener, daemon=True).start()

    @Property(int, notify=notificationsChanged)
    def unreadCount(self) -> int:
        return self._unread_count

    @Property("QVariantList", notify=notificationsChanged)
    def notifications(self) -> list[dict]:
        return self._items

    def _init_listener(self) -> None:
        try:
            from winrt.windows.ui.notifications.management import (
                UserNotificationListener,
                UserNotificationListenerAccessStatus,
            )

            async def _setup():
                listener = UserNotificationListener.current
                status = await listener.request_access_async()
                return listener, status == UserNotificationListenerAccessStatus.ALLOWED

            listener, allowed = asyncio.run(_setup())
            if not allowed:
                log.warning("WinRT UserNotificationListener access denied")
                return

            self._listener = listener
            self._ready = True

            # Subscribe to live Action Center changes (0.0% idle CPU)
            def _on_changed(_sender, _args):
                # Trigger debounced refresh on Qt main thread
                QTimer.singleShot(0, self._debounce.start)

            try:
                self._listener.add_notification_changed(_on_changed)
            except Exception as e:
                log.debug("Notification changed hook fallback: %s", e)

            self._fetch_sync(initial=True)
            log.info("NotificationsBackend attached (WinRT UserNotificationListener, %d unread)", self._unread_count)
        except Exception as exc:
            log.warning("NotificationsBackend unavailable: %s", exc)

    @Slot()
    def refresh(self) -> None:
        if not self._ready or self._busy:
            return
        threading.Thread(target=self._fetch_sync, args=(False,), daemon=True).start()

    def _fetch_sync(self, initial: bool = False) -> None:
        with self._refresh_lock:
            if self._busy or not self._listener:
                return
            self._busy = True
        try:
            from winrt.windows.ui.notifications import KnownNotificationBindings, NotificationKinds

            async def _read():
                return await self._listener.get_notifications_async(NotificationKinds.TOAST)

            raw_list = list(asyncio.run(_read()))
            parsed: list[dict] = []
            max_id = 0

            for n in raw_list:
                nid = int(n.id)
                if nid > max_id:
                    max_id = nid

                app_name = "Windows"
                try:
                    if n.app_info and n.app_info.display_info:
                        dn = (n.app_info.display_info.display_name or "").strip()
                        if dn:
                            app_name = dn
                except Exception:
                    pass

                texts: list[str] = []
                try:
                    binding = n.notification.visual.get_binding(KnownNotificationBindings.toast_generic)
                    if binding:
                        for el in binding.get_text_elements():
                            t = (el.text or "").strip()
                            if t:
                                texts.append(t)
                except Exception:
                    pass

                title = texts[0] if texts else app_name
                body = " · ".join(texts[1:]) if len(texts) > 1 else ""
                if not body and title == app_name:
                    body = "New notification"

                time_str = ""
                try:
                    ct = n.creation_time
                    if isinstance(ct, datetime):
                        time_str = ct.astimezone().strftime("%H:%M")
                except Exception:
                    pass

                parsed.append({
                    "id": nid,
                    "appName": app_name,
                    "initial": app_name[0].upper() if app_name else "!",
                    "title": title,
                    "body": body,
                    "timeStr": time_str,
                })

            # Newest first (highest Windows notification ID first)
            parsed.sort(key=lambda x: x["id"], reverse=True)

            is_new = (not initial) and (max_id > self._last_max_id) and (len(parsed) > 0)
            if max_id > self._last_max_id:
                self._last_max_id = max_id

            self._items = parsed[:40]
            self._unread_count = len(parsed)
            self.notificationsChanged.emit()
            if is_new:
                self.newNotificationArrived.emit()
        except Exception as exc:
            log.debug("Notification fetch error: %s", exc)
        finally:
            self._busy = False

    @Slot(int)
    def dismiss(self, notif_id: int) -> None:
        if not self._listener:
            return

        def _worker():
            try:
                self._listener.remove_notification(int(notif_id))
            except Exception as exc:
                log.debug("Dismiss notification %s failed: %s", notif_id, exc)
            self._fetch_sync(initial=False)

        threading.Thread(target=_worker, daemon=True).start()

    @Slot()
    def clearAll(self) -> None:
        if not self._listener:
            return

        def _worker():
            try:
                self._listener.clear_notifications()
            except Exception as exc:
                log.debug("Clear notifications failed: %s", exc)
            self._fetch_sync(initial=False)

        threading.Thread(target=_worker, daemon=True).start()

"""
Zero-bloatware memory & GC helper for P3R Kotone Shell.
Properly 64-bit typed Win32 working-set trimming + QML/Python garbage collection
after heavy modal windows unload.
"""
from __future__ import annotations

import ctypes
from ctypes import wintypes
import gc
import logging
from PySide6.QtCore import QObject, Slot

log = logging.getLogger("kotone_shell.mem")

kernel32 = ctypes.windll.kernel32
kernel32.GetCurrentProcess.restype = wintypes.HANDLE

psapi = ctypes.windll.psapi
psapi.EmptyWorkingSet.argtypes = [wintypes.HANDLE]
psapi.EmptyWorkingSet.restype = wintypes.BOOL


class MemoryHelper(QObject):
    def __init__(self, engine, icon_provider=None) -> None:
        super().__init__()
        self._engine = engine
        self._icon_provider = icon_provider

    @Slot()
    def reclaimIdleMemory(self) -> None:
        """Run QML GC + Python GC + trim unused Windows working set pages (64-bit safe)."""
        try:
            if self._icon_provider is not None and hasattr(self._icon_provider, "trim_cache"):
                self._icon_provider.trim_cache(max_items=48)
        except Exception:
            pass
        try:
            if self._engine is not None:
                self._engine.trimComponentCache()
                self._engine.collectGarbage()
        except Exception:
            pass
        gc.collect()
        try:
            handle = kernel32.GetCurrentProcess()
            ok = bool(psapi.EmptyWorkingSet(handle))
            log.info("Idle memory trimmed (EmptyWorkingSet=%s)", ok)
        except Exception as e:
            log.warning("EmptyWorkingSet failed: %s", e)

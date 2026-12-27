"""
Lightweight persistent local notes & pinned tasks for the FeMC Monthly Calendar.
Stored in C:/P3R linux port/calendar_notes.json (0% background CPU/RAM).
"""
from __future__ import annotations

import json
from datetime import date
from pathlib import Path
from PySide6.QtCore import Property, QObject, Signal, Slot

NOTES_PATH = Path(__file__).resolve().parent.parent / "calendar_notes.json"


class CalendarNotesBackend(QObject):
    notesChanged = Signal()

    def __init__(self) -> None:
        super().__init__()
        self._notes: dict[str, list[str]] = {}
        self._load()

    def _load(self) -> None:
        try:
            if NOTES_PATH.exists():
                raw = json.loads(NOTES_PATH.read_text(encoding="utf-8"))
                if isinstance(raw, dict):
                    clean: dict[str, list[str]] = {}
                    for k, v in raw.items():
                        if isinstance(k, str) and isinstance(v, list):
                            items = [str(x).strip() for x in v if str(x).strip()]
                            if items:
                                clean[k] = items
                    self._notes = clean
        except Exception:
            self._notes = {}

    def _save(self) -> None:
        try:
            NOTES_PATH.write_text(
                json.dumps(self._notes, indent=2, ensure_ascii=False) + "\n",
                encoding="utf-8",
            )
        except Exception:
            pass

    @Property("QVariantMap", notify=notesChanged)
    def allNotes(self) -> dict[str, list[str]]:
        return dict(self._notes)

    @Property("QVariantList", notify=notesChanged)
    def upcomingPlans(self) -> list[dict]:
        """Return up to 4 upcoming (or today's) plans sorted chronologically for the top-right TASKS cards."""
        today_iso = date.today().isoformat()
        out: list[dict] = []
        for date_key in sorted(self._notes.keys()):
            if date_key < today_iso:
                continue
            parts = date_key.split("-")
            short_date = f"{int(parts[1])}/{int(parts[2])}" if len(parts) == 3 else date_key
            for idx, text in enumerate(self._notes[date_key]):
                out.append(
                    {
                        "dateKey": date_key,
                        "shortDate": short_date,
                        "text": text,
                        "index": idx,
                    }
                )
                if len(out) >= 4:
                    return out
        return out

    @Slot(str, result="QVariantList")
    def notesForDate(self, date_key: str) -> list[str]:
        return list(self._notes.get(date_key, []))

    @Slot(str, result=bool)
    def hasNotes(self, date_key: str) -> bool:
        return bool(self._notes.get(date_key))

    @Slot(str, str)
    def addNote(self, date_key: str, text: str) -> None:
        clean = text.strip()
        if not date_key or not clean:
            return
        lst = list(self._notes.get(date_key, []))
        lst.append(clean)
        self._notes[date_key] = lst
        self._save()
        self.notesChanged.emit()

    @Slot(str, int)
    def removeNote(self, date_key: str, index: int) -> None:
        lst = list(self._notes.get(date_key, []))
        if 0 <= index < len(lst):
            lst.pop(index)
            if lst:
                self._notes[date_key] = lst
            else:
                self._notes.pop(date_key, None)
            self._save()
            self.notesChanged.emit()

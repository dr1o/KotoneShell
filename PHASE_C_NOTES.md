# KotoneShell v2 — Phase C Notes (Fuuka AI Navigator & Interactive Social Link)

> **Status:** Idea & Spec Notes (saved for after Phase B UI overhaul finishes).

---

## 1. Interactive Persona 3 Social Link Dialogue Loop (`Alt+Q` / Hourly Report / Alerts)
- **Zero awkward chat-window typing:** Kotone replies via **2–3 RPG dialogue choices** right inside the P3R dialogue choice box (100% keyboard-only: `Up`/`Down` + `Enter`, with optional free-text override).
- **Structured JSON output from local Qwen 3.5 4B (`~0.8s` on RTX 4050):**
  ```json
  {
    "fuuka_line": "K-Kotone, you have a Kulon assignment due in 4 hours... did you start it yet?",
    "fuuka_mood": "worried",
    "kotone_choices": [
      { "text": "Opening it right now, promise!", "action": "open_kulon" },
      { "text": "Can you scan my screen and help?", "action": "oracle_scan" },
      { "text": "Stay on comms with me a bit longer?", "action": "reply_banter" }
    ]
  }
  ```
- **Action + Banter Mix:** Choices can trigger real OS actions (`open_kulon`, `oracle_scan`, `snooze_1h`, `open_mail`, `cool_fan_tip`) OR continue a short 1–2 turn Social Link banter exchange.
- **Dynamic Portrait Expression + Voice Clip:** `fuuka_mood` (`happy`, `worried`, `flustered`, `serious`, `urgent`, `sleepy`) switches Fuuka's bustup expression and plays a matching P3R voice clip.

## 2. Fuuka Bond / Vibe Toggle (`CONFIG`)
- **SEES Navigator (Default):** Warm, helpful, tactical comms.
- **Social Link Rank 10 (Wholesome / Flustered Fuuka):** Extra fond, protective, and easily flustered around Kotone (paired with her sweetest/shyest P3R voice clips). Editable system prompt so the user can fine-tune her tone anytime.

## 3. Automated P3R Fuuka Voice Line Pipeline (No Manual Grinding!)
- Batch-transcribe extracted P3R Fuuka `.wav` clips in ~25 seconds on the RTX 4050 using `faster-whisper` (CUDA).
- Auto-tag & sort clips into mood buckets (`greeting`, `urgent_alert`, `overheat_danger`, `battery_low`, `mail_arrived`, `schedule_reminder`, `happy_done`, `flustered`, `late_night`, `oracle_scan`) from transcripts + P3R cue names.
- User only auditions the top 2–3 picks per bucket (~20 clips total instead of 500+).

## 4. Core Phase C Architecture (from `kotoneshell_v2_plan.md`)
- Single on-demand local multimodal VLM (**Qwen 3.5 4B / Qwen VL 4B `Q4_K_M`**, ~2.8 GB) via `llama-server.exe` (auto-unloads to `0 MB` VRAM after 90s idle & pauses during fullscreen games) + optional DeepSeek API fallback.
- **Oracle Scan** built into `Alt+S` / `Win+Shift+S` snipping (Decode Error, OCR, Translate JP/ID/EN, Summarize Slide/Chart).
- **Private Hourly Triage & Assignment Scheduler** across 4 read-only offline-cached sources: WinRT Notifications (WhatsApp Desktop + Teams), Campus SSO Kulon (Moodle `.ics`), 3 Gmail accounts (read-only IMAP/OAuth), and local manual assignments.

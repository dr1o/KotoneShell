#!/usr/bin/env python3
"""
Automated Fuuka Voice Clip Sorter for KotoneShell (Phase C / Milestone C3).

Usage:
    python tools/sort_fuuka_voices.py <input_wav_folder> [--out assets/sfx/fuuka_voice] [--top 3]

Pipeline:
  1. Scans .wav files recursively and filters to durations between 0.6s and 6.5s.
  2. Transcribes clips using faster_whisper (WhisperModel("small", cuda/float16 -> cpu/int8 fallback)).
  3. Classifies each transcript into one of 10 mood/event buckets via local LLM
     (http://127.0.0.1:11435/v1/chat/completions), automatically falling back to keyword heuristics.
  4. Copies the top N clips per bucket into <out>/<bucket>/ and writes <out>/catalog.json.
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import sys
import urllib.error
import urllib.request
import wave
from pathlib import Path
from typing import Any

BUCKETS: tuple[str, ...] = (
    "greeting",
    "urgent_alert",
    "overheat_danger",
    "battery_low",
    "mail_arrived",
    "schedule_reminder",
    "happy_done",
    "flustered",
    "late_night",
    "oracle_scan",
)

BUCKET_DESCRIPTIONS: dict[str, str] = {
    "greeting": "Warm greetings, hello, good morning, welcome back, ready to help.",
    "urgent_alert": "Urgent warnings, watch out, be careful, emergency, danger, trouble ahead.",
    "overheat_danger": "Heat, fire, burning, overheating, too hot, cooling down, thermal danger.",
    "battery_low": "Low energy, tired, running out of power, need to recharge, almost drained.",
    "mail_arrived": "New message, mail, letter, incoming transmission, someone reached out.",
    "schedule_reminder": "Reminder, don't forget, time to go, schedule, plan, check your calendar.",
    "happy_done": "Success, great job, all done, mission complete, relief, happy celebration.",
    "flustered": "Shy, embarrassed, stammering, blushing, flustered reaction, oh my, wait.",
    "late_night": "Late night, sleepy, dark hour, midnight, get some rest, staying up late.",
    "oracle_scan": "Analyzing, scanning, detecting, reading signals, enemy/target analysis, Oracle.",
}

KEYWORD_RULES: dict[str, tuple[str, ...]] = {
    "greeting": ("hello", "hi ", "good morning", "welcome", "ready", "here to help", "nice to see", "hey ", "greetings"),
    "urgent_alert": ("careful", "watch out", "danger", "warning", "emergency", "hurry", "alert", "trouble", "look out", "incoming"),
    "overheat_danger": ("hot", "heat", "fire", "burn", "flame", "overheat", "temperature", "melt", "blaze"),
    "battery_low": ("energy", "power", "battery", "low", "drained", "exhausted", "weak", "recharge", "running out", "fatigue"),
    "mail_arrived": ("message", "mail", "letter", "call", "signal", "transmission", "contact", "news", "received"),
    "schedule_reminder": ("remember", "forget", "time to", "schedule", "plan", "meeting", "tomorrow", "today", "prepare", "check"),
    "happy_done": ("great job", "did it", "awesome", "wonderful", "done", "finished", "success", "victory", "amazing", "yay", "glad", "thank"),
    "flustered": ("um", "uh", "w-wait", "s-sorry", "oh!", "eh?", "embarrass", "blush", "really?", "me?", "wh-what", "oh my"),
    "late_night": ("night", "sleep", "rest", "tired", "late", "midnight", "dark hour", "bed", "dream"),
    "oracle_scan": ("analyz", "scan", "detect", "weakness", "reading", "sensor", "found", "oracle", "info", "data", "status", "sensing"),
}

MIN_DURATION_S = 0.6
MAX_DURATION_S = 6.5
LOCAL_LLM_URL = "http://127.0.0.1:11435/v1/chat/completions"


def get_wav_duration(path: Path) -> float | None:
    try:
        with wave.open(str(path), "rb") as wf:
            frames = wf.getnframes()
            rate = wf.getframerate()
            if rate <= 0:
                return None
            return frames / float(rate)
    except Exception:
        return None


def scan_wav_files(input_dir: Path, cue_range: tuple[int, int] | None = None) -> list[tuple[Path, float]]:
    candidates: list[tuple[Path, float]] = []
    for p in sorted(input_dir.rglob("*.wav")):
        if cue_range is not None:
            m = re.search(r"(\d+)$", p.stem)
            if not m:
                continue
            num = int(m.group(1))
            if not (cue_range[0] <= num <= cue_range[1]):
                continue
        dur = get_wav_duration(p)
        if dur is not None and MIN_DURATION_S <= dur <= MAX_DURATION_S:
            candidates.append((p, dur))
    return candidates


def load_whisper_model(model_name: str = "base.en"):
    import os
    cuda_bin = Path(os.environ.get("LOCALAPPDATA", "")) / "KotoneAI" / "bin"
    if cuda_bin.is_dir() and hasattr(os, "add_dll_directory"):
        os.add_dll_directory(str(cuda_bin))
    try:
        from faster_whisper import WhisperModel
    except ImportError as exc:
        raise RuntimeError(
            "faster-whisper is required. Install it with: pip install faster-whisper"
        ) from exc

    try:
        print(f"[sort_fuuka_voices] Loading faster_whisper '{model_name}' on CUDA (float16)...", flush=True)
        return WhisperModel(model_name, device="cuda", compute_type="float16")
    except Exception as cuda_err:
        print(f"[sort_fuuka_voices] CUDA unavailable ({cuda_err}); falling back to CPU (int8)...", flush=True)
        return WhisperModel(model_name, device="cpu", compute_type="int8")


def load_wav_16k_mono(path: Path):
    import numpy as np
    with wave.open(str(path), "rb") as wf:
        ch = wf.getnchannels()
        sw = wf.getsampwidth()
        sr = wf.getframerate()
        raw = wf.readframes(wf.getnframes())
    if sw == 2:
        arr = np.frombuffer(raw, dtype=np.int16).astype(np.float32) / 32768.0
    elif sw == 4:
        arr = np.frombuffer(raw, dtype=np.int32).astype(np.float32) / 2147483648.0
    elif sw == 1:
        arr = (np.frombuffer(raw, dtype=np.uint8).astype(np.float32) - 128.0) / 128.0
    else:
        raise ValueError(f"Unsupported sample width {sw}")
    if ch > 1:
        arr = arr.reshape(-1, ch).mean(axis=1)
    if sr != 16000 and len(arr) > 1:
        target_len = max(1, int(round(len(arr) * 16000.0 / sr)))
        x_old = np.linspace(0.0, 1.0, len(arr), endpoint=False)
        x_new = np.linspace(0.0, 1.0, target_len, endpoint=False)
        arr = np.interp(x_new, x_old, arr).astype(np.float32)
    return arr


def transcribe_clip(model: Any, path: Path) -> str:
    audio = load_wav_16k_mono(path)
    segments, _ = model.transcribe(audio, beam_size=3, vad_filter=True, language="en")
    text = " ".join(seg.text.strip() for seg in segments if seg.text and seg.text.strip())
    return re.sub(r"\s+", " ", text).strip()


def check_local_llm_available() -> bool:
    req = urllib.request.Request("http://127.0.0.1:11435/health", method="GET")
    try:
        with urllib.request.urlopen(req, timeout=1.5) as resp:
            return resp.status == 200
    except Exception:
        return False


def classify_with_llm(transcript: str) -> tuple[str | None, float]:
    bucket_list = "\n".join(f"- {b}: {BUCKET_DESCRIPTIONS[b]}" for b in BUCKETS)
    payload = {
        "model": "Qwen3.5-4B",
        "temperature": 0.1,
        "max_tokens": 96,
        "stream": False,
        "chat_template_kwargs": {"enable_thinking": False},
        "messages": [
            {
                "role": "system",
                "content": (
                    "You classify short voice-line transcripts for Fuuka Yamagishi into one of 10 buckets or 'none'.\n"
                    f"Buckets:\n{bucket_list}\n\n"
                    'Respond ONLY with JSON: {"bucket": "<bucket_name_or_none>", "score": 0.0_to_1.0}'
                ),
            },
            {
                "role": "user",
                "content": f'Transcript: "{transcript}"',
            },
        ],
    }

    req = urllib.request.Request(
        LOCAL_LLM_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=20.0) as resp:
        data = json.loads(resp.read().decode("utf-8"))

    content = data.get("choices", [{}])[0].get("message", {}).get("content", "")
    content = re.sub(r"<think>[\s\S]*?</think>", "", content).strip()
    start = content.find("{")
    end = content.rfind("}")
    if start == -1 or end <= start:
        return None, 0.0

    obj = json.loads(content[start : end + 1])
    bucket = str(obj.get("bucket", "")).strip().lower()
    score = float(obj.get("score", 0.5))
    if bucket not in BUCKETS:
        return None, 0.0
    return bucket, max(0.0, min(1.0, score))


def classify_with_keywords(transcript: str) -> tuple[str | None, float]:
    low = f" {transcript.lower()} "
    best_bucket: str | None = None
    best_hits = 0
    for bucket, keywords in KEYWORD_RULES.items():
        hits = sum(1 for kw in keywords if kw in low)
        if hits > best_hits:
            best_hits = hits
            best_bucket = bucket
    if best_bucket is None:
        return None, 0.0
    score = min(1.0, 0.45 + 0.18 * best_hits)
    return best_bucket, score


def duration_bonus(duration_s: float) -> float:
    # Prefer crisp 1.5s - 3.8s lines over very short or very long ones
    ideal = 2.6
    dist = abs(duration_s - ideal)
    return max(0.0, 0.15 * (1.0 - min(dist / 3.5, 1.0)))


def classify_batch_with_llm(items: list[dict[str, Any]]) -> dict[int, tuple[str, float]]:
    bucket_list = "\n".join(f"- {b}: {BUCKET_DESCRIPTIONS[b]}" for b in BUCKETS)
    lines = "\n".join(f'{i}: "{it["transcript"]}"' for i, it in enumerate(items))
    payload = {
        "model": "Qwen3.5-4B",
        "temperature": 0.1,
        "max_tokens": 1024,
        "stream": False,
        "chat_template_kwargs": {"enable_thinking": False},
        "messages": [
            {
                "role": "system",
                "content": (
                    "You classify short English voice lines from Fuuka Yamagishi (Persona 3 Reload) into one of 10 desktop-assistant mood buckets, or skip if not a good fit.\n"
                    f"Buckets:\n{bucket_list}\n\n"
                    "Only include lines that genuinely fit a bucket well (score >= 0.65). "
                    'Respond ONLY with a JSON array: [{"id": 0, "bucket": "<bucket>", "score": 0.85}, ...]'
                ),
            },
            {
                "role": "user",
                "content": f"Lines:\n{lines}",
            },
        ],
    }

    req = urllib.request.Request(
        LOCAL_LLM_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=60.0) as resp:
        data = json.loads(resp.read().decode("utf-8"))

    content = data.get("choices", [{}])[0].get("message", {}).get("content", "")
    content = re.sub(r"<think>[\s\S]*?</think>", "", content).strip()
    start = content.find("[")
    end = content.rfind("]")
    if start == -1 or end <= start:
        return {}
    arr = json.loads(content[start : end + 1])
    out: dict[int, tuple[str, float]] = {}
    for row in arr:
        try:
            idx = int(row.get("id", -1))
            bucket = str(row.get("bucket", "")).strip().lower()
            score = float(row.get("score", 0.7))
            if 0 <= idx < len(items) and bucket in BUCKETS:
                out[idx] = (bucket, max(0.0, min(1.0, score)))
        except Exception:
            continue
    return out


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Transcribe and sort Fuuka voice WAV clips into KotoneShell mood buckets."
    )
    parser.add_argument("input_wav_folder", type=Path, help="Folder containing source .wav voice files")
    parser.add_argument(
        "--out",
        type=Path,
        default=Path("assets/sfx/fuuka_voice"),
        help="Output root folder (default: assets/sfx/fuuka_voice)",
    )
    parser.add_argument(
        "--top",
        type=int,
        default=3,
        help="Maximum number of top clips to copy per bucket (default: 3)",
    )
    parser.add_argument(
        "--range",
        type=str,
        default="",
        help="Optional numeric cue ID range, e.g. 5001-6443",
    )
    parser.add_argument(
        "--model",
        type=str,
        default="base.en",
        help="faster-whisper model name (default: base.en)",
    )
    args = parser.parse_args()

    cue_range: tuple[int, int] | None = None
    if args.range:
        parts = args.range.split("-")
        if len(parts) == 2 and parts[0].isdigit() and parts[1].isdigit():
            cue_range = (int(parts[0]), int(parts[1]))

    input_dir: Path = args.input_wav_folder.resolve()
    out_dir: Path = args.out.resolve()
    top_n: int = max(1, args.top)

    if not input_dir.is_dir():
        print(f"Error: input folder does not exist: {input_dir}", file=sys.stderr)
        return 1

    out_dir.mkdir(parents=True, exist_ok=True)
    cache_path = out_dir / "transcripts_cache.json"

    print(f"[1/4] Scanning {input_dir} for .wav clips ({MIN_DURATION_S}s - {MAX_DURATION_S}s, range={args.range or 'all'})...", flush=True)
    candidates = scan_wav_files(input_dir, cue_range)
    print(f"      Found {len(candidates)} candidate clips within duration range.", flush=True)
    if not candidates:
        print("No matching .wav files found.")
        return 0

    if cache_path.exists():
        print(f"[2/4] Loading cached transcripts from {cache_path}...", flush=True)
        transcribed = json.loads(cache_path.read_text(encoding="utf-8"))
    else:
        print(f"[2/4] Transcribing {len(candidates)} clips with faster-whisper ({args.model})...", flush=True)
        model = load_whisper_model(args.model)
        transcribed = []
        for idx, (wav_path, dur) in enumerate(candidates, start=1):
            try:
                text = transcribe_clip(model, wav_path)
            except Exception as err:
                print(f"      [{idx}/{len(candidates)}] Skipping {wav_path.name}: {err}", flush=True)
                continue
            if not text or len(text) < 4:
                continue
            transcribed.append(
                {
                    "source": str(wav_path),
                    "filename": wav_path.name,
                    "duration_s": round(dur, 2),
                    "transcript": text,
                }
            )
            if idx % 50 == 0 or idx == len(candidates):
                print(f"      Transcribed {idx}/{len(candidates)} clips ({len(transcribed)} non-empty)", flush=True)
        del model
        cache_path.write_text(json.dumps(transcribed, indent=2, ensure_ascii=False), encoding="utf-8")

    use_llm = check_local_llm_available()
    mode_label = "local Qwen 3.5 4B (127.0.0.1:11435, batched)" if use_llm else "keyword heuristics (local LLM offline)"
    print(f"[3/4] Classifying {len(transcribed)} transcripts into {len(BUCKETS)} buckets via {mode_label}...", flush=True)

    bucket_entries: dict[str, list[dict[str, Any]]] = {b: [] for b in BUCKETS}
    if use_llm:
        batch_size = 25
        for b_start in range(0, len(transcribed), batch_size):
            batch = transcribed[b_start : b_start + batch_size]
            try:
                res = classify_batch_with_llm(batch)
                for idx, (bucket, score) in res.items():
                    item = batch[idx]
                    entry = dict(item)
                    entry["bucket"] = bucket
                    entry["score"] = round(score + duration_bonus(item["duration_s"]), 3)
                    entry["method"] = "llm"
                    bucket_entries[bucket].append(entry)
            except Exception as err:
                print(f"      Batch {b_start} LLM error ({err}); falling back to keywords for batch.", flush=True)
                for item in batch:
                    bucket, score = classify_with_keywords(item["transcript"])
                    if bucket in bucket_entries:
                        entry = dict(item)
                        entry["bucket"] = bucket
                        entry["score"] = round(score + duration_bonus(item["duration_s"]), 3)
                        entry["method"] = "keywords"
                        bucket_entries[bucket].append(entry)
            if (b_start + batch_size) % 100 == 0 or (b_start + batch_size) >= len(transcribed):
                print(f"      Classified {min(b_start + batch_size, len(transcribed))}/{len(transcribed)}", flush=True)
    else:
        for item in transcribed:
            bucket, score = classify_with_keywords(item["transcript"])
            if bucket in bucket_entries:
                entry = dict(item)
                entry["bucket"] = bucket
                entry["score"] = round(score + duration_bonus(item["duration_s"]), 3)
                entry["method"] = "keywords"
                bucket_entries[bucket].append(entry)

    # Top up any sparse buckets with keyword fallback so no bucket is empty if matches exist
    for item in transcribed:
        bucket, score = classify_with_keywords(item["transcript"])
        if bucket in bucket_entries and len(bucket_entries[bucket]) < top_n:
            if not any(e["filename"] == item["filename"] for e in bucket_entries[bucket]):
                entry = dict(item)
                entry["bucket"] = bucket
                entry["score"] = round(score * 0.8 + duration_bonus(item["duration_s"]), 3)
                entry["method"] = "keywords_fallback"
                bucket_entries[bucket].append(entry)

    print(f"[4/4] Copying top {top_n} clips per bucket into {out_dir}...")
    out_dir.mkdir(parents=True, exist_ok=True)
    catalog: dict[str, Any] = {
        "source_dir": str(input_dir),
        "top_per_bucket": top_n,
        "total_scanned": len(candidates),
        "total_transcribed": len(transcribed),
        "buckets": {},
    }

    total_copied = 0
    for bucket in BUCKETS:
        ranked = sorted(
            bucket_entries[bucket],
            key=lambda x: (-x["score"], abs(x["duration_s"] - 2.6)),
        )[:top_n]

        bucket_dir = out_dir / bucket
        bucket_dir.mkdir(parents=True, exist_ok=True)

        selected_records: list[dict[str, Any]] = []
        for rank_idx, entry in enumerate(ranked, start=1):
            src = Path(entry["source"])
            dest_name = f"{rank_idx:02d}_{src.name}"
            dest = bucket_dir / dest_name
            shutil.copy2(src, dest)
            total_copied += 1
            selected_records.append(
                {
                    "file": f"{bucket}/{dest_name}",
                    "source": entry["source"],
                    "duration_s": entry["duration_s"],
                    "score": entry["score"],
                    "method": entry["method"],
                    "transcript": entry["transcript"],
                }
            )
        catalog["buckets"][bucket] = selected_records
        print(f"      {bucket:18s}: {len(selected_records)} clip(s)")

    catalog_path = out_dir / "catalog.json"
    catalog_path.write_text(json.dumps(catalog, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Done! Copied {total_copied} finalist clip(s) and wrote {catalog_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

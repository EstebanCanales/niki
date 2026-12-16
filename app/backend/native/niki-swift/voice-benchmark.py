#!/usr/bin/env python3
"""Summarize local Niki traces and optional annotated acoustic measurements."""

import argparse
from collections import Counter, defaultdict
import json
import math
from pathlib import Path


def read_jsonl(path):
    with path.open() as stream:
        for number, line in enumerate(stream, 1):
            if line.strip():
                try:
                    yield json.loads(line)
                except ValueError as error:
                    raise ValueError(f"{path}:{number}: {error}") from error


def percentiles(samples):
    values = sorted(samples)
    if not values:
        return {"n": 0}
    return {
        "n": len(values),
        **{f"p{p}": round(values[math.ceil(len(values) * p / 100) - 1], 2)
           for p in (50, 95, 99)},
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=Path)
    parser.add_argument("--acoustic", type=Path)
    args = parser.parse_args()
    groups = defaultdict(lambda: {"outcomes": Counter(), "stages": defaultdict(list)})
    stages = {
        "voice_evidence_to_first_partial": ("firstVoiceEvidence", "firstPartial"),
        "evidence_to_asr_final": (None, "asrFinal"),
        "evidence_to_endpoint": (None, "endpoint"),
        "dispatch_wait": ("endpoint", "dispatch"),
        "first_text_after_dispatch": ("dispatch", "firstText"),
        "first_phrase_after_text": ("firstText", "firstPhrase"),
        "first_wav_after_phrase": ("firstPhrase", "firstWAV"),
        "handoff_after_wav": ("firstWAV", "playbackHandoff"),
        "evidence_to_handoff": (None, "playbackHandoff"),
    }
    seen = set()
    for row in read_jsonl(args.trace):
        if row["schema"] != 1 or row["turn"] in seen:
            parser.error("unexpected trace schema or duplicate turn")
        seen.add(row["turn"])
        group = groups[f'{row.get("route") or "undispatched"}/{row["trigger"]}']
        group["outcomes"][row["outcome"]] += 1
        marks = row["ms"]
        for name, (start, end) in stages.items():
            if end in marks and (start is None or start in marks):
                duration = marks[end] - (0 if start is None else marks[start])
                if math.isfinite(duration) and duration >= 0:
                    group["stages"][name].append(duration)
    report = {
        key: {"outcomes": value["outcomes"],
              "ms": {stage: percentiles(value["stages"][stage]) for stage in stages}}
        for key, value in groups.items()
    }
    result = {"trace": report}
    if args.acoustic:
        acoustic = defaultdict(list)
        turn_confusion = Counter()
        for row in read_jsonl(args.acoustic):
            for name in ("speech_end_to_audio_ms", "interrupt_to_stop_ms"):
                value = row.get(name)
                if value is not None and math.isfinite(value):
                    acoustic[name].append(value)
            if "expected_yield" in row and "observed_yield" in row:
                turn_confusion[(row["expected_yield"], row["observed_yield"])] += 1
        tp = turn_confusion[True, True]
        fp = turn_confusion[False, True]
        fn = turn_confusion[True, False]
        tn = turn_confusion[False, False]
        total = tp + fp + fn + tn
        result["acoustic"] = {
            "ms": {name: percentiles(values) for name, values in acoustic.items()},
            "turns": {"tp": tp, "fp": fp, "fn": fn, "tn": tn,
                      "accuracy": (tp + tn) / total if total else None,
                      "precision": tp / (tp + fp) if tp + fp else None,
                      "recall": tp / (tp + fn) if tp + fn else None},
        }
    print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Measure offline Whisper CLI cold calls over a local JSONL fixture manifest."""

import argparse
from collections import defaultdict
import json
import math
from pathlib import Path
import re
import subprocess
import tempfile
import time
import wave


def normalized(text):
    return " ".join(re.findall(r"[^\W_]+", text.casefold(), re.UNICODE))


def distance(reference, actual):
    row = list(range(len(actual) + 1))
    for j, expected in enumerate(reference, 1):
        next_row = [j]
        for i, observed in enumerate(actual, 1):
            next_row.append(min(row[i] + 1, next_row[-1] + 1, row[i - 1] + (expected != observed)))
        row = next_row
    return row[-1]


def percentiles(samples):
    values = sorted(samples)
    return {f"p{p}": round(values[math.ceil(len(values) * p / 100) - 1], 3)
            for p in (50, 95, 99)} if values else {}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("--model", required=True, type=Path)
    parser.add_argument("--cli", default="/opt/homebrew/bin/whisper-cli")
    parser.add_argument("--repeat", type=int, default=3)
    args = parser.parse_args()
    if args.repeat < 1:
        parser.error("--repeat must be at least one")
    fixtures = [json.loads(item) for item in args.manifest.read_text().splitlines() if item.strip()]
    samples = defaultdict(list)
    errors = defaultdict(lambda: [0, 0, 0, 0])
    failures = defaultdict(int)

    with tempfile.TemporaryDirectory() as folder:
        filename = Path(folder) / "decoded.txt"
        for repetition in range(args.repeat):
            for fixture in fixtures:
                path = args.manifest.parent / fixture["wav"]
                with wave.open(str(path)) as audio:
                    if (audio.getnchannels(), audio.getsampwidth(), audio.getframerate()) != (1, 2, 16_000):
                        parser.error(f"{path.name} must be mono PCM16 at 16 kHz")
                    seconds = audio.getnframes() / audio.getframerate()
                    if seconds <= 0:
                        parser.error(f"{path.name} contains no audio")
                expected = normalized(fixture["reference"])
                for mode in (("cpu", "auto") if repetition % 2 == 0 else ("auto", "cpu")):
                    filename.unlink(missing_ok=True)
                    command = [args.cli, "-m", str(args.model), "-f", str(path),
                               "-l", fixture["language"], "-nt", "-np", "-otxt",
                               "-of", str(filename.with_suffix(""))]
                    if mode == "cpu":
                        command.append("-ng")
                    key = f'{mode}/{fixture["language"]}'
                    start = time.perf_counter()
                    try:
                        result = subprocess.run(command, capture_output=True, text=True, timeout=45)
                    except subprocess.TimeoutExpired:
                        failures[key] += 1
                        continue
                    elapsed = time.perf_counter() - start
                    if result.returncode or not filename.exists():
                        failures[key] += 1
                        continue
                    actual = normalized(filename.read_text())
                    word_error = distance(expected.split(), actual.split())
                    char_error = distance(expected.replace(" ", ""), actual.replace(" ", ""))
                    counts = errors[key]
                    counts[0] += word_error
                    counts[1] += len(expected.split())
                    counts[2] += char_error
                    counts[3] += len(expected.replace(" ", ""))
                    metal = any("using Metal backend" in line for line in result.stderr.splitlines())
                    samples[key].append((elapsed * 1000, elapsed / seconds, metal))
    print(json.dumps({
        key: {
            "n": len(samples[key]), "failures": failures[key],
            "cold_ms": percentiles([sample[0] for sample in samples[key]]),
            "rtf": percentiles([sample[1] for sample in samples[key]]),
            "metal_reported": sum(sample[2] for sample in samples[key]),
            "wer": errors[key][0] / errors[key][1] if errors[key][1] else None,
            "cer": errors[key][2] / errors[key][3] if errors[key][3] else None,
        } for key in sorted(samples.keys() | failures.keys())
    }, indent=2))


if __name__ == "__main__":
    main()

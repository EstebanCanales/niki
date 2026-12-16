#!/usr/bin/env python3
"""Train a local adapter exclusively from explicitly reviewed message examples."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile
from time import perf_counter
import sys


def validate_dataset(directory: Path) -> dict[str, dict]:
    manifest = {}
    seen = set()
    for split in ("train", "valid", "test"):
        file = directory / f"{split}.jsonl"
        raw = file.read_bytes()
        count = 0
        for index, line in enumerate(raw.decode().splitlines(), start=1):
            example = json.loads(line)
            messages = example.get("messages")
            if (
                not isinstance(messages, list)
                or len(messages) < 2
                or any(
                    not isinstance(message, dict)
                    or message.get("role") not in {"system", "user", "assistant"}
                    or not isinstance(message.get("content"), str)
                    or not message["content"].strip()
                    for message in messages
                )
                or messages[-1]["role"] != "assistant"
                or not any(message["role"] == "user" for message in messages)
            ):
                raise ValueError(f"{file.name}:{index}: se requiere una conversación con usuario y respuesta.")
            prompt = "\n".join(
                " ".join(message["content"].casefold().split())
                for message in messages if message["role"] == "user"
            )
            if prompt in seen:
                raise ValueError(f"{file.name}:{index}: entrada de usuario duplicada.")
            seen.add(prompt)
            count += 1
        if not count:
            raise ValueError(f"{file.name}: faltan ejemplos revisados.")
        manifest[split] = {"examples": count, "sha256": hashlib.sha256(raw).hexdigest()}
    return manifest


def compare_responses(model_path: Path, test_file: Path, output: Path) -> None:
    from mlx_lm import load, stream_generate
    from mlx_lm.sample_utils import make_sampler

    cases = [json.loads(line)["messages"] for line in test_file.read_text().splitlines()]
    results = [{"prompt": case[:-1], "reference": case[-1]["content"]} for case in cases]
    for name, adapter in (("base", None), ("candidate", output / "adapter")):
        model, tokenizer = load(str(model_path), adapter_path=str(adapter) if adapter else None)
        for case, result in zip(cases, results):
            prompt = tokenizer.apply_chat_template(case[:-1], tokenize=False, add_generation_prompt=True)
            started = perf_counter()
            first_text = None
            fragments = []
            for fragment in stream_generate(model, tokenizer, prompt, max_tokens=128, sampler=make_sampler(temp=0)):
                if fragment.text:
                    if first_text is None:
                        first_text = perf_counter() - started
                    fragments.append(fragment.text)
            result[name] = {
                "response": "".join(fragments),
                "first_text_ms": round(first_text * 1000) if first_text is not None else None,
                "total_ms": round((perf_counter() - started) * 1000),
            }
        del model, tokenizer
    (output / "comparison.json").write_text(json.dumps(results, indent=2, ensure_ascii=False) + "\n")


def has_complete_checkpoint(directory: Path) -> bool:
    if not (directory / "config.json").is_file():
        return False
    index = directory / "model.safetensors.index.json"
    if index.is_file():
        weights = set(json.loads(index.read_text())["weight_map"].values())
        return bool(weights) and all((directory / name).is_file() for name in weights)
    return (directory / "model.safetensors").is_file()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--data", type=Path, required=True)
    parser.add_argument("--model", type=Path)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--iters", type=int, default=40)
    parser.add_argument("--validate-only", action="store_true")
    parser.add_argument("--isolated-process-group", action="store_true")
    args = parser.parse_args()
    if args.isolated_process_group and os.getpgrp() != os.getpid():
        os.setsid()
    manifest = validate_dataset(args.data)
    if args.validate_only:
        print(json.dumps(manifest, indent=2))
        return

    if not args.model or not has_complete_checkpoint(args.model):
        parser.error("--model debe apuntar a un checkpoint MLX local con todos sus pesos.")
    if not args.output or args.output.exists() or args.iters < 1:
        parser.error("--output debe ser una carpeta nueva y --iters debe ser positivo.")

    os.umask(0o077)
    args.output.mkdir(parents=True, exist_ok=False)
    manifest["model"] = str(args.model.resolve())
    manifest["iterations"] = args.iters
    (args.output / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
    env = dict(os.environ, HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1")
    os.environ.update(HF_HUB_OFFLINE="1", TRANSFORMERS_OFFLINE="1")
    with tempfile.TemporaryDirectory(prefix="niki-training-") as work:
        snapshot = Path(work)
        for split in ("train", "valid", "test"):
            name = f"{split}.jsonl"
            raw = (args.data / name).read_bytes()
            if hashlib.sha256(raw).hexdigest() != manifest[split]["sha256"]:
                raise ValueError(f"{name} cambió después de la validación.")
            (snapshot / name).write_bytes(raw)

        command = [sys.executable, "-m", "mlx_lm", "lora", "--model", str(args.model),
                   "--data", str(snapshot), "--batch-size", "1", "--mask-prompt"]
        adapted = command + ["--adapter-path", str(args.output / "adapter")]
        jobs = {
            "baseline": command + ["--test"],
            "train": adapted + ["--train", "--iters", str(args.iters), "--grad-checkpoint"],
            "candidate": adapted + ["--test"],
        }
        for name, invocation in jobs.items():
            with (args.output / f"{name}.log").open("x") as log:
                subprocess.run(invocation, env=env, stdout=log, stderr=subprocess.STDOUT, check=True)
        compare_responses(args.model, snapshot / "test.jsonl", args.output)
    print(f"Adaptador y evaluaciones guardadas en {args.output}. Requiere revisar antes de activar.")


if __name__ == "__main__":
    main()

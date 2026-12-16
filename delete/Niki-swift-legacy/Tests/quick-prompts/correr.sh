#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
swiftc -O -o /tmp/niki-quick-prompts main.swift ../../Sources/Desktop/Core/NikiQuickPrompt.swift
/tmp/niki-quick-prompts

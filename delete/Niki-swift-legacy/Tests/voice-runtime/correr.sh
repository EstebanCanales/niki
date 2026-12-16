#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
CLANG_MODULE_CACHE_PATH=/tmp/niki-voice-clang-cache \
SWIFT_MODULECACHE_PATH=/tmp/niki-voice-swift-cache \
swiftc -O -o /tmp/niki-voice-runtime main.swift ../../Sources/Desktop/Core/NikiVoiceRuntimePolicy.swift
/tmp/niki-voice-runtime

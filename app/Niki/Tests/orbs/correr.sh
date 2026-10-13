#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

CLANG_MODULE_CACHE_PATH=/tmp/niki-orbs-clang-cache \
SWIFT_MODULECACHE_PATH=/tmp/niki-orbs-swift-cache \
swiftc \
  -O \
  -o /tmp/niki-orbs \
  main.swift \
  ../../Sources/Desktop/Core/NikiModels.swift \
  ../../Sources/Notch/NikiNotchCompanionPresentation.swift \
  ../../Sources/Desktop/Core/NikiOrbState.swift \
  ../../Sources/Desktop/Core/NikiOperatorContracts.swift \
  ../../Sources/Desktop/Components/NikiOrbGeometry.swift

/tmp/niki-orbs

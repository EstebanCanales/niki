#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
swiftc -O -o /tmp/niki-persona \
  main.swift \
  ../../Sources/Desktop/Core/NikiModels.swift \
  ../../Sources/Desktop/Core/NikiOrbState.swift \
  ../../Sources/Desktop/Core/NikiOperatorContracts.swift \
  ../../Sources/Desktop/Core/NikiFeatureRegistry.swift
/tmp/niki-persona

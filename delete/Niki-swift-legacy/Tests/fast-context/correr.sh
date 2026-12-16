#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
swiftc -O -o /tmp/niki-fast-context \
  main.swift \
  ../../Sources/Desktop/Core/NikiModels.swift \
  ../../Sources/Desktop/Core/NikiOrbState.swift \
  ../../Sources/Desktop/Core/NikiOperatorContracts.swift \
  ../../Sources/Desktop/Core/NikiFeatureRegistry.swift \
  ../../Sources/Desktop/Core/NikiConversationContext.swift
/tmp/niki-fast-context

if ! rg -q 'NikiConversationContext\.makeMessages' ../../Sources/Desktop/Core/NikiAppModel.swift; then
  echo "NikiAppModel is not using compact conversation context." >&2
  exit 1
fi

if ! rg -q 'NikiStreamPresentation\.shouldPublish' ../../Sources/Desktop/Core/NikiAppModel.swift; then
  echo "NikiAppModel is not using stream presentation throttling." >&2
  exit 1
fi

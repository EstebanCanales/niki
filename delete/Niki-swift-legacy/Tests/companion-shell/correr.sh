#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/../.."

legacy_surfaces='NikiProviderPanel|NikiComputerPanel|NikiMcpPanel|NikiDiscoverPanel|NikiTerminalPanel|NikiConsolePanel|NikiSurfacePanel|NikiDiagnosticsPanel|NikiSessionsPanel'
legacy_destinations='case (computer|approvals|sessions|mcp|provider|diagnostics|consola|terminal|identidad|discover|mic|sttLab)'
legacy_auth='NikiAuthRootView|Cerrar sesión'

if rg -n "$legacy_surfaces" Sources/Desktop; then
  echo "Legacy desktop surface found." >&2
  exit 1
fi

if rg -n "$legacy_destinations" Sources/Desktop/Models/DockItem.swift; then
  echo "Legacy dock destination found." >&2
  exit 1
fi

if rg -n "$legacy_auth" Sources/Desktop Sources/App; then
  echo "Legacy authentication surface found." >&2
  exit 1
fi

if rg -U -n '\.task \{\n            await appModel\.refreshSettingsData\(\)\n        \}' Sources/Desktop/Components/NikiSidebarPanels.swift; then
  echo "Opening Settings must not require a Hermes refresh." >&2
  exit 1
fi

echo "COMPANION_SHELL_OK"

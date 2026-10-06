#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
NATIVE_ROOT="$REPO_ROOT/app/Niki/Sources"
WEB_ORB="$REPO_ROOT/niki-web/src/components/landing/niki-orb.tsx"

fail_if_present() {
  local needle="$1"
  local target="$2"
  local label="$3"
  local matches

  if matches="$(rg -n -F "$needle" "$target")"; then
    printf '✘ %s\n%s\n' "$label" "$matches" >&2
    exit 1
  fi
}

require_pattern() {
  local pattern="$1"
  local target="$2"
  local label="$3"

  if ! rg -q "$pattern" "$target"; then
    printf '✘ %s\n' "$label" >&2
    exit 1
  fi
}

fail_if_present "NikiOrbHero" "$NATIVE_ROOT" "queda el renderer nativo alterno NikiOrbHero"
fail_if_present "niki-orb__" "$REPO_ROOT/niki-web/src" "quedan capas del orb web artesanal"
fail_if_present 'getContext("2d")' "$WEB_ORB" "el wrapper web volvió a dibujar su propio canvas"

require_pattern 'from "thinking-orbs"' "$WEB_ORB" "el orb web no importa el paquete oficial"
require_pattern '<ThinkingOrb' "$WEB_ORB" "el wrapper web no renderiza ThinkingOrb"

native_surfaces=(
  "$NATIVE_ROOT/Desktop/Shell/NikiShellView.swift"
  "$NATIVE_ROOT/Desktop/Components/NikiSidebarPanels.swift"
  "$NATIVE_ROOT/Desktop/Components/NikiChatRendering.swift"
  "$NATIVE_ROOT/Desktop/Components/NikiChatSidebar.swift"
  "$NATIVE_ROOT/Notch/NikiNotchContentView.swift"
  "$NATIVE_ROOT/Notch/NikiNotchShellView.swift"
)

for surface in "${native_surfaces[@]}"; do
  require_pattern 'Niki(Thinking)?OrbView\(' "$surface" "$(basename "$surface") no usa el renderer unificado"
done

printf 'TODO OK — no quedan renderers de orb alternos\n'

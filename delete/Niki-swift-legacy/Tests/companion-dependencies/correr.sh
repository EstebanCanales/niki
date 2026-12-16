#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/../.."

legacy_dependencies='AsyncXPCConnection|Defaults|KeyboardShortcuts|LaunchAtLoginModern|Lottie|MacroVisionKit|Pow|SkyLightWindow|Sparkle|SwiftCollections|SwiftSyntax|SwiftUIIntrospect|NikiXPCHelper|MediaRemoteAdapter|mediaremote-adapter'

if rg -n "$legacy_dependencies" project.yml; then
  echo "Legacy companion dependency found in project.yml." >&2
  exit 1
fi

if ! rg -n 'ArgmaxOSS|WhisperKit|TTSKit' project.yml >/dev/null; then
  echo "Local voice dependencies are missing." >&2
  exit 1
fi

echo "COMPANION_DEPENDENCIES_OK"

#!/bin/sh
set -eu
cd "$(dirname "$0")"
app="$PWD/Niki.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "${TMPDIR:-/tmp}/niki-swift-module-cache"
swiftc -module-cache-path "${TMPDIR:-/tmp}/niki-swift-module-cache" -parse-as-library Niki.swift AgentSteps.swift LiveSpeech.swift VoiceEndpoint.swift HermesBridge.swift LocalTraining.swift ChatStream.swift WhisperDraft.swift NeuralVoice.swift -o "$app/Contents/MacOS/Niki" -framework SwiftUI -framework AppKit -framework AVFoundation -framework Speech
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Niki</string><key>CFBundleIdentifier</key><string>com.niki.swift.prototype</string><key>CFBundleName</key><string>Niki</string><key>CFBundlePackageType</key><string>APPL</string><key>NSMicrophoneUsageDescription</key><string>Niki usa el micrófono para escuchar tus mensajes de voz.</string><key>NSSpeechRecognitionUsageDescription</key><string>Niki muestra subtítulos de tu voz durante una llamada.</string><key>NSPrincipalClass</key><string>NSApplication</string></dict></plist>
PLIST
cp train.py "$app/Contents/Resources/train.py"
codesign --force --sign - "$app"

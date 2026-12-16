#!/bin/sh
set -eu
cd "$(dirname "$0")"
app="$PWD/Niki.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "${TMPDIR:-/tmp}/niki-swift-module-cache"
swiftc -module-cache-path "${TMPDIR:-/tmp}/niki-swift-module-cache" -parse-as-library Niki.swift LiveSpeech.swift VoiceEndpoint.swift HermesBridge.swift LocalTraining.swift ChatStream.swift LocalChat.swift ChatMemory.swift WhisperDraft.swift NeuralVoice.swift SpokenReply.swift HestiaPersona.swift CalendarRequest.swift CalendarCard.swift SpeechChunks.swift VoiceTurnTrace.swift PCMVoiceWAV.swift VoiceInterruption.swift TranscriptDraft.swift CaptureFrameInbox.swift HestiaDiagnostics.swift HestiaRoute.swift -o "$app/Contents/MacOS/Niki" -framework SwiftUI -framework AppKit -framework AVFoundation -framework Speech -framework EventKit
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleExecutable</key><string>Niki</string><key>CFBundleIdentifier</key><string>com.niki.swift.prototype</string><key>CFBundleName</key><string>Hestia</string><key>CFBundleDisplayName</key><string>Hestia</string><key>CFBundlePackageType</key><string>APPL</string><key>NSMicrophoneUsageDescription</key><string>Hestia usa el micrófono para escuchar tus mensajes de voz.</string><key>NSSpeechRecognitionUsageDescription</key><string>Hestia muestra subtítulos de tu voz durante una llamada.</string><key>NSCalendarsFullAccessUsageDescription</key><string>Hestia lee tus eventos localmente cuando pedís ver el calendario.</string><key>NSPrincipalClass</key><string>NSApplication</string></dict></plist>
PLIST
cp train.py ../../src/modules/runtime/hestia-identity.json "$app/Contents/Resources/"
codesign --force --sign - "$app"

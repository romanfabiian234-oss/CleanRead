#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/CleanRead.app/Contents/MacOS build/module-cache
xcrun swiftc -O -module-cache-path "$PWD/build/module-cache" \
  -target "$(uname -m)-apple-macos13.0" \
  Sources/TextCleaner.swift Sources/SpeechShortcut.swift Sources/ShortcutGate.swift \
  Sources/SelectionReader.swift Sources/SystemSpeechBridge.swift Sources/main.swift \
  -framework AppKit -framework Carbon -framework ApplicationServices \
  -o build/CleanRead.app/Contents/MacOS/CleanRead
cp Info.plist build/CleanRead.app/Contents/Info.plist
codesign --force --sign - build/CleanRead.app
printf 'Built: %s/build/CleanRead.app\n' "$PWD"

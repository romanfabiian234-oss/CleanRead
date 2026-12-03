#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/module-cache
xcrun swiftc -module-cache-path "$PWD/build/module-cache" \
  Sources/TextCleaner.swift Sources/SpeechShortcut.swift Sources/ShortcutGate.swift \
  Sources/SelectionReader.swift Sources/SystemSpeechBridge.swift Tests/main.swift \
  -framework AppKit -framework Carbon -framework ApplicationServices -o build/cleaner-tests
build/cleaner-tests

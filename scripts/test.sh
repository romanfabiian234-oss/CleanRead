#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/module-cache
xcrun swiftc -module-cache-path "$PWD/build/module-cache" \
  Sources/TextCleaner.swift Sources/SpeechShortcut.swift Tests/main.swift -o build/cleaner-tests
build/cleaner-tests

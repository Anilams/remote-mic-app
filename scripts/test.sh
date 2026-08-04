#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
OUTPUT="$ROOT/.build/self-test/RemoteMicSelfTest"

if rg -q 'UserKeyMapping|IOHIDServiceClientSetProperty' "$ROOT/Sources/RemoteMic"; then
  print -u2 "Remote Mic must not write hardware key mappings"
  exit 1
fi

mkdir -p "${OUTPUT:h}"
xcrun swiftc \
  "$ROOT/Sources/RemoteMic/ATVVProtocol.swift" \
  "$ROOT/Sources/RemoteMic/BluetoothLifecycle.swift" \
  "$ROOT/Sources/RemoteMic/RemoteButtons.swift" \
  "$ROOT/Sources/RemoteMic/ApplicationMediaKeyPolicy.swift" \
  "$ROOT/Sources/RemoteMic/AppSettings.swift" \
  "$ROOT/Sources/RemoteMic/Localization.swift" \
  "$ROOT/Sources/RemoteMic/VoiceFunctionKeyLatch.swift" \
  "$ROOT/Sources/RemoteMic/SingleInstancePolicy.swift" \
  "$ROOT/Sources/RemoteMic/AppLogger.swift" \
  "$ROOT/Sources/RemoteMic/TestTone.swift" \
  "$ROOT/Tests/SelfTest/main.swift" \
  -o "$OUTPUT"
"$OUTPUT"

xcrun swift build

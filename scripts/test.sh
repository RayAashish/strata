#!/usr/bin/env bash
set -euo pipefail

DEV_DIR="$(xcode-select -p 2>/dev/null || true)"
EXTRA_FLAGS=()

if [[ "$DEV_DIR" != *"Xcode.app"* ]]; then
  if [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
  elif [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX15.2.sdk" ]]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX15.2.sdk"
  fi
  PLUGIN_PATH="/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
  if [[ -f "$PLUGIN_PATH" ]]; then
    EXTRA_FLAGS=(-Xswiftc -load-plugin-library -Xswiftc "$PLUGIN_PATH")
  fi
fi

swift test "${EXTRA_FLAGS[@]}" "$@"

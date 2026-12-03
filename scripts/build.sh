#!/usr/bin/env bash
set -euo pipefail

CONFIG="${1:-debug}"

DEV_DIR="$(xcode-select -p 2>/dev/null || true)"
if [[ "$DEV_DIR" != *"Xcode.app"* ]]; then
  if [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
  elif [[ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX15.2.sdk" ]]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX15.2.sdk"
  fi
fi

swift build -c "$CONFIG"

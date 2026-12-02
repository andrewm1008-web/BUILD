#!/usr/bin/env bash
set -euo pipefail
native_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$native_root"
if ! xcodebuild -version >/dev/null 2>&1; then
  echo 'Xcode with the iOS 26 SDK is required. Select it in Xcode Settings > Locations > Command Line Tools.' >&2
  exit 1
fi
swift test
xcodebuild -project BUILD.xcodeproj -scheme BUILD -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/DerivedData CODE_SIGNING_ALLOWED=NO build

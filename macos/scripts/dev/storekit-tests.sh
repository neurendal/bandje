#!/usr/bin/env bash
# StoreKit tests of the App Store build's pro.jws / pro.revoked export (Tests/StoreKitTests): a hosted
# test bundle with SKTestSession on mas/Bandje.storekit, ad-hoc signed, built into
# build/storekit-tests/. No App Store account, no App Group, no network.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
OUT=build/storekit-tests
mkdir -p "$OUT"
xcodegen generate --spec Tests/StoreKitTests/project.yml --quiet
xcodebuild test -project Tests/StoreKitTests/BandjeStoreKitTests.xcodeproj -scheme StoreKitTests \
  -derivedDataPath "$OUT/dd" -destination 'platform=macOS,arch=arm64' "$@" 2>&1 | tee "$OUT/last.log" \
  | grep -E "✔|✘|Test run|error:|\*\* TEST" || true
grep -q "\*\* TEST SUCCEEDED \*\*" "$OUT/last.log"

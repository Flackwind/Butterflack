#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"
flutter pub get
npm ci --prefix tools --omit=dev
flutter build linux --release
BUNDLE="$PROJECT_DIR/build/linux/x64/release/bundle"
mkdir -p "$BUNDLE/native_messaging"
dart compile exe native_messaging/host.dart -o "$BUNDLE/native_messaging/host"
cp -R chrome_extension scripts "$BUNDLE/"
cp native_messaging/com.flpasswordmanager.bridge.json "$BUNDLE/native_messaging/"
cp -R tools "$BUNDLE/"
echo "Bundle Linux: $BUNDLE"

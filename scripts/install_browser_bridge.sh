#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EXTENSION_ID="${1:-}"
APP_ROOT="${2:-$PROJECT_DIR}"
if [[ -z "$EXTENSION_ID" ]]; then
  echo "Uso: $0 <ID_ESTENSIONE_CHROME>" >&2
  exit 1
fi
HOST="$APP_ROOT/native_messaging/host"
mkdir -p "$(dirname "$HOST")"
if [[ ! -x "$HOST" ]]; then
  HOST="$PROJECT_DIR/build/native_messaging/host"
  mkdir -p "$(dirname "$HOST")"
  if [[ ! -x "$HOST" ]]; then
    dart compile exe "$PROJECT_DIR/native_messaging/host.dart" -o "$HOST" >/dev/null
  fi
fi
MANIFEST_DIR="$HOME/.config/google-chrome/NativeMessagingHosts"
MANIFEST="$MANIFEST_DIR/com.flpasswordmanager.bridge.json"
mkdir -p "$MANIFEST_DIR"
chmod +x "$HOST"

sed -e "s|REPLACE_WITH_ABSOLUTE_PATH_TO_NATIVE_HOST|$HOST|" \
    -e "s|REPLACE_WITH_EXTENSION_ID|$EXTENSION_ID|" \
    "$PROJECT_DIR/native_messaging/com.flpasswordmanager.bridge.json" > "$MANIFEST"

echo "Native Messaging configurato: $MANIFEST"
echo "Riavvia Chrome dopo aver ricaricato l'estensione."

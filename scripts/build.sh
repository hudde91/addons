#!/usr/bin/env bash
# Zippar varje addon till dist/<Addon>-<version>.zip
# Varje zip innehåller addonens mapp på toppnivå, så den kan packas upp
# direkt i _forever_/Interface/AddOns.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$ROOT/dist"
mkdir -p "$DIST"

for toc in "$ROOT"/*/*.toc; do
  dir="$(dirname "$toc")"
  name="$(basename "$dir")"
  [ "$(basename "$toc" .toc)" = "$name" ] || continue
  version="$(grep -m1 '^## Version:' "$toc" | sed 's/^## Version:[[:space:]]*//' | tr -d '\r')"
  out="$DIST/${name}-${version:-dev}.zip"
  rm -f "$out"
  (cd "$ROOT" && zip -qr "$out" "$name" -x "*.DS_Store")
  echo "Byggde $out"
done

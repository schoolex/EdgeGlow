#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
swiftc -O script/Icon.swift -o "$stage/icon"
"$stage/icon"
dir="$stage/EdgeGlow.iconset"
mkdir "$dir"
for s in 16 32 128 256 512; do
  sips -z "$s" "$s" Assets/EdgeGlow.png --out "$dir/icon_${s}x${s}.png" >/dev/null
  sips -z "$((s*2))" "$((s*2))" Assets/EdgeGlow.png --out "$dir/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$dir" -o Assets/EdgeGlow.icns

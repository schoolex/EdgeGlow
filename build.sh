#!/bin/bash
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
if [[ -f .local-build ]]; then
    set -a
    source .local-build
    set +a
fi
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
swiftc Tests/main.swift Sample.swift Strip.swift Schedule.swift -o "$stage/tests"
"$stage/tests"
app="$stage/EdgeGlow.app"
mkdir -p "$app/Contents/MacOS" "/Applications"
swiftc -O main.swift Glow.swift Strip.swift Sample.swift Panel.swift Preview.swift Schedule.swift SchedulePage.swift -o "$app/Contents/MacOS/EdgeGlow"
cp Info.plist "$app/Contents/"
mkdir -p "$app/Contents/Resources"
cp Assets/EdgeGlow.icns "$app/Contents/Resources/"
if [[ -n "${EDGEGLOW_BUNDLE_ID:-}" ]]; then
    plutil -replace CFBundleIdentifier -string "$EDGEGLOW_BUNDLE_ID" "$app/Contents/Info.plist"
fi
./script/sign.sh "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" == --check ]]; then exit 0; fi
if pgrep -x EdgeGlow >/dev/null; then
    pkill -x EdgeGlow
    for n in {1..40}; do
        if ! pgrep -x EdgeGlow >/dev/null; then break; fi
        sleep 0.1
    done
    if pgrep -x EdgeGlow >/dev/null; then echo "EdgeGlow did not quit"; exit 1; fi
fi
ditto "$app" "/Applications/EdgeGlow.app"
codesign --verify --strict "/Applications/EdgeGlow.app"

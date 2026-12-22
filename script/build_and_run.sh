#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app="/Applications/EdgeGlow.app"
./build.sh
open -n "$app"
if [[ "${1:-}" == --verify ]]; then
    sleep 2
    pgrep -x EdgeGlow
fi

#!/bin/bash
# Redraws the README images in Assets. Needs ffmpeg for the animation.
set -eu
cd "$(dirname "$0")/.."
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
swiftc script/Screenshots/main.swift Tests/Manual/Simulated.swift Glow.swift Sample.swift \
    Panel.swift Preview.swift Schedule.swift SchedulePage.swift -o "$stage/EdgeGlowScreenshots"
# Each part runs under its own name, so they do not share saved settings.
jobs=()
for part in pages 0 1 2; do
    cp "$stage/EdgeGlowScreenshots" "$stage/EdgeGlowScreenshots-$part"
    "$stage/EdgeGlowScreenshots-$part" "$stage" "$part" &
    jobs+=($!)
done
for job in "${jobs[@]}"; do wait "$job"; done
ffmpeg -v error -framerate 12 -i "$stage/frame%03d.png" -filter_complex \
    "scale=480:-2,split[a][b];[a]palettegen=stats_mode=single[p];[b][p]paletteuse=new=1:dither=sierra2_4a" \
    "$stage/Patterns.gif"
cp "$stage"/{Panel,Schedule,ScheduleEditor,Setup}.png "$stage/Patterns.gif" Assets/

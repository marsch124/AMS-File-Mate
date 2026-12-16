#!/bin/bash
# Takes the pictures for "How it works" and the check pictures (day and night, invented values)
# from a demo copy of the built app. The demo copy reads and writes nothing of the real iCloud Drive.
# Usage: Tools/pictures.sh [output folder]   (default build/pictures; guide-* are copied to App/Resources/Guide)
cd "$(dirname "$0")/.."
OUT="${1:-$PWD/build/pictures}"; mkdir -p "$OUT"
"build/Build/Products/Release/AMS File Mate.app/Contents/MacOS/AMS File Mate" -pictures "$OUT"
cp "$OUT"/guide-*.png App/Resources/Guide/
ls "$OUT"

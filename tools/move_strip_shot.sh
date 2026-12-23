#!/usr/bin/env bash
# Records tools/move_strip.gd from the side and from the front and cuts contact sheets to out/move_{side,front}.png.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out
for view in side front; do
  MOVE_VIEW=$view timeout 300 xvfb-run -a godot --path . --resolution 960x540 --fixed-fps 30 --write-movie out/move.avi \
    --script res://tools/move_strip.gd 2>&1 | grep -E "ERROR|SCRIPT" || true
  # One row a phase: eight frames from just before the move on.
  ffmpeg -v error -y -i out/move.avi -vf "select='between(n,8,29)*not(mod(n-8,3))+between(n,38,59)*not(mod(n-38,3))+between(n,68,89)*not(mod(n-68,3))+between(n,104,125)*not(mod(n-104,3))',crop=iw*0.8:ih*0.9,scale=384:-1,tile=8x4" \
    -frames:v 1 -vsync vfr "out/move_$view.png"
  rm -f out/move.avi
done

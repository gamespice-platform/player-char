#!/usr/bin/env bash
# Renders an uploaded clip on its own rig above what our figure plays of it (run from the repository root; routes to a GPU box through gpu.sh).
#   gpu.sh shot gs-player-char tools/upload_sheet.sh [FILE.glb:Clip,Clip]
set -euo pipefail
cd "$(dirname "$0")/.."
timeout 300 xvfb-run -a godot --path . --script res://tools/people_sheet.gd -- --out=res://screenshots/people "--upload=${1:-res://library/avatars/gs-kenney-criminal.glb:walk,crouch,death,idle_gun}" 2>&1 | grep -E "CLIP|SHEET|REFUSED|UNREADABLE|ERROR" || true

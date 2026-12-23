#!/usr/bin/env bash
# Films deaths as they fall now (top half) and as they fell before (bottom half) to out/ragdoll_<reaction>.png (run from the repository root).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out
timeout 300 xvfb-run -a godot --path . --resolution 600x480 --fixed-fps 60 --script res://tools/ragdoll_strip.gd 2>&1 | grep -E "RAGDOLL|ERROR|SCRIPT" || true

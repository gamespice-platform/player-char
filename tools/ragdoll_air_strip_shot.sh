#!/usr/bin/env bash
# Films deaths off the ground, thrown and with a limb lost, now (top) and before (bottom), to out/air_<case>.png (run from the repository root).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p out
timeout 600 xvfb-run -a godot --path . --resolution 600x520 --fixed-fps 60 --script res://tools/ragdoll_air_strip.gd 2>&1 | grep -E "RAGDOLL|ERROR|SCRIPT|at:" || true

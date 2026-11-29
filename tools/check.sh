#!/usr/bin/env bash
# Headless sanity check: import project, parse all scripts, run tests.
# Usage: tools/check.sh   (from repo root)
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
echo "== import =="
"$GODOT" --headless --path . --import 2>&1 | grep -E "ERROR|SCRIPT ERROR|Parse Error" && { echo "import errors"; exit 1; } || true
echo "== tests =="
"$GODOT" --headless --path . -s res://tests/run_tests.gd
echo "== smoke run (main scene, 60 frames) =="
out="$("$GODOT" --headless --path . --quit-after 60 2>&1)"
echo "$out" | tail -n 5
if echo "$out" | grep -qE "SCRIPT ERROR|Parse Error|ERROR:"; then echo "runtime errors"; exit 1; fi
echo "== naval UI (headless) =="
"$GODOT" --headless --path . -s res://tests/e2e_naval_ui.gd 2>&1 | grep "E2E naval" | tail -n 3 \
	| tee /dev/stderr | grep -q "E2E naval: OK" || { echo "naval UI broken"; exit 1; }
echo "== naval battle from the map (headless) =="
"$GODOT" --headless --path . -s res://tests/e2e_naval_battle.gd 2>&1 | grep "E2E naval battle" | tail -n 3 \
	| tee /dev/stderr | grep -q "E2E naval battle: OK" || { echo "naval battle broken"; exit 1; }
if command -v xvfb-run >/dev/null; then
	echo "== touch in a battle (xvfb) =="
	xvfb-run -a "$GODOT" --path . --rendering-driver opengl3 -s "$PWD/tests/e2e_battle_touch.gd" 2>&1 | grep "E2E" \
		| tee /dev/stderr | grep -q "E2E touch: OK" || { echo "battle touch broken"; exit 1; }
fi
echo "ALL OK"

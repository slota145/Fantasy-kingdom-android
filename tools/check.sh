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
echo "ALL OK"

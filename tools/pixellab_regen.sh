#!/bin/bash
# Rebuilds the battle sheets of PixelLab units from tools/pixellab_units.tsv (downloads each character first).
# Usage: tools/pixellab_regen.sh [unit ...]   (no units = all of them)
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
grep -v '^#' tools/pixellab_units.tsv | while IFS=$'\t' read -r unit id attack hit event feet idle; do
	if [ $# -gt 0 ] && ! printf '%s\n' "$@" | grep -qx "$unit"; then continue; fi
	mkdir -p "$tmp/$unit"
	curl -sfL --retry 3 -o "$tmp/$unit.zip" "https://api.pixellab.ai/mcp/characters/$id/download"
	unzip -qo "$tmp/$unit.zip" -d "$tmp/$unit"
	args=(--idle "${idle:-idle}" --attack "$attack" --hit "$hit" --windup $((hit > 2 ? hit - 2 : hit - 1)) --event "$event")
	[ "$feet" != "-" ] && args+=(--feet "$feet")
	python3 tools/pixellab_sheet.py "$tmp/$unit" "assets/pixellab/${unit}_battle" "${unit}_battle" "${args[@]}"
done

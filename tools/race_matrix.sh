#!/usr/bin/env bash
# Race balance matrix: every pair of races fights N AI duels (tools/battle_ai_duel.gd, level 1 vs 1, sides swapped);
# prints the wins of the first race per pair and each race's total win rate.
# Usage: tools/race_matrix.sh [battles=30] [extra env, e.g. PERKS_OFF=1 or HOME_SIDE=B]
#   PERKS_OFF=1 tools/race_matrix.sh 30     # without race perks
#   HOME_RACE=dwarves tools/race_matrix.sh 30   # dwarves defend their own province (home perks)
set -u
N=${1:-30}
RACES=(light orcs undead elves demons dwarves stormwings tidefolk prismborn)
OUT=$(mktemp -d)
pairs=()
for ((i = 0; i < ${#RACES[@]}; i++)); do
	for ((j = i + 1; j < ${#RACES[@]}; j++)); do
		pairs+=("${RACES[$i]}:${RACES[$j]}")
	done
done
run() { godot --headless --path . -s "$PWD/tools/battle_ai_duel.gd" -- 1 1 "$N" "$1" 2>/dev/null | grep -a "^battle" > "$OUT/$1.txt"; }
export -f run; export N OUT
printf '%s\n' "${pairs[@]}" | xargs -P "$(nproc)" -I{} bash -c 'run {}'
declare -A won games
for p in "${pairs[@]}"; do
	a=${p%%:*}; b=${p##*:}
	# battle_ai_duel: the first race is always team 0 (only the AI levels swap sides)
	wa=$(grep -c "winner=0" "$OUT/$p.txt" || true)
	echo "$p: $a won $wa/$N"
	won[$a]=$(( ${won[$a]:-0} + wa )); won[$b]=$(( ${won[$b]:-0} + N - wa ))
	games[$a]=$(( ${games[$a]:-0} + N )); games[$b]=$(( ${games[$b]:-0} + N ))
done
for r in "${RACES[@]}"; do
	echo "$r: $(( 100 * ${won[$r]} / ${games[$r]} ))%"
done
rm -rf "$OUT"

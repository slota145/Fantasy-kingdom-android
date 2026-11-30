#!/usr/bin/env bash
# Downloads the sounds listed in tools/audio_sources.tsv (PixelLab library) and turns them into game files:
#   sfx   -> assets/audio/sfx/<id>.ogg    mono, leading silence trimmed, loudness -16 LUFS
#   amb   -> assets/audio/sfx/<id>.ogg    stereo, seamless loop (tail cross-faded into the head), -20 LUFS
#   sting -> assets/audio/music/<id>.ogg  first 14 s with a fade-out, -16 LUFS
#   music -> assets/audio/music/<id>.ogg  cut at loop_end (column 5 = loop_start, 6 = loop_end), -18 LUFS
# Usage: tools/import_audio.sh [id ...]      (no ids = all). Needs curl + ffmpeg with libvorbis.
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
want=" $* "

while IFS=$'\t' read -r id kind url notes loop_start loop_end; do
	[[ -z "$id" || "$id" == \#* ]] && continue
	[[ $# -gt 0 && "$want" != *" $id "* ]] && continue
	src="$TMP/$id.${url##*.}"
	curl -sfL --retry 3 -o "$src" "$url"
	case "$kind" in
	sfx)
		out="assets/audio/sfx/$id.ogg"
		ffmpeg -nostdin -loglevel error -y -i "$src" -af "silenceremove=start_periods=1:start_threshold=-55dB,loudnorm=I=-16:TP=-1.5:LRA=11" \
			-ar 44100 -ac 1 -c:a libvorbis -q:a 4 "$out" ;;
	amb)
		out="assets/audio/sfx/$id.ogg"
		ffmpeg -nostdin -loglevel error -y -i "$src" -i "$src" -filter_complex \
			"[0:a]atrim=1,asetpts=PTS-STARTPTS[body];[1:a]atrim=0:1,asetpts=PTS-STARTPTS[head];[body][head]acrossfade=d=1:c1=tri:c2=tri,loudnorm=I=-20:TP=-2" \
			-ar 44100 -ac 2 -c:a libvorbis -q:a 3 "$out" ;;
	sting)
		out="assets/audio/music/$id.ogg"
		ffmpeg -nostdin -loglevel error -y -i "$src" -af "atrim=0:14,afade=t=out:st=11:d=3,loudnorm=I=-16:TP=-1.5" \
			-ar 44100 -ac 2 -c:a libvorbis -q:a 4 "$out" ;;
	music)
		out="assets/audio/music/$id.ogg"
		ffmpeg -nostdin -loglevel error -y -i "$src" -af "atrim=0:${loop_end},volume=0dB" -ar 44100 -ac 2 -c:a libvorbis -q:a 3 "$TMP/raw.ogg"
		# one gain for the whole file (no dynamic loudnorm): keeps the loop seam intact
		gain=$(ffmpeg -nostdin -hide_banner -i "$TMP/raw.ogg" -af ebur128=framelog=quiet -f null - 2>&1 | awk '/^ +I:/{print -18-$2; exit}')
		ffmpeg -nostdin -loglevel error -y -i "$src" -af "atrim=0:${loop_end},volume=${gain}dB" -ar 44100 -ac 2 -c:a libvorbis -q:a 3 "$out" ;;
	*) echo "unknown kind $kind for $id" >&2; exit 1 ;;
	esac
	printf '%-16s %-6s %s\n' "$id" "$kind" "$(du -h "$out" | cut -f1)"
done < tools/audio_sources.tsv

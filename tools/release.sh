#!/usr/bin/env bash
# Publishes a game update as a GitHub release that the in-game updater (UpdateService) picks up.
#
#   tools/release.sh [--apk] "<notes in Polish>" "<notes in English>"
#
# Every release: bumps fantasy_kingdom/build, exports game.pck (all content) and the full APK,
# writes update.json, commits + pushes, creates release "build-N" with the three files.
# --apk: this release changes something the APK owns (project.godot settings or autoload list,
#        export_presets.cfg / Android permissions, scripts/autoload/updater.gd, Godot version):
#        players must install the new APK; the game sends them to it.
set -euo pipefail
cd "$(dirname "$0")/.."
NEEDS_APK=0
if [ "${1:-}" = "--apk" ]; then NEEDS_APK=1; shift; fi
NOTES_PL="${1:?notes in Polish}"
NOTES_EN="${2:?notes in English}"
REPO="slota145/Fantasy-kingdom-android"

BUILD=$(( $(sed -n 's/^build=\([0-9]*\)$/\1/p' project.godot) + 1 ))
APK_BUILD=$(sed -n 's/^apk_build=\([0-9]*\)$/\1/p' project.godot)
if [ "$NEEDS_APK" = 1 ]; then APK_BUILD=$BUILD; fi
sed -i "s/^build=[0-9]*$/build=$BUILD/; s/^apk_build=[0-9]*$/apk_build=$APK_BUILD/" project.godot
# the APK's version code must grow with every APK so Android installs it over the old one
sed -i "s/^version\/code=[0-9]*$/version\/code=$BUILD/; s/^version\/name=\".*\"$/version\/name=\"0.1.$BUILD\"/" export_presets.cfg
echo "== release build $BUILD (min APK $APK_BUILD)"

tools/check.sh
OUT=build/release/$BUILD
mkdir -p "$OUT"
godot --headless --path . --export-pack "Android" "$OUT/game.pck" 2>&1 | grep -E "^ERROR" && exit 1 || true
godot --headless --path . --export-debug "Android" "$OUT/fantasy-kingdom.apk" 2>&1 | grep -E "^ERROR" && exit 1 || true
SHA=$(sha256sum "$OUT/game.pck" | cut -d' ' -f1)
SIZE=$(stat -c %s "$OUT/game.pck")
TAG="build-$BUILD"
BASE="https://github.com/$REPO/releases/download/$TAG"
python3 - "$OUT/update.json" "$BUILD" "$APK_BUILD" "$BASE" "$SHA" "$SIZE" "$NOTES_PL" "$NOTES_EN" <<'PY'
import json, sys
out, build, apk, base, sha, size, pl, en = sys.argv[1:]
json.dump({"build": int(build), "min_apk": int(apk), "pck_url": base + "/game.pck", "apk_url": base + "/fantasy-kingdom.apk",
           "sha256": sha, "size": int(size), "notes": {"pl": pl, "en": en}}, open(out, "w"), ensure_ascii=False, indent=1)
PY

BRANCH=$(git rev-parse --abbrev-ref HEAD)
git add project.godot export_presets.cfg
git commit -q -m "Release build $BUILD" -m "$NOTES_EN"
git push -q origin "$BRANCH"
SHA_COMMIT=$(git rev-parse HEAD)
BODY=$(printf '%s\n\n%s\n\nmin APK: %s' "$NOTES_PL" "$NOTES_EN" "$APK_BUILD")
RID=$(gh api -X POST "repos/$REPO/releases" -f tag_name="$TAG" -f target_commitish="$SHA_COMMIT" \
	-f name="Build $BUILD" -f body="$BODY" --jq .id)
for f in update.json game.pck fantasy-kingdom.apk; do
	gh api -X POST -H "Content-Type: application/octet-stream" \
		"https://uploads.github.com/repos/$REPO/releases/$RID/assets?name=$f" --input "$OUT/$f" --jq .browser_download_url
done
echo "== published $TAG"

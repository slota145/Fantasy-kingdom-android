#!/usr/bin/env bash
# Publishes a game update that the in-game updater (UpdateService) picks up.
#
#   tools/release.sh [--apk] "<notes in Polish>" "<notes in English>"
#
# Bumps fantasy_kingdom/build (and the APK version code), writes release/notes.json, runs tools/check.sh,
# commits "Release build N" and pushes. GitHub Actions (.github/workflows/release.yml) then exports
# game.pck + APK, writes update.json and creates release "build-N".
# --apk: this release changes something the APK owns (project.godot settings or autoload list,
#        export_presets.cfg / Android permissions, scripts/autoload/updater.gd, Godot version):
#        players must install the new APK; the game sends them to it.
set -euo pipefail
cd "$(dirname "$0")/.."
NEEDS_APK=0
if [ "${1:-}" = "--apk" ]; then NEEDS_APK=1; shift; fi
NOTES_PL="${1:?notes in Polish}"
NOTES_EN="${2:?notes in English}"

BUILD=$(( $(sed -n 's/^build=\([0-9]*\)$/\1/p' project.godot) + 1 ))
APK_BUILD=$(sed -n 's/^apk_build=\([0-9]*\)$/\1/p' project.godot)
if [ "$NEEDS_APK" = 1 ]; then APK_BUILD=$BUILD; fi
sed -i "s/^build=[0-9]*$/build=$BUILD/; s/^apk_build=[0-9]*$/apk_build=$APK_BUILD/" project.godot
# the APK's version code must grow with every APK so Android installs it over the old one
sed -i "s/^version\/code=[0-9]*$/version\/code=$BUILD/; s/^version\/name=\".*\"$/version\/name=\"0.1.$BUILD\"/" export_presets.cfg
mkdir -p release
python3 - "$BUILD" "$APK_BUILD" "$NOTES_PL" "$NOTES_EN" <<'PY'
import json, sys
build, apk, pl, en = sys.argv[1:]
json.dump({"build": int(build), "min_apk": int(apk), "notes": {"pl": pl, "en": en}},
          open("release/notes.json", "w"), ensure_ascii=False, indent=1)
PY
echo "== release build $BUILD (min APK $APK_BUILD)"
tools/check.sh
BRANCH=$(git rev-parse --abbrev-ref HEAD)
git add project.godot export_presets.cfg release/notes.json
git commit -q -m "Release build $BUILD" -m "$NOTES_EN"
git push -q origin "$BRANCH"
echo "== pushed; GitHub Actions builds and publishes build-$BUILD:"
echo "   https://github.com/slota145/Fantasy-kingdom-android/actions"

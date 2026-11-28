# Budowanie na Androida

Stan na 2026-11-28: w kontenerze cloud jest **tylko silnik Godot 4.7.2** — brak export templates,
Android SDK i keystore'a, więc APK nie da się jeszcze zbudować tutaj. `export_presets.cfg` jest gotowy
(presety: Android, Linux, Windows Desktop).

## Co trzeba doinstalować (jednorazowo)

1. **Export templates 4.7.2** → `~/.local/share/godot/export_templates/4.7.2.stable/`
   (plik `Godot_v4.7.2-stable_export_templates.tpz` z oficjalnej strony/GitHub releases Godota; to zip).
2. **JDK 17** i **Android SDK** (platform-tools, build-tools, platforms; `sdkmanager`).
   W edytorze: Editor Settings → Export → Android → `java_sdk_path`, `android_sdk_path`.
   Headless: ustaw je w `~/.config/godot/editor_settings-4.7.tres` albo zmiennymi
   `GODOT_ANDROID_KEYSTORE_DEBUG_PATH`/`..._USER`/`..._PASSWORD`.
3. **Debug keystore**:
   ```bash
   keytool -keyalg RSA -genkeypair -alias androiddebugkey -keypass android \
     -keystore debug.keystore -storepass android -dname "CN=Android Debug,O=Android,C=US" -validity 9999
   ```
   Keystore'y NIE trafiają do gita (`.gitignore`). Release keystore trzyma tylko właściciel projektu.

## Komendy

```bash
godot --headless --path . --export-debug "Android" build/android/fantasy-kingdom.apk
adb install -r build/android/fantasy-kingdom.apk   # na telefonie z włączonym debugowaniem USB
```

Release do Google Play wymaga `.aab` (`gradle_build/use_gradle_build=true`, `export_format=1`) — zrobimy później.

## PC

Presety „Linux” i „Windows Desktop” są gotowe; potrzebują tylko export templates.

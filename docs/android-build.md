# Budowanie na Androida

Stan na 2026-11-28: APK buduje się w kontenerze cloud. Skrypt startowy środowiska „Default” instaluje wszystko
automatycznie przy starcie nowej sesji (~2 min). Poniższe kroki są na wypadek innego środowiska / ręcznej naprawy. `export_presets.cfg` jest gotowy
(presety: Android, Linux, Windows Desktop).

## Szybki setup w kontenerze cloud (sprawdzony)

```bash
# 1. export templates (1.3 GB)
mkdir -p ~/.local/share/godot/export_templates/4.7.2.stable /opt/android-sdk
curl -sSLf -o /tmp/tpl.tpz https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz
unzip -q /tmp/tpl.tpz -d /tmp/tpl && mv /tmp/tpl/templates/* ~/.local/share/godot/export_templates/4.7.2.stable/ && rm -rf /tmp/tpl /tmp/tpl.tpz
# 2. Android SDK (JDK 21 jest w kontenerze i działa)
cd /opt/android-sdk && curl -sSLf -o c.zip https://dl.google.com/android/repository/commandlinetools-linux-13114758_latest.zip
unzip -q c.zip && mkdir -p cmdline-tools/latest && mv cmdline-tools/bin cmdline-tools/lib cmdline-tools/NOTICE.txt cmdline-tools/source.properties cmdline-tools/latest/ && rm c.zip
yes | cmdline-tools/latest/bin/sdkmanager --sdk_root=/opt/android-sdk --licenses
cmdline-tools/latest/bin/sdkmanager --sdk_root=/opt/android-sdk "platform-tools" "platforms;android-35"
cmdline-tools/latest/bin/sdkmanager --sdk_root=/opt/android-sdk "build-tools;35.0.0"   # osobno — w jednym wywołaniu potrafi się pominąć
# 3. ustawienia edytora (tworzy je pierwsze uruchomienie edytora; debug keystore Godot generuje sam)
cd - && godot --headless --editor --quit --path .
sed -i 's#export/android/android_sdk_path = .*#export/android/android_sdk_path = "/opt/android-sdk"#' ~/.config/godot/editor_settings-4.7.tres
# 4. build
mkdir -p build/android && godot --headless --path . --export-debug "Android" build/android/fantasy-kingdom-debug.apk
```

Wyeksportowana gra nie przyjmuje ścieżki sceny z linii poleceń — do testów służą argumenty użytkownika,
np. `-- --benchmark --quit-after-bench` (obsługuje je `scenes/main/boot.gd`).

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

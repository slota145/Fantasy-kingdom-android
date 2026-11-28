# Aktualizacje gry (bez instalowania nowego APK)

## Jak to działa

1. Każde wydanie to **GitHub Release** `build-N` w publicznym repo z trzema plikami:
   `update.json` (manifest), `game.pck` (cała zawartość gry: skrypty, sceny, grafiki, tłumaczenia), `fantasy-kingdom.apk`.
2. Gra (`scripts/autoload/update_service.gd`) czyta `releases/latest/download/update.json` — automatycznie przy
   wejściu do menu (przycisk „Aktualizacje (nowa!)”) i na ekranie **Aktualizacje**.
3. Gdy `build` w manifeście > bieżący build: pobiera `game.pck` do `user://update.pck.part`, sprawdza SHA-256,
   zmienia nazwę na `user://update.pck` i zapisuje `user://update.json`.
4. Przy następnym starcie **pierwszy autoload `Updater`** (`scripts/autoload/updater.gd`) wczytuje paczkę
   (`ProjectSettings.load_resource_pack(..., replace_files=true)`) **zanim** załadują się pozostałe autoloady i sceny,
   po czym przeładowuje tłumaczenia. Sprawdzone (Linux export): podmieniają się skrypty autoloadów, sceny,
   tłumaczenia, działają nowe `class_name`.
5. Restart: przycisk „Uruchom ponownie” (`OS.set_restart_on_exit`); jeśli platforma nie restartuje sama,
   gracz po prostu otwiera grę jeszcze raz.

Numery w `project.godot` → `[fantasy_kingdom]`:
- `build` — numer zawartości, rośnie z każdym wydaniem,
- `apk_build` — najstarszy APK, z którym działa ta zawartość (= build, w którym ostatnio wymagano nowego APK).

Paczka starsza niż zainstalowany APK (gracz zainstalował nowszy APK) albo wymagająca nowszego APK jest usuwana przy starcie.

## Kiedy wymagany jest nowy APK (`tools/release.sh --apk`)

Paczka NIE zmienia rzeczy, które APK czyta przed nią:
- `project.godot` (ustawienia, **lista autoloadów**, lista plików tłumaczeń, input map, główna scena),
- `export_presets.cfg` (uprawnienia Androida, ikona, nazwa pakietu),
- `scripts/autoload/updater.gd` (zawsze działa z APK),
- wersja silnika Godot.

Wszystko inne (kod gry, sceny, grafiki, dane, teksty, nowe pliki i klasy) idzie zwykłą aktualizacją.

## Wydanie (agent — właściciel dał ogólną zgodę na publikowanie wydań, 2026-11-28)

```bash
tools/release.sh "Opis zmian po polsku" "Changes in English"          # zwykła aktualizacja
tools/release.sh --apk "Opis zmian po polsku" "Changes in English"    # wymaga nowego APK
```
Skrypt: podbija `build` (i `apk_build` z `--apk`, oraz `version/code` APK), zapisuje `release/notes.json`,
uruchamia `tools/check.sh`, robi commit „Release build N” i push. Resztę robi **GitHub Actions**
(`.github/workflows/release.yml`, ustawione za zgodą właściciela): instaluje Godota, eksportuje `game.pck` + APK
(podpisany kluczem `android/debug.keystore`), liczy SHA-256, zapisuje `update.json` i tworzy release `build-N`.
Sesja agenta nie może tworzyć wydań przez API — robi to workflow z `GITHUB_TOKEN`.
Postęp: https://github.com/slota145/Fantasy-kingdom-android/actions

Każdy APK (agent, CI) musi być podpisany tym samym kluczem `android/debug.keystore`, inaczej Android nie zainstaluje
go na starszej wersji. Lokalnie: skopiuj go do `~/.local/share/godot/keystores/debug.keystore`
albo ustaw `GODOT_ANDROID_KEYSTORE_DEBUG_PATH/_USER/_PASSWORD` (`androiddebugkey` / `android`).

## Test lokalny (bez publikowania)

```bash
# serwer z update.json + game.pck na 127.0.0.1:8765, potem:
FK_UPDATE_URL=http://127.0.0.1:8765/update.json godot --headless --path . -s res://tests/e2e_update.gd
<wyeksportowana gra> --headless -- --print-build     # wypisuje BUILD n APK m (po pobraniu: nowy build)
```

## Bezpieczeństwo

Paczka to kod wykonywany przez grę — pobierana tylko po HTTPS z wydań tego repo i weryfikowana SHA-256 z manifestu.
Kto ma prawo publikować wydania w repo, ten może zmienić grę u graczy — chroń konto GitHub (2FA).

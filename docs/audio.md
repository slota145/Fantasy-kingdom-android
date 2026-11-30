# Dźwięk i muzyka

**Styl (decyzja 2026-11-30):** bajkowa orkiestra — smyczki, flety, harfa, dzwonki; w bitwie bębny i rogi.
Źródło: PixelLab (`create_music`, `make_music_loop`, `create_sound_effect`, plan Tier 2 właściciela).

## Jak to działa
- `scripts/audio/sound.gd` (`Sound`) — węzeł tworzony przez autoload `Settings` (bez zmiany listy autoloadów
  w `project.godot`, więc wchodzi zwykłą aktualizacją). Szyny `Music` i `Sfx` tworzone w kodzie.
  - `Sound.play(&"coins")`, `Sound.music(&"battle")` (przenikanie 1,2 s), `Sound.level(&"battle_clamor", 0..1)` (pętle tła),
    `Sound.cues(AudioMix.battle_cues(...))` (bitwa).
  - Muzyka sceny sama z `scene_music` w `data/audio.json` (sygnał `SceneTree.scene_changed`).
  - Każdy przycisk (`BaseButton`) klika `ui_click`; meta `silent` na przycisku wyłącza klik.
  - W trybie headless (testy, narzędzia) nic nie gra — odtwarzanie żywe przy wyjściu Godot zgłasza jako wyciek.
- `scripts/core/audio_mix.gd` (`AudioMix`) — czysta logika: krzywa głośności suwaka, warianty bez powtórek, cooldowny,
  głośność tłumu (`crowd_db`), poziom wrzawy, mapowanie zdarzeń bitwy na dźwięki. Testy: `tests/test_audio.gd`.
- Bitwa: `BattleSim` liczy `snd_melee` / `snd_shots` / `snd_machines` w ticku; `battle.gd` czyta je po kroku (jak
  `fx_events`). Pojedyncze trafienia strzał nie mają dźwięku (setki na sekundę) — tylko salwy, wybuchy, bramy, czary.
- Głośność: `Settings.music_volume` / `sfx_volume` (0..1, `user://settings.cfg` [audio]); suwaki `SoundSettings`
  w menu głównym (przycisk „Dźwięk”) i w menu gry na mapie.

## Pliki i nowe dźwięki
- `data/audio.json` — katalog: plik(i), `volume_db`, `cooldown`, `pitch` (losowa zmiana wysokości ±), dla muzyki `loop_start`.
- `tools/audio_sources.tsv` — lista źródeł (URL z biblioteki PixelLab), `tools/import_audio.sh [id...]` — pobiera
  i konwertuje do OGG: sfx mono −16 LUFS (ucięta cisza na początku), `amb` pętla bez szwu (koniec przenikany w początek),
  `sting` 14 s z wyciszeniem, `music` ucięta na `loop_end` (kol. 6), `loop_start` (kol. 5) → `data/audio.json`.
- Nowy dźwięk: `create_sound_effect` → `get_sound_effect` (URL) → wiersz w TSV → `tools/import_audio.sh id` → wpis w
  `data/audio.json` → `Sound.play(&"id")`. Test `test_every_catalog_file_exists` pilnuje plików.
- Muzyka: 2 wersje (take) na zamówienie; użyta take 1, ID drugiej w TSV (właściciel może chcieć zamienić).
- Koszt pierwszego zestawu: ~6 utworów × 10 + 4 pętle × 4 + ~25 efektów ≈ 120 generacji.

## Do zrobienia / pomysły
- Ocena na telefonie: głośności (`volume_db` w katalogu), czy wrzawa bitwy nie męczy, czy kliknięcia nie za głośne.
- Muzyka per rasa / tematy dla oblężeń, ambient mapy (ptaki, wiatr), dźwięki jednostek (rżenie koni, ryk smoka).

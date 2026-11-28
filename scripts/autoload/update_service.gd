extends Node
## In-game updates without reinstalling the APK.
##
## Each release on GitHub (tools/release.sh) carries `update.json`, `game.pck` (all scripts, scenes,
## assets, translations) and the full APK. The game reads the manifest of the latest release; when its
## content build is newer it downloads the pack to user://, verifies its SHA-256, and the Updater autoload
## loads it on the next start. When a release needs a newer APK (min_apk), the player is sent to the APK.

signal state_changed(state: State)

enum State { IDLE, CHECKING, UP_TO_DATE, AVAILABLE, NEEDS_APK, DOWNLOADING, READY, ERROR }

const REPO := "slota145/Fantasy-kingdom-android"
const MANIFEST_URL := "https://github.com/" + REPO + "/releases/latest/download/update.json"
const PART := "user://update.pck.part"

var state: State = State.IDLE
var manifest: Dictionary = {}
var error_text: String = ""

var _http: HTTPRequest


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 30.0
	_http.max_redirects = 8   # release assets redirect to GitHub's storage host
	_http.use_threads = true
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


## Content build the game runs now (from the loaded update, else from the APK).
func current_build() -> int:
	return maxi(Updater.loaded_build, int(ProjectSettings.get_setting("fantasy_kingdom/build", 0)))


func apk_build() -> int:
	return int(ProjectSettings.get_setting("fantasy_kingdom/apk_build", 1))


func check() -> void:
	if state == State.CHECKING or state == State.DOWNLOADING:
		return
	_http.download_file = ""
	# FK_UPDATE_URL: point the game at another manifest (local end-to-end tests)
	var url := OS.get_environment("FK_UPDATE_URL")
	var err := _http.request(url if url != "" else MANIFEST_URL)
	if err != OK:
		_fail("request %d" % err)
		return
	_set_state(State.CHECKING)


func download() -> void:
	if state != State.AVAILABLE:
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PART))
	_http.download_file = PART
	var err := _http.request(manifest["pck_url"])
	if err != OK:
		_fail("request %d" % err)
		return
	_set_state(State.DOWNLOADING)


## 0..1 while downloading.
func progress() -> float:
	var total := _http.get_body_size()
	if total <= 0:
		total = int(manifest.get("size", 0))
	return clampf(float(_http.get_downloaded_bytes()) / maxf(total, 1.0), 0.0, 1.0)


func size_mb() -> float:
	return float(manifest.get("size", 0)) / 1048576.0


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if state == State.CHECKING and result == HTTPRequest.RESULT_SUCCESS and code == 404:
		_set_state(State.UP_TO_DATE)   # nothing published yet
		return
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("HTTP %d / %d" % [result, code])
		return
	if state == State.CHECKING:
		var data: Variant = JSON.parse_string(body.get_string_from_utf8())
		if not (data is Dictionary and data.has("build") and data.has("pck_url")):
			_fail("bad manifest")
			return
		manifest = data
		if int(manifest["build"]) <= current_build():
			_set_state(State.UP_TO_DATE)
		elif int(manifest.get("min_apk", 1)) > apk_build():
			_set_state(State.NEEDS_APK)
		else:
			_set_state(State.AVAILABLE)
	elif state == State.DOWNLOADING:
		_finish_download()


func _finish_download() -> void:
	var part := ProjectSettings.globalize_path(PART)
	if FileAccess.get_sha256(PART) != String(manifest.get("sha256", "")):
		DirAccess.remove_absolute(part)
		_fail("checksum")
		return
	var pack := ProjectSettings.globalize_path(Updater.PACK)
	DirAccess.remove_absolute(pack)
	if DirAccess.rename_absolute(part, pack) != OK:
		_fail("rename")
		return
	var meta := FileAccess.open(Updater.META, FileAccess.WRITE)
	meta.store_string(JSON.stringify({"build": int(manifest["build"]), "min_apk": int(manifest.get("min_apk", 1))}))
	meta.close()
	_set_state(State.READY)


## Restarts where the platform allows it; otherwise the player opens the game again.
func restart() -> void:
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()


func open_apk_page() -> void:
	OS.shell_open(String(manifest.get("apk_url", "https://github.com/" + REPO + "/releases/latest")))


func _fail(why: String) -> void:
	error_text = why
	push_warning("UpdateService: " + why)
	_set_state(State.ERROR)


func _set_state(s: State) -> void:
	state = s
	state_changed.emit(s)

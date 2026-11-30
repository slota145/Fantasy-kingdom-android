extends Control
## Game updates screen: current version, check, download with progress, restart / get the new APK.

@onready var _version: Label = %VersionLabel
@onready var _status: Label = %StatusLabel
@onready var _notes: Label = %NotesLabel
@onready var _progress: ProgressBar = %Progress
@onready var _action: Button = %ActionButton


func _ready() -> void:
	$Background.visible = false
	UiTheme.add_backdrop(self, 0.7)
	%BackButton.pressed.connect(func() -> void: get_tree().change_scene_to_file(Scenes.MAIN_MENU))
	_action.pressed.connect(_on_action)
	UpdateService.state_changed.connect(_on_state)
	EventBus.locale_changed.connect(func(_l: String) -> void: _refresh())
	if UpdateService.state in [UpdateService.State.IDLE, UpdateService.State.ERROR, UpdateService.State.UP_TO_DATE]:
		UpdateService.check()
	_refresh()


func _process(_delta: float) -> void:
	if UpdateService.state == UpdateService.State.DOWNLOADING:
		_progress.value = UpdateService.progress()
		_status.text = tr("UPD_DOWNLOADING") % int(UpdateService.progress() * 100.0)


func _on_state(_s: int) -> void:
	_refresh()


func _refresh() -> void:

	var st: int = UpdateService.state
	_version.text = tr("UPD_VERSION") % [UpdateService.current_build(), UpdateService.apk_build()]
	_progress.visible = st == UpdateService.State.DOWNLOADING
	_action.visible = true
	_action.disabled = false
	match st:
		UpdateService.State.IDLE, UpdateService.State.CHECKING:
			_status.text = tr("UPD_CHECKING")
			_action.text = tr("UPD_CHECK")
			_action.disabled = true
		UpdateService.State.UP_TO_DATE:
			_status.text = tr("UPD_UP_TO_DATE")
			_action.text = tr("UPD_CHECK")
		UpdateService.State.AVAILABLE:
			_status.text = tr("UPD_AVAILABLE") % [int(UpdateService.manifest["build"]), UpdateService.size_mb()]
			_action.text = tr("UPD_DOWNLOAD")
		UpdateService.State.NEEDS_APK:
			_status.text = tr("UPD_NEEDS_APK")
			_action.text = tr("UPD_GET_APK")
		UpdateService.State.DOWNLOADING:
			_action.visible = false
		UpdateService.State.READY:
			_status.text = tr("UPD_READY")
			_action.text = tr("UPD_RESTART")
		UpdateService.State.ERROR:
			_status.text = tr("UPD_ERROR") % UpdateService.error_text
			_action.text = tr("UPD_CHECK")
	var notes := _notes_text()
	_notes.text = "" if notes == "" else tr("UPD_NOTES") + "\n" + notes
	_notes.visible = notes != "" and st in [UpdateService.State.AVAILABLE, UpdateService.State.NEEDS_APK, UpdateService.State.DOWNLOADING, UpdateService.State.READY]


func _notes_text() -> String:
	var n: Variant = UpdateService.manifest.get("notes", {})
	if n is Dictionary:
		return String(n.get(Settings.locale, n.get("en", "")))
	return ""


func _on_action() -> void:

	match UpdateService.state:
		UpdateService.State.AVAILABLE:
			UpdateService.download()
		UpdateService.State.NEEDS_APK:
			UpdateService.open_apk_page()
		UpdateService.State.READY:
			UpdateService.restart()
		_:
			UpdateService.check()

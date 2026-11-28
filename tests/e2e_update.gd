extends SceneTree
## End-to-end check of UpdateService against a local server (not part of run_tests.gd: needs a server).
## FK_UPDATE_URL=http://127.0.0.1:8765/update.json godot --headless --path . -s res://tests/e2e_update.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var svc: Node = root.get_node("UpdateService")
	svc.check()
	while svc.state == svc.State.CHECKING:
		await process_frame
	print("E2E after check: ", svc.State.keys()[svc.state], " ", svc.manifest.get("build"))
	if svc.state != svc.State.AVAILABLE:
		quit(1)
		return
	svc.download()
	while svc.state == svc.State.DOWNLOADING:
		await process_frame
	print("E2E after download: ", svc.State.keys()[svc.state], " ", svc.error_text)
	quit(0 if svc.state == svc.State.READY else 1)

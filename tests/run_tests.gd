extends SceneTree
## Minimal headless test runner (no addon needed).
## Run: godot --headless --path . -s res://tests/run_tests.gd
## Every file tests/test_*.gd must extend RefCounted and expose methods named test_*.
## A test fails by returning a non-empty String (the failure message).

func _initialize() -> void:
	var failed := 0
	var passed := 0
	var dir := DirAccess.open("res://tests")
	for file in dir.get_files():
		if not (file.begins_with("test_") and file.ends_with(".gd")):
			continue
		var suite: RefCounted = load("res://tests/" + file).new()
		for m in suite.get_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			var err: Variant = suite.call(name)
			if err is String and err != "":
				failed += 1
				printerr("FAIL %s::%s — %s" % [file, name, err])
			else:
				passed += 1
				print("ok   %s::%s" % [file, name])
	print("\n%d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)

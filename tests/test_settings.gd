extends RefCounted

const SettingsScript := preload("res://scripts/autoload/settings.gd")
const TMP := "user://test_settings.cfg"


func _make() -> Node:
	var s: Node = SettingsScript.new()
	s.path = TMP
	return s


func test_no_file_means_no_locale() -> String:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	var s := _make()
	s.load_settings()
	var ok: bool = not s.has_locale()
	s.free()
	return "" if ok else "fresh install must show the language picker"


func test_locale_roundtrip() -> String:
	var s := _make()
	s.locale = "pl"
	s.save_settings()
	var s2 := _make()
	s2.load_settings()
	var ok: bool = s2.locale == "pl" and s2.has_locale()
	s.free()
	s2.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))
	return "" if ok else "saved locale should load back"


func test_next_locale_cycles() -> String:
	var s := _make()
	s.locale = "pl"
	var a: String = s.next_locale()
	s.locale = a
	var b: String = s.next_locale()
	s.free()
	return "" if a == "en" and b == "pl" else "expected pl→en→pl, got %s, %s" % [a, b]


func test_every_key_translated() -> String:
	var f := FileAccess.open("res://localization/translations.csv", FileAccess.READ)
	var header := f.get_csv_line()
	var missing: PackedStringArray = []
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 2 or row[0] == "":
			continue
		if row.size() > header.size():   # an unquoted comma split a text into an extra column
			missing.append("%s (too many columns: quote the text)" % row[0])
		for i in range(1, header.size()):
			if i >= row.size() or row[i].strip_edges() == "":
				missing.append("%s/%s" % [row[0], header[i]])
	return "" if missing.is_empty() else "missing translations: %s" % ", ".join(missing)

extends SceneTree
## Map generator preview (provinces in random colours): godot --headless --path . -s "$PWD/tools/map_preview.gd" -- <seed> <provinces> <continents|pangaea|islands> <out.png>
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var m := MapGenerator.generate({"seed": int(args[0]), "provinces": int(args[1]), "map_type": args[2], "continents": 3})
	var img := Image.create_empty(m.width, m.height, false, Image.FORMAT_RGB8)
	var cols := {}
	for p in m.province_count:
		cols[p] = Color.from_hsv(fmod(p * 0.618, 1.0), 0.5, 0.9)
	for y in m.height:
		for x in m.width:
			var p := m.cell[y * m.width + x]
			img.set_pixel(x, y, Color(0.2, 0.3, 0.6) if p < 0 else cols[p])
	img.resize(m.width * 3, m.height * 3, Image.INTERPOLATE_NEAREST)
	img.save_png(args[3])
	var masses := {}
	for l in m.landmass:
		masses[l] = true
	print("landmasses=", masses.size(), " routes=", m.sea_routes.size(), " provinces=", m.province_count)
	quit()

extends SceneTree
## Screenshot a scene (needs a display: xvfb-run on servers).
## xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tools/screenshot.gd -- <scene.tscn> <out.png> [locale] [frames]
## tools/ has .gdignore, so run it via an absolute path: -s "$PWD/tools/screenshot.gd".

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var scene_path := args[0]
	var out := args[1]
	if args.size() > 2:
		TranslationServer.set_locale(args[2])
	root.add_child((load(scene_path) as PackedScene).instantiate())
	var frames := int(args[3]) if args.size() > 3 else 10
	for i in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out)
	print("saved ", out)
	quit()

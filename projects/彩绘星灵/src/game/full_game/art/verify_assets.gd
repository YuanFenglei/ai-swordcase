extends SceneTree
## Standalone art import/render check, never loads or mutates gameplay saves.
var ids := [
	"fox",
	"fox_stage2",
	"fox_stage3",
	"fox_stage4",
	"bird",
	"ray",
	"squirrel",
	"turtle",
	"moth",
	"fusion",
	"hero",
	"chaos",
	"boss",
	"eco_red",
	"eco_yellow",
	"eco_blue",
	"eco_orange",
	"eco_green",
	"eco_purple"
]


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	root.size = Vector2i(1000, 800)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var background := ColorRect.new()
	background.color = Color("24293d")
	background.size = Vector2(1000, 800)
	root.add_child(background)
	var failures: Array[String] = []
	for i in ids.size():
		var path: String = "res://full_game/art/" + ids[i] + ".png"
		var texture = load(path)
		if not texture is Texture2D or texture.get_size() != Vector2(256, 256):
			failures.append(ids[i] + ": invalid imported texture")
			continue
		var image: Image = texture.get_image()
		if image.detect_alpha() == Image.ALPHA_NONE:
			failures.append(ids[i] + ": missing alpha")
		var tile := Sprite2D.new()
		tile.texture = texture
		tile.position = Vector2((i % 5) * 200 + 100, (i / 5) * 200 + 88)
		tile.scale = Vector2.ONE * (160.0 / 256.0)
		background.add_child(tile)
	var output: String = ProjectSettings.globalize_path("res://../../_local/planet-assets")
	DirAccess.make_dir_recursive_absolute(output)
	if DisplayServer.get_name() != "headless":
		for i in 4:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join("engine-assets.png"))
	var report := {
		"date": "2026-11-08",
		"engine": Engine.get_version_info().string,
		"texture_count": ids.size(),
		"failures": failures,
		"scope":
		"Imported static textures, dimensions, alpha and standalone render; not gameplay/mobile approval"
	}
	var file := FileAccess.open(output.path_join("engine-report.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	print(JSON.stringify(report))
	quit(0 if failures.is_empty() else 1)

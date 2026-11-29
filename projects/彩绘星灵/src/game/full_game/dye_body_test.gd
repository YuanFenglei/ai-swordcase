extends SceneTree
## Read-only dye presentation: restoration, burst hits, pause, settings and GPU pixels.
const Visual = preload("res://full_game/enemy_visual.gd")
var checks := 0
var failures: Array[String] = []
var visual: Node3D
var palette: ImageTexture
var sample := {
	"id": 70001,
	"archetype": "scraper",
	"pos": Vector2.ZERO,
	"hp": 70.0,
	"max_hp": 100.0,
	"ai_state": "approach",
	"clean_warn": 0.0
}


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func parameter(name: String) -> float:
	return float(visual.paint_material.get_shader_parameter(name))


func execute() -> void:
	var image := Image.create(256, 1, false, Image.FORMAT_RGBA8)
	for x in 256:
		image.set_pixel(
			x, 0, Color(0.93, 0.20, 0.28, 0.0) if x < 77 else Color(0.15, 0.55, 0.95, 0.8)
		)
	palette = ImageTexture.create_from_image(image)
	visual = Visual.new()
	root.add_child(visual)
	visual.setup("scraper", ThemeDB.fallback_font)
	var saved := sample.duplicate(true)
	visual.update_state(sample, palette, 10.0)
	check(is_equal_approx(parameter("coverage"), 0.30), "authority coverage remains HP-derived")
	check(
		is_equal_approx(parameter("display_coverage"), 0.30),
		"first observation restores existing dye immediately"
	)
	check(is_zero_approx(parameter("wet_amount")), "first observation never replays a wet flash")
	check(visual.dye_scale == Vector3.ONE, "first observation never replays impact")
	sample.hp = 30.0
	visual.update_state(sample, palette, 10.1)
	check(is_equal_approx(parameter("coverage"), 0.70), "damage authority is immediate")
	check(
		is_equal_approx(parameter("display_coverage"), 0.30),
		"new visible front begins at previous coverage"
	)
	visual.update_state(sample, palette, 10.19)
	check(
		absf(parameter("display_coverage") - 0.50) < 0.0001,
		"new dye advances over 0.18 simulation seconds"
	)
	check(visual.dye_scale != Vector3.ONE, "damage adds a local artwork impact")
	var frozen_coverage := parameter("display_coverage")
	var frozen_wet := parameter("wet_amount")
	var frozen_scale: Vector3 = visual.dye_scale
	var frozen_frame: int = visual.sprite.frame
	for i in 6:
		visual.update_state(sample, palette, 10.19)
	check(parameter("display_coverage") == frozen_coverage, "repeated renders freeze dye")
	check(parameter("wet_amount") == frozen_wet, "repeated renders freeze wet edge")
	check(
		visual.dye_scale == frozen_scale and visual.sprite.frame == frozen_frame,
		"pause freezes pose and impact"
	)
	check(visual.transform == Transform3D.IDENTITY, "impact never changes enemy position or facing")
	check(visual.sprite.offset == Vector2(0, 52), "foot anchor remains unchanged")
	sample.hp = 10.0
	visual.update_state(sample, palette, 10.20)
	check(
		parameter("display_coverage") >= frozen_coverage,
		"rapid second hit never retracts the front"
	)
	visual.update_state(sample, palette, 10.39)
	check(
		is_equal_approx(parameter("display_coverage"), 0.90),
		"rapid hits settle at latest HP-derived coverage"
	)
	visual.update_state(sample, palette, 10.70)
	check(
		visual.dye_scale == Vector3.ONE and is_zero_approx(parameter("wet_amount")),
		"impact and wet edge settle completely"
	)
	sample.hp = 60.0
	visual.update_state(sample, palette, 10.8)
	check(
		is_equal_approx(parameter("display_coverage"), 0.40),
		"HP restoration resets presentation immediately"
	)
	check(visual.dye_scale == Vector3.ONE, "HP restoration cancels old impact")
	sample.hp = 20.0
	visual.update_state(sample, palette, 11.0)
	visual.update_state(sample, palette, 11.04, Vector2.DOWN, [], {"reduce_flash": true})
	check(is_zero_approx(parameter("wet_amount")), "reduced flash disables wet brightening")
	visual.update_state(sample, palette, 11.04, Vector2.DOWN, [], {"low_fx": true})
	check(parameter("wet_amount") <= 0.35, "low effects bounds wet brightening")
	check(
		visual.paint_material.get_shader_parameter("body_low_fx") == true,
		"low effects disables fine brush texture"
	)
	visual.update_state(sample, palette, 9.0)
	check(
		is_equal_approx(parameter("display_coverage"), 0.80),
		"clock rewind restores current dye immediately"
	)
	sample.hp = 0.0
	visual.update_state(sample, palette, 9.1)
	check(
		is_equal_approx(parameter("display_coverage"), 1.0), "death presents full dye immediately"
	)
	check(
		visual.dye_scale == Vector3.ONE and is_zero_approx(parameter("wet_amount")),
		"death does not prolong impact"
	)
	check(visual.action == "death", "existing death action remains authoritative")
	sample = saved.duplicate(true)
	check(sample == saved, "fixture retained original snapshot")
	var readonly := sample.duplicate(true)
	visual.update_state(sample, palette, 20.0)
	visual.update_state(sample, palette, 20.2)
	check(sample == readonly, "render sampling never writes enemy data")
	check(
		palette.get_image().get_data() == image.get_data(),
		"render sampling never changes colour intervals"
	)
	verify_rank_areas()
	if DisplayServer.get_name() != "headless":
		await verify_pixels()
		await verify_real_roster()
	print(
		JSON.stringify(
			{"checks": checks, "failures": failures, "renderer": DisplayServer.get_name()}
		)
	)
	quit(0 if failures.is_empty() else 1)


func verify_rank_areas() -> void:
	for kind in Visual.Director.NORMAL + Visual.Director.ELITES + Visual.Director.BOSSES:
		var art: Texture2D = load("res://full_game/art/enemies/%s.svg" % kind)
		var pixels := art.get_image()
		var rank_texture = Visual.DyeRank.texture_for(kind, art)
		check(
			rank_texture == Visual.DyeRank.texture_for(kind, art),
			kind + " rank lookup is cached per archetype"
		)
		var ranks: Image = rank_texture.get_image()
		for frame in 96:
			var total := 0
			var covered := [0, 0, 0]
			var second_colour := 0
			var origin := Vector2i(frame % 16, frame / 16) * 128
			for y in 128:
				for x in 128:
					if not Visual.DyeRank.paintable(pixels.get_pixel(origin.x + x, origin.y + y)):
						continue
					total += 1
					var bin: int = Visual.DyeRank.coordinates[y * 128 + x]
					var rank := ranks.get_pixel(bin, frame).r
					for index in 3:
						if rank < float(index + 1) * 0.25:
							covered[index] += 1
					if rank >= 0.25 and rank < 0.37:
						second_colour += 1
			check(total > 100, kind + " actual paintable source pixels " + str(frame))
			for index in 3:
				var expected := float(index + 1) * 0.25
				check(
					absf(float(covered[index]) / maxf(1, total) - expected) < 0.025,
					kind + " actual frame coverage matches " + str(expected) + " / " + str(frame)
				)
			check(
				absf(float(second_colour) / maxf(1, total) - 0.12) < 0.025,
				kind + " new colour keeps its own 12 percent area / " + str(frame)
			)


func capture() -> Image:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func verify_pixels() -> void:
	root.size = Vector2i(540, 540)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.5
	camera.position = Vector3(0, 0.8, 5)
	root.add_child(camera)
	camera.current = true
	visual.label.hide()
	sample.hp = 70.0
	visual.update_state(sample, palette, 1.0)
	visual.sprite.frame = 0
	var before := await capture()
	sample.hp = 20.0
	visual.update_state(sample, palette, 2.0)
	visual.update_state(sample, palette, 2.45)
	visual.sprite.frame = 0
	var after := await capture()
	var changed := 0
	var preserved_red := 0
	for y in before.get_height():
		for x in before.get_width():
			var a := before.get_pixel(x, y)
			var b := after.get_pixel(x, y)
			if a.r > a.b * 1.8 and a.r > 0.30:
				if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < 0.02:
					preserved_red += 1
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.10:
				changed += 1
	check(changed > 100, "GPU pixels show newly painted body area")
	check(preserved_red > 100, "GPU previous red body pixels retain their position and colour")
	var frozen := await capture()
	check(
		after.get_data() == frozen.get_data(),
		"GPU body shader has no wall-clock animation while paused"
	)


func verify_real_roster() -> void:
	visual.hide()
	root.size = Vector2i(1080, 1080)
	var camera: Camera3D = root.get_camera_3d()
	camera.size = 8.1
	camera.position = Vector3(0, 0, 10)
	var red_image := Image.create(256, 1, false, Image.FORMAT_RGBA8)
	red_image.fill(Color(0.93, 0.20, 0.28, 0.0))
	var red := ImageTexture.create_from_image(red_image)
	var roster: Array = []
	var kinds: Array = Visual.Director.NORMAL + Visual.Director.ELITES + Visual.Director.BOSSES
	for index in kinds.size():
		var actor := Visual.new()
		root.add_child(actor)
		actor.setup(kinds[index], ThemeDB.fallback_font)
		actor.position = Vector3((index % 3 - 1) * 2.7, (1 - int(index / 3)) * 2.7 - 0.8, 0)
		actor.label.hide()
		roster.append(actor)
	var images: Array[Image] = []
	for coverage in [0.0, 0.25, 0.5, 0.75, 1.0]:
		for actor in roster:
			var state := {
				"id": 17,
				"archetype": kinds[roster.find(actor)],
				"pos": Vector2.ZERO,
				"hp": 100.0 * (1.0 - coverage),
				"max_hp": 100.0
			}
			actor.dye_known = -1.0
			actor.update_state(state, red, 5.0)
			actor.sprite.frame = 0
		images.append(await capture())
	var output := ProjectSettings.globalize_path("res://../../_local/paint-presentation-2026-11-10")
	DirAccess.make_dir_recursive_absolute(output)
	for index in 3:
		images[index + 1].save_png(output.path_join("body-roster-%d.png" % ((index + 1) * 25)))
	for index in kinds.size():
		var eligible := 0
		var painted := [0, 0, 0]
		var dark_preserved := 0
		var origin := Vector2i(index % 3, index / 3) * 360
		for y in range(origin.y, origin.y + 360):
			for x in range(origin.x, origin.x + 360):
				var baseline := images[0].get_pixel(x, y)
				var full := images[4].get_pixel(x, y)
				var full_delta := colour_delta(baseline, full)
				if full_delta > 0.12:
					eligible += 1
					for step in 3:
						if colour_delta(images[step + 1].get_pixel(x, y), baseline) > 0.10:
							painted[step] += 1
				elif maxf(baseline.r, maxf(baseline.g, baseline.b)) < 0.12 and full_delta < 0.015:
					dark_preserved += 1
		check(eligible > 500, kinds[index] + " GPU actual body has measurable paintable area")
		for step in 3:
			var fraction := float(painted[step]) / maxf(1, eligible)
			check(
				absf(fraction - (step + 1) * 0.25) < 0.09,
				(
					kinds[index]
					+ " GPU painted/grey balance "
					+ str((step + 1) * 25)
					+ " percent: "
					+ str(fraction)
				)
			)
		check(dark_preserved > 200, kinds[index] + " GPU black lines remain dark")


func colour_delta(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)

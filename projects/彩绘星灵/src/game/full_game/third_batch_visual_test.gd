extends SceneTree
## GPU atlas playback plus actual scene/touch fixtures; no direct frame assignment.
const C = preload("res://full_game/catalog.gd")
const Frames = preload("res://full_game/final_pet_frames.gd")
const Style = preload("res://full_game/render_style.gd")
const SceneFixture = preload("res://full_game/third_batch_visual_scene_test.gd")
const NEW_SPECIES := [
	"fox", "bird", "squirrel", "ray",
	"lion", "boar", "kangaroo", "raccoon", "crab", "crocodile", "pangolin", "sheep",
	"rabbit", "hedgehog", "honey_squirrel", "horse", "bison", "bee", "wolf", "penguin",
	"bear", "bat", "shark", "seahorse"
]
const OUTPUT := "user://tests/two-facing-visual/"
const STEP := 1.0 / 120.0
var checks := 0
var failures: Array[String] = []
var screenshots: Array[String] = []
var sequences: Array[Dictionary] = []
var markers: Array[Dictionary] = []
var viewport: SubViewport
var gallery_camera: Camera3D
var sprites: Array[Sprite3D] = []
var gpu_signatures: Array[Dictionary] = []
var clock := 0.0


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func save_image(image: Image, label: String) -> void:
	var path := OUTPUT + label + ".png"
	check(image != null and image.save_png(path) == OK, "capture " + label)
	screenshots.append(path)


func make_gallery() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(768, 320)
	viewport.transparent_bg = true
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var scene := Node3D.new()
	viewport.add_child(scene)
	gallery_camera = Camera3D.new()
	gallery_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	gallery_camera.current = true
	scene.add_child(gallery_camera)
	for stage in range(1, 4):
		var sprite := Sprite3D.new()
		sprite.shaded = false
		scene.add_child(sprite)
		sprites.append(sprite)
	for frame in 3:
		await process_frame


func reset_gallery(species: String) -> void:
	var horizontal := 0.0
	var top := 0.0
	var bottom := 0.0
	for index in sprites.size():
		Frames.setup(sprites[index], species, index + 1)
		Style.new().sticker(sprites[index])
		var entry := Frames.entry(species, index + 1)
		for action in entry.actions.values():
			for clip in action.values():
				var pixel_size := float(clip.world_height) / float(clip.reference_height_px)
				horizontal = maxf(horizontal, maxf(float(clip.anchor[0]),
					float(clip.frame_width) - float(clip.anchor[0])) * pixel_size)
				top = maxf(top, float(clip.anchor[1]) * pixel_size)
				bottom = minf(bottom, (float(clip.anchor[1]) - float(clip.frame_height)) * pixel_size)
	# Fit the widest tail or wing in a separate GPU cell, independently of frame dimensions.
	var aspect := float(viewport.size.x) / float(viewport.size.y)
	gallery_camera.size = maxf(top - bottom + 0.5, (horizontal * 2.0 + 0.5) * 3.0 / aspect)
	gallery_camera.position = Vector3(0, (top + bottom) * 0.5, 10)
	var spacing := gallery_camera.size * aspect / 3.0
	for index in sprites.size():
		sprites[index].position = Vector3(float(index - 1) * spacing, 0, 0)


func sequence_duration(species: String, direction: int, action: String, speed: float) -> float:
	if action == "attack":
		return 1.02
	var duration := 0.0
	for stage in range(1, 4):
		var clip := Frames.clip(Frames.entry(species, stage), action, direction)
		var rate := float(clip.preview_fps) * clampf(speed / 5.0, 0.15, 1.6)
		duration = maxf(duration, float(clip.frame_count) / rate)
	return duration + STEP * 2.0


func sample_step(species: String, direction: int, action: String,
	age: float, seen: Array[Dictionary]) -> bool:
	var changed := false
	var speed := 2.0
	var effect := {}
	if action == "attack":
		speed = 0.0
		effect = {"brush": C.SPECIES[species].brush, "mods": {}, "age": age, "active": false}
	for index in sprites.size():
		var sprite := sprites[index]
		Frames.sample(sprite, clock, {"direction": direction,
			"distance": speed * STEP, "delta": STEP}, effect)
		if sprite.get_meta("action") != action:
			continue
		if not seen[index].has(sprite.frame):
			seen[index][sprite.frame] = true
			changed = true
	clock += STEP
	return changed


func gpu_probe(label: String, action: String) -> void:
	await process_frame
	RenderingServer.force_draw(false)
	var image := viewport.get_texture().get_image()
	check(image != null and image.get_size() == viewport.size, "GPU target readable " + label)
	if image == null:
		return
	for stage in 3:
		var cell := image.get_region(Rect2i(stage * 256, 0, 256, 320))
		var bounds := cell.get_used_rect()
		var sprite := sprites[stage]
		if sprite.get_meta("action") == action:
			if not gpu_signatures[stage].has(sprite.frame):
				gpu_signatures[stage][sprite.frame] = hash(cell.get_data())
		check(bounds.size.x > 3 and bounds.size.y > 3,
			"GPU alpha pixels stage%d " % (stage + 1) + label)


func coverage(species: String, direction: int, action: String,
	seen: Array[Dictionary]) -> void:
	var records: Array = []
	for index in sprites.size():
		var frames: Array = seen[index].keys()
		frames.sort()
		var expected: Array = range(8)
		check(frames == expected, "%s/%d/%s/%s sees all eight natural frames" % [
			species, index + 1, Frames.DIRECTIONS[direction], action])
		var gpu_frames: Array = gpu_signatures[index].keys()
		gpu_frames.sort()
		var distinct: Dictionary = {}
		for signature in gpu_signatures[index].values():
			distinct[signature] = true
		check(gpu_frames == expected and distinct.size() == 8,
			"eight distinct GPU poses %s/%d/%s/%s" % [species, index + 1,
			Frames.DIRECTIONS[direction], action])
		var sprite := sprites[index]
		var entry: Dictionary = sprite.get_meta("final_pet")
		var final_action: String = sprite.get_meta("action")
		var clip := Frames.clip(entry, "walk" if final_action == "idle" else final_action, direction)
		check(sprite.texture.resource_path == Frames.ROOT + str(clip.file),
			"direction selects its atlas " + species + str(index + 1))
		records.append({"stage": index + 1, "frames": frames,
			"gpu_frames": gpu_frames, "distinct_gpu_pixels": distinct.size()})
	sequences.append({"species": species, "direction": Frames.DIRECTIONS[direction],
		"action": action, "stages": records})


func play_sequence(species: String, direction: int, action: String) -> void:
	reset_gallery(species)
	gpu_signatures = [{}, {}, {}]
	var seen: Array[Dictionary] = [{}, {}, {}]
	var speed := 2.0
	var duration := sequence_duration(species, direction, action, speed)
	var captured := false
	var label := "%s-%s-%s" % [species, Frames.DIRECTIONS[direction], action]
	for step in range(int(ceil(duration / STEP)) + 1):
		var age := float(step) * STEP
		if sample_step(species, direction, action, age, seen):
			await gpu_probe(label, action)
		if not captured and age >= (0.7 if action == "attack" else duration * 0.5):
			await gpu_probe(label, action)
			save_image(viewport.get_texture().get_image(), "atlas-" + label)
			captured = true
	coverage(species, direction, action, seen)
	check(Frames.textures.size() <= Frames.TEXTURE_CACHE_LIMIT, "bounded atlas cache " + label)
	if action == "attack":
		for sprite in sprites:
			check(sprite.get_meta("action") == "idle", "attack naturally settles to idle " + label)


func atlas_checks() -> void:
	await make_gallery()
	for species in NEW_SPECIES:
		for direction in 2:
			for action in ["walk", "attack"]:
				await play_sequence(species, direction, action)
	viewport.queue_free()
	for frame in 3:
		await process_frame
	sprites.clear()


func write_report() -> void:
	var report := {"checks": checks, "failures": failures, "passed": failures.is_empty(),
		"display": DisplayServer.get_name(), "screenshots": screenshots,
		"sequences": sequences, "markers": markers,
		"scope": "GPU playback: all 24 pets, three stages, two sides, eight walk/attack frames reached by motion/age with eight distinct rendered pixels per clip. Actual scene stage stars and 360/540 single-tap admission, including rosters beyond six. Guard deaths are injected; phone, human art approval and natural playthrough are untested."}
	var file := FileAccess.open(OUTPUT + "report.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.close()
	print("THIRD_BATCH_VISUAL checks=%d failures=%d captures=%d" % [
		checks, failures.size(), screenshots.size()])


func execute() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	check(DisplayServer.get_name() != "headless", "GPU display required for visual acceptance")
	for species in NEW_SPECIES:
		for stage in range(1, 4):
			check(not Frames.entry(species, stage).is_empty(), "complete new art " + species + str(stage))
	check(Frames.Resources.entries.size() == 73, "manifest contains exactly 72 pet forms and the hero")
	if failures.is_empty():
		await atlas_checks()
		var scene := SceneFixture.new()
		await scene.execute(self)
	write_report()
	quit(0 if failures.is_empty() else 1)

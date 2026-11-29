extends SceneTree
## Actual World/PetView updates for complete and incomplete saved species.
const C = preload("res://full_game/catalog.gd")
const Frames = preload("res://full_game/final_pet_frames.gd")
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func exercise(game: Node, species: String, stage: int) -> void:
	game.run.data.slots.clear()
	var slot: Dictionary = game.run.instance(species)
	slot.stage = stage
	slot.rostered = true
	slot.ai.pos = Vector2(0, -1)
	game.run.data.slots.append(slot)
	game.run.data.effects.clear()
	game.world.tick()
	var actor: Node3D = game.world.actors["friend_%s_%s" % [slot.id, stage]]
	var sprite: Sprite3D = actor.get_meta("sprite")
	var missing := species in Frames.NAMES and not Frames.available(species, stage)
	check((sprite.texture == null and not sprite.visible and actor.has_node("MissingResource"))
		if missing else sprite.texture != null, "scene shows own artwork or explicit missing text " + species)
	check(ResourceLoader.exists(C.portrait_path(species, stage)), "scene portrait " + species + str(stage))
	if species in Frames.NAMES:
		var entry: Dictionary = sprite.get_meta("final_pet", {})
		check(entry.is_empty() if missing else entry.get("name") == Frames.NAMES[species]
			and int(entry.stage) == mini(stage, 3), "animation must match the exact species and stage " + species)
	for step in range(12):
		game.run.data.elapsed += 0.1
		slot.ai.pos += Vector2.from_angle(float(step) * TAU / 8.0) * 0.1
		slot.attack_started = game.run.data.elapsed if step == 6 else slot.attack_started
		var before: Dictionary = game.run.data.duplicate(true)
		game.world.tick()
		check(sprite.frame >= 0 and sprite.frame < sprite.hframes * sprite.vframes,
			"actual pet update keeps frame in bounds " + species)
		check(game.run.data == before, "display leaves authoritative species and state unchanged " + species)
	game.refresh_ui()
	game.world.align_actors()


func missing_resources(game: Node) -> void:
	var key := "lion:2"
	var original: Dictionary = Frames.Resources.entries[key].duplicate(true)
	Frames.Resources.entries.erase(key)
	check("lion" not in C.pet_candidates(), "any missing stage excludes the whole species")
	for attempt in range(24):
		check("lion" not in game.run.level.pet_choices(), "real node draw excludes incomplete species")
	game.run.data.panel = "pet_reward"
	game.run.data.reward_choices = ["lion", "fox", "bird"]
	var saved: Dictionary = game.run.data.duplicate(true)
	check(not game.run.choose_reward(0, int(game.run.data.decision_id)) and game.run.data == saved,
		"saved incomplete candidate cannot be admitted or consume a reward")
	game.refresh_ui()
	var forbidden_button := false
	for button in game.hud._content.find_children("*", "Button", true, false):
		if button.text == "选择 " + str(C.SPECIES.lion.name):
			forbidden_button = true
	check(not forbidden_button, "saved incomplete candidate is omitted from the choice UI")
	game.run.data.reward_choices = []
	game.run.data.panel = ""
	game.run.data.pending_reward = game.run.instance("lion")
	game.run.data.panel = "reward"
	var id := int(game.run.data.pending_reward.id)
	check(not game.run.reward("join", -1, id), "incomplete pending reward cannot join")
	check(not game.run.reward("replace", int(game.run.data.slots[0].id), id),
		"incomplete pending reward cannot replace an existing companion")
	check(game.run.reward("discard", -1, id), "incomplete pending reward can still be discarded")
	exercise(game, "lion", 2)
	var sprite := Sprite3D.new()
	Frames.setup(sprite, "fox", 1)
	Frames.setup(sprite, "lion", 2)
	check(sprite.texture == null and not sprite.has_meta("final_pet"), "reused sprite cannot retain previous species")
	Frames.Resources.entries[key] = original.duplicate(true)
	Frames.Resources.entries[key].actions.walk.left.file = Frames.Resources.entries["fox:2"].actions.walk.left.file
	check(not Frames.available("lion", 2) and "lion" not in C.pet_candidates(),
		"an existing texture from another species cannot satisfy admission")
	Frames.Resources.entries[key].actions.walk.left.file = "不存在.png"
	check(not Frames.available("lion", 2), "missing direction is rejected")
	Frames.Resources.entries[key] = original
	var portrait: String = C.SPECIES.lion.stage_portraits[1]
	C.SPECIES.lion.stage_portraits[1] = C.portrait_path("fox", 2)
	check("lion" not in C.pet_candidates() and C.portrait_path("lion", 2).is_empty(),
		"another species portrait cannot satisfy admission or display")
	var rect: TextureRect = game.hud._portrait("lion", game.hud, 70, 2)
	check(rect.texture == null and rect.tooltip_text.contains("立绘缺失"),
		"portrait UI reports absence without borrowing animation or another species")
	rect.free()
	C.SPECIES.lion.stage_portraits[1] = "res://full_game/art/星灵角色资源/不存在.png"
	check("lion" not in C.pet_candidates(), "missing portrait excludes species")
	C.SPECIES.lion.stage_portraits[1] = portrait
	C.SPECIES.lion.name = Frames.NAMES.fox
	check("lion" not in C.pet_candidates(), "species IDs cannot be relabelled to admit another species artwork")
	C.SPECIES.lion.name = Frames.NAMES.lion
	check("lion" in C.pet_candidates(), "restoring exact resources restores eligibility")
	Frames.setup(sprite, "lion", 2)
	check(sprite.visible and sprite.get_meta("final_pet").name == Frames.NAMES.lion,
		"restored sprite uses its own animation")
	sprite.free()


func execute() -> void:
	DirAccess.make_dir_recursive_absolute("user://tests")
	var game = load("res://full_game/main.tscn").instantiate()
	game.injected_save_path = "user://tests/pet-resource-fallback.json"
	game.simulation_enabled = false
	root.add_child(game)
	await process_frame
	game.ui_action("new_run", {"seed": 161116})
	game.hud._resume()
	game.run.data.enemies.clear()
	game.run.data.node.obstacles = []
	game.run.data.player = Vector2.ZERO
	game._restore_position()
	for species in C.SPECIES:
		for stage in range(1, 4):
			exercise(game, species, stage)
		await process_frame
	missing_resources(game)
	game.queue_free()
	for frame in 3:
		await process_frame
	var report := {"checks": checks, "failures": failures,
		"scope": "All 27 species/three stages in actual scene; injected missing stage/direction/portrait and cross-species mappings reject candidates; old records show missing text without substituted artwork; no mobile or human art acceptance"}
	FileAccess.open("user://tests/pet-resource-fallback-report.json", FileAccess.WRITE).store_string(JSON.stringify(report, "\t"))
	print("PET_RESOURCE_FALLBACK ", checks, " checks; failures: ", failures)
	quit(0 if failures.is_empty() else 1)

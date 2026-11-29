extends SceneTree
## Real node/reward/growth/save transactions; guard deaths use injected lethal damage.
const Run = preload("res://full_game/game_world.gd")
const Fixture = preload("res://full_game/paint_fixture_test.gd")
const Frames = preload("res://full_game/final_pet_frames.gd")
const Movement = preload("res://full_game/movement_frames.gd")
const NEW_PETS := {
	"lion": ["绯焰狮", 0], "boar": ["焰鬃野猪", 0], "kangaroo": ["炽拳袋鼠", 0],
	"raccoon": ["枫绒貉", 0], "crab": ["熔珊蟹", 0], "crocodile": ["赤脊鳄", 0],
	"pangolin": ["金沙甲兽", 1], "sheep": ["暖霆羊", 1], "rabbit": ["柠月兔", 1],
	"hedgehog": ["金棘刺猬", 1], "honey_squirrel": ["蜜穗松鼠", 1], "horse": ["晴鬃马", 1],
	"bison": ["雷肩野牛", 1], "bee": ["蜜绒蜂", 1], "wolf": ["霜啸狼", 2],
	"penguin": ["汐羽企鹅", 2], "bear": ["霜岳熊", 2], "bat": ["月膜蝠", 2],
	"shark": ["澜刃鲨", 2], "seahorse": ["潮冠海马", 2]
}
var checks := 0
var failures: Array[String] = []
var loads := 0


func _initialize() -> void:
	call_deferred("execute")


func check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures.append(label)
		push_error(label)


func fresh(seed_value: int = 161100) -> RefCounted:
	var run := Run.new()
	run.save_path = "user://tests/third_batch_pets.json"
	run.new_run(seed_value)
	return run


func reload_run(run: RefCounted) -> RefCounted:
	check(run.save_game(), "third-batch save accepted")
	var loaded := Run.new()
	loaded.save_path = run.save_path
	check(loaded.load_game(), "third-batch load accepted")
	loads += 1
	return loaded


func configuration() -> void:
	check(Run.C.validate_species(Run.C.SPECIES).is_empty(), "all pet configurations validate")
	check(Run.C.pet_candidates().size() == 24, "current node pool contains 24 complete exact species")
	check(Run.C.STARTER_PET_SPECIES == ["fox", "ray"], "starter pool remains fox and otter")
	var expected: Array = ["fox", "bird", "squirrel", "ray"]
	expected.append_array(NEW_PETS.keys())
	for species in Run.C.RANDOM_PET_SPECIES:
		check(expected.has(species) and Run.C.RANDOM_PET_SPECIES.count(species) == 1,
			"unique node species " + species)
		for stage in range(1, 4):
			check(Frames.available(species, stage), "reward has both authored side atlases " + species)
			check(ResourceLoader.exists(Run.C.configured_portrait_path(species, stage)),
				"reward has its own stage portrait " + species)
	for species in NEW_PETS:
		check(Run.C.SPECIES.has(species), "configured new pet " + species)
		if not Run.C.SPECIES.has(species):
			continue
		var entry: Dictionary = Run.C.SPECIES[species]
		var name: String = NEW_PETS[species][0]
		var color: int = NEW_PETS[species][1]
		check(entry.name == name and int(entry.color) == color, "name and source color " + species)
		check(Frames.NAMES.get(species, "") == name, "directional animation route " + species)
		var base: String = ["fox", "squirrel", "ray"][color]
		check(entry.attack == Run.C.SPECIES[base].attack
			and entry.behavior == Run.C.SPECIES[base].behavior, "existing color template " + species)
		for stage in range(1, 4):
			var path := Frames.ROOT + "%s_阶段%02d_立绘.png" % [species, stage]
			check(Run.C.configured_portrait_path(species, stage) == path,
				"configured stage portrait " + species + str(stage))
			check(ResourceLoader.exists(Run.C.portrait_path(species, stage)),
				"display portrait exists for old saves " + species + str(stage))
		var invalid: Dictionary = Run.C.SPECIES.duplicate(true)
		invalid[species].attack.interval = -1
		check(not Run.C.validate_species(invalid).is_empty(), "new pet values are validated " + species)


func gather_node_draws() -> Dictionary:
	var draws: Dictionary = {}
	var starters: Dictionary = {}
	for seed_value in range(512):
		var seed_number := 161100 + seed_value
		var run := fresh(seed_number)
		check(run.data.slots.size() == 1 and run.data.panel == ""
			and run.data.starter_choices.is_empty(), "automatic single starter " + str(seed_number))
		var starter: String = run.data.slots[0].species
		check(starter in ["fox", "ray"], "starter excludes new pets " + str(seed_number))
		starters[starter] = true
		check(Fixture.open_node(run), "real node opens " + str(seed_number))
		var choices: Array = run.data.node.reward_choices
		check(choices.size() == 3, "node offers three species " + str(seed_number))
		for species in choices:
			check(species in Run.C.RANDOM_PET_SPECIES and choices.count(species) == 1,
				"configured distinct node candidate " + str(species))
			if not draws.has(species):
				draws[species] = seed_number
		if draws.size() == Run.C.RANDOM_PET_SPECIES.size() and starters.size() == 2:
			break
	check(draws.size() == Run.C.RANDOM_PET_SPECIES.size(), "all ready pets occur in real seeded node choices")
	check(starters.size() == 2, "both original starters remain obtainable")
	return draws


func finish_node(run: RefCounted) -> void:
	# Keep the actual spawn, emergence, death and node-completion transactions.
	run.data.battle_time += 30
	for wave in run.data.waves:
		wave.warn = 0.0
	run._tick_waves(0.1)
	run._tick_enemies(Run.Enemies.Entry.EXIT_TIME)
	for enemy in run.data.enemies.duplicate():
		if enemy.get("encounter", false):
			run.damage_enemy(enemy, enemy.hp, 0)
	run.complete_node()
	Fixture.finish_restoration(run)
	check(run.data.node.cleared and run.data.panel == "pet_reward", "cleared node offers partners")


func reward_run(species: String, seed_number: int) -> RefCounted:
	var run := fresh(seed_number)
	check(Fixture.open_node(run), "reward fixture opens real node " + species)
	if species not in Run.C.RANDOM_PET_SPECIES:
		# Previous builds already persisted incomplete species in pending node rewards.
		run.data.node.reward_choices[0] = species
		run.data.node.reward_species = species
	var choices: Array = run.data.node.reward_choices.duplicate()
	check(species in choices and choices.size() == 3, "new pet appears in three choices " + species)
	run = reload_run(run)
	check(run.data.node.reward_choices == choices, "battle save keeps candidate draw " + species)
	finish_node(run)
	check(run.data.reward_choices == choices, "clear presents locked candidates " + species)
	run = reload_run(run)
	check(run.data.reward_choices == choices and run.data.panel == "pet_reward",
		"reward save keeps candidate draw " + species)
	return run


func new_pet_admission(species: String, seed_number: int) -> void:
	var run := reward_run(species, seed_number)
	var token := int(run.data.decision_id)
	var before: int = run.data.slots.size()
	var index: int = run.data.reward_choices.find(species)
	check(index >= 0 and run.choose_reward(index, token), "choose new partner " + species)
	check(run.data.slots.size() == before + 1 and run.data.slots.back().species == species,
		"selected new partner joins " + species)
	check(species in run.profile.discoveries, "new partner enters album " + species)
	check(not run.choose_reward(index, token), "reward cannot grant twice " + species)
	if run.data.slots.size() != before + 1:
		return
	var id := int(run.data.slots.back().id)
	run = reload_run(run)
	check(run.find_slot(id).get("species", "") == species, "admission survives load " + species)
	for slot in run.data.slots:
		if int(slot.id) != id:
			slot.stage = 3
	var chosen: Dictionary = run.find_slot(id)
	chosen.attack_cooldown = 1.75
	chosen.active_cooldown = 3.25
	var color := int(Run.C.SPECIES[species].color)
	# The stele's own drops may already have upgraded the newly admitted partner.
	var expected_stock := 72 - int([36, 24, 0][int(chosen.stage) - 1])
	run.data.color_fragments[color] = 72
	run.progression.auto_grow()
	check(int(chosen.stage) == 3 and int(run.data.color_fragments[color]) == expected_stock,
		"new partner reaches stage three using its own color " + species)
	check(chosen.attack_cooldown == 1.75 and chosen.active_cooldown == 3.25,
		"growth keeps attack clocks " + species)
	run = reload_run(run)
	check(int(run.find_slot(id).get("stage", 0)) == 3
		and int(run.data.color_fragments[color]) == expected_stock, "growth and paid materials survive load " + species)
	run.progression.auto_grow()
	check(int(run.find_slot(id).get("stage", 0)) == 3
		and int(run.data.color_fragments[color]) == expected_stock, "load never charges growth twice " + species)


func unlimited_roster_admission(species: String, seed_number: int) -> void:
	var run := reward_run(species, seed_number)
	while run.data.slots.size() < 7:
		run.characters.join(run.instance("fox"))
	var before: Array = run.data.slots.duplicate(true)
	var target_id := int(before[0].id)
	var token := int(run.data.decision_id)
	var index: int = run.data.reward_choices.find(species)
	check(index >= 0 and run.choose_reward(index, token), "long team selects new pet " + species)
	check(run.data.slots.size() == before.size() + 1 and run.data.slots.back().species == species,
		"new pet directly joins beyond six " + species)
	check(run.data.panel == "" and run.data.pending_reward.is_empty(),
		"long team needs no replacement decision " + species)
	check(not run.choose_reward(index, token), "long team reward cannot duplicate pet " + species)
	var reward_id := int(run.data.slots.back().id)
	var admitted: Array = run.data.slots.duplicate(true)
	check(not run.reward("replace", target_id, reward_id) and run.data.slots == admitted,
		"stale replacement cannot delete an admitted companion " + species)
	run = reload_run(run)
	check(run.data.slots.size() == before.size() + 1
		and run.find_slot(reward_id).get("species", "") == species,
		"long team and new identity survive load " + species)
	for old in before:
		var kept: Dictionary = run.find_slot(int(old.id))
		check(kept.get("species", "") == old.species
			and int(kept.get("join_order", -1)) == int(old.join_order),
			"prior companion identity and admission retained " + species + ":" + str(old.id))
	admitted = run.data.slots.duplicate(true)
	check(not run.reward("replace", target_id, reward_id) and run.data.slots == admitted,
		"loaded long team rejects stale replacement without deletion " + species)


func legacy_starter(keep_hero: bool) -> void:
	var legacy := fresh()
	legacy.data.slots = []
	legacy.data.panel = "starter"
	legacy.data.starter_choices = ["bird", "squirrel", "fox"]
	legacy.data.selected_slot_id = 0
	if not keep_hero:
		legacy.data.erase("hero")
	legacy.checkpoint = legacy.data.duplicate(true)
	var probe := RandomNumberGenerator.new()
	probe.seed = int(legacy.data.get("rng_seed", legacy.data.seed))
	probe.state = int(legacy.data.rng)
	var expected: String = ["fox", "ray"][probe.randi_range(0, 1)]
	var payload: Dictionary = Run.SaveRepository.Codec.payload(
		legacy.data, legacy.checkpoint, legacy.profile, legacy.settings)
	check(legacy.valid_save(payload) and legacy.saves.write(payload), "old starter fixture accepted")
	var loaded := Run.new()
	loaded.save_path = legacy.save_path
	check(loaded.load_game(), "old starter loads with hero " + str(keep_hero))
	loads += 1
	for state in [loaded.data, loaded.checkpoint]:
		check(state.slots.size() == 1 and state.slots[0].species == expected
			and state.panel == "", "old starter still draws fox or otter exactly once")
		check(int(state.rng) == probe.state, "old starter preserves saved random stream")
	var id := int(loaded.data.slots[0].id)
	loaded = reload_run(loaded)
	check(loaded.data.slots.size() == 1 and int(loaded.data.slots[0].id) == id
		and loaded.data.slots[0].species == expected, "migrated starter cannot duplicate or reroll")


func legacy_reward() -> void:
	var run := fresh()
	var choices: Array = ["fox", "bird", "ray"]
	run.data.node.reward_choices = choices.duplicate()
	run.data.node.reward_species = "fox"
	run.data.reward_choices = choices.duplicate()
	run.data.phase = "reward"
	run.data.panel = "pet_reward"
	run.data.decision_id += 1
	var token := int(run.data.decision_id)
	var random_state: int = run.rng.state
	run.checkpoint = run.data.duplicate(true)
	run = reload_run(run)
	check(run.data.reward_choices == choices and run.checkpoint.reward_choices == choices,
		"old fixed candidate rewards are not redrawn from the enlarged pool")
	check(run.rng.state == random_state, "old fixed reward load consumes no randomness")
	check(run.choose_reward(1, token) and run.data.slots.back().species == "bird",
		"old pending partner remains selectable")


func resource_cache() -> void:
	var held := Sprite3D.new()
	Frames.setup(held, "fox", 1)
	var animation: Dictionary = held.get_meta("art_clip")
	for species in Frames.NAMES:
		for stage in range(1, 4):
			var sprite := Sprite3D.new()
			Movement.setup(sprite, species, stage, 1.5)
			check(sprite.texture != null, "new catalog texture loads " + species + str(stage))
			check(sprite.has_meta("final_pet") and sprite.hframes * sprite.vframes == 8,
				"missing entry cannot leave a one-frame legacy sprite " + species)
			for direction in range(8):
				for distance in [0.0, 0.3, 0.8]:
					var motion := Vector2.from_angle(float(direction) * TAU / 8.0)
					Movement.sample(sprite, motion, distance, 0.1)
					check(sprite.frame >= 0 and sprite.frame < 8, "idle walk run remain in atlas " + species)
				Frames.sample(sprite, 1.0, {"direction": Movement.direction_index(Vector2.from_angle(direction * TAU / 8)), "distance": 0, "delta": 0},
					{"brush": "bucket", "active": false, "mods": {}, "age": 0.7})
				check(sprite.get_meta("action") == "attack" and sprite.frame >= 0 and sprite.frame < 8, "attack remains in atlas " + species)
			sprite.free()
	check(Frames.textures.size() <= Frames.TEXTURE_CACHE_LIMIT, "catalog texture cache is bounded")
	check(not Frames.textures.has(animation.file), "old cache entry is evicted after full catalog")
	check(held.texture.get_size() == Vector2(animation.frame_width * animation.columns, animation.frame_height * animation.rows),
		"eviction preserves a texture still displayed by an actor")
	check(Frames.texture(animation.file) == held.texture, "evicted texture can be requested again")
	held.free()


func execute() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://tests"))
	configuration()
	var draws := gather_node_draws()
	for species in NEW_PETS:
		if species in Run.C.RANDOM_PET_SPECIES and not draws.has(species):
			check(false, "missing seed for new pet " + species)
			continue
		var seed_number := int(draws.get(species, 161100))
		new_pet_admission(species, seed_number)
		unlimited_roster_admission(species, seed_number)
	legacy_starter(true)
	legacy_starter(false)
	legacy_reward()
	resource_cache()
	var report := {"checks": checks, "failures": failures, "passed": failures.is_empty(),
		"loads": loads, "node_draw_seeds": draws,
		"scope": "24 exact-resource species in seeded choices; all 20 new pets directly admitted beyond six without replacement, grown and saved; all three stages and eight directions sampled without substitution; guard deaths injected; no natural/mobile/art acceptance"}
	var file := FileAccess.open("res://full_game/third-batch-pets-verification.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print("Third batch pets: %d checks, %d failures, %d loads" % [checks, failures.size(), loads])
	quit(0 if failures.is_empty() else 1)

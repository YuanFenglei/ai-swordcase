extends Node3D
const StartupTrace = preload("res://full_game/startup_trace.gd")
## Camera-facing 2D frames; combat state and clocks remain simulation-owned.
const Blend = preload("res://full_game/frame_blend.gd")
const Director = preload("res://full_game/enemy_director.gd")
const Style = preload("res://full_game/render_style.gd")
const DyeRank = preload("res://full_game/body_dye_rank.gd")
const ACTIONS := ["idle", "walk", "windup", "attack", "recover", "death"]
const DYE_SECONDS := 0.18
const IMPACT_SECONDS := 0.26
var sprite: Sprite3D
var label: Label3D
var paint_material: ShaderMaterial
var skill := ""
var art_key := ""
var action := "idle"
var direction := 0
var sampled_time := -1.0
var previous_point := Vector2.ZERO
var action_started := 0.0
var dye_scale := Vector3.ONE
var dye_known := -1.0
var dye_from := 0.0
var dye_started := -1.0
var dye_clock := -1.0
var impact_started := -1.0


func setup(archetype: String, font: Font, height: float = 1.6) -> void:
	var _startup_span := StartupTrace.scope("enemy_visual.gd:setup")
	sprite = Sprite3D.new()
	sprite.name = "EnemyFrames"
	sprite.texture = load("res://full_game/art/enemies/%s.svg" % archetype)
	sprite.hframes = 16
	sprite.vframes = 6
	sprite.pixel_size = height / 80.0
	sprite.offset = Vector2(0, 52)
	sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	add_child(sprite)
	Style.new().sticker(sprite, true)
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paint_material = sprite.material_override
	paint_material.set_shader_parameter(
		"dye_rank_map", DyeRank.texture_for(archetype, sprite.texture)
	)
	paint_material.set_shader_parameter("use_dye_rank", true)
	set_meta("sprite", sprite)
	label = Label3D.new()
	label.font = font
	label.font_size = 32
	label.pixel_size = 0.007
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = height + 0.75
	label.modulate = Color("ffd9ce")
	label.outline_modulate = Color("240e16")
	label.outline_size = 10
	label.text = "◆ " + Director.NAMES.get(archetype, "混沌")
	add_child(label)


static func view_direction(screen_direction: Vector2) -> int:
	if absf(screen_direction.x) > absf(screen_direction.y):
		return 1 if screen_direction.x > 0 else 3
	return 0 if screen_direction.y >= 0 else 2


func update_state(
	enemy: Dictionary,
	bands: Texture2D,
	clock: float = 0.0,
	screen_direction: Vector2 = Vector2.DOWN,
	hazards: Array = [],
	settings: Dictionary = {}
) -> void:
	_sample_dye(enemy, clock, settings)
	paint_material.set_shader_parameter("bands", bands)
	if paint_material.shader == Style.ActorForeground:
		paint_material.set_shader_parameter(
			"occlusion_outline", enemy.has("hp") and float(enemy.hp) > 0
		)
	label.text = Director.NAMES.get(enemy.get("archetype", "scraper"), "混沌")
	if enemy.get("encounter", false) and not enemy.get("boss", false):
		label.text = "◆ 守卫"
	if enemy.get("dormant", false):
		label.text += " · 沉睡中"
	if screen_direction.length_squared() > 0.000001:
		direction = view_direction(screen_direction)
	# Repeated renders can update view direction but never advance animation time.
	if not is_equal_approx(sampled_time, clock):
		var next_action := "idle"
		if enemy.get("dormant", false) or Director.Entry.emerging(enemy):
			next_action = "idle"
		elif not enemy.has("hp") or float(enemy.hp) <= 0:
			next_action = "death"
		elif enemy.get("ai_state", "") == "recover":
			next_action = "recover"
		elif enemy.get("ai_state", "") == "attack":
			next_action = "windup" if float(enemy.get("attack", 0)) > 0 else "attack"
		elif float(enemy.get("clean_warn", 0)) > 0:
			next_action = "windup"
		elif (
			sampled_time >= 0 and Vector2(enemy.pos).distance_squared_to(previous_point) > 0.000001
		):
			next_action = "walk"
		if next_action != action or sampled_time < 0:
			action_started = clock
		action = next_action
		previous_point = enemy.pos
		sampled_time = clock
	_sample_frames(enemy, clock, hazards)


func _sample_frames(enemy: Dictionary, clock: float, hazards: Array) -> void:
	skill = enemy.get("last_attack_kind", skill)
	var cursor := maxf(0, clock - action_started) * 8.0
	cursor = fposmod(cursor, 4.0) if action in ["idle", "walk"] else minf(3.0, cursor)
	if action in ["windup", "attack"]:
		for hazard in hazards:
			if hazard.owner != enemy.id:
				continue
			skill = hazard.kind
			var progress: float = (
				hazard.age / maxf(0.001, hazard.delay) if action == "windup"
				else (hazard.age - hazard.delay) / maxf(0.001, hazard.duration)
			)
			cursor = clampf(progress * 3.0, 0.0, 3.0)
	var archetype: String = enemy.get("archetype", "scraper")
	var suffix := ""
	if action in ["windup", "attack", "recover"]:
		if archetype == "devourer" and skill == "stamp":
			suffix = "_stamp"
		elif archetype == "crown" and skill == "stamp":
			suffix = "_fall"
		elif archetype == "erosion" and skill == "gap_ring":
			suffix = "_tide"
	var key := archetype + suffix
	if art_key != key:
		art_key = key
		sprite.texture = load("res://full_game/art/enemies/%s.svg" % key)
		sprite.vframes = 6 if suffix.is_empty() else 3
		paint_material.set_shader_parameter("dye_rank_map", DyeRank.texture_for(key, sprite.texture))
	var row := ACTIONS.find(action) if suffix.is_empty() else ["windup", "attack", "recover"].find(action)
	var base := row * 16 + direction * 4
	sprite.frame = base + int(cursor)
	var next := (int(cursor) + 1) % 4 if action in ["idle", "walk"] else mini(3, int(cursor) + 1)
	Blend.sample(sprite, clock, {
		"next": base + next, "weight": fposmod(cursor, 1.0),
		"key": "%s:%s:%d" % [key, action, direction]
	})
	sprite.set_meta("action", action)
	sprite.set_meta("direction", direction)


func _visible_dye(clock: float) -> float:
	var progress := clampf((clock - dye_started) / DYE_SECONDS, 0.0, 1.0)
	return lerpf(dye_from, dye_known, smoothstep(0.0, 1.0, progress))


func _sample_dye(enemy: Dictionary, clock: float, settings: Dictionary) -> void:
	var coverage := clampf(
		1.0 - float(enemy.get("hp", 0)) / maxf(1.0, float(enemy.get("max_hp", 1))), 0.0, 1.0
	)
	var dead := not enemy.has("hp") or float(enemy.hp) <= 0.0
	var reset := dye_known < 0.0 or clock < dye_clock or coverage < dye_known
	if reset or dead:
		dye_known = 1.0 if dead else coverage
		dye_from = dye_known
		dye_started = clock - DYE_SECONDS
		impact_started = -1.0
	elif coverage > dye_known + 0.00001:
		dye_from = _visible_dye(clock)
		dye_known = coverage
		dye_started = clock
		impact_started = clock
	dye_clock = clock
	var impact_age := clock - impact_started if impact_started >= 0.0 else 100.0
	var pulse := 0.0
	if impact_age < IMPACT_SECONDS:
		var progress := impact_age / IMPACT_SECONDS
		pulse = sin(progress * TAU) * exp(-progress * 3.0)
	var motion_strength := 0.5 if settings.get("low_fx", false) else 1.0
	dye_scale = Vector3(
		1.0 + pulse * 0.07 * motion_strength, 1.0 - pulse * 0.085 * motion_strength, 1.0
	)
	# The frame's foot anchor is the local origin, so this cannot slide the feet.
	sprite.scale = dye_scale
	var wet := 1.0 - smoothstep(0.10, 0.40, impact_age)
	if settings.get("reduce_flash", false):
		wet = 0.0
	elif settings.get("low_fx", false):
		wet *= 0.35
	paint_material.set_shader_parameter("coverage", coverage)
	paint_material.set_shader_parameter("display_coverage", _visible_dye(clock))
	paint_material.set_shader_parameter("wet_from", dye_from)
	paint_material.set_shader_parameter("wet_amount", wet)
	paint_material.set_shader_parameter("body_low_fx", bool(settings.get("low_fx", false)))

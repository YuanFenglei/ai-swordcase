extends Node3D
## Isolated sphere combat sandbox. No progression, rewards or saves.
const Actor = preload("res://通用组件/billboard_actor.gd")
const Projectiles = preload("res://通用组件/projectile_3d.gd")
const ENEMY_HP := 24.0
const ENEMY_SPEED := 2.2
const ENEMY_LIMIT := 8
const SPAWN_MIN := 8.0
const SPAWN_MAX := 13.0
const SPAWN_GRACE := 0.7
const ATTACK_REACH := 1.6
const ATTACK_WINDUP := 0.65
const ATTACK_COOLDOWN := 1.4
const ATTACK_DAMAGE := 10.0
const PLAYER_HP := 100.0
const SHOT_DAMAGE := 8.0
const SHOT_INTERVAL := 0.3
const SHOT_SPEED := 22.0
const SHOT_LIFE := 1.1
const SHOT_HEIGHT := 0.8
var game
var projectiles
var enemies: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var next_enemy_id := 0
var health := PLAYER_HP
var invulnerable := 0.0
var firing := false
var fire_clock := 0.0
var spawn_clock := 0.7
var spawn_enabled := true
var defeated := 0
var length_scale := 1.0
var actor_height := 1.45


func setup(owner_game: Node3D) -> void:
	game = owner_game
	rng.randomize()
	projectiles = Projectiles.new()
	add_child(projectiles)


func reset() -> void:
	for enemy in enemies:
		enemy.node.queue_free()
	enemies.clear()
	for i in range(projectiles.shots.size() - 1, -1, -1):
		projectiles._remove_at(i)
	health = PLAYER_HP
	invulnerable = 0.0
	firing = false
	fire_clock = 0.0
	spawn_clock = 0.7
	defeated = 0
	game.hero.sprite.modulate = Color.WHITE


func set_firing(value: bool) -> void:
	if game.paused or health <= 0.0:
		return
	firing = value
	fire_clock = 0.0


func tick(delta: float) -> void:
	if game.paused or health <= 0.0:
		return
	# Curved projectile sweeps use short arc segments, including low-FPS frames.
	var remaining := maxf(delta, 0.0)
	while remaining > 0.000001 and health > 0.0:
		var dt := minf(remaining, 1.0 / 90.0)
		_step(dt)
		remaining -= dt


func _step(dt: float) -> void:
	invulnerable = maxf(0.0, invulnerable - dt)
	game.hero.sprite.modulate = Color(1.0, 0.35, 0.35) if invulnerable > 0.25 else Color.WHITE
	if spawn_enabled:
		spawn_clock -= dt
		if spawn_clock <= 0.0:
			spawn_random()
			spawn_clock = rng.randf_range(1.5, 2.5)
	for enemy in enemies:
		_step_enemy(enemy, dt)
	if health <= 0.0:
		return
	if firing:
		fire_clock -= dt
		if fire_clock <= 0.0:
			fire_shot()
			fire_clock += SHOT_INTERVAL
	_tick_shots(dt)


func spawn_random() -> void:
	if enemies.size() >= ENEMY_LIMIT:
		return
	for attempt in 16:
		var angle := rng.randf_range(0.0, TAU)
		var tangent: Vector3 = game.surface_frame * Vector3(cos(angle), 0, sin(angle))
		var distance := rng.randf_range(SPAWN_MIN, SPAWN_MAX) * length_scale
		var normal: Vector3 = (
			Basis(game.surface_frame.y.cross(tangent).normalized(), distance / game.radius)
			* game.surface_frame.y
		)
		var clear := true
		for enemy in enemies:
			if normal.angle_to(enemy.normal) * game.radius < 2.0 * length_scale:
				clear = false
		if clear:
			spawn_enemy(normal)
			return


func spawn_enemy(normal: Vector3) -> Dictionary:
	next_enemy_id += 1
	var root := Node3D.new()
	root.name = "Enemy_%d" % next_enemy_id
	add_child(root)
	var actor := Actor.new()
	actor.setup("chaos")
	actor.sprite.pixel_size = actor_height / 224.0
	actor.sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	root.add_child(actor)
	var bar := MeshInstance3D.new()
	var back := BoxMesh.new()
	back.size = Vector3(1.25, 0.13, 0.04)
	bar.mesh = back
	bar.material_override = _material(Color("251f35"))
	bar.position.y = 1.9
	root.add_child(bar)
	var fill := MeshInstance3D.new()
	var fill_mesh := BoxMesh.new()
	fill_mesh.size = Vector3(1.18, 0.08, 0.02)
	fill.mesh = fill_mesh
	fill.material_override = _material(Color("ff677c"))
	fill.position.z = 0.04
	bar.add_child(fill)
	var label := Label3D.new()
	label.font_size = 32
	label.pixel_size = 0.008
	label.position.y = 2.14
	label.outline_size = 6
	root.add_child(label)
	var warning := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.65
	ring.outer_radius = 0.78
	ring.rings = 24
	ring.ring_segments = 8
	warning.mesh = ring
	warning.material_override = _material(Color("ffb15e"))
	warning.position.y = 0.12
	root.add_child(warning)
	# Keep the visual overlays and contact geometry in the same world units.
	for overlay in [bar, label, warning]:
		overlay.position *= length_scale
		overlay.scale = Vector3.ONE * length_scale
	var enemy := {
		"id": str(next_enemy_id),
		"normal": normal.normalized(),
		"hp": ENEMY_HP,
		"node": root,
		"actor": actor,
		"fill": fill,
		"label": label,
		"warning": warning,
		"grace": SPAWN_GRACE,
		"windup": 0.0,
		"cooldown": 0.0,
		"age": 0.0,
		"flash": 0.0
	}
	enemies.append(enemy)
	_update_enemy_visual(enemy, false)
	return enemy


func _material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _step_enemy(enemy: Dictionary, dt: float) -> void:
	enemy.age += dt
	enemy.flash = maxf(0.0, enemy.flash - dt)
	var normal: Vector3 = enemy.normal
	var target: Vector3 = game.surface_frame.y
	var distance: float = normal.angle_to(target) * game.radius
	var moved := false
	if enemy.grace > 0.0:
		enemy.grace = maxf(0, enemy.grace - dt)
	elif enemy.windup > 0.0:
		enemy.windup = maxf(0, enemy.windup - dt)
		if enemy.windup <= 0.0:
			if distance <= (ATTACK_REACH + 0.3) * length_scale:
				damage_player(ATTACK_DAMAGE)
			enemy.cooldown = ATTACK_COOLDOWN
	else:
		enemy.cooldown = maxf(0, enemy.cooldown - dt)
		if distance <= ATTACK_REACH * length_scale:
			if enemy.cooldown <= 0.0:
				enemy.windup = ATTACK_WINDUP
		else:
			var axis := normal.cross(target)
			if axis.length_squared() < 0.000001:
				axis = normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP)
			var arc: float = (
				minf(
					ENEMY_SPEED * length_scale * dt,
					maxf(0, distance - ATTACK_REACH * 0.8 * length_scale)
				)
				/ game.radius
			)
			enemy.normal = (Basis(axis.normalized(), arc) * normal).normalized()
			moved = true
	_update_enemy_visual(enemy, moved)
	enemy["moving"] = moved


func _update_enemy_visual(enemy: Dictionary, moved: bool) -> void:
	var normal: Vector3 = enemy.normal
	var point: Vector3 = normal * game.radius
	var toward_camera: Vector3 = game.camera.position - point
	var z := toward_camera - normal * toward_camera.dot(normal)
	if z.length_squared() < 0.000001:
		z = normal.cross(Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.UP)
	z = z.normalized()
	enemy.node.transform = Transform3D(Basis(normal.cross(z).normalized(), normal, z), point)
	enemy.actor.sprite.frame = int(enemy.age * 7.0) % 6 if moved else 1
	enemy.actor.sprite.modulate = (
		Color(1, 0.4, 0.4) if enemy.flash > 0 or enemy.windup > 0 else Color.WHITE
	)
	enemy.fill.scale.x = maxf(0.001, enemy.hp / ENEMY_HP)
	enemy.fill.position.x = -(1.0 - enemy.hp / ENEMY_HP) * 0.59
	enemy.label.text = "%d / %d" % [enemy.hp, ENEMY_HP]
	enemy.warning.visible = enemy.grace > 0 or enemy.windup > 0
	enemy.warning.scale = Vector3.ONE * length_scale * (1.0 + 0.25 * sin(enemy.age * 15.0))


func fire_shot() -> void:
	var normal: Vector3 = game.surface_frame.y
	var direction: Vector3 = (game.surface_frame * game.facing_local).normalized()
	# A spherical muzzle offset keeps the bullet height constant on every hemisphere.
	var turn := Basis(normal.cross(direction).normalized(), 0.65 * length_scale / game.radius)
	var origin: Vector3 = (turn * normal) * (game.radius + SHOT_HEIGHT * length_scale)
	var tangent := turn * direction
	projectiles.spawn(
		origin,
		tangent * SHOT_SPEED * length_scale,
		"player",
		SHOT_DAMAGE,
		Color("7df7ff"),
		SHOT_LIFE,
		0.14 * length_scale
	)
	projectiles.shots.back()["tangent"] = tangent


func _tick_shots(dt: float) -> void:
	var targets: Array = []
	for enemy in enemies:
		targets.append(
			{
				"id": enemy.id,
				"faction": "enemy",
				"pos": enemy.normal * (game.radius + SHOT_HEIGHT * length_scale),
				"radius": 0.62 * length_scale
			}
		)
	for shot in projectiles.shots:
		var step := minf(dt, shot.life)
		var normal: Vector3 = shot.pos.normalized()
		var tangent: Vector3 = shot.tangent
		var turn := Basis(
			normal.cross(tangent).normalized(), SHOT_SPEED * length_scale * step / game.radius
		)
		var end: Vector3 = (turn * normal) * (game.radius + SHOT_HEIGHT * length_scale)
		shot.velocity = (end - shot.pos) / maxf(step, 0.000001)
		shot.tangent = (turn * tangent).normalized()
	var hits: Array = projectiles.tick(dt, targets)
	for hit in hits:
		for enemy in enemies:
			if enemy.id == hit.target:
				enemy.hp = maxf(0.0, enemy.hp - hit.power)
				enemy.flash = 0.12
	for i in range(enemies.size() - 1, -1, -1):
		if enemies[i].hp <= 0.0:
			enemies[i].node.queue_free()
			enemies.remove_at(i)
			defeated += 1
		else:
			_update_enemy_visual(enemies[i], enemies[i].get("moving", false))
	for shot in projectiles.shots:
		if is_instance_valid(shot.visual):
			shot.visual.look_at(shot.pos + shot.tangent, shot.pos.normalized())


func damage_player(amount: float) -> void:
	if invulnerable > 0.0 or health <= 0.0:
		return
	health = maxf(0, health - amount)
	invulnerable = 0.5
	game.hero.sprite.modulate = Color(1.0, 0.35, 0.35)
	if health <= 0.0:
		firing = false
		game.joystick.release()

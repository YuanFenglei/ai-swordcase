extends Node3D

const SOURCE := "res://assets/anims/"
const CYCLE := 12.0

var dragon: Node3D
var player: AnimationPlayer
var camera := Camera3D.new()
var skeleton: Skeleton3D
var follow := false
var paused := false
var chest: int
var pelvis: int
var elapsed := 0.0

func _ready() -> void:
	var clip := "Idle_SkyWeave" if "--original" in OS.get_cmdline_user_args() else "Idle_SkyWeave_Stride"
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(SOURCE + clip + ".glb", state) != OK:
		push_error("Failed to load Idle_SkyWeave")
		return
	dragon = document.generate_scene(state)
	add_child(dragon)
	player = dragon.find_children("*", "AnimationPlayer", true, false)[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play(clip)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#182638")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e1edf0")
	environment.ambient_light_energy = 1.25
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52, -30, 0)
	key.light_energy = 1.65
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 90
	add_child(key)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(250, 250)
	floor_mesh.mesh = plane
	var shader := Shader.new()
	shader.code = """shader_type spatial;
	
	varying vec2 coords;
	void vertex(){coords = VERTEX.xz;}
	void fragment(){
		vec2 uv = coords / 1.6;
		vec2 dist = abs(fract(uv - 0.5) - 0.5) / max(fwidth(uv), vec2(0.0001));
		float line = 1.0 - smoothstep(0.0, 1.0, min(dist.x, dist.y));
		ALBEDO = mix(vec3(0.027,0.046,0.072), vec3(0.052,0.084,0.12), line);
		ROUGHNESS = 1.0;
	}"""
	var grid := ShaderMaterial.new()
	grid.shader = shader
	floor_mesh.material_override = grid
	add_child(floor_mesh)
	add_child(camera)
	var target := Vector3(0, 7, 0)
	camera.position = target + Vector3(0, 26, 39)
	camera.look_at(target, Vector3.UP)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 19.0
	camera.current = true
	skeleton = dragon.find_children("*", "Skeleton3D", true, false)[0]
	chest = skeleton.find_bone("Bip001 Neck")
	pelvis = skeleton.find_bone("Bip001 Pelvis")
	follow = "--follow" in OS.get_cmdline_user_args()
	player.seek(0.0, true)

func _process(delta: float) -> void:
	if player:
		player.seek(fposmod(elapsed, CYCLE), true)
		if follow and chest >= 0 and pelvis >= 0:
			var a := skeleton.get_bone_global_pose(chest).origin
			var b := skeleton.get_bone_global_pose(pelvis).origin
			camera.position = skeleton.to_global(a.lerp(b, 0.39)) + Vector3(0, 12, 45)
			camera.size = 11.0
		else:
			camera.position = Vector3(0, 33, 39)
			camera.size = 19.0
		camera.look_at(camera.position - (Vector3(0, 12, 45) if follow else Vector3(0, 26, 39)), Vector3.UP)
		if not paused:
			elapsed += delta

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo():
		if event.keycode == KEY_TAB:
			follow = not follow
		if event.keycode == KEY_SPACE:
			paused = not paused



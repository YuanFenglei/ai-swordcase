extends Node3D

const SOURCE := "res://assets/anims/Move_Approach_LowCruise.glb"
const CYCLE := 0.6
const PASS_TIME := 2.4
const SPEED := 8.0
const GRID_STEP := 1.6

var dragon: Node3D
var player: AnimationPlayer
var camera := Camera3D.new()
var grid: ShaderMaterial
var elapsed := 0.0
var forward_pass := false

func _ready() -> void:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(SOURCE, state) != OK:
		push_error("无法加载低空疾行动作")
		return
	dragon = document.generate_scene(state)
	add_child(dragon)
	player = dragon.find_children("*", "AnimationPlayer", true, false)[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play("Move_Approach_LowCruise")
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#35383d")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#e1edf0")
	environment.ambient_light_energy = 0.90
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52, -30, 0)
	key.light_energy = 1.45
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 90
	add_child(key)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(250, 250)
	floor_mesh.mesh = plane
	var shader := Shader.new()
	shader.code = """shader_type spatial;
	uniform float offset;
	varying vec2 coords;
	void vertex(){coords = VERTEX.xz;}
	void fragment(){
		vec2 uv = (coords - vec2(0.0, offset)) / 1.6;
		vec2 dist = abs(fract(uv - 0.5) - 0.5) / max(fwidth(uv), vec2(0.0001));
		float line = 1.0 - smoothstep(0.0, 1.0, min(dist.x, dist.y));
		ALBEDO = mix(vec3(0.074,0.080,0.088), vec3(0.135,0.145,0.156), line);
		ROUGHNESS = 1.0;
	}"""
	grid = ShaderMaterial.new()
	grid.shader = shader
	floor_mesh.material_override = grid
	add_child(floor_mesh)
	add_child(camera)
	var target := Vector3(0, 1.15, 5.4)
	camera.position = target + Vector3(-36, 29, -12)
	camera.look_at(target, Vector3.UP)
	camera.fov = 27.0
	camera.current = true
	forward_pass = "--forward-pass" in OS.get_cmdline_user_args()
	pose_at(0.0)

func pose_at(seconds: float) -> void:
	if not player:
		return
	camera.fov = 38.0 if forward_pass else 27.0
	player.seek(fposmod(seconds, CYCLE), true)
	if forward_pass:
		dragon.position.z = (PASS_TIME * 0.5 - minf(seconds, PASS_TIME)) * SPEED
		grid.set_shader_parameter("offset", 0.0)
	else:
		dragon.position.z = 0.0
		grid.set_shader_parameter("offset", fposmod(seconds * SPEED, GRID_STEP))

func _process(delta: float) -> void:
	elapsed += delta
	pose_at(elapsed)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_SPACE and event.pressed and not event.echo:
		forward_pass = not forward_pass
		elapsed = 0.0
		pose_at(elapsed)

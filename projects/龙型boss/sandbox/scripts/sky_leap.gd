extends Node3D

var sequence := "--sequence" in OS.get_cmdline_user_args()
var clip := "Move_SwimLeap" if sequence else "Move_SkyLeap"
var source := "res://assets/anims/" + clip
var player: AnimationPlayer
var camera := Camera3D.new()
var backdrop := ShaderMaterial.new()
var follow: Array
var elapsed := 0.0
var paused := false

func _ready() -> void:
	follow = JSON.parse_string(FileAccess.get_file_as_string(source + ".json"))
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(source + ".glb", state) != OK:
		get_tree().quit(1)
		return
	var dragon := doc.generate_scene(state)
	add_child(dragon)
	player = dragon.find_children("*","AnimationPlayer",true,false)[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play(clip)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#101f38")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d7f4ff")
	env.ambient_light_energy = 1.42
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	for angle in [Vector3(-40, -58, 0),Vector3(-28, 125, 0)]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = angle
		light.light_energy = 1.85
		add_child(light)
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 22.5
	camera.position = Vector3(48,20,0)
	camera.look_at(Vector3(-2,10,0),Vector3.UP)
	camera.current = true
	var sky := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(46,25)
	sky.mesh = quad
	camera.add_child(sky)
	sky.position.z = -80
	var shader := Shader.new()
	shader.code = """shader_type spatial;
	render_mode unshaded, fog_disabled;
	uniform float sweep;
	float ridge(float a) {
		return .51*sin(a*3.+.4*sin(a*4.))+.22*sin(a*7.)+.15*sin(a*15.+sin(a*5.))+.042*sin(a*34.)+.009*sin(a*87.);
	}
	void fragment(){
		vec2 p=UV;
		float a=p.x*7.5+6.2831853*sweep;
		vec3 mist=vec3(.37,.49,.54);
		vec3 col=mix(vec3(.038,.113,.206),mist,smoothstep(.0,.88,p.y));
		float disk=length((p-vec2(.176,.155))*vec2(1.84,1.));
		col+=vec3(.23,.18,.11)*exp(-disk*9.)+vec3(.48,.36,.22)*(1.-smoothstep(.059,.060,disk));
		float cloud=sin(p.y*72.+1.1*sin(2.*a)+sin(3.*a+p.y*13.));
		col+=vec3(.021,.023,.025)*cloud*smoothstep(.25,.82,p.y);
		for(int k=0;k<3;k++){
			float f=float(k);
			float h=.814+.066*f+.049*ridge(a+f*3.5);
			vec3 ink=mix(vec3(.11,.20,.29),vec3(.006,.049,.092),f*.5);
			vec3 rock=mix(ink,mist,.49*smoothstep(0.,.14,p.y-h));
			col=mix(col,rock,smoothstep(h-.001,h+.002,p.y));
		}
		ALBEDO=col;
	}"""
	backdrop.shader=shader
	sky.material_override=backdrop

func _process(delta: float) -> void:
	if not player: return
	var f := fposmod(elapsed*30.,float(follow.size()-1))
	var i := int(f)
	player.seek(f/30.,true)
	var z := lerpf(follow[i],follow[i+1],f-i)
	camera.position.z = z+1.1
	if sequence:
		var t := f / 30.0
		var lift := smoothstep(4.45,6.05,t)*(1.0-smoothstep(8.12,9.85,t))
		var offset := Vector3(50.0,lerpf(30.0,10.0,lift),0.0)
		var focus := Vector3(-2.0*lift,lerpf(5.4,10.0,lift),z+1.1)
		camera.position = focus + offset
		camera.look_at(focus,Vector3.UP)
	backdrop.set_shader_parameter("sweep",(z-follow[0])/(follow[-1]-follow[0]))
	if not paused: elapsed += delta

func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"): paused = not paused

extends Node3D

var player: AnimationPlayer
var mat := ShaderMaterial.new()
var distance: Array
var elapsed := 0.0

func _ready() -> void:
	var clip := "Swim_Paddle" if "Paddle" in OS.get_cmdline_user_args() else "Swim_Wave"
	if "Glide" in OS.get_cmdline_user_args():
		clip = "Swim_Glide"
	for variant in ["RollB", "RollC", "Gaze"]:
		if variant in OS.get_cmdline_user_args():
			clip = "Swim_" + variant
	var source := "res://assets/anims/" + clip
	distance = JSON.parse_string(FileAccess.get_file_as_string(source+".json"))
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(source+".glb", state) != OK:
		get_tree().quit(1)
		return
	var dragon := document.generate_scene(state)
	add_child(dragon)
	player = dragon.find_children("*", "AnimationPlayer", true, false)[0]
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	player.play(clip)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#092038")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d2f6ff")
	env.ambient_light_energy = 1.65
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	for angle in [Vector3(-56, 20, 0),Vector3(-26,-135,0)]:
		var light := DirectionalLight3D.new()
		light.rotation_degrees = angle
		light.light_energy = 1.6
		add_child(light)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200,200)
	water.mesh = plane
	var sh := Shader.new()
	sh.code = """shader_type spatial;
	render_mode unshaded;
	uniform float phase;
	uniform float travel;
	uniform float period;
	varying vec2 pos;
	void vertex(){pos=VERTEX.xz;}
	void fragment(){
		float x=pos.x+5.5;
		float z=6.283185*(pos.y-travel)/period;
		float caustic=sin(z*3.+x*.45+sin(x*.7+phase))+cos(x*1.6+sin(z*4.-phase));
		vec3 deep=vec3(.016,.06,.115);
		vec3 surf=vec3(.018,.255,.345);
		vec3 c=mix(deep,surf,(1.-smoothstep(-18.,14.,x)));
		c+=vec3(.0,.012,.014)*pow(.5+.25*caustic,4.);
		vec2 uv=vec2(x*.55,z*2.546479);
		vec2 id=floor(uv);
		id.y=mod(id.y,16.);
		vec2 seed=fract(sin(vec2(dot(id,vec2(7.3,21.1)),dot(id,vec2(4.1,2.8))))*321.45);
		float fleck=length((fract(uv)-.15-.7*seed)*vec2(1.,1.4));
		c+=vec3(.33,.48,.58)*(1.-smoothstep(.009,.047,fleck))*seed.x;
		ALBEDO=c;
	}"""
	mat.shader=sh
	water.material_override=mat
	add_child(water)
	var camera := Camera3D.new()
	add_child(camera)
	var target := Vector3(0,5,2)
	camera.position=target+Vector3(29,38,0)
	camera.look_at(target,Vector3.UP)
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=19.8
	camera.current=true
	if clip == "Swim_Gaze" or "marker" in OS.get_cmdline_user_args():
		camera.size = 23.6
		camera.position.z = 0.0
		var xyz: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/anims/gaze_target.json"))
		var focus := Vector3(xyz[0],xyz[1],xyz[2])
		var gold := StandardMaterial3D.new()
		gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gold.albedo_color = Color("#ffce69")
		var orb := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.22
		ball.height = 0.44
		orb.mesh = ball
		orb.material_override = gold
		orb.position = focus
		add_child(orb)
		var halo := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = 0.48
		ring.outer_radius = 0.55
		halo.mesh = ring
		halo.material_override = gold
		halo.position = focus
		halo.basis = camera.basis * Basis(Vector3.RIGHT,PI/2)
		add_child(halo)
	mat.set_shader_parameter("period",distance.back())

func _process(delta: float) -> void:
	var t := fposmod(elapsed,8.0)
	player.seek(t,true)
	var i := int(t*30)
	mat.set_shader_parameter("travel",lerpf(distance[i],distance[i+1],t*30-i))
	mat.set_shader_parameter("phase",t*TAU/8)
	elapsed+=delta





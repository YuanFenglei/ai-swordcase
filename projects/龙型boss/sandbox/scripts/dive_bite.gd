extends "res://scripts/sky_leap.gd"

var detail := "--detail" in OS.get_cmdline_user_args()
var speed := 1.0

func _ready() -> void:
	clip = "Atk_DiveBite"
	source = "res://assets/anims/" + clip
	super._ready()

func tracked(i: int, part: int) -> Vector3:
	var p: Array = follow[i][part]
	return Vector3(p[0],p[1],p[2])

func _process(delta: float) -> void:
	if not player: return
	var f := fposmod(elapsed*30.,float(follow.size()-1))
	var i := int(f)
	player.seek(f/30.,true)
	var head := tracked(i,0).lerp(tracked(i+1,0),f-i)
	var tail := tracked(i,2).lerp(tracked(i+1,2),f-i)
	var hip := tracked(i,1).lerp(tracked(i+1,1),f-i)
	var focus := (head+tail)*.5
	focus.y = 14.7-5.7*smoothstep(31.,65.,f)-1.6*smoothstep(90.,120.,f)
	focus.z = lerpf(focus.z,hip.z,.25)
	var offset := Vector3(45.,16.,-9.)
	camera.size = 21.0
	if detail:
		focus = head+Vector3(0.,-.2,.0)
		offset = Vector3(45.,-12.,2.)
		camera.size = 4.2
	camera.position = focus+offset
	camera.look_at(focus,Vector3.UP)
	backdrop.set_shader_parameter("sweep",(16.6-head.z)/44.)
	if not paused: elapsed += delta*speed

func _unhandled_key_input(event: InputEvent) -> void:
	super._unhandled_key_input(event)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C: detail = not detail
			KEY_S: speed = 1.0 if speed < 1.0 else .25
			KEY_R: elapsed = 0.
			KEY_LEFT, KEY_RIGHT:
				paused = true
				elapsed = (round(elapsed*30.)+(1 if event.keycode==KEY_RIGHT else -1))/30.

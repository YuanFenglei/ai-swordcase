extends Camera3D

const HOME_TARGET := Vector3(1.94, 1.6, 8.18)
const HOME_DISTANCE := 53.5

var home_target := HOME_TARGET
var home_distance := HOME_DISTANCE
var target := HOME_TARGET
var distance := HOME_DISTANCE
var yaw := 2.18
var pitch := 0.36
var dragging := MOUSE_BUTTON_NONE


func _ready() -> void:
	_refresh()


func _refresh() -> void:
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	global_position = target + offset * distance
	look_at(target, Vector3.UP)


func _input(event: InputEvent) -> void:
	if not current:
		return
	# A drag that started in the viewport also ends when released over a panel.
	if event is InputEventMouseButton and not event.pressed and event.button_index == dragging:
		dragging = MOUSE_BUTTON_NONE
	elif event is InputEventMouseMotion and dragging != MOUSE_BUTTON_NONE:
		if dragging == MOUSE_BUTTON_LEFT:
			yaw -= event.relative.x * 0.007
			pitch = clampf(pitch + event.relative.y * 0.007, -0.12, 1.45)
		else:
			target += (-global_basis.x * event.relative.x + global_basis.y * event.relative.y) * distance * 0.0012
		_refresh()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not current:
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT:
				dragging = event.button_index
			MOUSE_BUTTON_WHEEL_UP:
				distance = maxf(1.5, distance / 1.13)
			MOUSE_BUTTON_WHEEL_DOWN:
				distance = minf(120.0, distance * 1.13)
			_:
				return
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F:
		target = home_target
		distance = home_distance
		yaw = 2.18
		pitch = 0.36
	else:
		return
	_refresh()
	get_viewport().set_input_as_handled()


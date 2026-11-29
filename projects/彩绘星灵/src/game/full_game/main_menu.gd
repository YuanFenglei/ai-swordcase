extends Control
## The host UI owns navigation and new-run confirmation.
signal start_requested

const StartupTrace = preload("res://full_game/startup_trace.gd")
const MAX_COVER_FILL_RATIO := 0.65
const NARROW_ART_WIDTH := 0.95
const NARROW_ART_MIN_HEIGHT := 0.90

@export var motion_enabled: bool = true

@onready var _cover: TextureRect = $Cover
@onready var _art_material: ShaderMaterial = _cover.material
@onready var _start: Button = $StartButton
@onready var _prompt: Label = $StartButton/StartPrompt


func _ready() -> void:
	var _startup_span := StartupTrace.scope("main_menu.gd:_ready")
	_prompt.text = _start.text
	_start.pressed.connect(func(): start_requested.emit())
	_focus_start_if_visible.call_deferred()
	resized.connect(_layout_cover)
	_layout_cover()
	_art_material.set_shader_parameter("animate_wind", motion_enabled)
	if motion_enabled:
		var breath := create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		breath.tween_property(_prompt, "modulate:a", 0.78, 1.45).from(1.0)
		breath.tween_property(_prompt, "modulate:a", 1.0, 1.45)
	StartupTrace.watch_cover(self)


func _focus_start_if_visible() -> void:
	if _start.is_inside_tree() and _start.is_visible_in_tree():
		_start.grab_focus()


func _layout_cover() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var ratio := size.aspect()
	var narrow_ratio := _cover.texture.get_size().aspect() * NARROW_ART_WIDTH
	var fit := Vector2.ONE
	if ratio < narrow_ratio:
		_cover.stretch_mode = TextureRect.STRETCH_SCALE
		fit = Vector2(NARROW_ART_WIDTH, maxf(ratio / narrow_ratio, NARROW_ART_MIN_HEIGHT))
	elif ratio > MAX_COVER_FILL_RATIO:
		_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	else:
		_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_art_material.set_shader_parameter("portrait_fit", fit)

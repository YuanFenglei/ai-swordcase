extends RefCounted
## Runtime settings loaded atomically from the single editable CFG file.
const DEFAULT_PATH := "res://球面基础/tuning.cfg"
const MOVE_SPEED := 5.0
const HERO_HEIGHT := 1.8
const MARKER_SPACING := 5.0
var RADII: Array[float] = [800.0, 1200.0, 1800.0]
var DEFAULT_INDEX := 1
var CAMERA_DISTANCE := 12.0
var CAMERA_MIN_DISTANCE := 4.0
var CAMERA_MAX_DISTANCE := 22.0
var CAMERA_FOCUS_HEIGHT := 1.8
var CAMERA_FOV := 50.0
var CAMERA_PITCH := PI / 12.0
var CAMERA_MIN_PITCH := PI / 18.0
var CAMERA_MAX_PITCH := PI / 9.0
var CAMERA_YAW := 0.0
var CAMERA_FOLLOW_SPEED := 12.0
var WIDE_ASPECT_LIMIT := 16.0 / 9.0
var YAW_SENSITIVITY := 0.006
var PITCH_SENSITIVITY := 0.004
var WHEEL_ZOOM_STEP := 0.7
var BUTTON_ZOOM_STEP := 1.4
var OVERVIEW_FOV := 62.0
var OVERVIEW_MARGIN := 1.18
# key, runtime property, minimum, maximum, convert degrees to radians.
const CAMERA_FIELDS := [
	["pitch_degrees", "CAMERA_PITCH", 0.0, 85.0, true],
	["min_pitch_degrees", "CAMERA_MIN_PITCH", 0.0, 85.0, true],
	["max_pitch_degrees", "CAMERA_MAX_PITCH", 0.0, 85.0, true],
	["fov_degrees", "CAMERA_FOV", 10.0, 120.0, false],
	["distance_m", "CAMERA_DISTANCE", 1.0, 100.0, false],
	["min_distance_m", "CAMERA_MIN_DISTANCE", 1.0, 100.0, false],
	["max_distance_m", "CAMERA_MAX_DISTANCE", 1.0, 100.0, false],
	["focus_height_m", "CAMERA_FOCUS_HEIGHT", 0.0, 20.0, false],
	["yaw_degrees", "CAMERA_YAW", -360.0, 360.0, true],
	["follow_speed", "CAMERA_FOLLOW_SPEED", 0.1, 100.0, false],
	["wide_aspect_limit", "WIDE_ASPECT_LIMIT", 0.0, 4.0, false],
	["yaw_degrees_per_pixel", "YAW_SENSITIVITY", 0.001, 5.0, true],
	["pitch_degrees_per_pixel", "PITCH_SENSITIVITY", 0.001, 5.0, true],
	["wheel_zoom_step_m", "WHEEL_ZOOM_STEP", 0.1, 20.0, false],
	["button_zoom_step_m", "BUTTON_ZOOM_STEP", 0.1, 20.0, false],
	["overview_fov_degrees", "OVERVIEW_FOV", 10.0, 120.0, false],
	["overview_margin", "OVERVIEW_MARGIN", 1.01, 2.0, false],
]


func _number(value: Variant, minimum: float, maximum: float) -> bool:
	return (
		(value is int or value is float)
		and is_finite(float(value))
		and float(value) >= minimum
		and float(value) <= maximum
	)


func load_file(path := DEFAULT_PATH) -> String:
	var cfg := ConfigFile.new()
	var error := cfg.load(path)
	if error != OK:
		return "%s: 无法读取配置（%s）" % [path, error_string(error)]
	var allowed := {"planet": ["diameters_m", "default_size"], "camera": []}
	for field in CAMERA_FIELDS:
		allowed.camera.append(field[0])
	for section in cfg.get_sections():
		if not allowed.has(section):
			return "未知配置分组：%s" % section
		for key in cfg.get_section_keys(section):
			if key not in allowed[section]:
				return "未知配置项：[%s] %s" % [section, key]
	var diameters: Variant = cfg.get_value("planet", "diameters_m", null)
	if not diameters is Array or diameters.size() != 3:
		return "[planet] diameters_m 必须包含三个递增直径"
	var radii: Array[float] = []
	for diameter in diameters:
		if not _number(diameter, 20.0, 20000.0):
			return "[planet] diameters_m 必须在20～20000米之间"
		if not radii.is_empty() and float(diameter) * 0.5 <= radii.back():
			return "[planet] diameters_m 必须递增"
		radii.append(float(diameter) * 0.5)
	var selected: Variant = cfg.get_value("planet", "default_size", null)
	if not selected is int or selected < 1 or selected > 3:
		return "[planet] default_size 必须是1、2或3"
	var values := {}
	for field in CAMERA_FIELDS:
		var value: Variant = cfg.get_value("camera", field[0], null)
		if not _number(value, field[2], field[3]):
			return "[camera] %s 必须是%s～%s之间的数值" % [field[0], field[2], field[3]]
		values[field[1]] = deg_to_rad(float(value)) if field[4] else float(value)
	if (
		values.CAMERA_MIN_PITCH > values.CAMERA_PITCH
		or values.CAMERA_PITCH > values.CAMERA_MAX_PITCH
	):
		return "俯角必须满足 min_pitch_degrees <= pitch_degrees <= max_pitch_degrees"
	if (
		values.CAMERA_MIN_DISTANCE > values.CAMERA_DISTANCE
		or values.CAMERA_DISTANCE > values.CAMERA_MAX_DISTANCE
	):
		return "距离必须满足 min_distance_m <= distance_m <= max_distance_m"
	if values.WIDE_ASPECT_LIMIT > 0.0 and values.WIDE_ASPECT_LIMIT < 1.0:
		return "wide_aspect_limit 必须是0或1～4"
	# No partial application if any field is invalid.
	RADII = radii
	DEFAULT_INDEX = selected - 1
	for property in values:
		set(property, values[property])
	return ""

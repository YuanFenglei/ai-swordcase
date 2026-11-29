extends RefCounted
## Startup-only wall-clock spans; inactive calls neither allocate spans nor write files.
const Span = preload("res://full_game/startup_span.gd")
const LIMIT := 4096
static var active := "--profile-startup" in OS.get_cmdline_user_args()
static var live := "--startup-live" in OS.get_cmdline_user_args()
static var logging_usec := 0
static var events: Array[Dictionary] = []
static var pending: Dictionary = {}
static var stack: Array[int] = []
static var problems: Array[String] = []
static var serial := 0
static var first_hook_usec := 0
static var entry := "direct_scene_late_hook"
static var output_path := ""
static var cover_armed := false


static func start(kind: String) -> void:
	if not active:
		return
	entry = kind
	first_hook_usec = Time.get_ticks_usec()
	output_path = "user://tests/startup_%d.json" % Time.get_unix_time_from_system()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--startup-report="):
			output_path = argument.trim_prefix("--startup-report=")
	print("STARTUP_BEGIN ", JSON.stringify({"entry": entry, "engine_ticks_usec": first_hook_usec}))
	mark("first_script_hook")


static func begin(label: String) -> int:
	if not active:
		return -1
	if first_hook_usec == 0:
		start(entry)
	if serial >= LIMIT:
		if not problems.has("Scope limit exceeded"):
			problems.append("Scope limit exceeded")
		return -1
	serial += 1
	pending[serial] = {"id": serial, "name": label, "start_usec": Time.get_ticks_usec(),
		"parent": stack.back() if not stack.is_empty() else -1, "child_usec": 0}
	stack.append(serial)
	_live_log("STARTUP_ENTER ", pending[serial])
	return serial


static func end(token: int) -> void:
	if token < 0 or not pending.has(token):
		return
	var ended := Time.get_ticks_usec()
	var event: Dictionary = pending[token]
	if stack.is_empty() or stack.back() != token:
		problems.append("Non-LIFO scope: " + str(event.name))
	stack.erase(token)
	pending.erase(token)
	event.end_usec = ended
	event.inclusive_usec = ended - int(event.start_usec)
	event.self_usec = maxi(0, int(event.inclusive_usec) - int(event.child_usec))
	if pending.has(event.parent):
		pending[event.parent].child_usec += int(event.inclusive_usec)
	events.append(event)
	_live_log("STARTUP_LEAVE ", event)


static func _live_log(prefix: String, event: Dictionary) -> void:
	if live:
		var started := Time.get_ticks_usec()
		print(prefix, JSON.stringify(event))
		logging_usec += Time.get_ticks_usec() - started


static func scope(label: String) -> RefCounted:
	if not active:
		return null
	var token := begin(label)
	if token < 0:
		return null
	var value := Span.new()
	value.token = token
	value.close = end
	return value


static func mark(label: String) -> void:
	var token := begin(label)
	end(token)


static func watch_cover(menu: Control) -> void:
	if not active or cover_armed:
		return
	cover_armed = true
	menu.draw.connect(_cover_draw, CONNECT_ONE_SHOT)


static func _cover_draw() -> void:
	if active:
		mark("cover.canvas_draw")
		RenderingServer.frame_post_draw.connect(_cover_frame, CONNECT_ONE_SHOT)


static func _cover_frame() -> void:
	finish("cover.frame_post_draw")


static func finish(reason: String) -> void:
	if not active:
		return
	mark(reason)
	active = false
	var completed := Time.get_ticks_usec()
	if reason == "cover.frame_post_draw":
		print("STARTUP_COVER ", JSON.stringify({"engine_ticks_usec": completed}))
	var report := {"schema": 1, "entry": entry, "engine_ticks_at_first_hook_usec": first_hook_usec,
		"live_logging": live, "live_logging_usec": logging_usec,
		"engine_ticks_at_finish_usec": completed, "observed_usec": completed - first_hook_usec,
		"reason": reason, "events": events, "open_scopes": pending.values(), "problems": problems,
		"clock": "Godot monotonic Time.get_ticks_usec; not OS process creation time",
		"limits": ["inclusive spans include dependencies; self excludes only instrumented direct children",
			"resource load in a fresh process includes transitive dependencies; do not sum different runs",
			"frame_post_draw is not display scanout; GPU and worker-thread execution are not CPU scopes",
			"native initialization before first hook requires engine log and external launcher clock"]}
	var error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_path).get_base_dir())
	var file := FileAccess.open(output_path, FileAccess.WRITE) if error == OK else null
	if file == null:
		push_error("Startup report could not be written: " + output_path)
	else:
		file.store_string(JSON.stringify(report, "\t") + "\n")
		file.close()
	for event in events:
		print("STARTUP_SCOPE ", JSON.stringify(event))
	print("STARTUP_REPORT ", JSON.stringify({"path": output_path, "reason": reason,
		"engine_ticks_usec": completed, "ok": file != null and pending.is_empty() and problems.is_empty()}))
	events.clear()

extends SceneTree
## Explicit diagnostic entry: start tracing BEFORE loading any gameplay dependency.
const Trace = preload("res://full_game/startup_trace.gd")


func _initialize() -> void:
	if not Trace.active:
		push_error("Startup profiling requires -- --profile-startup")
		quit(1)
		return
	Trace.start("profile_entry_before_main_resource")
	call_deferred("_load_target")


func _load_target() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--startup-module="):
			_load_module(argument.trim_prefix("--startup-module="))
			return
	var token := Trace.begin("resource.main_scene.load_including_dependencies")
	var scene := load("res://full_game/main.tscn") as PackedScene
	Trace.end(token)
	if scene == null:
		Trace.finish("main_scene.load_failed")
		quit(1)
		return
	token = Trace.begin("scene.main.instantiate_including_member_initializers")
	var game := scene.instantiate()
	Trace.end(token)
	token = Trace.begin("scene.main.enter_tree_and_ready")
	root.add_child(game)
	current_scene = game
	Trace.end(token)
	if "--startup-quit" in OS.get_cmdline_user_args():
		RenderingServer.frame_post_draw.connect(_quit_after_report)


func _load_module(path: String) -> void:
	if not path.begins_with("res://") or not FileAccess.file_exists(path):
		push_error("Startup module must name an existing project resource")
		Trace.finish("module.invalid_path")
		quit(1)
		return
	var token := Trace.begin("resource.module.load_including_dependencies:" + path)
	var resource := load(path)
	Trace.end(token)
	Trace.finish("module.loaded" if resource != null else "module.failed")
	quit(0 if resource != null else 1)


func _quit_after_report() -> void:
	if not Trace.active:
		quit()

extends SceneTree
## Window-rendered presentation fixtures; not a gameplay or phone acceptance run.
const Interface = preload("res://full_game/ui.gd")
const Fixture = preload("res://full_game/ui_test.gd")
var ui
var state: Dictionary
var folder: String


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	folder = ProjectSettings.globalize_path("res://../../_local/full-game/ui-render")
	DirAccess.make_dir_recursive_absolute(folder)
	root.content_scale_size = Vector2i(540, 960)
	root.size = Vector2i(540, 960)
	var fixture = Fixture.new()
	state = fixture.fixture()
	fixture.free()
	var background := ColorRect.new()
	background.color = Color("132539")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(background)
	ui = Interface.new()
	root.add_child(ui)
	ui.action_requested.connect(
		func(action: String, payload: Dictionary):
			if action == "pause":
				state.paused = payload.value
			if action == "color":
				state.color = payload.index
			ui.refresh(state)
	)
	ui.refresh(state)
	await capture("hud-540")
	ui._show_page("menu")
	await capture("menu-540")
	ui._show_page("active_confirm", state.slots[0])
	await capture("active-540")
	ui._show_page("harmonize")
	await capture("harmony-540")
	ui._page = ""
	ui.modal_open = false
	ui._modal.hide()
	ui.wheel.open_keyboard()
	await capture("wheel-540")
	ui.wheel.cancel()
	root.content_scale_size = Vector2i(360, 800)
	root.size = Vector2i(360, 800)
	ui.refresh(state)
	await capture("hud-360")
	ui._show_page("active")
	await capture("active-360")
	ui._show_page("team")
	await capture("team-360")
	print("UI fixtures rendered: ", folder)
	quit()


func capture(filename: String) -> void:
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder.path_join(filename + ".png"))

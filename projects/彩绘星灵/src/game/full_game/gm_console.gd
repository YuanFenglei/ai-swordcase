extends CanvasLayer
## Opt-in local console. It only dispatches requests and keeps UI state.
const Commands = preload("res://full_game/gm_commands.gd")
var game: Node3D
var panel: PanelContainer
var output: Label
var input: LineEdit
var prior_paused := false
var opened_page := false


func setup(host: Node3D) -> void:
	game = host
	layer = 100
	panel = PanelContainer.new()
	panel.position = Vector2(12, 120)
	panel.custom_minimum_size = Vector2(320, 0)
	var background := StyleBoxFlat.new()
	background.bg_color = Color("18212b")
	background.content_margin_left = 8
	background.content_margin_right = 8
	background.content_margin_top = 8
	background.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", background)
	add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(296, 200)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	output = Label.new()
	output.custom_minimum_size = Vector2(296, 0)
	output.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	output.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	output.text = "GM隔离存档 · F8开关\n输入 help 查看指令"
	scroll.add_child(output)
	input = LineEdit.new()
	input.placeholder_text = "例如 pet random 3 / enemy 20"
	input.text_submitted.connect(submit)
	column.add_child(input)
	var send := Button.new()
	send.text = "执行"
	send.pressed.connect(func(): submit(input.text))
	column.add_child(send)
	var close := Button.new()
	close.text = "关闭并恢复"
	close.pressed.connect(toggle)
	column.add_child(close)
	panel.hide()
	var button := Button.new()
	button.text = "GM"
	button.position = Vector2(12, 85)
	button.pressed.connect(toggle)
	add_child(button)


func toggle() -> void:
	if panel.visible:
		panel.hide()
		input.release_focus()
		if opened_page:
			game.hud.close_page()
		else:
			game.set_paused(prior_paused)
	else:
		prior_paused = game.paused
		opened_page = not game.hud.modal_open
		if opened_page:
			game.hud.open_page("pause")
		else:
			game.set_paused(true)
		game.joystick.release()
		panel.show()
		input.grab_focus()


func submit(command: String) -> void:
	output.text = Commands.execute(game.run, command)
	input.clear()
	game.world.tick()
	game.refresh_ui(false)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		toggle()
		get_viewport().set_input_as_handled()

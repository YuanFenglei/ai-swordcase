extends Button
## Native touch ownership avoids a global emulated mouse competing with the stick.
## Mouse/keyboard continue through BaseButton's normal event handling.
var touch_allowed: Callable
var touch_id := -1
var touch_inside := false
var touch_scroll: ScrollContainer


func _ready() -> void:
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is ScrollContainer and ancestor.has_method("begin_touch"):
			touch_scroll = ancestor
			break
		ancestor = ancestor.get_parent()
	visibility_changed.connect(
		func():
			if not is_visible_in_tree():
				release_touch()
	)


func _input(event: InputEvent) -> void:
	if touch_allowed.is_valid() and not touch_allowed.call():
		release_touch()
		return
	if event is InputEventScreenTouch:
		if event.index == touch_id and (not event.pressed or event.canceled):
			var activate: bool = (
				(touch_scroll == null or not touch_scroll.dragging)
				and not event.canceled
				and not disabled
				and is_visible_in_tree()
				and _contains(event.position)
			)
			release_touch()
			get_viewport().set_input_as_handled()
			if activate:
				pressed.emit()
		elif (
			event.pressed
			and not event.canceled
			and touch_id < 0
			and not disabled
			and is_visible_in_tree()
			and _contains(event.position)
		):
			if touch_scroll != null and not touch_scroll.begin_touch(event.index, event.position):
				return
			touch_id = event.index
			touch_inside = true
			button_down.emit()
			queue_redraw()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == touch_id:
		if touch_scroll != null:
			touch_scroll.move_touch(event.index, event.position)
		touch_inside = (
			_contains(event.position) and (touch_scroll == null or not touch_scroll.dragging)
		)
		queue_redraw()
		get_viewport().set_input_as_handled()


func _contains(point: Vector2) -> bool:
	if not get_global_rect().has_point(point):
		return false
	var ancestor := get_parent()
	while ancestor != null:
		if (
			ancestor is Control
			and (ancestor.clip_contents or ancestor is ScrollContainer)
			and not ancestor.get_global_rect().has_point(point)
		):
			return false
		ancestor = ancestor.get_parent()
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_EXIT_TREE:
		release_touch()


func release_touch() -> void:
	var was_held := touch_id >= 0
	if is_instance_valid(touch_scroll):
		touch_scroll.end_touch(touch_id)
	touch_id = -1
	touch_inside = false
	if was_held:
		button_up.emit()
	queue_redraw()


func _draw() -> void:
	if touch_id >= 0 and touch_inside and not disabled:
		draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color(0.8, 0.95, 1.0, 0.65), false, 2)

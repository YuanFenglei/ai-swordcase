extends ScrollContainer
## Native vertical drag for panels, including gestures that begin on a button.
var touch_id := -1
var dragging := false
var start_point := Vector2.ZERO
var start_scroll := 0


func begin_touch(id: int, point: Vector2) -> bool:
	if touch_id >= 0:
		return touch_id == id
	touch_id = id
	dragging = false
	start_point = point
	start_scroll = scroll_vertical
	return true


func move_touch(id: int, point: Vector2) -> void:
	if id != touch_id:
		return
	var distance := point.y - start_point.y
	if absf(distance) > 10.0:
		dragging = true
	if dragging:
		scroll_vertical = start_scroll - roundi(distance)


func end_touch(id: int) -> void:
	if touch_id == id:
		touch_id = -1
		dragging = false


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		end_touch(touch_id)
		return
	if event is InputEventScreenTouch:
		if event.index == touch_id and (not event.pressed or event.canceled):
			end_touch(event.index)
			get_viewport().set_input_as_handled()
		elif (
			event.pressed
			and not event.canceled
			and get_global_rect().has_point(event.position)
			and begin_touch(event.index, event.position)
		):
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == touch_id:
		move_touch(event.index, event.position)
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_EXIT_TREE:
		end_touch(touch_id)

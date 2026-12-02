extends Node

signal notice(message: String)
signal frame_event(kind: String, clip_id: String)
signal layer_transition_started(edge_id: String)
signal clip_changed

const FPS := 30.0
const STATE := "STATE"
const STATE_TRANSITION := "STATE_TRANSITION"
const LAYER_TRANSITION := "LAYER_TRANSITION"
const MARKERS := ["windup_end", "hitbox_start", "hitbox_end", "recovery_start"]
const EPSILON := 0.000001

var current_layer := ""
var current_state := ""
var current_clip := ""
var active_edge := ""
var phase := STATE
var paused := false

var _player: AnimationPlayer
var _tree: AnimationTree
var _blueprint: Dictionary
var _layers := {}
var _nodes := {}
var _machine := AnimationNodeStateMachine.new()
var _transitions := {}
var _playback: AnimationNodeStateMachinePlayback
var _queue: Array[Dictionary] = []
var _edge: Dictionary
var _pending_id := ""
var _pending_is_layer := false
var _position := 0.0
var _emitted_frame := -1


func setup(player: AnimationPlayer, tree: AnimationTree, blueprint: Dictionary) -> void:
	_player = player
	_tree = tree
	_blueprint = blueprint
	player.stop()
	tree.active = false
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	tree.anim_player = tree.get_path_to(player)
	tree.root_node = tree.get_path_to(player.get_node(player.root_node))
	for layer: Dictionary in blueprint.layers:
		_layers[layer.id] = layer
		for node: Dictionary in layer.nodes:
			_nodes[node.id] = node
	for id: String in blueprint.clips:
		if player.has_animation(id):
			_register_clip(id)
	tree.tree_root = _machine
	_playback = tree.get("parameters/playback")
	tree.active = true
	current_layer = blueprint.layers[0].id
	_enter_state(_layers[current_layer].entry_state, 0.0)


func _register_clip(id: String) -> void:
	var graph := AnimationNodeBlendTree.new()
	var clip := AnimationNodeAnimation.new()
	clip.animation = id
	graph.add_node("Clip", clip, Vector2(-540, 0))
	graph.add_node("Seek", AnimationNodeTimeSeek.new(), Vector2(-360, 0))
	graph.add_node("Rate", AnimationNodeTimeScale.new(), Vector2(-180, 0))
	graph.connect_node("Seek", 0, "Clip")
	graph.connect_node("Rate", 0, "Seek")
	graph.connect_node("output", 0, "Rate")
	_machine.add_node(id, graph)


func queued_edges() -> Array[String]:
	var ids: Array[String] = []
	for edge in _queue:
		ids.append(edge.id)
	return ids


func _reject(message: String) -> bool:
	notice.emit(message)
	return false


func _busy() -> bool:
	return phase != STATE or _playback.get_fading_from_node() != &""


func _defer_request(id: String, is_layer: bool) -> bool:
	_pending_id = id
	_pending_is_layer = is_layer
	paused = false
	notice.emit("已排队：%s，当前混合或转场结束后执行。" % id)
	return true


func _apply_pending() -> bool:
	if _pending_id.is_empty() or _busy():
		return false
	var id := _pending_id
	_pending_id = ""
	var label: String = _layers[id].get("label", id) if _pending_is_layer else _nodes[id].get("label", id)
	notice.emit("预演 · %s" % label)
	if _pending_is_layer:
		return request_layer(id)
	return request_state(id)


func request_state(id: String) -> bool:
	var layer: Dictionary = _layers[current_layer]
	if not _nodes.has(id) or not layer.nodes.has(_nodes[id]):
		return _reject("当前层无法到达该状态，请先切换层级。")
	var required := str(_nodes[id].get("required_from", ""))
	if phase == STATE and id != current_state and not required.is_empty() and required != current_state:
		return _reject("无法从 %s 切入 %s，须先进入 %s。" % [current_state, id, required])

	if _busy():
		return _defer_request(id, false)
	if id == current_state:
		_queue.clear()
		paused = false
		_play_clip(current_clip, 0.0)
		return true
	var visited := {current_state: {}}
	var frontier: Array[String] = [current_state]
	while not frontier.is_empty() and not visited.has(id):
		var source: String = frontier.pop_front()
		for edge: Dictionary in layer.edges:
			if edge.from != source or visited.has(edge.to):
				continue
			var prerequisite := str(_nodes[edge.to].get("required_from", ""))
			if not prerequisite.is_empty() and prerequisite != source:
				continue
			visited[edge.to] = edge
			frontier.append(edge.to)
	if not visited.has(id):
		return _reject("当前状态到 %s 没有可用的有向路径。" % id)
	_queue.clear()
	var cursor := id
	while cursor != current_state:
		var edge: Dictionary = visited[cursor]
		_queue.push_front(edge)
		cursor = edge.from
	paused = false
	_begin_edge(_queue.pop_front(), false)
	return true


func request_layer(id: String) -> bool:
	if not _layers.has(id):
		return _reject("未定义层级：%s。" % id)
	if _busy():
		return _defer_request(id, true)
	if id == current_layer:
		return true
	for edge: Dictionary in _blueprint.layer_transitions:
		if edge.from_layer == current_layer and edge.to_layer == id:
			_queue.clear()
			paused = false
			_begin_edge(edge, true)
			return true
	return _reject("从当前层到 %s 没有层级转场。" % id)


func _begin_edge(edge: Dictionary, cross_layer: bool) -> void:
	_edge = edge
	active_edge = edge.id
	phase = LAYER_TRANSITION if cross_layer else STATE_TRANSITION
	if cross_layer:
		layer_transition_started.emit(active_edge)
	var clip := str(edge.get("transition_clip", ""))
	if not clip.is_empty() and _machine.has_node(clip):
		_play_clip(clip, float(edge.xfade_time))
		return
	if cross_layer:
		notice.emit("待补层级过渡动画，使用配置的混合时间切层。")
	_finish_edge()


func _finish_edge() -> void:
	var destination: String
	if phase == LAYER_TRANSITION:
		current_layer = _edge.to_layer
		destination = _edge.get("target_state", _layers[current_layer].entry_state)
	else:
		destination = _edge.to
	_enter_state(destination, float(_edge.xfade_time))


func _enter_state(id: String, fade: float) -> void:
	phase = STATE
	active_edge = ""
	_edge = {}
	current_state = id
	_play_clip(_nodes[id].clip_id, fade)


func _play_clip(id: String, fade: float) -> void:
	var source := current_clip
	current_clip = id
	_position = 0.0
	_emitted_frame = -1
	refresh_settings()
	if source.is_empty():
		_playback.start(id, true)
	elif source == id:
		_tree.set("parameters/%s/Seek/seek_request" % id, 0.0)
	else:
		var key := [source, id]
		if not _transitions.has(key):
			var transition := AnimationNodeStateMachineTransition.new()
			transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
			_machine.add_transition(source, id, transition)
			_transitions[key] = transition
		_transitions[key].xfade_time = maxf(0.0, fade)
		_playback.travel(id)
		_tree.advance(0.0)
	_tree.advance(0.0)
	clip_changed.emit()
	_emit_through(0)


func _settings() -> Dictionary:
	return _nodes[current_state] if phase == STATE else _blueprint.clips[current_clip]


func refresh_settings() -> void:
	if not current_clip.is_empty():
		_tree.set("parameters/%s/Rate/scale" % current_clip, _rate())


func _rate() -> float:
	return maxf(0.01, float(_settings().get("play_rate", 1.0)))


func refresh_clip(id: String) -> void:
	if not _player.has_animation(id):
		return
	if not _machine.has_node(id):
		_register_clip(id)
	_tree.clear_caches()
	if current_clip == id:
		_sample_frame(frame_index())
		clip_changed.emit()


func set_paused(value: bool) -> void:
	paused = value


func start_preview_at(layer_id: String, state_id: String) -> void:
	# Starting the demo and taking manual control both discard the previous route.
	_queue.clear()
	_pending_id = ""
	current_layer = layer_id
	current_clip = ""
	paused = false
	_enter_state(state_id, 0.0)


func seek_frame(frame: int) -> void:
	if current_clip.is_empty():
		return
	paused = true
	if not _pending_id.is_empty():
		_pending_id = ""
		notice.emit("已定位到选定帧，取消之前排队的点击")
	_sample_frame(frame)


func _sample_frame(frame: int) -> void:
	var clamped := clampi(frame, 0, last_frame())
	_position = minf(clamped / FPS, _player.get_animation(current_clip).length)
	_playback.start(current_clip, true)
	_tree.advance(0.0)
	_tree.set("parameters/%s/Seek/seek_request" % current_clip, _position)
	_tree.advance(0.0)
	_emitted_frame = clamped


func frame_index() -> int:
	return clampi(roundi(_position * FPS), 0, last_frame())


func last_frame() -> int:
	if current_clip.is_empty():
		return 0
	return clip_last_frame(_player.get_animation(current_clip))


static func clip_last_frame(clip: Animation) -> int:
	var samples := ceili(clip.length * FPS - 0.00001)
	return maxi(0, samples - 1) if clip.loop_mode != Animation.LOOP_NONE else samples


func update(delta: float) -> void:
	if paused or current_clip.is_empty():
		return
	var remaining := delta
	while remaining > EPSILON:
		_apply_pending()
		var animation := _player.get_animation(current_clip)
		var duration := animation.length
		if duration <= EPSILON:
			return
		var rate := _rate()
		var step := minf(remaining, maxf(0.0, duration - _position) / rate)
		# An AnimationNodeStateMachine postpones travel until the outgoing mix ends.
		# Split at that actual boundary so a large delta and small ticks agree.
		if _playback.get_fading_from_node() != &"":
			var fade_left := maxf(EPSILON, _playback.get_fading_length() - _playback.get_fading_position())
			if step <= EPSILON:
				step = minf(remaining, fade_left)
			else:
				step = minf(step, fade_left)
		_tree.advance(step)
		_position = minf(duration, _position + step * rate)
		remaining -= step
		_emit_through(frame_index())
		if _apply_pending():
			continue
		if _position < duration - EPSILON:
			continue
		if _playback.get_fading_from_node() != &"" and animation.loop_mode == Animation.LOOP_NONE:
			continue
		if phase != STATE:
			_finish_edge()
			_apply_pending()
		elif not _queue.is_empty() and not _busy():
			_begin_edge(_queue.pop_front(), false)
		elif animation.loop_mode != Animation.LOOP_NONE:
			_position = 0.0
			_emitted_frame = -1
			_emit_through(0)
		else:
			var exit_edge := _auto_exit()
			if exit_edge.is_empty():
				return
			_begin_edge(exit_edge, false)


func _auto_exit() -> Dictionary:
	for edge: Dictionary in _layers[current_layer].edges:
		if edge.from == current_state and edge.get("auto_exit", false):
			return edge
	return {}


func _emit_through(frame: int) -> void:
	var settings := _settings()
	var markers_enabled := not bool(settings.get("loop", false)) or settings.has("socket")
	if not markers_enabled:
		for marker: String in MARKERS:
			if int(settings.get(marker + "_frame", 0)) > 0:
				markers_enabled = true
				break
	for index in range(_emitted_frame + 1, frame + 1):
		for marker: String in MARKERS:
			var value := int(settings.get(marker + "_frame", -1))
			if markers_enabled and value == index:
				frame_event.emit(marker, current_clip)
		for event: Dictionary in settings.get("events", []):
			if int(event.frame) == index:
				frame_event.emit(event.type, current_clip)
	_emitted_frame = frame

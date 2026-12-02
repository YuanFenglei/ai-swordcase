extends Node

const FPS := 30.0
const IDLE := "Idle_Base"
const MOVE := "Move_Approach"
const BITE := "Atk_Bite"
const TAIL := "Atk_TailSweep"
const RECOVERY := "Recovery_Pant"
const STAGGER := "Stagger_Down"
const STATES := [IDLE, MOVE, BITE, TAIL, RECOVERY, STAGGER]
const ROUTES := {
	IDLE: [MOVE, BITE, TAIL, RECOVERY, STAGGER],
	MOVE: [IDLE, BITE],
	BITE: [IDLE, RECOVERY],
	TAIL: [IDLE],
	RECOVERY: [IDLE, STAGGER],
	STAGGER: [IDLE],
}

var current: String = IDLE
var paused := false
var bite_to_recovery := false

var _player: AnimationPlayer
var _tree: AnimationTree
var _configs: Dictionary
var _machine := AnimationNodeStateMachine.new()
var _playback: AnimationNodeStateMachinePlayback


func setup(player: AnimationPlayer, tree: AnimationTree, configs: Dictionary) -> void:
	_player = player
	_tree = tree
	_configs = configs
	_player.stop()
	_tree.active = false
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.anim_player = _tree.get_path_to(_player)
	_tree.root_node = _tree.get_path_to(_player.get_node(_player.root_node))
	for state: String in STATES:
		_set_loop_mode(state)
		_machine.add_node(state, _clip_graph(state))
	for source: String in STATES:
		for destination: String in ROUTES[source]:
			var edge := AnimationNodeStateMachineTransition.new()
			edge.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
			_machine.add_transition(source, destination, edge)
	_tree.tree_root = _machine
	_playback = _tree.get("parameters/playback")
	for state: String in STATES:
		refresh_settings(state)
	_tree.active = true
	focus(IDLE, true)


func _clip_graph(state: String) -> AnimationNodeBlendTree:
	var graph := AnimationNodeBlendTree.new()
	var clip := AnimationNodeAnimation.new()
	clip.animation = state
	graph.add_node("Clip", clip, Vector2(-540, 0))
	graph.add_node("Seek", AnimationNodeTimeSeek.new(), Vector2(-360, 0))
	graph.add_node("Rate", AnimationNodeTimeScale.new(), Vector2(-180, 0))
	graph.connect_node("Seek", 0, "Clip")
	graph.connect_node("Rate", 0, "Seek")
	graph.connect_node("output", 0, "Rate")
	return graph


func _set_loop_mode(state: String) -> void:
	var clip := _player.get_animation(state)
	clip.loop_mode = Animation.LOOP_LINEAR if state in [IDLE, MOVE] else Animation.LOOP_NONE


func update(delta: float) -> void:
	if paused or _playback == null:
		return
	_advance(delta)
	if current in [IDLE, MOVE] or not _playback.get_travel_path().is_empty():
		return
	var length := _player.get_animation(current).length
	if _playback.get_current_play_position() >= length - 0.00001:
		focus(RECOVERY if current == BITE and bite_to_recovery else IDLE, false)


func _advance(delta: float) -> void:
	_tree.advance(delta)
	current = _playback.get_current_node()


func focus(state: String, hard: bool) -> void:
	if state not in STATES:
		return
	paused = false
	if hard or state == current:
		_playback.start(state, true)
	else:
		_playback.travel(state)
		# Travel selects the next node, then resets its playback on the following tick.
		_advance(0.0)
	_advance(0.0)


func set_paused(value: bool) -> void:
	paused = value


func seek_frame(frame: int) -> void:
	paused = true
	# Remove any outgoing pose from an active fade before sampling a single clip.
	_playback.start(current, true)
	_advance(0.0)
	var seconds := minf(clampi(frame, 0, last_frame()) / FPS, _player.get_animation(current).length)
	_tree.set("parameters/%s/Seek/seek_request" % current, seconds)
	_advance(0.0)


func frame_index() -> int:
	if _playback == null:
		return 0
	var position := _playback.get_current_play_position()
	if is_equal_approx(position, _player.get_animation(current).length):
		return last_frame()
	return clampi(roundi(position * FPS), 0, last_frame())


func last_frame() -> int:
	if _player == null:
		return 0
	return clip_last_frame(_player.get_animation(current))


static func clip_last_frame(clip: Animation) -> int:
	var sample_count := ceili(clip.length * FPS - 0.00001)
	# Loop clips wrap to frame zero at their duration.
	return maxi(0, sample_count - 1) if clip.loop_mode != Animation.LOOP_NONE else sample_count


func refresh_settings(state: String) -> void:
	if state not in STATES:
		return
	var settings: Dictionary = _configs[state]
	_tree.set("parameters/%s/Rate/scale" % state, float(settings["play_rate"]))
	for index in _machine.get_transition_count():
		if _machine.get_transition_to(index) == state:
			_machine.get_transition(index).xfade_time = float(settings["xfade_time"])


func refresh_clip(state: String) -> void:
	if state not in STATES:
		return
	_set_loop_mode(state)
	_tree.clear_caches()
	focus(state, true)

extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
## Frame-based liquid feedback. Damage and retained paint belong to their existing authorities.
var frames := preload("res://full_game/splash_frame_fx.gd").new()
var spray_balls := preload("res://full_game/spray_ball_view.gd").new()
var impacts := preload("res://full_game/brush_impact_fx.gd").new()


func setup(world: Node3D) -> void:
	frames.setup(world)
	world.add_child(impacts)


func update(world: Node3D, effects: Array, settings: Dictionary) -> void:
	var _startup_span := StartupTrace.scope("brush_fx.gd:update")
	spray_balls.update(world, effects)
	frames.update(effects, settings)
	impacts.update(world, effects, settings)

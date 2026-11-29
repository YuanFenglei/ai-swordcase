extends RefCounted
## Presentation-only, premultiplied frame interpolation and short action crossfades.
const TRANSITION := 0.12


static func sample(sprite: Sprite3D, clock: float, selection: Dictionary) -> void:
	if not sprite.material_override is ShaderMaterial:
		return
	var material: ShaderMaterial = sprite.material_override
	# 2026-11-11试玩：相邻姿势交叉淡化会同时显示不同位置的脚，形成幻影。
	# blend=false须同时禁用帧间和动作/转向融合，并将缓存权重清零，避免后续过渡带回重影。
	# 此开关只影响图像采样；角色位置和镜头的平滑插值应继续保留。
	var enabled: bool = selection.get("blend", true)
	var current := {
		"texture": sprite.texture, "atlas": Vector2(sprite.hframes, sprite.vframes),
		"frame": sprite.frame, "next": int(selection.next),
		"weight": float(selection.weight) if enabled else 0.0,
		"key": str(selection.key), "clock": clock
	}
	var last: Dictionary = sprite.get_meta("blend_sample", {})
	if last.is_empty() or clock < float(last.clock):
		sprite.set_meta("blend_previous", current)
		sprite.set_meta("blend_started", clock - TRANSITION)
	elif last.key != current.key:
		sprite.set_meta("blend_previous", last)
		sprite.set_meta("blend_started", clock)
	var previous: Dictionary = sprite.get_meta("blend_previous", current)
	material.set_shader_parameter("art", sprite.texture)
	material.set_shader_parameter("atlas", current.atlas)
	material.set_shader_parameter("frame_blending", enabled)
	material.set_shader_parameter("next_frame", current.next)
	material.set_shader_parameter("frame_weight", current.weight)
	material.set_shader_parameter("previous_art", previous.texture)
	material.set_shader_parameter("previous_atlas", previous.atlas)
	material.set_shader_parameter("previous_frame", previous.frame)
	material.set_shader_parameter("previous_next", previous.next)
	material.set_shader_parameter("previous_weight", previous.weight)
	var age := clock - float(sprite.get_meta("blend_started", clock))
	# Single-frame movement also bypasses turn and stop/start crossfades.
	var action_weight := smoothstep(0.0, TRANSITION, age) if enabled else 1.0
	material.set_shader_parameter("action_weight", action_weight)
	sprite.set_meta("blend_sample", current)

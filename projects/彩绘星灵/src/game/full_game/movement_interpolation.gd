extends RefCounted
## Fixed-tick snapshots. Never feed rendered transforms back into simulation.
var samples: Dictionary = {}


func restore() -> void:
	for node in samples:
		if is_instance_valid(node):
			node.global_transform = samples[node].current


func reset() -> void:
	restore()
	samples.clear()


func capture(nodes: Array) -> void:
	var next: Dictionary = {}
	for node in nodes:
		if not is_instance_valid(node) or not node.visible:
			continue
		var current: Transform3D = node.global_transform
		var previous: Transform3D = samples[node].current if samples.has(node) else current
		next[node] = {"previous": previous, "current": current}
	samples = next


func render(fraction: float) -> void:
	for node in samples:
		if not is_instance_valid(node):
			continue
		var item: Dictionary = samples[node]
		var transform: Transform3D = item.previous.interpolate_with(
			item.current, clampf(fraction, 0, 1)
		)
		# Preserve spherical altitude instead of cutting a chord through the ground.
		var radius := lerpf(
			item.previous.origin.length(), item.current.origin.length(), clampf(fraction, 0, 1)
		)
		transform.origin = transform.origin.normalized() * radius
		node.global_transform = transform

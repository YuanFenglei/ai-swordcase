extends RefCounted
## Frozen v3 in-flight compatibility only. New releases always carry a target.
const DRAW_TIME = 0.62


static func inside(
	brush: String,
	p: Vector2,
	origin: Vector2,
	direction: Vector2,
	mods: Dictionary = {},
	active: bool = false
) -> bool:
	var d = direction.normalized()
	var q = p - origin
	var x = q.dot(Vector2(-d.y, d.x))
	var y = q.dot(d)
	var size = 1.7 if active else 1.0
	var reach = 1.0 + 0.15 * float(mods.get("reach", 0))
	var width = 1.0 + 0.20 * float(mods.get("width", 0))
	x /= size
	y /= size
	match brush:
		"bucket":
			return (
				Vector2(x, y).length() <= 3.0 * reach
				and y >= 0
				and absf(atan2(x, y)) <= deg_to_rad(35)
			)
		"horizontal":
			return (
				absf(x) <= 3.0 * float(mods.get("horizontal_length", 1.0))
				and absf(y - 4.0 * reach) <= 0.5 * width
			)
		"vertical":
			return absf(x) <= 0.5 * width and absf(y - 4.0 * reach) <= 3.0
		"ring":
			return (
				absf(Vector2(x, y).length() - 3.5 * (1.0 + 0.15 * float(mods.get("ring", 0))))
				<= 0.5
			)
		"circle":
			return (
				Vector2(x, y - 4.5 * reach).length()
				<= 2.25 * (1.0 + 0.15 * float(mods.get("circle", 0)))
			)
		"triple":
			for center in [
				Vector2(0, 4.5 * reach + 1.732),
				Vector2(-1.5, 4.5 * reach - 0.866),
				Vector2(1.5, 4.5 * reach - 0.866)
			]:
				if (
					Vector2(x, y).distance_to(center)
					<= 0.875 * (1.0 + 0.2 * float(mods.get("triple", 0)))
				):
					return true
	return false


static func local_point(effect: Dictionary, point: Vector2) -> Vector2:
	var direction: Vector2 = effect.direction.normalized()
	var relative: Vector2 = (point - Vector2(effect.pos)) / (1.7 if effect.active else 1.0)
	return Vector2(relative.dot(Vector2(-direction.y, direction.x)), relative.dot(direction))


static func arrival(effect: Dictionary, point: Vector2) -> float:
	var p := local_point(effect, point)
	var mods: Dictionary = effect.mods
	var reach := 1.0 + 0.15 * float(mods.get("reach", 0))
	var progress := 0.0
	match effect.brush:
		"bucket":
			progress = p.length() / (3.0 * reach)
		"horizontal":
			progress = (p.x / (3.0 * float(mods.get("horizontal_length", 1.0))) + 1.0) * 0.5
		"vertical":
			progress = (p.y - 4.0 * reach + 3.0) / 6.0
		"ring":
			progress = fposmod(atan2(p.x, p.y), TAU) / TAU
		"circle":
			progress = (
				p.distance_to(Vector2(0, 4.5 * reach))
				/ (2.25 * (1.0 + 0.15 * float(mods.get("circle", 0))))
			)
		"triple":
			var centers := [
				Vector2(-1.5, 4.5 * reach - 0.866),
				Vector2(0, 4.5 * reach + 1.732),
				Vector2(1.5, 4.5 * reach - 0.866)
			]
			var nearest := 0
			for i in range(1, 3):
				if p.distance_to(centers[i]) < p.distance_to(centers[nearest]):
					nearest = i
			progress = (
				float(nearest) * 0.32
				+ (
					0.26
					* p.distance_to(centers[nearest])
					/ (0.875 * (1.0 + 0.2 * float(mods.get("triple", 0))))
				)
			)
	return 0.10 + clampf(progress, 0.0, 1.0) * (DRAW_TIME - 0.10)

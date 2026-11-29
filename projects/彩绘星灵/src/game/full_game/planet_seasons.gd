extends RefCounted
## Stable save IDs and landscape colours. The encounter RNG belongs to Level.
const SPRING := "spring"
const IDS := [SPRING, "summer", "autumn"]
const PALETTES := {
	"spring": {"title": "春日平原", "meadow_tint": Vector3.ONE, "canopy": Color(0.96, 0.80, 0.86)},
	"summer": {"title": "夏季平原", "meadow_tint": Vector3(0.64, 0.92, 0.82), "canopy": Color("65ad58")},
	"autumn": {"title": "秋日平原", "meadow_tint": Vector3(1.42, 0.80, 0.48), "canopy": Color("df7941")},
}


static func palette_for(state: Dictionary) -> Dictionary:
	return PALETTES[state.get("planet_season", SPRING)]


static func draw(run_seed: int, planet: int, previous: String = "") -> String:
	var random := RandomNumberGenerator.new()
	random.seed = hash("plain-season:%d:%d" % [run_seed, planet])
	var previous_index := IDS.find(previous)
	if previous_index < 0:
		return IDS[random.randi_range(0, IDS.size() - 1)]
	var offset := random.randi_range(1, IDS.size() - 1)
	return IDS[(previous_index + offset) % IDS.size()]

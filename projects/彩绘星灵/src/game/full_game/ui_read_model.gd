extends RefCounted
## Detached UI read model. Queries cannot mutate simulation or configuration.
const C = preload("res://full_game/catalog.gd")
const Attributes = preload("res://full_game/attack_attributes.gd")
const Encounters = preload("res://full_game/encounter_system.gd")
const HeroInk = preload("res://full_game/hero_ink.gd")
const Seasons = preload("res://full_game/planet_seasons.gd")
# Detached, read-only species table shared by HUD snapshots until the configuration changes.
static var _species_view: Dictionary = {}
static var _species_signature := 0


static func snapshot(data: Dictionary, profile: Dictionary, settings: Dictionary,
	message: String, offers: Dictionary, include_ground_fragments: bool = true) -> Dictionary:
	var s := _detached_state(data, include_ground_fragments)
	if s.is_empty():
		s = {
			"phase": "menu",
			"panel": "",
			"slots": [],
			"selected_slot_id": 0,
			"capacity": 3,
			"health": 5,
			"max_health": 5,
			"ink": [60, 60, 60, 60, 60, 60],
			"color": 0,
			"seed": 0,
			"node": {},
			"firing": true,
			"cooldown": 0,
			"upgrades": {},
			"pending_reward": {},
			"upgrade_choices": [],
			"route_options": []
		}
	if not data.is_empty():
		# The map displays the season. The saved planet_theme still identifies the encounter theme.
		s.planet_theme = Seasons.palette_for(data).title
	s.upgrade_choices = offers.upgrade_choices.call()
	s.fragment_pickup_radius = offers.fragment_pickup_radius.call()
	var source: Dictionary = data.get("hero", {"id": -1, "species": "fox", "stage": 1, "attack_cooldown": 0.0})
	s.current_brush = C.SPECIES[source.species].brush
	s.current_species = source.species
	s.hero_species = source.species
	s.cooldown = source.attack_cooldown
	s.attack_interval = Attributes.ordinary(source, data.get("upgrades", {})).interval
	s.hero_palette = {
		"selected": HeroInk.selected_color(data),
		"unlocked": HeroInk.unlocked_mask(data),
	}
	s.species_info = _species_info()
	for slot in s.slots:
		slot.erase("active_offer")
		slot.preview = Attributes.ordinary(slot, data.get("upgrades", {}))
	s.discoveries = profile.discoveries.duplicate(true)
	s.albums = profile.albums.duplicate(true)
	s.settings = settings.duplicate(true)
	s.message = message
	s.stats = {
		"kills": data.get("kills", 0),
		"elapsed": data.get("elapsed", 0),
		"nodes": int(data.get("normal_clears", 0)) + int(data.get("elite_clears", 0)),
		"seed": data.get("seed", 0)
	}
	s.can_continue = not data.is_empty() and data.phase != "summary"
	s.can_harmonize = offers.can_harmonize.call()
	s.can_reorder = offers.safe.call()
	s.evolution_ready = 0
	for slot in s.slots:
		slot.evolution = offers.evolution_offer.call(int(slot.id))
		if slot.evolution.available:
			s.evolution_ready += 1
	s.departure = offers.departure_offer.call()
	s.node_activation = offers.node_activation_offer.call()
	s.portal = offers.portal_snapshot.call()
	if s.phase == "battle":
		s.guards_remaining = Encounters.guards_remaining(data)
	return s


static func _detached_state(data: Dictionary, include_ground_fragments: bool) -> Dictionary:
	var view := data.duplicate()
	for field in ["paint", "ground", "color_score_cells", "effects", "enemies", "corpses", "hazards"]:
		view.erase(field)
	if not include_ground_fragments:
		view.erase("fragments")
	return view.duplicate(true)


static func _species_info() -> Dictionary:
	# The HUD refreshes about twelve times a second; hashing is far cheaper than a deep copy.
	var signature := C.SPECIES.hash()
	if _species_view.is_empty() or signature != _species_signature:
		var view: Dictionary = C.SPECIES.duplicate(true)
		for species in view:
			view[species].base_damage = C.SPECIES[species].attack.damage
			view[species].base_dot = C.SPECIES[species].attack.dot
		_freeze_config(view)
		_species_view = view
		_species_signature = signature
	return _species_view


static func _freeze_config(value: Variant) -> void:
	if value is Dictionary:
		for child in value.values():
			_freeze_config(child)
		value.make_read_only()
	elif value is Array:
		for child in value:
			_freeze_config(child)
		value.make_read_only()

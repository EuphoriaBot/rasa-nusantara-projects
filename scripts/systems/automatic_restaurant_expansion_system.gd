class_name AutomaticRestaurantExpansionSystem
extends Node

signal expansion_level_completed(
	business_level: int,
	chunk_coordinate: Vector2i,
	chunk_type: String,
	display_name: String
)
signal expansion_level_failed(business_level: int, reason: String)

const FIRST_EXPANSION_LEVEL: int = 11
const MAX_BUSINESS_LEVEL: int = 50
const INVALID_COORDINATE: Vector2i = Vector2i(2147483647, 2147483647)
const NEIGHBOR_OFFSETS: Array[Vector2i] = [
	Vector2i.LEFT,
	Vector2i.RIGHT,
	Vector2i.UP,
	Vector2i.DOWN
]

# Every Level 11-50 has an explicit facility blueprint. The blueprint changes
# the new property chunk, not the restaurant's primary visual stage.
const MILESTONE_BLUEPRINTS: Dictionary = {
	11: {"chunk_type": "dining_area", "display_name": "Ruang Makan Tambahan I"},
	12: {"chunk_type": "kitchen", "display_name": "Dapur Produksi Tambahan"},
	13: {"chunk_type": "regional_pavilion", "display_name": "Paviliun Kuliner Daerah"},
	14: {"chunk_type": "garden", "display_name": "Taman Tropis Restoran"},
	15: {"chunk_type": "dining_area", "display_name": "Ruang Makan Keluarga II"},
	16: {"chunk_type": "dining_area", "display_name": "Area Makan VIP"},
	17: {"chunk_type": "parking", "display_name": "Area Parkir Luas"},
	18: {"chunk_type": "service_area", "display_name": "Pusat Layanan Restoran"},
	19: {"chunk_type": "garden", "display_name": "Taman Tematik Nusantara"},
	20: {"chunk_type": "decorative_area", "display_name": "Plaza Kuliner Nusantara"},
	21: {"chunk_type": "kitchen", "display_name": "Dapur Persiapan Terpusat"},
	22: {"chunk_type": "warehouse", "display_name": "Gudang Bahan Baku"},
	23: {"chunk_type": "regional_pavilion", "display_name": "Paviliun Cita Rasa Sumatra"},
	24: {"chunk_type": "regional_pavilion", "display_name": "Paviliun Cita Rasa Kalimantan"},
	25: {"chunk_type": "regional_pavilion", "display_name": "Paviliun Cita Rasa Sulawesi"},
	26: {"chunk_type": "garden", "display_name": "Kebun Rempah Nusantara"},
	27: {"chunk_type": "dining_area", "display_name": "Ruang Makan Keluarga III"},
	28: {"chunk_type": "parking", "display_name": "Parkir dan Area Antar Jemput"},
	29: {"chunk_type": "service_area", "display_name": "Area Sanitasi dan Servis"},
	30: {"chunk_type": "decorative_area", "display_name": "Courtyard Air Mancur"},
	31: {"chunk_type": "decorative_area", "display_name": "Festival Kuliner Nusantara"},
	32: {"chunk_type": "regional_pavilion", "display_name": "Paviliun Cita Rasa Jawa"},
	33: {"chunk_type": "regional_pavilion", "display_name": "Paviliun Cita Rasa Bali dan Nusa Tenggara"},
	34: {"chunk_type": "regional_pavilion", "display_name": "Paviliun Cita Rasa Maluku dan Papua"},
	35: {"chunk_type": "garden", "display_name": "Taman Botani dan Rempah"},
	36: {"chunk_type": "dining_area", "display_name": "Rooftop Dining Nusantara"},
	37: {"chunk_type": "garden", "display_name": "Rooftop Garden"},
	38: {"chunk_type": "dining_area", "display_name": "Rooftop Lounge Keluarga"},
	39: {"chunk_type": "dining_area", "display_name": "Fine Dining Nusantara"},
	40: {"chunk_type": "kitchen", "display_name": "Dapur Chef's Table"},
	41: {"chunk_type": "kitchen", "display_name": "Dapur Produksi Utama"},
	42: {"chunk_type": "warehouse", "display_name": "Pusat Logistik Restoran"},
	43: {"chunk_type": "dining_area", "display_name": "VIP Private Dining"},
	44: {"chunk_type": "dining_area", "display_name": "Grand Event Hall"},
	45: {"chunk_type": "decorative_area", "display_name": "Galeri Kuliner Nusantara"},
	46: {"chunk_type": "garden", "display_name": "Taman Tepi Kolam"},
	47: {"chunk_type": "parking", "display_name": "Parkir Premium dan Valet"},
	48: {"chunk_type": "dining_area", "display_name": "Outdoor Dining Pavilion"},
	49: {"chunk_type": "regional_pavilion", "display_name": "Paviliun Agung Nusantara"},
	50: {"chunk_type": "decorative_area", "display_name": "Grand Culinary Estate"}
}

var _expansion_system: RestaurantExpansionSystem
var _save_session: SaveSession
var _initialized: bool = false
var _processing: bool = false
var _core_rect: Rect2i = Rect2i()


func setup(
	expansion_system: RestaurantExpansionSystem,
	save_session: SaveSession
) -> bool:
	if _initialized:
		return false
	if not is_instance_valid(expansion_system) or not expansion_system.is_initialized():
		return false
	if not is_instance_valid(save_session) or not save_session.is_active():
		return false
	if not save_session.has_restaurant_expansion_system():
		return false

	var grid_data: RestaurantExpansionGridData = expansion_system.get_grid_data()
	if grid_data == null or not grid_data.is_valid():
		return false
	if not validate_blueprints():
		return false

	_expansion_system = expansion_system
	_save_session = save_session
	_core_rect = grid_data.get_core_chunk_rect()
	_initialized = true

	# Repair an interrupted expansion sequence when loading a save. Previously
	# committed chunks are preserved and only missing levels are appended.
	if not apply_business_level(GameState.get_warung_level()):
		_initialized = false
		_expansion_system = null
		_save_session = null
		return false
	return true


func is_initialized() -> bool:
	return (
		_initialized
		and is_instance_valid(_expansion_system)
		and _expansion_system.is_initialized()
		and is_instance_valid(_save_session)
		and _save_session.is_active()
	)


func validate_blueprints() -> bool:
	if MILESTONE_BLUEPRINTS.size() != MAX_BUSINESS_LEVEL - FIRST_EXPANSION_LEVEL + 1:
		return false
	var supported_types: Array[String] = RestaurantExpansionSystem.SUPPORTED_CHUNK_TYPES
	for level in range(FIRST_EXPANSION_LEVEL, MAX_BUSINESS_LEVEL + 1):
		if not MILESTONE_BLUEPRINTS.has(level):
			return false
		var blueprint: Dictionary = MILESTONE_BLUEPRINTS[level]
		var chunk_type: String = str(blueprint.get("chunk_type", ""))
		var display_name: String = str(blueprint.get("display_name", "")).strip_edges()
		if not supported_types.has(chunk_type) or display_name.is_empty():
			return false
	return true


func get_last_applied_business_level() -> int:
	if not is_initialized():
		return 0
	return _save_session.get_automatic_expansion_level()


func apply_business_level(business_level: int) -> bool:
	if not is_initialized():
		return _reject(business_level, "automatic_expansion_system_not_initialized")
	if _processing:
		return _reject(business_level, "automatic_expansion_transaction_busy")
	if business_level < 1 or business_level > MAX_BUSINESS_LEVEL:
		return _reject(business_level, "business_level_out_of_range")
	if business_level < FIRST_EXPANSION_LEVEL:
		return true

	var applied_level: int = _save_session.get_automatic_expansion_level()
	if applied_level >= business_level:
		return true
	if applied_level < 10 or applied_level >= MAX_BUSINESS_LEVEL:
		return _reject(business_level, "automatic_expansion_progress_is_invalid")

	_processing = true
	for target_level in range(maxi(applied_level + 1, FIRST_EXPANSION_LEVEL), business_level + 1):
		var blueprint: Dictionary = get_blueprint_for_level(target_level)
		var chunk_type: String = str(blueprint.get("chunk_type", ""))
		var coordinate: Vector2i = _find_next_available_chunk(chunk_type)
		if coordinate == INVALID_COORDINATE:
			_processing = false
			return _reject(target_level, "no_connected_expansion_chunk_available")

		var commit_error: Error = _save_session.commit_automatic_restaurant_expansion(
			target_level,
			coordinate,
			chunk_type
		)
		if commit_error != OK:
			_processing = false
			return _reject(
				target_level,
				"automatic_expansion_save_failed: " + error_string(commit_error)
			)

		expansion_level_completed.emit(
			target_level,
			coordinate,
			chunk_type,
			str(blueprint.get("display_name", "Area Restoran"))
		)
		print(
			"[EXPANSION][AUTO] Level ", target_level,
			" | ", str(blueprint.get("display_name", "Area Restoran")),
			" | Chunk ", coordinate
		)

	_processing = false
	return true


func get_blueprint_for_level(business_level: int) -> Dictionary:
	if business_level < FIRST_EXPANSION_LEVEL or business_level > MAX_BUSINESS_LEVEL:
		return {}
	if MILESTONE_BLUEPRINTS.has(business_level):
		return MILESTONE_BLUEPRINTS[business_level].duplicate(true)

	return {}


func get_automatic_expansion_chunks() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not is_initialized():
		return result
	for record in _expansion_system.get_owned_expansion_chunks():
		if str(record.get("ownership_source", "manual")) == "automatic":
			result.append(record.duplicate(true))
	return result


func _find_next_available_chunk(chunk_type: String) -> Vector2i:
	if not is_initialized():
		return INVALID_COORDINATE

	var candidate_lookup: Dictionary = {}
	for y in range(_core_rect.position.y, _core_rect.position.y + _core_rect.size.y):
		for x in range(_core_rect.position.x, _core_rect.position.x + _core_rect.size.x):
			_add_neighbor_candidates(candidate_lookup, Vector2i(x, y))

	for record in _expansion_system.get_owned_expansion_chunks():
		_add_neighbor_candidates(
			candidate_lookup,
			Vector2i(int(record.get("chunk_x", 0)), int(record.get("chunk_y", 0)))
		)

	var candidates: Array[Vector2i] = []
	for candidate_value in candidate_lookup.values():
		var candidate: Vector2i = candidate_value
		if _expansion_system.can_claim_chunk(candidate, chunk_type):
			candidates.append(candidate)
	candidates.sort_custom(_sort_candidates)
	if candidates.is_empty():
		return INVALID_COORDINATE
	return candidates[0]


func _add_neighbor_candidates(
	candidate_lookup: Dictionary,
	coordinate: Vector2i
) -> void:
	for offset in NEIGHBOR_OFFSETS:
		var candidate: Vector2i = coordinate + offset
		candidate_lookup["%d,%d" % [candidate.x, candidate.y]] = candidate


func _sort_candidates(left: Vector2i, right: Vector2i) -> bool:
	var left_side: int = _get_side_priority(left)
	var right_side: int = _get_side_priority(right)
	if left_side != right_side:
		return left_side < right_side

	var left_distance: int = _expansion_system.get_chunk_distance_from_core(left)
	var right_distance: int = _expansion_system.get_chunk_distance_from_core(right)
	if left_distance != right_distance:
		return left_distance < right_distance
	if left.y != right.y:
		return left.y < right.y
	return left.x < right.x


func _get_side_priority(coordinate: Vector2i) -> int:
	var core_right: int = _core_rect.position.x + _core_rect.size.x
	var core_bottom: int = _core_rect.position.y + _core_rect.size.y
	if coordinate.x >= core_right and coordinate.y >= _core_rect.position.y and coordinate.y < core_bottom:
		return 0
	if coordinate.y >= core_bottom:
		return 1
	if coordinate.y < _core_rect.position.y:
		return 2
	if coordinate.x < _core_rect.position.x:
		return 3
	return 4


func _reject(business_level: int, reason: String) -> bool:
	expansion_level_failed.emit(business_level, reason)
	push_warning(
		"[EXPANSION][AUTO] Business level %d was not expanded: %s" % [business_level, reason]
	)
	return false

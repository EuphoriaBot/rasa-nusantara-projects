class_name RestaurantExpansionBuildingSystem
extends Node

signal setup_rejected(reason: String)
signal selection_changed(building_id: String, rotation_degrees: int)
signal selection_rejected(building_id: String, reason: String)
signal preview_changed(preview_state: Dictionary)
signal placement_added(placement_record: Dictionary)
signal placement_rejected(building_id: String, reason: String)
signal snapshot_restored(placement_count: int)
signal snapshot_rejected(reason: String)

const SNAPSHOT_VERSION: int = 1
const MAX_PLACEMENTS: int = 2048
const MAX_SAFE_INTEGER: int = 9007199254740991
const INVALID_COORDINATE: Vector2i = Vector2i(2147483647, 2147483647)

const REASON_NOT_INITIALIZED: String = "building_placement_not_initialized"
const REASON_INVALID_BUILDING: String = "unknown_expansion_building"
const REASON_LEVEL_LOCKED: String = "building_locked_at_current_business_level"
const REASON_NO_SELECTION: String = "no_building_selected"
const REASON_NO_OWNED_CHUNK: String = "building_requires_owned_expansion_land"
const REASON_WRONG_LAND_TYPE: String = "building_does_not_match_land_type"
const REASON_OUT_OF_BOUNDS: String = "building_footprint_outside_chunk"
const REASON_OCCUPIED: String = "building_footprint_overlaps_existing_building"
const REASON_INSUFFICIENT_FUNDS: String = "insufficient_funds"
const REASON_INVALID_RECORD: String = "invalid_building_placement_record"
const REASON_DUPLICATE_ID: String = "duplicate_building_placement_id"
const REASON_MAXIMUM_REACHED: String = "maximum_expansion_buildings_reached"

var _catalog: RestaurantExpansionBuildingCatalog
var _expansion_system: RestaurantExpansionSystem
var _placements: Dictionary = {}
var _cell_occupants: Dictionary = {}
var _selected_building_id: String = ""
var _selected_rotation_degrees: int = 0
var _preview_state: Dictionary = {}
var _next_placement_serial: int = 1
var _initialized: bool = false


func setup(
	catalog: RestaurantExpansionBuildingCatalog,
	expansion_system: RestaurantExpansionSystem
) -> bool:
	if _initialized:
		return _reject_setup("Expansion building placement system is already initialized.")
	if catalog == null or not catalog.is_valid():
		return _reject_setup("Expansion building catalog is invalid.")
	if not is_instance_valid(expansion_system) or not expansion_system.is_initialized():
		return _reject_setup("Restaurant expansion system is not initialized.")
	if not expansion_system.has_method("world_to_chunk_cell"):
		return _reject_setup("Restaurant expansion system lacks world-to-cell mapping.")
	if not expansion_system.has_method("get_chunk_cell_dimensions"):
		return _reject_setup("Restaurant expansion system lacks chunk dimensions.")
	_catalog = catalog.duplicate(true) as RestaurantExpansionBuildingCatalog
	_expansion_system = expansion_system
	_reset_preview()
	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func get_catalog() -> RestaurantExpansionBuildingCatalog:
	if not _initialized or _catalog == null:
		return null
	return _catalog.duplicate(true) as RestaurantExpansionBuildingCatalog


func get_available_buildings(
	business_level: int = -1
) -> Array[RestaurantExpansionBuildingData]:
	if not _initialized:
		return []
	var level: int = business_level if business_level > 0 else GameState.get_warung_level()
	return _catalog.get_buildings_for_business_level(level)


func get_building_data(building_id: String) -> RestaurantExpansionBuildingData:
	if not _initialized:
		return null
	return _catalog.get_building(building_id)


func select_building(
	building_id: String,
	business_level: int = -1
) -> bool:
	if not _initialized:
		return _reject_selection(building_id, REASON_NOT_INITIALIZED)
	var building: RestaurantExpansionBuildingData = _catalog.get_building(building_id)
	if building == null:
		return _reject_selection(building_id, REASON_INVALID_BUILDING)
	var level: int = business_level if business_level > 0 else GameState.get_warung_level()
	if not building.is_available_at_business_level(level):
		return _reject_selection(building_id, REASON_LEVEL_LOCKED)

	_selected_building_id = building_id
	_selected_rotation_degrees = 0
	_reset_preview()
	selection_changed.emit(_selected_building_id, _selected_rotation_degrees)
	return true


func clear_selection() -> void:
	if not _initialized:
		return
	_selected_building_id = ""
	_selected_rotation_degrees = 0
	_reset_preview()
	selection_changed.emit("", 0)


func has_selection() -> bool:
	return _initialized and not _selected_building_id.is_empty()


func get_selected_building_id() -> String:
	return _selected_building_id if _initialized else ""


func get_selected_rotation_degrees() -> int:
	return _selected_rotation_degrees if _initialized else 0


func rotate_selected(clockwise: bool = true) -> bool:
	if not has_selection():
		return false
	var building: RestaurantExpansionBuildingData = _catalog.get_building(
		_selected_building_id
	)
	if building == null or not building.can_rotate:
		return false
	var direction: int = 90 if clockwise else -90
	var next_rotation: int = posmod(
		_selected_rotation_degrees + direction,
		360
	)
	if building.get_footprint_for_rotation(next_rotation) == Vector2i.ZERO:
		return false
	_selected_rotation_degrees = next_rotation
	if bool(_preview_state.get("has_position", false)):
		var world_position: Vector2 = _preview_state.get("world_position", Vector2.ZERO)
		update_preview_world_position(world_position)
	else:
		preview_changed.emit(get_preview_state())
	selection_changed.emit(_selected_building_id, _selected_rotation_degrees)
	return true


func update_preview_world_position(world_position: Vector2) -> bool:
	if not _initialized or not has_selection():
		_reset_preview()
		return false

	var mapping: Dictionary = _expansion_system.world_to_chunk_cell(world_position)
	if mapping.is_empty():
		_preview_state = {
			"building_id": _selected_building_id,
			"rotation_degrees": _selected_rotation_degrees,
			"has_position": false,
			"is_valid": false,
			"reason": REASON_OUT_OF_BOUNDS,
			"chunk_coordinate": INVALID_COORDINATE,
			"cell_coordinate": Vector2i(-1, -1),
			"footprint_cells": Vector2i.ZERO,
			"purchase_cost": 0,
			"world_position": world_position
		}
		preview_changed.emit(get_preview_state())
		return false

	var chunk_coordinate: Vector2i = mapping.get(
		"chunk_coordinate",
		INVALID_COORDINATE
	)
	var cell_coordinate: Vector2i = mapping.get(
		"cell_coordinate",
		Vector2i(-1, -1)
	)
	var building: RestaurantExpansionBuildingData = _catalog.get_building(
		_selected_building_id
	)
	var footprint: Vector2i = Vector2i.ZERO
	if building != null:
		footprint = building.get_footprint_for_rotation(
			_selected_rotation_degrees
		)

	var validation_reason: String = _get_preview_validation_reason(
		building,
		chunk_coordinate,
		cell_coordinate,
		footprint
	)
	_preview_state = {
		"building_id": _selected_building_id,
		"rotation_degrees": _selected_rotation_degrees,
		"has_position": true,
		"is_valid": validation_reason.is_empty(),
		"reason": validation_reason,
		"chunk_coordinate": chunk_coordinate,
		"cell_coordinate": cell_coordinate,
		"footprint_cells": footprint,
		"purchase_cost": building.purchase_cost if building != null else 0,
		"world_position": world_position
	}
	preview_changed.emit(get_preview_state())
	return validation_reason.is_empty()


func get_preview_state() -> Dictionary:
	return _preview_state.duplicate(true)


func create_placement_record_at_world_position(
	world_position: Vector2
) -> Dictionary:
	if not update_preview_world_position(world_position):
		return {}
	if not bool(_preview_state.get("is_valid", false)):
		return {}
	if _placements.size() >= MAX_PLACEMENTS:
		placement_rejected.emit(_selected_building_id, REASON_MAXIMUM_REACHED)
		return {}

	var placement_id: String = _generate_placement_id()
	if placement_id.is_empty():
		placement_rejected.emit(_selected_building_id, REASON_MAXIMUM_REACHED)
		return {}
	var coordinate: Vector2i = _preview_state["chunk_coordinate"]
	var cell: Vector2i = _preview_state["cell_coordinate"]
	var footprint: Vector2i = _preview_state["footprint_cells"]
	var building: RestaurantExpansionBuildingData = _catalog.get_building(
		_selected_building_id
	)
	if building == null:
		return {}

	return {
		"placement_id": placement_id,
		"building_id": building.building_id,
		"chunk_x": coordinate.x,
		"chunk_y": coordinate.y,
		"cell_x": cell.x,
		"cell_y": cell.y,
		"footprint_x": footprint.x,
		"footprint_y": footprint.y,
		"rotation_degrees": _selected_rotation_degrees,
		"purchase_cost": building.purchase_cost
	}


func get_placement_validation_error(record: Variant) -> String:
	if not _initialized:
		return REASON_NOT_INITIALIZED
	if typeof(record) != TYPE_DICTIONARY:
		return REASON_INVALID_RECORD
	if _placements.size() >= MAX_PLACEMENTS:
		return REASON_MAXIMUM_REACHED
	return _get_record_validation_error(record, _cell_occupants, {})


func can_register_placement(record: Variant) -> bool:
	return get_placement_validation_error(record).is_empty()


func register_placement(record: Variant) -> bool:
	var validation_error: String = get_placement_validation_error(record)
	if not validation_error.is_empty():
		placement_rejected.emit(
			str(record.get("building_id", "")) if typeof(record) == TYPE_DICTIONARY else "",
			validation_error
		)
		return false

	var placement_record: Dictionary = record.duplicate(true)
	var placement_id: String = str(placement_record["placement_id"])
	_placements[placement_id] = placement_record
	_mark_cells(_cell_occupants, placement_record, placement_id)
	_next_placement_serial += 1
	placement_added.emit(placement_record.duplicate(true))
	return true


func get_placement(placement_id: String) -> Dictionary:
	if not _initialized:
		return {}
	var record: Variant = _placements.get(placement_id)
	if typeof(record) != TYPE_DICTIONARY:
		return {}
	var placement_record: Dictionary = record
	return placement_record.duplicate(true)


func has_placement(placement_id: String) -> bool:
	return _initialized and _placements.has(placement_id)


func get_placement_count() -> int:
	return _placements.size() if _initialized else 0


func get_placed_buildings() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _initialized:
		return result
	var ids: Array[String] = []
	for placement_id_variant in _placements.keys():
		ids.append(str(placement_id_variant))
	ids.sort()
	for placement_id in ids:
		var record: Dictionary = _placements[placement_id]
		result.append(record.duplicate(true))
	return result


func get_occupied_cell_count() -> int:
	return _cell_occupants.size() if _initialized else 0


func is_cell_occupied(
	chunk_coordinate: Vector2i,
	cell_coordinate: Vector2i
) -> bool:
	if not _initialized:
		return false
	return _cell_occupants.has(_cell_key(chunk_coordinate, cell_coordinate))


func create_snapshot() -> Dictionary:
	return {
		"version": SNAPSHOT_VERSION,
		"records": get_placed_buildings()
	}


func restore_snapshot(snapshot: Variant) -> bool:
	if not _initialized:
		return _reject_snapshot("Expansion building system is not initialized.")
	if typeof(snapshot) != TYPE_DICTIONARY:
		return _reject_snapshot("Expansion building snapshot must be a Dictionary.")
	var snapshot_dictionary: Dictionary = snapshot
	var version_value: Variant = snapshot_dictionary.get("version")
	if not _is_integer_value(version_value) or int(version_value) != SNAPSHOT_VERSION:
		return _reject_snapshot("Expansion building snapshot version is unsupported.")
	var records_value: Variant = snapshot_dictionary.get("records")
	if typeof(records_value) != TYPE_ARRAY:
		return _reject_snapshot("Expansion building snapshot records must be an Array.")
	var records: Array = records_value
	if records.size() > MAX_PLACEMENTS:
		return _reject_snapshot("Expansion building snapshot exceeds the placement limit.")

	var candidate_placements: Dictionary = {}
	var candidate_occupants: Dictionary = {}
	var maximum_serial: int = 0
	for record_variant in records:
		if typeof(record_variant) != TYPE_DICTIONARY:
			return _reject_snapshot("Expansion building snapshot contains an invalid record.")
		var record: Dictionary = record_variant
		var validation_error: String = _get_record_validation_error(
			record,
			candidate_occupants,
			candidate_placements,
			true
		)
		if not validation_error.is_empty():
			return _reject_snapshot(validation_error)
		var placement_id: String = str(record["placement_id"])
		candidate_placements[placement_id] = record.duplicate(true)
		_mark_cells(candidate_occupants, record, placement_id)
		maximum_serial = maxi(maximum_serial, _extract_serial(placement_id))

	_placements = candidate_placements
	_cell_occupants = candidate_occupants
	_next_placement_serial = maximum_serial + 1
	snapshot_restored.emit(_placements.size())
	return true


func _get_preview_validation_reason(
	building: RestaurantExpansionBuildingData,
	chunk_coordinate: Vector2i,
	cell_coordinate: Vector2i,
	footprint: Vector2i
) -> String:
	if building == null:
		return REASON_INVALID_BUILDING
	if GameState.get_warung_level() < building.required_business_level:
		return REASON_LEVEL_LOCKED
	if not _expansion_system.has_expansion_chunk(chunk_coordinate):
		return REASON_NO_OWNED_CHUNK
	var chunk_record: Dictionary = _expansion_system.get_expansion_chunk(
		chunk_coordinate
	)
	if str(chunk_record.get("chunk_type", "")) != building.required_land_type:
		return REASON_WRONG_LAND_TYPE
	var chunk_dimensions: Vector2i = _expansion_system.get_chunk_cell_dimensions()
	if (
		footprint == Vector2i.ZERO
		or cell_coordinate.x < 0
		or cell_coordinate.y < 0
		or cell_coordinate.x + footprint.x > chunk_dimensions.x
		or cell_coordinate.y + footprint.y > chunk_dimensions.y
	):
		return REASON_OUT_OF_BOUNDS
	for cell_y in range(cell_coordinate.y, cell_coordinate.y + footprint.y):
		for cell_x in range(cell_coordinate.x, cell_coordinate.x + footprint.x):
			if _cell_occupants.has(_cell_key(chunk_coordinate, Vector2i(cell_x, cell_y))):
				return REASON_OCCUPIED
	if not GameState.can_afford(building.purchase_cost):
		return REASON_INSUFFICIENT_FUNDS
	return ""


func _get_record_validation_error(
	record_variant: Variant,
	occupant_lookup: Dictionary,
	placement_lookup: Dictionary,
	is_restoring: bool = false
) -> String:
	if typeof(record_variant) != TYPE_DICTIONARY:
		return REASON_INVALID_RECORD
	var record: Dictionary = record_variant

	var placement_id_value: Variant = record.get("placement_id")
	var building_id_value: Variant = record.get("building_id")
	if typeof(placement_id_value) != TYPE_STRING or typeof(building_id_value) != TYPE_STRING:
		return REASON_INVALID_RECORD
	var placement_id: String = str(placement_id_value)
	var building_id: String = str(building_id_value)
	if not _is_valid_placement_id(placement_id) or not _catalog.has_building(building_id):
		return REASON_INVALID_RECORD
	if (not is_restoring and _placements.has(placement_id)) or placement_lookup.has(placement_id):
		return REASON_DUPLICATE_ID

	var coordinate_values: Array = [record.get("chunk_x"), record.get("chunk_y")]
	var cell_values: Array = [record.get("cell_x"), record.get("cell_y")]
	var footprint_values: Array = [record.get("footprint_x"), record.get("footprint_y")]
	for value in coordinate_values + cell_values + footprint_values:
		if not _is_integer_value(value):
			return REASON_INVALID_RECORD

	# Bound numeric values before converting them to Vector2i. This keeps
	# malformed large JSON numbers away from integer conversion and arithmetic.
	var grid_data: RestaurantExpansionGridData = _expansion_system.get_grid_data()
	if grid_data == null:
		return REASON_INVALID_RECORD
	for value in coordinate_values:
		var coordinate_number: float = float(value)
		if (
			coordinate_number < -float(RestaurantExpansionGridData.MAX_CHUNK_COORDINATE)
			or coordinate_number > float(RestaurantExpansionGridData.MAX_CHUNK_COORDINATE)
		):
			return REASON_INVALID_RECORD

	var chunk_dimensions: Vector2i = _expansion_system.get_chunk_cell_dimensions()
	for index in range(2):
		var cell_number: float = float(cell_values[index])
		var footprint_number: float = float(footprint_values[index])
		var dimension: int = chunk_dimensions.x if index == 0 else chunk_dimensions.y
		if cell_number < 0.0 or cell_number >= float(dimension):
			return REASON_OUT_OF_BOUNDS
		if footprint_number <= 0.0 or footprint_number > float(dimension):
			return REASON_OUT_OF_BOUNDS

	var chunk_coordinate := Vector2i(int(coordinate_values[0]), int(coordinate_values[1]))
	var cell_coordinate := Vector2i(int(cell_values[0]), int(cell_values[1]))
	var footprint := Vector2i(int(footprint_values[0]), int(footprint_values[1]))

	var rotation_value: Variant = record.get("rotation_degrees")
	var cost_value: Variant = record.get("purchase_cost")
	if not _is_integer_value(rotation_value) or not _is_integer_value(cost_value):
		return REASON_INVALID_RECORD
	if float(cost_value) <= 0.0 or float(cost_value) > float(MAX_SAFE_INTEGER):
		return REASON_INVALID_RECORD
	var rotation_degrees: int = int(rotation_value)
	var purchase_cost: int = int(cost_value)
	if rotation_degrees not in RestaurantExpansionBuildingData.VALID_ROTATIONS:
		return REASON_INVALID_RECORD
	if purchase_cost <= 0 or purchase_cost > MAX_SAFE_INTEGER:
		return REASON_INVALID_RECORD

	var building: RestaurantExpansionBuildingData = _catalog.get_building(building_id)
	if building == null:
		return REASON_INVALID_BUILDING
	# New placements must match the current catalog. Restored placements are
	# historical purchases: balance updates must not rewrite their saved price,
	# footprint, or business-level requirement.
	if not is_restoring:
		if not building.is_available_at_business_level(GameState.get_warung_level()):
			return REASON_LEVEL_LOCKED
		if building.get_footprint_for_rotation(rotation_degrees) != footprint:
			return REASON_INVALID_RECORD
		if building.purchase_cost != purchase_cost:
			return REASON_INVALID_RECORD
	if not _expansion_system.has_expansion_chunk(chunk_coordinate):
		return REASON_NO_OWNED_CHUNK
	var chunk_record: Dictionary = _expansion_system.get_expansion_chunk(chunk_coordinate)
	if str(chunk_record.get("chunk_type", "")) != building.required_land_type:
		return REASON_WRONG_LAND_TYPE

	if (
		cell_coordinate.x < 0
		or cell_coordinate.y < 0
		or footprint.x <= 0
		or footprint.y <= 0
		or footprint.x * footprint.y > RestaurantExpansionBuildingData.MAX_FOOTPRINT_CELLS
		or cell_coordinate.x + footprint.x > chunk_dimensions.x
		or cell_coordinate.y + footprint.y > chunk_dimensions.y
	):
		return REASON_OUT_OF_BOUNDS

	for cell_y in range(cell_coordinate.y, cell_coordinate.y + footprint.y):
		for cell_x in range(cell_coordinate.x, cell_coordinate.x + footprint.x):
			var key: String = _cell_key(
				chunk_coordinate,
				Vector2i(cell_x, cell_y)
			)
			if occupant_lookup.has(key):
				return REASON_OCCUPIED
	return ""


func _mark_cells(
	occupant_lookup: Dictionary,
	record: Dictionary,
	placement_id: String
) -> void:
	var coordinate := Vector2i(int(record["chunk_x"]), int(record["chunk_y"]))
	var top_left := Vector2i(int(record["cell_x"]), int(record["cell_y"]))
	var footprint := Vector2i(int(record["footprint_x"]), int(record["footprint_y"]))
	for cell_y in range(top_left.y, top_left.y + footprint.y):
		for cell_x in range(top_left.x, top_left.x + footprint.x):
			occupant_lookup[_cell_key(coordinate, Vector2i(cell_x, cell_y))] = placement_id


func _cell_key(chunk_coordinate: Vector2i, cell_coordinate: Vector2i) -> String:
	return "%d,%d:%d,%d" % [
		chunk_coordinate.x,
		chunk_coordinate.y,
		cell_coordinate.x,
		cell_coordinate.y
	]


func _generate_placement_id() -> String:
	var starting_serial: int = clampi(_next_placement_serial, 1, MAX_PLACEMENTS)
	for offset in range(MAX_PLACEMENTS):
		var serial: int = posmod(starting_serial - 1 + offset, MAX_PLACEMENTS) + 1
		var candidate: String = "building_%06d" % serial
		if not _placements.has(candidate):
			_next_placement_serial = (serial % MAX_PLACEMENTS) + 1
			return candidate
	return ""


func _extract_serial(placement_id: String) -> int:
	if not placement_id.begins_with("building_"):
		return 0
	var suffix: String = placement_id.trim_prefix("building_")
	return int(suffix) if suffix.is_valid_int() else 0


func _is_valid_placement_id(value: String) -> bool:
	if not value.begins_with("building_") or value != value.strip_edges():
		return false
	var serial_text: String = value.trim_prefix("building_")
	if not serial_text.is_valid_int():
		return false
	var serial: int = int(serial_text)
	return (
		serial >= 1
		and serial <= MAX_PLACEMENTS
		and value == "building_%06d" % serial
	)


func _is_integer_value(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var numeric_value: float = float(value)
	return is_finite(numeric_value) and is_equal_approx(
		numeric_value,
		roundf(numeric_value)
	)


func _reset_preview() -> void:
	_preview_state = {
		"building_id": _selected_building_id,
		"rotation_degrees": _selected_rotation_degrees,
		"has_position": false,
		"is_valid": false,
		"reason": REASON_NO_SELECTION if _selected_building_id.is_empty() else "preview_position_not_set",
		"chunk_coordinate": INVALID_COORDINATE,
		"cell_coordinate": Vector2i(-1, -1),
		"footprint_cells": Vector2i.ZERO,
		"purchase_cost": 0,
		"world_position": Vector2.ZERO
	}
	preview_changed.emit(get_preview_state())


func _reject_setup(reason: String) -> bool:
	setup_rejected.emit(reason)
	return false


func _reject_selection(building_id: String, reason: String) -> bool:
	selection_rejected.emit(building_id, reason)
	return false


func _reject_snapshot(reason: String) -> bool:
	snapshot_rejected.emit(reason)
	return false

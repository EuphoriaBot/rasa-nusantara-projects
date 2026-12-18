class_name FurniturePlacementSystem
extends Node

signal setup_rejected(reason: String)
signal selection_changed(
	furniture_id: String,
	rotation_degrees: int,
	available_owned_count: int
)
signal selection_rejected(furniture_id: String, reason: String)
signal preview_changed(
	top_left_cell: Vector2i,
	footprint_cells: Vector2i,
	is_valid: bool,
	reason: String
)
signal placement_rejected(
	furniture_id: String,
	top_left_cell: Vector2i,
	reason: String
)
signal furniture_placed(
	placement_id: String,
	furniture_id: String,
	top_left_cell: Vector2i,
	footprint_cells: Vector2i,
	rotation_degrees: int
)
signal furniture_moved(
	placement_id: String,
	furniture_id: String,
	previous_top_left_cell: Vector2i,
	new_top_left_cell: Vector2i
)
signal furniture_removed(placement_id: String, furniture_id: String)
signal owned_count_changed(
	furniture_id: String,
	total_owned_count: int,
	available_owned_count: int
)

const REASON_NOT_INITIALIZED: String = "placement_system_not_initialized"
const REASON_INVALID_FURNITURE: String = "unknown_furniture_id"
const REASON_LEVEL_LOCKED: String = "furniture_locked_at_current_business_level"
const REASON_PLACEMENT_DISABLED: String = "furniture_placement_disabled"
const REASON_NO_OWNED_COPY: String = "no_unplaced_owned_copy"
const REASON_INVALID_ROTATION: String = "invalid_furniture_rotation"
const REASON_OUT_OF_BOUNDS: String = "footprint_outside_layout"
const REASON_NOT_BUILDABLE: String = "footprint_not_in_buildable_area"
const REASON_RESERVED: String = "footprint_overlaps_reserved_area"
const REASON_OCCUPIED: String = "footprint_overlaps_existing_furniture"
const REASON_INVALID_PLACEMENT_ID: String = "invalid_placement_id"
const REASON_DUPLICATE_PLACEMENT_ID: String = "duplicate_placement_id"

const PREVIEW_PROBE_ID: String = "furniture_preview_probe"

var _catalog: FurnitureCatalog
var _layout_system: RestaurantLayoutSystem
var _occupancy_system: RestaurantLayoutOccupancySystem

# This is the ownership adapter for this milestone. Counts represent total
# owned copies, including copies currently placed. The later inventory system
# can populate this through set_owned_count() without changing placement rules.
var _owned_counts: Dictionary = {}

# placement_id -> {"furniture_id": String, "rotation_degrees": int}
var _placed_furniture: Dictionary = {}

var _selected_furniture_id: String = ""
var _selected_rotation_degrees: int = 0
var _preview_top_left_cell: Vector2i = Vector2i(-1, -1)
var _preview_is_valid: bool = false
var _preview_reason: String = ""
var _next_instance_serial: int = 1
var _initialized: bool = false


func setup(
	catalog: FurnitureCatalog,
	layout_system: RestaurantLayoutSystem,
	occupancy_system: RestaurantLayoutOccupancySystem
) -> bool:
	if _initialized:
		return _reject_setup("Furniture placement system is already initialized.")
	if catalog == null or layout_system == null or occupancy_system == null:
		return _reject_setup("Furniture placement dependencies cannot be null.")
	if not catalog.is_valid():
		return _reject_setup("Furniture catalog validation failed.")
	if not layout_system.is_initialized():
		return _reject_setup("Restaurant layout system is not initialized.")
	if not occupancy_system.is_initialized():
		return _reject_setup("Restaurant occupancy system is not initialized.")
	if not layout_system.has_method("get_active_business_level"):
		return _reject_setup("Restaurant layout system lacks business-level access.")
	if not layout_system.has_method("is_furniture_placement_enabled"):
		return _reject_setup("Restaurant layout system lacks placement availability access.")
	if not layout_system.has_method("can_place_cells"):
		return _reject_setup("Restaurant layout system lacks footprint validation.")
	if not layout_system.has_method("is_cell_in_bounds"):
		return _reject_setup("Restaurant layout system lacks grid-boundary access.")
	if not layout_system.has_method("is_cell_in_buildable_zone"):
		return _reject_setup("Restaurant layout system lacks buildable-zone access.")
	if not layout_system.has_method("is_cell_reserved"):
		return _reject_setup("Restaurant layout system lacks reserved-zone access.")
	if not layout_system.has_signal("layout_changed"):
		return _reject_setup("Restaurant layout system lacks the layout_changed signal.")
	if not occupancy_system.has_method("can_place"):
		return _reject_setup("Restaurant occupancy system lacks placement validation.")
	if not occupancy_system.has_method("try_place"):
		return _reject_setup("Restaurant occupancy system lacks placement registration.")
	if not occupancy_system.has_method("try_move"):
		return _reject_setup("Restaurant occupancy system lacks placement movement.")
	if not occupancy_system.has_method("remove_placement"):
		return _reject_setup("Restaurant occupancy system lacks placement removal.")
	if not occupancy_system.has_method("get_placement"):
		return _reject_setup("Restaurant occupancy system lacks placement lookup.")
	if not occupancy_system.has_method("has_placement"):
		return _reject_setup("Restaurant occupancy system lacks placement identity lookup.")

	_catalog = catalog
	_layout_system = layout_system
	_occupancy_system = occupancy_system

	var layout_callback: Callable = Callable(self, "_on_layout_changed")
	if not _layout_system.is_connected("layout_changed", layout_callback):
		var connect_error: Error = _layout_system.connect(
			"layout_changed",
			layout_callback
		)
		if connect_error != OK:
			_clear_setup_state()
			return _reject_setup("Could not subscribe to restaurant layout changes.")

	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func set_owned_count(furniture_id: String, total_owned_count: int) -> bool:
	if not _initialized:
		return false
	var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
	if furniture == null:
		return false
	if total_owned_count < 0 or total_owned_count > FurnitureData.MAX_OWNED_COUNT:
		return false
	if total_owned_count < get_placed_count_for_furniture(furniture_id):
		return false
	if (
		furniture.max_owned_count > 0
		and total_owned_count > furniture.max_owned_count
	):
		return false

	_owned_counts[furniture_id] = total_owned_count
	owned_count_changed.emit(
		furniture_id,
		total_owned_count,
		get_available_owned_count(furniture_id)
	)
	if _selected_furniture_id == furniture_id:
		_refresh_preview()
		_emit_selection_changed()
	return true


func get_owned_count(furniture_id: String) -> int:
	if not _initialized or not _catalog.has_furniture(furniture_id):
		return 0
	return int(_owned_counts.get(furniture_id, 0))


func get_available_owned_count(furniture_id: String) -> int:
	if not _initialized or not _catalog.has_furniture(furniture_id):
		return 0
	return maxi(
		0,
		get_owned_count(furniture_id) - get_placed_count_for_furniture(furniture_id)
	)


func get_placed_count_for_furniture(furniture_id: String) -> int:
	if not _initialized:
		return 0
	var count: int = 0
	for placement_data_variant in _placed_furniture.values():
		var placement_data: Dictionary = placement_data_variant
		if str(placement_data.get("furniture_id", "")) == furniture_id:
			count += 1
	return count


func select_furniture(furniture_id: String) -> bool:
	if not _initialized:
		return _reject_selection(furniture_id, REASON_NOT_INITIALIZED)
	if not _layout_system.is_furniture_placement_enabled():
		return _reject_selection(furniture_id, REASON_PLACEMENT_DISABLED)

	var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
	if furniture == null:
		return _reject_selection(furniture_id, REASON_INVALID_FURNITURE)

	var current_level: int = _layout_system.get_active_business_level()
	if not furniture.is_available_at_business_level(current_level):
		return _reject_selection(furniture_id, REASON_LEVEL_LOCKED)
	if get_available_owned_count(furniture_id) <= 0:
		return _reject_selection(furniture_id, REASON_NO_OWNED_COPY)

	_selected_furniture_id = furniture_id
	_selected_rotation_degrees = 0
	_preview_top_left_cell = Vector2i(-1, -1)
	_preview_is_valid = false
	_preview_reason = "preview_position_not_set"
	_emit_selection_changed()
	_emit_preview_changed()
	return true


func clear_selection() -> void:
	if not _initialized:
		return
	_selected_furniture_id = ""
	_selected_rotation_degrees = 0
	_preview_top_left_cell = Vector2i(-1, -1)
	_preview_is_valid = false
	_preview_reason = "no_furniture_selected"
	_emit_selection_changed()
	_emit_preview_changed()


func has_selection() -> bool:
	return _initialized and not _selected_furniture_id.is_empty()


func get_selected_furniture_id() -> String:
	if not _initialized:
		return ""
	return _selected_furniture_id


func get_selected_rotation_degrees() -> int:
	if not _initialized:
		return 0
	return _selected_rotation_degrees


func rotate_selected(clockwise: bool = true) -> bool:
	if not has_selection():
		return false
	var furniture: FurnitureData = _catalog.get_furniture(_selected_furniture_id)
	if furniture == null or not furniture.can_rotate:
		return false

	var rotation_step: int = 90 if clockwise else -90
	_selected_rotation_degrees = posmod(
		_selected_rotation_degrees + rotation_step,
		360
	)
	_refresh_preview()
	_emit_selection_changed()
	return true


func set_preview_cell(top_left_cell: Vector2i) -> bool:
	if not _initialized:
		return false
	_preview_top_left_cell = top_left_cell
	_refresh_preview()
	return _preview_is_valid


func can_place_selected_at(top_left_cell: Vector2i) -> bool:
	if not _initialized or _selected_furniture_id.is_empty():
		return false
	return _get_validation_reason(
		_selected_furniture_id,
		_selected_rotation_degrees,
		top_left_cell,
		true
	).is_empty()


func get_preview_data() -> Dictionary:
	if not _initialized or _selected_furniture_id.is_empty():
		return {
			"furniture_id": "",
			"rotation_degrees": 0,
			"top_left_cell": Vector2i(-1, -1),
			"footprint_cells": Vector2i.ZERO,
			"is_valid": false,
			"reason": "no_furniture_selected"
		}

	var furniture: FurnitureData = _catalog.get_furniture(_selected_furniture_id)
	var footprint: Vector2i = Vector2i.ZERO
	if furniture != null:
		footprint = furniture.get_footprint_for_rotation(
			_selected_rotation_degrees
		)

	return {
		"furniture_id": _selected_furniture_id,
		"rotation_degrees": _selected_rotation_degrees,
		"top_left_cell": _preview_top_left_cell,
		"footprint_cells": footprint,
		"is_valid": _preview_is_valid,
		"reason": _preview_reason
	}


func place_selected(instance_id: String = "") -> String:
	if not _initialized:
		_reject_placement(_selected_furniture_id, _preview_top_left_cell, REASON_NOT_INITIALIZED)
		return ""
	if _selected_furniture_id.is_empty():
		_reject_placement("", _preview_top_left_cell, "no_furniture_selected")
		return ""

	var validation_reason: String = _get_validation_reason(
		_selected_furniture_id,
		_selected_rotation_degrees,
		_preview_top_left_cell,
		true
	)
	if not validation_reason.is_empty():
		_preview_is_valid = false
		_preview_reason = validation_reason
		_emit_preview_changed()
		_reject_placement(
			_selected_furniture_id,
			_preview_top_left_cell,
			validation_reason
		)
		return ""

	var placement_id: String = instance_id
	if placement_id.is_empty():
		placement_id = _generate_placement_id()
	if not _is_valid_placement_id(placement_id):
		_reject_placement(
			_selected_furniture_id,
			_preview_top_left_cell,
			REASON_INVALID_PLACEMENT_ID
		)
		return ""
	if _occupancy_system.has_placement(placement_id):
		_reject_placement(
			_selected_furniture_id,
			_preview_top_left_cell,
			REASON_DUPLICATE_PLACEMENT_ID
		)
		return ""

	var furniture: FurnitureData = _catalog.get_furniture(_selected_furniture_id)
	if furniture == null:
		_reject_placement(
			_selected_furniture_id,
			_preview_top_left_cell,
			REASON_INVALID_FURNITURE
		)
		return ""
	var footprint: Vector2i = furniture.get_footprint_for_rotation(
		_selected_rotation_degrees
	)
	var furniture_id: String = _selected_furniture_id
	var rotation_degrees: int = _selected_rotation_degrees
	var target_cell: Vector2i = _preview_top_left_cell

	if not _occupancy_system.try_place(
		placement_id,
		target_cell,
		footprint
	):
		_reject_placement(
			furniture_id,
			target_cell,
			REASON_OCCUPIED
		)
		return ""

	_placed_furniture[placement_id] = {
		"furniture_id": furniture_id,
		"rotation_degrees": rotation_degrees
	}
	furniture_placed.emit(
		placement_id,
		furniture_id,
		target_cell,
		footprint,
		rotation_degrees
	)
	_refresh_preview()
	_emit_selection_changed()
	return placement_id


func move_placement(placement_id: String, new_top_left_cell: Vector2i) -> bool:
	if not _initialized or not _placed_furniture.has(placement_id):
		return false
	var placement_data: Dictionary = _placed_furniture[placement_id]
	return transform_placement(
		placement_id,
		new_top_left_cell,
		int(placement_data.get("rotation_degrees", 0))
	)


func transform_placement(
	placement_id: String,
	new_top_left_cell: Vector2i,
	new_rotation_degrees: int
) -> bool:
	if not _initialized:
		return false
	if not _placed_furniture.has(placement_id):
		return false
	if not _occupancy_system.has_placement(placement_id):
		return false

	var previous_record: Dictionary = _occupancy_system.get_placement(placement_id)
	var previous_cell: Vector2i = previous_record.get(
		"top_left_cell",
		Vector2i(-1, -1)
	)
	var placement_data: Dictionary = _placed_furniture[placement_id]
	var furniture_id: String = str(placement_data.get("furniture_id", ""))
	var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
	if furniture == null or not _layout_system.is_furniture_placement_enabled():
		return false
	if not furniture.is_available_at_business_level(
		_layout_system.get_active_business_level()
	):
		return false

	var normalized_rotation: int = posmod(new_rotation_degrees, 360)
	if normalized_rotation not in FurnitureData.VALID_ROTATIONS:
		return false
	var previous_rotation: int = int(placement_data.get("rotation_degrees", 0))
	if not furniture.can_rotate and normalized_rotation != previous_rotation:
		return false
	var next_footprint: Vector2i = furniture.get_footprint_for_rotation(
		normalized_rotation
	)
	if next_footprint == Vector2i.ZERO:
		return false

	if not _occupancy_system.try_move_with_footprint(
		placement_id,
		new_top_left_cell,
		next_footprint
	):
		return false

	placement_data["rotation_degrees"] = normalized_rotation
	_placed_furniture[placement_id] = placement_data
	furniture_moved.emit(
		placement_id,
		furniture_id,
		previous_cell,
		new_top_left_cell
	)
	return true


func remove_placement(placement_id: String) -> bool:
	if not _initialized or not _placed_furniture.has(placement_id):
		return false
	var placement_data: Dictionary = _placed_furniture[placement_id]
	var furniture_id: String = str(placement_data.get("furniture_id", ""))
	if not _occupancy_system.remove_placement(placement_id):
		return false

	_placed_furniture.erase(placement_id)
	furniture_removed.emit(placement_id, furniture_id)
	if _selected_furniture_id == furniture_id:
		_refresh_preview()
		_emit_selection_changed()
	return true


func has_placement(placement_id: String) -> bool:
	return (
		_initialized
		and _placed_furniture.has(placement_id)
		and _occupancy_system.has_placement(placement_id)
	)


func get_placement(placement_id: String) -> Dictionary:
	if not has_placement(placement_id):
		return {}
	var occupancy_record: Dictionary = _occupancy_system.get_placement(placement_id)
	var placement_data: Dictionary = _placed_furniture[placement_id]
	occupancy_record["furniture_id"] = str(
		placement_data.get("furniture_id", "")
	)
	occupancy_record["rotation_degrees"] = int(
		placement_data.get("rotation_degrees", 0)
	)
	var furniture: FurnitureData = _catalog.get_furniture(
		str(placement_data.get("furniture_id", ""))
	)
	if furniture != null:
		occupancy_record["display_name"] = furniture.display_name
	return occupancy_record


# Export a JSON-compatible, deterministic snapshot of all tracked placements.
# Footprints are derived from FurnitureData and therefore are not duplicated.
func get_placement_snapshot() -> Array[Dictionary]:
	var snapshot: Array[Dictionary] = []
	for placement_id in get_placement_ids():
		var placement: Dictionary = get_placement(placement_id)
		if placement.is_empty():
			continue
		var top_left_cell: Vector2i = placement.get(
			"top_left_cell",
			Vector2i(-1, -1)
		)
		snapshot.append({
			"placement_id": placement_id,
			"furniture_id": str(placement.get("furniture_id", "")),
			"cell_x": top_left_cell.x,
			"cell_y": top_left_cell.y,
			"rotation_degrees": int(placement.get("rotation_degrees", 0))
		})
	return snapshot


# Restore all placements transactionally. Existing placements are not replaced;
# callers must attach this system to an empty runtime placement registry.
func restore_placements(snapshot: Variant) -> bool:
	if not _initialized:
		return false
	if typeof(snapshot) != TYPE_ARRAY:
		return false
	if not _placed_furniture.is_empty() or _occupancy_system.get_placement_count() > 0:
		return false
	var records: Array = snapshot
	if records.size() > SaveData.MAX_FURNITURE_PLACEMENTS:
		return false
	if records.is_empty():
		clear_selection()
		return true

	var normalized_records: Array[Dictionary] = []
	var placement_ids: Dictionary = {}
	var required_counts: Dictionary = {}

	# Validate identity, catalog membership, rotation, coordinates and ownership
	# before mutating occupancy. JSON integer values may arrive as whole floats.
	for record_variant in records:
		if typeof(record_variant) != TYPE_DICTIONARY:
			return false
		var record: Dictionary = record_variant
		var placement_id_value: Variant = record.get("placement_id")
		var furniture_id_value: Variant = record.get("furniture_id")
		if typeof(placement_id_value) != TYPE_STRING or typeof(furniture_id_value) != TYPE_STRING:
			return false
		var placement_id: String = placement_id_value
		var furniture_id: String = furniture_id_value
		if not _is_valid_placement_id(placement_id) or placement_ids.has(placement_id):
			return false
		if _occupancy_system.has_placement(placement_id):
			return false
		var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
		if furniture == null:
			return false
		var cell_x: Variant = record.get("cell_x")
		var cell_y: Variant = record.get("cell_y")
		var rotation_value: Variant = record.get("rotation_degrees")
		if not _is_valid_persistence_integer(cell_x, 0, SaveData.MAX_FURNITURE_GRID_COORDINATE):
			return false
		if not _is_valid_persistence_integer(cell_y, 0, SaveData.MAX_FURNITURE_GRID_COORDINATE):
			return false
		if not _is_valid_persistence_integer(rotation_value, 0, 270):
			return false
		var rotation_degrees: int = int(rotation_value)
		if rotation_degrees not in [0, 90, 180, 270]:
			return false
		var footprint: Vector2i = furniture.get_footprint_for_rotation(rotation_degrees)
		if footprint == Vector2i.ZERO:
			return false
		placement_ids[placement_id] = true
		required_counts[furniture_id] = int(required_counts.get(furniture_id, 0)) + 1
		normalized_records.append({
			"placement_id": placement_id,
			"furniture_id": furniture_id,
			"top_left_cell": Vector2i(int(cell_x), int(cell_y)),
			"rotation_degrees": rotation_degrees,
			"footprint_cells": footprint
		})

	for furniture_id_variant in required_counts.keys():
		var furniture_id: String = str(furniture_id_variant)
		if int(required_counts[furniture_id]) > get_owned_count(furniture_id):
			return false

	var restored_ids: Array[String] = []
	for record in normalized_records:
		var placement_id: String = str(record["placement_id"])
		var furniture_id: String = str(record["furniture_id"])
		var top_left_cell: Vector2i = record["top_left_cell"]
		var rotation_degrees: int = int(record["rotation_degrees"])
		var footprint: Vector2i = record["footprint_cells"]

		_selected_furniture_id = furniture_id
		_selected_rotation_degrees = rotation_degrees
		_preview_top_left_cell = top_left_cell
		var reason: String = _get_validation_reason(
			furniture_id,
			rotation_degrees,
			top_left_cell,
			true
		)

		var restored: bool = false
		if reason.is_empty():
			_refresh_preview()
			restored = place_selected(placement_id) == placement_id
		elif reason in [
			REASON_PLACEMENT_DISABLED,
			REASON_LEVEL_LOCKED,
			REASON_OUT_OF_BOUNDS,
			REASON_NOT_BUILDABLE,
			REASON_RESERVED,
			REASON_OCCUPIED
		]:
			if _occupancy_system.restore_invalid_placement(
				placement_id,
				top_left_cell,
				footprint,
				reason
			):
				_placed_furniture[placement_id] = {
					"furniture_id": furniture_id,
					"rotation_degrees": rotation_degrees
				}
				furniture_placed.emit(
					placement_id,
					furniture_id,
					top_left_cell,
					footprint,
					rotation_degrees
				)
				_emit_selection_changed()
				restored = true

		if not restored:
			for restored_id in restored_ids:
				remove_placement(restored_id)
			clear_selection()
			return false
		restored_ids.append(placement_id)

	clear_selection()
	return true


func _is_valid_persistence_integer(
	value: Variant,
	minimum: int,
	maximum: int
) -> bool:
	var numeric_value: float
	match typeof(value):
		TYPE_INT:
			numeric_value = float(value)
		TYPE_FLOAT:
			numeric_value = value
			if not is_finite(numeric_value) or floorf(numeric_value) != numeric_value:
				return false
		_:
			return false
	return numeric_value >= float(minimum) and numeric_value <= float(maximum)


func get_placement_ids() -> Array[String]:
	var result: Array[String] = []
	if not _initialized:
		return result
	for placement_id_variant in _placed_furniture.keys():
		result.append(str(placement_id_variant))
	result.sort()
	return result


func get_placement_count() -> int:
	if not _initialized:
		return 0
	return _placed_furniture.size()


func get_placed_furniture() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for placement_id in get_placement_ids():
		result.append(get_placement(placement_id))
	return result


func _get_validation_reason(
	furniture_id: String,
	rotation_degrees: int,
	top_left_cell: Vector2i,
	require_available_copy: bool
) -> String:
	if not _initialized:
		return REASON_NOT_INITIALIZED
	if not _layout_system.is_furniture_placement_enabled():
		return REASON_PLACEMENT_DISABLED

	var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
	if furniture == null:
		return REASON_INVALID_FURNITURE

	var current_level: int = _layout_system.get_active_business_level()
	if not furniture.is_available_at_business_level(current_level):
		return REASON_LEVEL_LOCKED
	if require_available_copy and get_available_owned_count(furniture_id) <= 0:
		return REASON_NO_OWNED_COPY

	var footprint: Vector2i = furniture.get_footprint_for_rotation(rotation_degrees)
	if footprint == Vector2i.ZERO:
		return REASON_INVALID_ROTATION

	for y in range(top_left_cell.y, top_left_cell.y + footprint.y):
		for x in range(top_left_cell.x, top_left_cell.x + footprint.x):
			var cell: Vector2i = Vector2i(x, y)
			if not _layout_system.is_cell_in_bounds(cell):
				return REASON_OUT_OF_BOUNDS
			if not _layout_system.is_cell_in_buildable_zone(cell):
				return REASON_NOT_BUILDABLE
			if _layout_system.is_cell_reserved(cell):
				return REASON_RESERVED
			if _occupancy_system.is_cell_occupied(cell):
				return REASON_OCCUPIED

	if not _layout_system.can_place_cells(top_left_cell, footprint):
		return REASON_NOT_BUILDABLE
	if not _occupancy_system.can_place(
		PREVIEW_PROBE_ID,
		top_left_cell,
		footprint
	):
		return REASON_OCCUPIED

	return ""


func _refresh_preview() -> void:
	if not _initialized:
		return
	if _selected_furniture_id.is_empty():
		_preview_is_valid = false
		_preview_reason = "no_furniture_selected"
		_emit_preview_changed()
		return

	_preview_reason = _get_validation_reason(
		_selected_furniture_id,
		_selected_rotation_degrees,
		_preview_top_left_cell,
		true
	)
	_preview_is_valid = _preview_reason.is_empty()
	_emit_preview_changed()


func _emit_selection_changed() -> void:
	if not _initialized:
		return
	selection_changed.emit(
		_selected_furniture_id,
		_selected_rotation_degrees,
		get_available_owned_count(_selected_furniture_id)
	)


func _emit_preview_changed() -> void:
	if not _initialized:
		return
	var preview: Dictionary = get_preview_data()
	preview_changed.emit(
		preview["top_left_cell"],
		preview["footprint_cells"],
		bool(preview["is_valid"]),
		str(preview["reason"])
	)


func _generate_placement_id() -> String:
	var candidate: String = ""
	while candidate.is_empty():
		candidate = "furniture_instance_%06d" % _next_instance_serial
		_next_instance_serial += 1
		if _occupancy_system.has_placement(candidate) or _placed_furniture.has(candidate):
			candidate = ""
	return candidate


func _is_valid_placement_id(value: String) -> bool:
	return (
		not value.is_empty()
		and value == value.strip_edges()
		and value.is_valid_identifier()
		and value == value.to_lower()
	)


func _reject_setup(reason: String) -> bool:
	setup_rejected.emit(reason)
	return false


func _reject_selection(furniture_id: String, reason: String) -> bool:
	selection_rejected.emit(furniture_id, reason)
	return false


func _reject_placement(
	furniture_id: String,
	top_left_cell: Vector2i,
	reason: String
) -> void:
	placement_rejected.emit(furniture_id, top_left_cell, reason)


func _on_layout_changed(
	_business_level: int,
	_layout_id: String,
	_display_name: String
) -> void:
	if _initialized and not _selected_furniture_id.is_empty():
		_refresh_preview()
		_emit_selection_changed()


func _clear_setup_state() -> void:
	_catalog = null
	_layout_system = null
	_occupancy_system = null
	_initialized = false

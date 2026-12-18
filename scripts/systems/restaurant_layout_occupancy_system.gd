class_name RestaurantLayoutOccupancySystem
extends Node

signal placement_added(
	object_id: String,
	top_left_cell: Vector2i,
	footprint_cells: Vector2i
)
signal placement_removed(object_id: String)
signal placement_moved(
	object_id: String,
	previous_top_left_cell: Vector2i,
	new_top_left_cell: Vector2i
)
signal placement_rejected(object_id: String, reason: String)
signal placement_validity_changed(object_id: String, is_valid: bool, reason: String)
signal layout_revalidated(
	business_level: int,
	active_placement_count: int,
	invalid_placement_count: int
)
signal placements_cleared(removed_count: int)

const MAX_FOOTPRINT_CELLS: int = 256
const REASON_NOT_INITIALIZED: String = "occupancy_system_not_initialized"
const REASON_INVALID_OBJECT_ID: String = "invalid_object_id"
const REASON_DUPLICATE_OBJECT_ID: String = "duplicate_object_id"
const REASON_INVALID_FOOTPRINT: String = "invalid_footprint"
const REASON_NOT_BUILDABLE: String = "footprint_not_in_buildable_area"
const REASON_CELL_OCCUPIED: String = "footprint_overlaps_existing_object"
const REASON_UNKNOWN_OBJECT: String = "unknown_object_id"

var _layout_system: RestaurantLayoutSystem
var _cell_occupants: Dictionary = {}
var _placements: Dictionary = {}
var _initialized: bool = false


func setup(layout_system: RestaurantLayoutSystem) -> bool:
	if _initialized:
		return false
	if not is_instance_valid(layout_system):
		return false
	if not layout_system.has_method("is_initialized"):
		return false
	if not bool(layout_system.call("is_initialized")):
		return false
	if not layout_system.has_method("can_place_cells"):
		return false
	if not layout_system.has_method("get_active_business_level"):
		return false
	if not layout_system.has_signal("layout_changed"):
		return false

	_layout_system = layout_system
	var layout_changed_callback: Callable = Callable(
		self,
		"_on_layout_changed"
	)
	if not _layout_system.is_connected("layout_changed", layout_changed_callback):
		var connect_error: Error = _layout_system.connect(
			"layout_changed",
			layout_changed_callback
		)
		if connect_error != OK:
			_layout_system = null
			return false

	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func can_place(
	object_id: String,
	top_left_cell: Vector2i,
	footprint_cells: Vector2i
) -> bool:
	if not _initialized:
		return false
	if _placements.has(object_id):
		return false
	return _get_placement_validation_reason(
		object_id,
		top_left_cell,
		footprint_cells,
		_cell_occupants
	).is_empty()


func try_place(
	object_id: String,
	top_left_cell: Vector2i,
	footprint_cells: Vector2i
) -> bool:
	if not _initialized:
		return _reject_placement(object_id, REASON_NOT_INITIALIZED)
	if _placements.has(object_id):
		return _reject_placement(object_id, REASON_DUPLICATE_OBJECT_ID)

	var validation_reason: String = _get_placement_validation_reason(
		object_id,
		top_left_cell,
		footprint_cells,
		_cell_occupants
	)
	if not validation_reason.is_empty():
		return _reject_placement(object_id, validation_reason)

	var record: Dictionary = {
		"object_id": object_id,
		"top_left_cell": top_left_cell,
		"footprint_cells": footprint_cells,
		"is_valid": true,
		"invalid_reason": ""
	}
	_placements[object_id] = record
	_mark_footprint_cells(
		_cell_occupants,
		object_id,
		top_left_cell,
		footprint_cells
	)
	placement_added.emit(object_id, top_left_cell, footprint_cells)
	return true


# Register an owned placement that cannot currently occupy the active layout.
# Invalid placements remain tracked (but reserve no cells) so an expansion or
# layout change can make them valid later without losing the furniture.
func restore_invalid_placement(
	object_id: String,
	top_left_cell: Vector2i,
	footprint_cells: Vector2i,
	invalid_reason: String
) -> bool:
	if not _initialized:
		return _reject_placement(object_id, REASON_NOT_INITIALIZED)
	if not _is_valid_object_id(object_id):
		return _reject_placement(object_id, REASON_INVALID_OBJECT_ID)
	if _placements.has(object_id):
		return _reject_placement(object_id, REASON_DUPLICATE_OBJECT_ID)
	if (
		footprint_cells.x <= 0
		or footprint_cells.y <= 0
		or footprint_cells.x * footprint_cells.y > MAX_FOOTPRINT_CELLS
	):
		return _reject_placement(object_id, REASON_INVALID_FOOTPRINT)
	if invalid_reason.is_empty():
		return _reject_placement(object_id, REASON_NOT_BUILDABLE)

	_placements[object_id] = {
		"object_id": object_id,
		"top_left_cell": top_left_cell,
		"footprint_cells": footprint_cells,
		"is_valid": false,
		"invalid_reason": invalid_reason
	}
	placement_added.emit(object_id, top_left_cell, footprint_cells)
	placement_validity_changed.emit(object_id, false, invalid_reason)
	return true


func can_move_with_footprint(
	object_id: String,
	new_top_left_cell: Vector2i,
	new_footprint_cells: Vector2i
) -> bool:
	if not _initialized or not _placements.has(object_id):
		return false
	return _get_placement_validation_reason(
		object_id,
		new_top_left_cell,
		new_footprint_cells,
		_cell_occupants,
		object_id
	).is_empty()


func try_move_with_footprint(
	object_id: String,
	new_top_left_cell: Vector2i,
	new_footprint_cells: Vector2i
) -> bool:
	if not _initialized:
		return _reject_placement(object_id, REASON_NOT_INITIALIZED)
	if not _placements.has(object_id):
		return _reject_placement(object_id, REASON_UNKNOWN_OBJECT)
	if (
		new_footprint_cells.x <= 0
		or new_footprint_cells.y <= 0
		or new_footprint_cells.x * new_footprint_cells.y > MAX_FOOTPRINT_CELLS
	):
		return _reject_placement(object_id, REASON_INVALID_FOOTPRINT)

	var record: Dictionary = _placements[object_id]
	var previous_top_left_cell: Vector2i = record.get(
		"top_left_cell",
		Vector2i(-1, -1)
	)
	var previous_footprint_cells: Vector2i = record.get(
		"footprint_cells",
		Vector2i.ZERO
	)
	var was_valid: bool = bool(record.get("is_valid", false))
	var validation_reason: String = _get_placement_validation_reason(
		object_id,
		new_top_left_cell,
		new_footprint_cells,
		_cell_occupants,
		object_id
	)
	if not validation_reason.is_empty():
		return _reject_placement(object_id, validation_reason)

	if was_valid:
		_clear_footprint_cells(
			_cell_occupants,
			object_id,
			previous_top_left_cell,
			previous_footprint_cells
		)

	record["top_left_cell"] = new_top_left_cell
	record["footprint_cells"] = new_footprint_cells
	record["is_valid"] = true
	record["invalid_reason"] = ""
	_placements[object_id] = record
	_mark_footprint_cells(
		_cell_occupants,
		object_id,
		new_top_left_cell,
		new_footprint_cells
	)
	placement_moved.emit(
		object_id,
		previous_top_left_cell,
		new_top_left_cell
	)
	if not was_valid:
		placement_validity_changed.emit(object_id, true, "")
	return true


func can_move(object_id: String, new_top_left_cell: Vector2i) -> bool:
	if not _initialized or not _placements.has(object_id):
		return false

	var record: Dictionary = _placements[object_id]
	var footprint_cells: Vector2i = record.get(
		"footprint_cells",
		Vector2i.ZERO
	)
	return _get_placement_validation_reason(
		object_id,
		new_top_left_cell,
		footprint_cells,
		_cell_occupants,
		object_id
	).is_empty()


func try_move(object_id: String, new_top_left_cell: Vector2i) -> bool:
	if not _initialized:
		return _reject_placement(object_id, REASON_NOT_INITIALIZED)
	if not _placements.has(object_id):
		return _reject_placement(object_id, REASON_UNKNOWN_OBJECT)

	var record: Dictionary = _placements[object_id]
	var previous_top_left_cell: Vector2i = record.get(
		"top_left_cell",
		Vector2i(-1, -1)
	)
	var was_valid: bool = bool(record.get("is_valid", false))
	var footprint_cells: Vector2i = record.get(
		"footprint_cells",
		Vector2i.ZERO
	)
	var validation_reason: String = _get_placement_validation_reason(
		object_id,
		new_top_left_cell,
		footprint_cells,
		_cell_occupants,
		object_id
	)
	if not validation_reason.is_empty():
		return _reject_placement(object_id, validation_reason)

	if was_valid:
		_clear_footprint_cells(
			_cell_occupants,
			object_id,
			previous_top_left_cell,
			footprint_cells
		)

	record["top_left_cell"] = new_top_left_cell
	record["is_valid"] = true
	record["invalid_reason"] = ""
	_placements[object_id] = record
	_mark_footprint_cells(
		_cell_occupants,
		object_id,
		new_top_left_cell,
		footprint_cells
	)
	placement_moved.emit(
		object_id,
		previous_top_left_cell,
		new_top_left_cell
	)
	if not was_valid:
		placement_validity_changed.emit(object_id, true, "")
	return true


func remove_placement(object_id: String) -> bool:
	if not _initialized or not _placements.has(object_id):
		return false

	var record: Dictionary = _placements[object_id]
	if bool(record.get("is_valid", false)):
		_clear_footprint_cells(
			_cell_occupants,
			object_id,
			record.get("top_left_cell", Vector2i(-1, -1)),
			record.get("footprint_cells", Vector2i.ZERO)
		)
	_placements.erase(object_id)
	placement_removed.emit(object_id)
	return true


func clear_all_placements() -> void:
	var removed_count: int = _placements.size()
	_placements.clear()
	_cell_occupants.clear()
	if removed_count > 0:
		placements_cleared.emit(removed_count)


func is_cell_occupied(cell: Vector2i) -> bool:
	if not _initialized:
		return false
	return _cell_occupants.has(cell)


func get_occupant_at_cell(cell: Vector2i) -> String:
	if not _initialized:
		return ""
	return str(_cell_occupants.get(cell, ""))


func get_placement(object_id: String) -> Dictionary:
	if not _initialized or not _placements.has(object_id):
		return {}
	var record: Dictionary = _placements[object_id]
	return record.duplicate(true)


func has_placement(object_id: String) -> bool:
	return _initialized and _placements.has(object_id)


func is_placement_valid(object_id: String) -> bool:
	if not _initialized or not _placements.has(object_id):
		return false
	return bool(_placements[object_id].get("is_valid", false))


func get_placement_count() -> int:
	if not _initialized:
		return 0
	return _placements.size()


func get_active_placement_count() -> int:
	if not _initialized:
		return 0
	var count: int = 0
	for record_variant in _placements.values():
		var record: Dictionary = record_variant
		if bool(record.get("is_valid", false)):
			count += 1
	return count


func get_invalid_placement_count() -> int:
	if not _initialized:
		return 0
	return get_placement_count() - get_active_placement_count()


func get_occupied_cell_count() -> int:
	if not _initialized:
		return 0
	return _cell_occupants.size()


func get_occupied_cells_for(object_id: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if not is_placement_valid(object_id):
		return result

	var record: Dictionary = _placements[object_id]
	return _build_footprint_cells(
		record.get("top_left_cell", Vector2i(-1, -1)),
		record.get("footprint_cells", Vector2i.ZERO)
	)


func get_tracked_placement_ids() -> Array[String]:
	var result: Array[String] = []
	if not _initialized:
		return result
	for key in _placements.keys():
		result.append(str(key))
	result.sort()
	return result


func _get_placement_validation_reason(
	object_id: String,
	top_left_cell: Vector2i,
	footprint_cells: Vector2i,
	occupancy_map: Dictionary,
	ignore_object_id: String = ""
) -> String:
	if not _is_valid_object_id(object_id):
		return REASON_INVALID_OBJECT_ID
	if footprint_cells.x <= 0 or footprint_cells.y <= 0:
		return REASON_INVALID_FOOTPRINT
	if footprint_cells.x * footprint_cells.y > MAX_FOOTPRINT_CELLS:
		return REASON_INVALID_FOOTPRINT
	if not _layout_system.can_place_cells(top_left_cell, footprint_cells):
		return REASON_NOT_BUILDABLE

	var cells: Array[Vector2i] = _build_footprint_cells(
		top_left_cell,
		footprint_cells
	)
	for cell in cells:
		if not occupancy_map.has(cell):
			continue
		var occupant_id: String = str(occupancy_map[cell])
		if occupant_id != ignore_object_id:
			return REASON_CELL_OCCUPIED

	return ""


func _build_footprint_cells(
	top_left_cell: Vector2i,
	footprint_cells: Vector2i
) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if footprint_cells.x <= 0 or footprint_cells.y <= 0:
		return cells
	if footprint_cells.x * footprint_cells.y > MAX_FOOTPRINT_CELLS:
		return cells

	for y in range(top_left_cell.y, top_left_cell.y + footprint_cells.y):
		for x in range(top_left_cell.x, top_left_cell.x + footprint_cells.x):
			cells.append(Vector2i(x, y))
	return cells


func _mark_footprint_cells(
	occupancy_map: Dictionary,
	object_id: String,
	top_left_cell: Vector2i,
	footprint_cells: Vector2i
) -> void:
	for cell in _build_footprint_cells(top_left_cell, footprint_cells):
		occupancy_map[cell] = object_id


func _clear_footprint_cells(
	occupancy_map: Dictionary,
	object_id: String,
	top_left_cell: Vector2i,
	footprint_cells: Vector2i
) -> void:
	for cell in _build_footprint_cells(top_left_cell, footprint_cells):
		if str(occupancy_map.get(cell, "")) == object_id:
			occupancy_map.erase(cell)


func _on_layout_changed(
	business_level: int,
	_layout_id: String,
	_display_name: String
) -> void:
	if not _initialized:
		return
	_revalidate_tracked_placements(business_level)


func _revalidate_tracked_placements(business_level: int) -> void:
	var rebuilt_occupancy: Dictionary = {}
	var object_ids: Array[String] = get_tracked_placement_ids()
	var active_count: int = 0
	var invalid_count: int = 0

	# Sorted IDs provide deterministic priority if future migration causes
	# two saved footprints to overlap in the new business layout.
	for object_id in object_ids:
		var record: Dictionary = _placements[object_id]
		var was_valid: bool = bool(record.get("is_valid", false))
		var top_left_cell: Vector2i = record.get(
			"top_left_cell",
			Vector2i(-1, -1)
		)
		var footprint_cells: Vector2i = record.get(
			"footprint_cells",
			Vector2i.ZERO
		)
		var validation_reason: String = _get_placement_validation_reason(
			object_id,
			top_left_cell,
			footprint_cells,
			rebuilt_occupancy
		)

		if validation_reason.is_empty():
			record["is_valid"] = true
			record["invalid_reason"] = ""
			_mark_footprint_cells(
				rebuilt_occupancy,
				object_id,
				top_left_cell,
				footprint_cells
			)
			active_count += 1
			if not was_valid:
				placement_validity_changed.emit(object_id, true, "")
		else:
			record["is_valid"] = false
			record["invalid_reason"] = validation_reason
			invalid_count += 1
			if was_valid:
				placement_validity_changed.emit(
					object_id,
					false,
					validation_reason
				)

		_placements[object_id] = record

	_cell_occupants = rebuilt_occupancy
	layout_revalidated.emit(
		business_level,
		active_count,
		invalid_count
	)


func _is_valid_object_id(value: String) -> bool:
	return (
		not value.is_empty()
		and value == value.strip_edges()
		and value.is_valid_identifier()
		and value == value.to_lower()
	)


func _reject_placement(object_id: String, reason: String) -> bool:
	placement_rejected.emit(object_id, reason)
	return false

class_name FurnitureInventorySystem
extends Node

signal setup_rejected(reason: String)
signal ownership_changed(
	furniture_id: String,
	total_owned_count: int,
	available_owned_count: int
)
signal ownership_rejected(furniture_id: String, reason: String)

const REASON_NOT_INITIALIZED: String = "inventory_system_not_initialized"
const REASON_ALREADY_INITIALIZED: String = "inventory_system_already_initialized"
const REASON_INVALID_DEPENDENCIES: String = "invalid_inventory_dependencies"
const REASON_UNKNOWN_FURNITURE: String = "unknown_furniture_id"
const REASON_INVALID_COUNT: String = "invalid_owned_count"
const REASON_MAX_OWNED_REACHED: String = "maximum_owned_count_reached"
const REASON_CANNOT_REMOVE_PLACED: String = "cannot_remove_furniture_while_placed"
const REASON_INVALID_SNAPSHOT: String = "invalid_furniture_inventory_snapshot"
const REASON_PLACEMENT_SYNC_FAILED: String = "placement_ownership_sync_failed"

var _catalog: FurnitureCatalog
var _placement_system: FurniturePlacementSystem
var _owned_counts: Dictionary = {}
var _initialized: bool = false
var _last_rejection_reason: String = ""


func setup(
	catalog: FurnitureCatalog,
	placement_system: FurniturePlacementSystem
) -> bool:
	if _initialized:
		return _reject_setup(REASON_ALREADY_INITIALIZED)
	if catalog == null or placement_system == null:
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not catalog.is_valid() or not placement_system.is_initialized():
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not placement_system.has_method("get_owned_count"):
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not placement_system.has_method("get_placed_count_for_furniture"):
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not placement_system.has_method("set_owned_count"):
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not placement_system.has_signal("furniture_placed"):
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not placement_system.has_signal("furniture_removed"):
		return _reject_setup(REASON_INVALID_DEPENDENCIES)

	_catalog = catalog
	_placement_system = placement_system

	# Adopt the current placement adapter values. This also supports tests and
	# future load restoration where ownership is prepared before this system.
	var candidate_counts: Dictionary = {}
	for furniture_id in _catalog.get_furniture_ids():
		var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
		if furniture == null:
			_clear_setup_state()
			return _reject_setup(REASON_INVALID_DEPENDENCIES)

		var total_owned_count: int = _placement_system.get_owned_count(furniture_id)
		var placed_count: int = _placement_system.get_placed_count_for_furniture(
			furniture_id
		)
		if not _is_count_valid_for_item(
			furniture,
			total_owned_count,
			placed_count
		):
			_clear_setup_state()
			return _reject_setup(REASON_INVALID_COUNT)
		candidate_counts[furniture_id] = total_owned_count

	# Refuse placements that refer to furniture outside this catalog.
	for placement_data in _placement_system.get_placed_furniture():
		var placed_furniture_id: String = str(
			placement_data.get("furniture_id", "")
		)
		if not _catalog.has_furniture(placed_furniture_id):
			_clear_setup_state()
			return _reject_setup(REASON_INVALID_DEPENDENCIES)

	_owned_counts = candidate_counts
	_initialized = true

	var placed_callback: Callable = Callable(self, "_on_furniture_placed")
	var removed_callback: Callable = Callable(self, "_on_furniture_removed")
	if not _placement_system.is_connected("furniture_placed", placed_callback):
		var placed_error: Error = _placement_system.connect(
			"furniture_placed",
			placed_callback
		)
		if placed_error != OK:
			_clear_setup_state()
			return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not _placement_system.is_connected("furniture_removed", removed_callback):
		var removed_error: Error = _placement_system.connect(
			"furniture_removed",
			removed_callback
		)
		if removed_error != OK:
			_clear_setup_state()
			return _reject_setup(REASON_INVALID_DEPENDENCIES)

	return true


func is_initialized() -> bool:
	return _initialized


func get_last_rejection_reason() -> String:
	return _last_rejection_reason


func get_owned_count(furniture_id: String) -> int:
	if not _initialized or not _catalog.has_furniture(furniture_id):
		return 0
	return int(_owned_counts.get(furniture_id, 0))


func get_placed_count(furniture_id: String) -> int:
	if not _initialized or not _catalog.has_furniture(furniture_id):
		return 0
	return _placement_system.get_placed_count_for_furniture(furniture_id)


func get_available_count(furniture_id: String) -> int:
	if not _initialized or not _catalog.has_furniture(furniture_id):
		return 0
	return maxi(0, get_owned_count(furniture_id) - get_placed_count(furniture_id))


func has_available_copy(furniture_id: String) -> bool:
	return get_available_count(furniture_id) > 0


func can_set_owned_count(furniture_id: String, total_owned_count: int) -> bool:
	return _get_count_validation_reason(
		furniture_id,
		total_owned_count
	).is_empty()


# Administrative/load adapter. Player purchases should go through the
# transactional FurniturePurchaseSystem added in the next milestone.
func set_owned_count(furniture_id: String, total_owned_count: int) -> bool:
	if not _initialized:
		return _reject_ownership(furniture_id, REASON_NOT_INITIALIZED)

	var reason: String = _get_count_validation_reason(
		furniture_id,
		total_owned_count
	)
	if not reason.is_empty():
		return _reject_ownership(furniture_id, reason)

	if not _placement_system.set_owned_count(furniture_id, total_owned_count):
		return _reject_ownership(furniture_id, REASON_PLACEMENT_SYNC_FAILED)

	_owned_counts[furniture_id] = total_owned_count
	_last_rejection_reason = ""
	_emit_ownership_changed(furniture_id)
	return true


# Grants are intended for scripted rewards, migration, and tests. They do not
# spend money; store purchases must use FurniturePurchaseSystem.
func grant_owned(furniture_id: String, quantity: int = 1) -> bool:
	if quantity <= 0:
		return _reject_ownership(furniture_id, REASON_INVALID_COUNT)
	if not _initialized:
		return _reject_ownership(furniture_id, REASON_NOT_INITIALIZED)
	if not _catalog.has_furniture(furniture_id):
		return _reject_ownership(furniture_id, REASON_UNKNOWN_FURNITURE)

	return set_owned_count(
		furniture_id,
		get_owned_count(furniture_id) + quantity
	)


func remove_unplaced_owned(furniture_id: String, quantity: int = 1) -> bool:
	if quantity <= 0:
		return _reject_ownership(furniture_id, REASON_INVALID_COUNT)
	if not _initialized:
		return _reject_ownership(furniture_id, REASON_NOT_INITIALIZED)
	if not _catalog.has_furniture(furniture_id):
		return _reject_ownership(furniture_id, REASON_UNKNOWN_FURNITURE)

	var target_count: int = get_owned_count(furniture_id) - quantity
	if target_count < get_placed_count(furniture_id):
		return _reject_ownership(furniture_id, REASON_CANNOT_REMOVE_PLACED)
	return set_owned_count(furniture_id, target_count)


func get_owned_counts_snapshot() -> Dictionary:
	if not _initialized:
		return {}
	return _owned_counts.duplicate(true)


func can_restore_owned_counts(snapshot: Variant) -> bool:
	return _build_candidate_counts(snapshot).get("valid", false)


func restore_owned_counts(snapshot: Variant) -> bool:
	if not _initialized:
		return _reject_ownership("", REASON_NOT_INITIALIZED)

	var validation: Dictionary = _build_candidate_counts(snapshot)
	if not bool(validation.get("valid", false)):
		return _reject_ownership(
			"",
			str(validation.get("reason", REASON_INVALID_SNAPSHOT))
		)

	var candidate_counts: Dictionary = validation["counts"]
	var previous_counts: Dictionary = _owned_counts.duplicate(true)
	var applied_ids: Array[String] = []

	for furniture_id in _catalog.get_furniture_ids():
		var target_count: int = int(candidate_counts.get(furniture_id, 0))
		if not _placement_system.set_owned_count(furniture_id, target_count):
			for rollback_id in applied_ids:
				_placement_system.set_owned_count(
					rollback_id,
					int(previous_counts.get(rollback_id, 0))
				)
			return _reject_ownership(furniture_id, REASON_PLACEMENT_SYNC_FAILED)
		applied_ids.append(furniture_id)

	_owned_counts = candidate_counts.duplicate(true)
	_last_rejection_reason = ""
	for furniture_id in _catalog.get_furniture_ids():
		if int(previous_counts.get(furniture_id, 0)) != int(
			_owned_counts.get(furniture_id, 0)
		):
			_emit_ownership_changed(furniture_id)
	return true


func _get_count_validation_reason(
	furniture_id: String,
	total_owned_count: int
) -> String:
	if not _initialized:
		return REASON_NOT_INITIALIZED
	var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
	if furniture == null:
		return REASON_UNKNOWN_FURNITURE
	if total_owned_count < 0 or total_owned_count > FurnitureData.MAX_OWNED_COUNT:
		return REASON_INVALID_COUNT
	if furniture.max_owned_count > 0 and total_owned_count > furniture.max_owned_count:
		return REASON_MAX_OWNED_REACHED
	if total_owned_count < get_placed_count(furniture_id):
		return REASON_CANNOT_REMOVE_PLACED
	return ""


func _build_candidate_counts(snapshot: Variant) -> Dictionary:
	if not _initialized:
		return {"valid": false, "reason": REASON_NOT_INITIALIZED}
	if typeof(snapshot) != TYPE_DICTIONARY:
		return {"valid": false, "reason": REASON_INVALID_SNAPSHOT}

	var source: Dictionary = snapshot
	if source.size() > _catalog.get_furniture_count():
		return {"valid": false, "reason": REASON_INVALID_SNAPSHOT}

	var candidate: Dictionary = {}
	for key_variant in source.keys():
		if typeof(key_variant) != TYPE_STRING:
			return {"valid": false, "reason": REASON_INVALID_SNAPSHOT}
		var furniture_id: String = str(key_variant)
		if not _catalog.has_furniture(furniture_id):
			return {"valid": false, "reason": REASON_UNKNOWN_FURNITURE}

	for furniture_id in _catalog.get_furniture_ids():
		var count_variant: Variant = source.get(furniture_id, 0)
		if not _is_valid_saved_count(count_variant):
			return {"valid": false, "reason": REASON_INVALID_COUNT}
		# JSON.parse may decode an integer-looking JSON number as float
		# (for example 3.0). Normalize it to int after strict validation.
		var count: int = int(count_variant)
		var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
		var placed_count: int = _placement_system.get_placed_count_for_furniture(
			furniture_id
		)
		if not _is_count_valid_for_item(furniture, count, placed_count):
			var reason: String = REASON_INVALID_COUNT
			if furniture != null and furniture.max_owned_count > 0 and count > furniture.max_owned_count:
				reason = REASON_MAX_OWNED_REACHED
			elif count < placed_count:
				reason = REASON_CANNOT_REMOVE_PLACED
			return {"valid": false, "reason": reason}
		candidate[furniture_id] = count

	return {"valid": true, "reason": "", "counts": candidate}


func _is_valid_saved_count(value: Variant) -> bool:
	var numeric_count: float
	match typeof(value):
		TYPE_INT:
			numeric_count = float(value)
		TYPE_FLOAT:
			numeric_count = value
			if not is_finite(numeric_count):
				return false
			if floorf(numeric_count) != numeric_count:
				return false
		_:
			return false

	return (
		numeric_count >= 0.0
		and numeric_count <= float(FurnitureData.MAX_OWNED_COUNT)
	)


func _is_count_valid_for_item(
	furniture: FurnitureData,
	count: int,
	placed_count: int
) -> bool:
	if furniture == null:
		return false
	if count < 0 or count > FurnitureData.MAX_OWNED_COUNT:
		return false
	if furniture.max_owned_count > 0 and count > furniture.max_owned_count:
		return false
	return count >= placed_count


func _emit_ownership_changed(furniture_id: String) -> void:
	ownership_changed.emit(
		furniture_id,
		get_owned_count(furniture_id),
		get_available_count(furniture_id)
	)


func _on_furniture_placed(
	_placement_id: String,
	furniture_id: String,
	_top_left_cell: Vector2i,
	_footprint_cells: Vector2i,
	_rotation_degrees: int
) -> void:
	if _initialized:
		_emit_ownership_changed(furniture_id)


func _on_furniture_removed(
	_placement_id: String,
	furniture_id: String
) -> void:
	if _initialized:
		_emit_ownership_changed(furniture_id)


func _reject_setup(reason: String) -> bool:
	_last_rejection_reason = reason
	setup_rejected.emit(reason)
	return false


func _reject_ownership(furniture_id: String, reason: String) -> bool:
	_last_rejection_reason = reason
	ownership_rejected.emit(furniture_id, reason)
	return false


func _clear_setup_state() -> void:
	if is_instance_valid(_placement_system):
		var placed_callback: Callable = Callable(self, "_on_furniture_placed")
		var removed_callback: Callable = Callable(self, "_on_furniture_removed")
		if _placement_system.is_connected("furniture_placed", placed_callback):
			_placement_system.disconnect("furniture_placed", placed_callback)
		if _placement_system.is_connected("furniture_removed", removed_callback):
			_placement_system.disconnect("furniture_removed", removed_callback)
	_catalog = null
	_placement_system = null
	_owned_counts.clear()
	_initialized = false

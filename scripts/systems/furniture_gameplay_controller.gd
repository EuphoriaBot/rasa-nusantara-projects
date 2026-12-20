class_name FurnitureGameplayController
extends Node

signal setup_rejected(reason: String)
signal inventory_changed(
	furniture_id: String,
	total_owned_count: int,
	placed_count: int,
	available_count: int
)
signal purchase_completed(
	furniture_id: String,
	quantity: int,
	total_cost: int,
	remaining_balance: int,
	new_owned_count: int
)
signal purchase_rejected(furniture_id: String, reason: String)
signal placement_mode_changed(is_active: bool, furniture_id: String)
signal placement_committed(
	placement_id: String,
	furniture_id: String,
	remaining_owned_count: int
)
signal placement_failed(furniture_id: String, reason: String)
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
signal sale_completed(
	placement_id: String,
	furniture_id: String,
	resale_value: int,
	remaining_balance: int,
	new_owned_count: int
)
signal sale_rejected(placement_id: String, reason: String)

const REASON_NOT_INITIALIZED: String = "furniture_gameplay_controller_not_initialized"
const REASON_INVALID_DEPENDENCIES: String = "invalid_furniture_gameplay_dependencies"
const REASON_UNKNOWN_FURNITURE: String = "unknown_furniture_id"
const REASON_SAVE_NOT_ATTACHED: String = "furniture_save_dependencies_not_attached"
const REASON_PLACEMENT_INPUT_BLOCKED: String = "furniture_placement_input_blocked"

var _catalog: FurnitureCatalog
var _inventory_system: FurnitureInventorySystem
var _purchase_system: FurniturePurchaseSystem
var _placement_system: FurniturePlacementSystem
var _interaction: FurniturePlacementInteraction
var _save_session: SaveSession
var _initialized: bool = false
var _last_action_error: String = ""


func setup(
	catalog: FurnitureCatalog,
	inventory_system: FurnitureInventorySystem,
	purchase_system: FurniturePurchaseSystem,
	placement_system: FurniturePlacementSystem,
	interaction: FurniturePlacementInteraction,
	save_session: SaveSession
) -> bool:
	if _initialized:
		return _reject_setup("Furniture gameplay controller is already initialized.")
	if (
		catalog == null
		or inventory_system == null
		or purchase_system == null
		or placement_system == null
		or interaction == null
		or save_session == null
	):
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if (
		not catalog.is_valid()
		or not inventory_system.is_initialized()
		or not purchase_system.is_initialized()
		or not placement_system.is_initialized()
		or not interaction.is_initialized()
		or not save_session.is_active()
	):
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if (
		not save_session.has_furniture_inventory_system()
		or not save_session.has_furniture_placement_system()
	):
		return _reject_setup(REASON_SAVE_NOT_ATTACHED)

	_catalog = catalog
	_inventory_system = inventory_system
	_purchase_system = purchase_system
	_placement_system = placement_system
	_interaction = interaction
	_save_session = save_session

	_inventory_system.ownership_changed.connect(_on_inventory_ownership_changed)
	_purchase_system.purchase_completed.connect(_on_purchase_completed)
	_purchase_system.purchase_rejected.connect(_on_purchase_rejected)
	_interaction.interaction_started.connect(_on_interaction_started)
	_interaction.interaction_cancelled.connect(_on_interaction_cancelled)
	_interaction.placement_committed.connect(_on_placement_committed)
	_interaction.placement_failed.connect(_on_placement_failed)
	_placement_system.furniture_placed.connect(_on_furniture_placed)
	_placement_system.furniture_moved.connect(_on_furniture_moved)
	_placement_system.furniture_removed.connect(_on_furniture_removed)

	_initialized = true
	_last_action_error = ""
	return true


func is_initialized() -> bool:
	return (
		_initialized
		and is_instance_valid(_catalog)
		and is_instance_valid(_inventory_system)
		and is_instance_valid(_purchase_system)
		and is_instance_valid(_placement_system)
		and is_instance_valid(_interaction)
		and is_instance_valid(_save_session)
	)


func get_last_action_error() -> String:
	return _last_action_error


func get_catalog() -> FurnitureCatalog:
	return _catalog if is_initialized() else null


func get_furniture_ids(category: String = "") -> Array[String]:
	if not is_initialized():
		return []
	if not category.is_empty() and category not in FurnitureData.VALID_CATEGORIES:
		return []
	var result: Array[String] = []
	for furniture in _catalog.get_all_furniture(category):
		result.append(furniture.furniture_id)
	return result


func get_inventory_rows(category: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not is_initialized():
		return result
	if not category.is_empty() and category not in FurnitureData.VALID_CATEGORIES:
		return result

	var business_level: int = GameState.get_warung_level()
	for furniture in _catalog.get_all_furniture(category):
		var furniture_id: String = furniture.furniture_id
		var owned_count: int = _inventory_system.get_owned_count(furniture_id)
		var placed_count: int = _inventory_system.get_placed_count(furniture_id)
		var available_count: int = _inventory_system.get_available_count(furniture_id)
		var purchase_preview: Dictionary = _purchase_system.get_purchase_preview(
			furniture_id,
			1
		)
		result.append({
			"furniture_id": furniture_id,
			"display_name": furniture.display_name,
			"category": furniture.category,
			"description": furniture.description,
			"style_tags": furniture.style_tags.duplicate(),
			"icon": furniture.icon,
			"purchase_cost": furniture.purchase_cost,
			"resale_value": furniture.resale_value,
			"required_business_level": furniture.required_business_level,
			"business_level": business_level,
			"is_unlocked": furniture.is_available_at_business_level(business_level),
			"footprint_cells": furniture.footprint_cells,
			"can_rotate": furniture.can_rotate,
			"seating_capacity": furniture.seating_capacity,
			"max_owned_count": furniture.max_owned_count,
			"owned_count": owned_count,
			"placed_count": placed_count,
			"available_count": available_count,
			"can_purchase": bool(purchase_preview.get("can_purchase", false)),
			"purchase_block_reason": str(purchase_preview.get("reason", "")),
			"purchase_preview": purchase_preview
		})
	return result


func get_furniture_details(furniture_id: String) -> Dictionary:
	if not is_initialized() or not _catalog.has_furniture(furniture_id):
		return {}
	for row in get_inventory_rows():
		if str(row.get("furniture_id", "")) == furniture_id:
			return row.duplicate(true)
	return {}


func get_purchase_preview(furniture_id: String, quantity: int = 1) -> Dictionary:
	if not is_initialized():
		return {"can_purchase": false, "reason": REASON_NOT_INITIALIZED}
	return _purchase_system.get_purchase_preview(furniture_id, quantity)


func purchase_furniture(furniture_id: String, quantity: int = 1) -> bool:
	if not is_initialized():
		return _reject_purchase_action(furniture_id, REASON_NOT_INITIALIZED)
	if not _catalog.has_furniture(furniture_id):
		return _reject_purchase_action(furniture_id, REASON_UNKNOWN_FURNITURE)
	var purchased: bool = _purchase_system.try_purchase(furniture_id, quantity)
	if purchased:
		_last_action_error = ""
	else:
		_last_action_error = _purchase_system.get_last_rejection_reason()
	return purchased


func begin_placement(furniture_id: String) -> bool:
	if not is_initialized():
		return _reject_placement_action(furniture_id, REASON_NOT_INITIALIZED)
	if not _interaction.is_input_enabled():
		return _reject_placement_action(furniture_id, REASON_PLACEMENT_INPUT_BLOCKED)
	var started: bool = _interaction.begin_placement(furniture_id)
	if started:
		_last_action_error = ""
	else:
		_last_action_error = _interaction.get_last_failure_reason()
	return started


func confirm_placement() -> String:
	if not is_initialized():
		_reject_placement_action("", REASON_NOT_INITIALIZED)
		return ""
	if not _interaction.is_input_enabled():
		_reject_placement_action("", REASON_PLACEMENT_INPUT_BLOCKED)
		return ""
	var placement_id: String = _interaction.confirm_placement()
	_last_action_error = (
		""
		if not placement_id.is_empty()
		else _interaction.get_last_failure_reason()
	)
	return placement_id


func confirm_placement_at_world_position(world_position: Vector2) -> String:
	if not is_initialized():
		_reject_placement_action("", REASON_NOT_INITIALIZED)
		return ""
	if not _interaction.is_input_enabled():
		_reject_placement_action("", REASON_PLACEMENT_INPUT_BLOCKED)
		return ""
	var placement_id: String = _interaction.confirm_placement_at_world_position(
		world_position
	)
	_last_action_error = "" if not placement_id.is_empty() else _interaction.get_last_failure_reason()
	return placement_id


func rotate_selected(clockwise: bool = true) -> bool:
	if not is_initialized():
		return _reject_action("", REASON_NOT_INITIALIZED)
	if not _interaction.is_input_enabled():
		return _reject_action("", REASON_PLACEMENT_INPUT_BLOCKED)
	var rotated: bool = _interaction.rotate_selected(clockwise)
	_last_action_error = "" if rotated else "furniture_rotation_rejected"
	return rotated


func cancel_placement() -> void:
	if not is_initialized():
		return
	_interaction.cancel_placement()
	_last_action_error = ""


func set_placement_input_enabled(enabled: bool) -> void:
	if is_initialized():
		_interaction.set_input_enabled(enabled)


func set_preview_tracking_enabled(enabled: bool) -> void:
	if is_initialized():
		_interaction.set_preview_tracking_enabled(enabled)


func get_placement_input_enabled() -> bool:
	return is_initialized() and _interaction.is_input_enabled()


func get_interaction_state() -> Dictionary:
	if not is_initialized():
		return {"is_active": false, "input_enabled": false}
	return _interaction.get_interaction_state()


func get_placement_snapshot() -> Array[Dictionary]:
	if not is_initialized():
		return []
	return _placement_system.get_placement_snapshot()


func get_placed_furniture_rows() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not is_initialized():
		return result
	for placement_id in _placement_system.get_placement_ids():
		var row: Dictionary = get_placement_details(placement_id)
		if not row.is_empty():
			result.append(row)
	return result


func get_placement_details(placement_id: String) -> Dictionary:
	if not is_initialized():
		return {}
	var placement: Dictionary = _placement_system.get_placement(placement_id)
	if placement.is_empty():
		return {}
	var furniture_id: String = str(placement.get("furniture_id", ""))
	var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
	if furniture == null:
		return {}

	var top_left_cell: Vector2i = placement.get(
		"top_left_cell",
		Vector2i(-1, -1)
	)
	var footprint_cells: Vector2i = placement.get(
		"footprint_cells",
		Vector2i.ZERO
	)
	var owned_count: int = _inventory_system.get_owned_count(furniture_id)
	var placed_count: int = _inventory_system.get_placed_count(furniture_id)

	return {
		"placement_id": placement_id,
		"furniture_id": furniture_id,
		"display_name": furniture.display_name,
		"category": furniture.category,
		"description": furniture.description,
		"style_tags": furniture.style_tags.duplicate(),
		"icon": furniture.icon,
		"resale_value": furniture.resale_value,
		"purchase_cost": furniture.purchase_cost,
		"required_business_level": furniture.required_business_level,
		"business_level": GameState.get_warung_level(),
		"is_unlocked": furniture.is_available_at_business_level(
			GameState.get_warung_level()
		),
		"can_rotate": furniture.can_rotate,
		"base_footprint_cells": furniture.footprint_cells,
		"top_left_cell": top_left_cell,
		"footprint_cells": footprint_cells,
		"rotation_degrees": int(placement.get("rotation_degrees", 0)),
		"is_valid": bool(placement.get("is_valid", false)),
		"invalid_reason": str(placement.get("invalid_reason", "")),
		"owned_count": owned_count,
		"placed_count": placed_count,
		"available_count": _inventory_system.get_available_count(furniture_id)
	}


func get_sale_preview(placement_id: String) -> Dictionary:
	if not is_initialized():
		return {"can_sell": false, "reason": REASON_NOT_INITIALIZED}

	var details: Dictionary = get_placement_details(placement_id)
	if details.is_empty():
		return {"can_sell": false, "reason": "unknown_placement_id"}

	var furniture_id: String = str(details.get("furniture_id", ""))
	var resale_value: int = int(details.get("resale_value", 0))
	var owned_count: int = int(details.get("owned_count", 0))
	var current_balance: int = GameState.get_money()
	var current_earnings: int = GameState.get_total_earnings()

	if owned_count <= 0:
		return {"can_sell": false, "reason": "furniture_ownership_missing"}
	if resale_value <= 0:
		return {"can_sell": false, "reason": "furniture_has_no_resale_value"}
	if (
		current_balance > FurnitureData.MAX_CURRENCY_AMOUNT - resale_value
		or current_earnings > FurnitureData.MAX_CURRENCY_AMOUNT - resale_value
	):
		return {"can_sell": false, "reason": "currency_limit_would_be_exceeded"}

	return {
		"can_sell": true,
		"reason": "",
		"placement_id": placement_id,
		"furniture_id": furniture_id,
		"display_name": str(details.get("display_name", furniture_id)),
		"resale_value": resale_value,
		"current_balance": current_balance,
		"remaining_balance": current_balance + resale_value,
		"owned_count": owned_count
	}


func sell_placement(placement_id: String) -> bool:
	if not is_initialized():
		return _reject_sale(placement_id, REASON_NOT_INITIALIZED)

	var preview: Dictionary = get_sale_preview(placement_id)
	if not bool(preview.get("can_sell", false)):
		return _reject_sale(
			placement_id,
			str(preview.get("reason", "furniture_sale_rejected"))
		)

	var furniture_id: String = str(preview["furniture_id"])
	var resale_value: int = int(preview["resale_value"])
	var balance_before: int = GameState.get_money()

	# Remove the physical placement first so the inventory adapter can safely
	# decrement one now-unplaced owned copy.
	if not _placement_system.remove_placement(placement_id):
		return _reject_sale(placement_id, "furniture_removal_rejected")

	if not _inventory_system.remove_unplaced_owned(furniture_id, 1):
		push_error(
			"Furniture sale could not decrement inventory after placement removal: "
			+ furniture_id
		)
		return _reject_sale(
			placement_id,
			_inventory_system.get_last_rejection_reason()
		)

	GameState.add_money(resale_value)
	var save_error: Error = _save_session.save_now()
	if save_error != OK:
		push_warning(
			"Furniture sale completed but immediate save failed: "
			+ error_string(save_error)
		)

	_last_action_error = ""
	sale_completed.emit(
		placement_id,
		furniture_id,
		resale_value,
		GameState.get_money(),
		_inventory_system.get_owned_count(furniture_id)
	)
	return GameState.get_money() == balance_before + resale_value


func _reject_sale(placement_id: String, reason: String) -> bool:
	_last_action_error = reason
	sale_rejected.emit(placement_id, reason)
	return false


func move_placement(placement_id: String, target_cell: Vector2i) -> bool:
	if not is_initialized():
		return _reject_action(placement_id, REASON_NOT_INITIALIZED)
	var moved: bool = _placement_system.move_placement(placement_id, target_cell)
	_last_action_error = "" if moved else "furniture_move_rejected"
	return moved


func transform_placement(
	placement_id: String,
	target_cell: Vector2i,
	rotation_degrees: int
) -> bool:
	if not is_initialized():
		return _reject_action(placement_id, REASON_NOT_INITIALIZED)
	var transformed: bool = _placement_system.transform_placement(
		placement_id,
		target_cell,
		rotation_degrees
	)
	_last_action_error = "" if transformed else "furniture_transform_rejected"
	return transformed


func remove_placement(placement_id: String) -> bool:
	if not is_initialized():
		return _reject_action(placement_id, REASON_NOT_INITIALIZED)
	var removed: bool = _placement_system.remove_placement(placement_id)
	_last_action_error = "" if removed else "furniture_removal_rejected"
	return removed


func _on_inventory_ownership_changed(
	furniture_id: String,
	total_owned_count: int,
	available_owned_count: int
) -> void:
	if not is_initialized():
		return
	inventory_changed.emit(
		furniture_id,
		total_owned_count,
		_inventory_system.get_placed_count(furniture_id),
		available_owned_count
	)


func _on_purchase_completed(
	furniture_id: String,
	quantity: int,
	total_cost: int,
	remaining_balance: int,
	new_owned_count: int
) -> void:
	purchase_completed.emit(
		furniture_id,
		quantity,
		total_cost,
		remaining_balance,
		new_owned_count
	)


func _on_purchase_rejected(furniture_id: String, reason: String) -> void:
	_last_action_error = reason
	purchase_rejected.emit(furniture_id, reason)


func _on_interaction_started(furniture_id: String) -> void:
	placement_mode_changed.emit(true, furniture_id)


func _on_interaction_cancelled(furniture_id: String, _reason: String) -> void:
	placement_mode_changed.emit(false, furniture_id)


func _on_placement_committed(
	placement_id: String,
	furniture_id: String,
	remaining_owned_count: int
) -> void:
	placement_committed.emit(placement_id, furniture_id, remaining_owned_count)


func _on_placement_failed(furniture_id: String, reason: String) -> void:
	_last_action_error = reason
	placement_failed.emit(furniture_id, reason)


func _on_furniture_placed(
	placement_id: String,
	furniture_id: String,
	top_left_cell: Vector2i,
	footprint_cells: Vector2i,
	rotation_degrees: int
) -> void:
	furniture_placed.emit(
		placement_id,
		furniture_id,
		top_left_cell,
		footprint_cells,
		rotation_degrees
	)


func _on_furniture_moved(
	placement_id: String,
	furniture_id: String,
	previous_top_left_cell: Vector2i,
	new_top_left_cell: Vector2i
) -> void:
	furniture_moved.emit(
		placement_id,
		furniture_id,
		previous_top_left_cell,
		new_top_left_cell
	)


func _on_furniture_removed(placement_id: String, furniture_id: String) -> void:
	furniture_removed.emit(placement_id, furniture_id)


func _reject_setup(reason: String) -> bool:
	setup_rejected.emit(reason)
	return false


func _reject_action(_context: String, reason: String) -> bool:
	_last_action_error = reason
	return false


func _reject_purchase_action(furniture_id: String, reason: String) -> bool:
	_last_action_error = reason
	purchase_rejected.emit(furniture_id, reason)
	return false


func _reject_placement_action(furniture_id: String, reason: String) -> bool:
	_last_action_error = reason
	placement_failed.emit(furniture_id, reason)
	return false

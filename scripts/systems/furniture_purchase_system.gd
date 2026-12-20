class_name FurniturePurchaseSystem
extends Node

signal setup_rejected(reason: String)
signal purchase_completed(
	furniture_id: String,
	quantity: int,
	total_cost: int,
	remaining_balance: int,
	new_owned_count: int
)
signal purchase_rejected(furniture_id: String, reason: String)

const REASON_NOT_INITIALIZED: String = "purchase_system_not_initialized"
const REASON_ALREADY_INITIALIZED: String = "purchase_system_already_initialized"
const REASON_INVALID_DEPENDENCIES: String = "invalid_purchase_dependencies"
const REASON_UNKNOWN_FURNITURE: String = "unknown_furniture_id"
const REASON_INVALID_QUANTITY: String = "invalid_purchase_quantity"
const REASON_LEVEL_LOCKED: String = "business_level_requirement_not_met"
const REASON_MAX_OWNED_REACHED: String = "maximum_owned_count_reached"
const REASON_INSUFFICIENT_FUNDS: String = "insufficient_funds"
const REASON_TRANSACTION_BUSY: String = "purchase_transaction_busy"
const REASON_INVALID_PRICE: String = "invalid_purchase_price"
const REASON_ECONOMY_SNAPSHOT_FAILED: String = "economy_snapshot_failed"
const REASON_INVENTORY_UPDATE_FAILED: String = "inventory_update_failed"
const REASON_ECONOMY_ROLLBACK_FAILED: String = "economy_rollback_failed"

var _catalog: FurnitureCatalog
var _inventory_system: FurnitureInventorySystem
var _initialized: bool = false
var _transaction_in_progress: bool = false
var _last_rejection_reason: String = ""


func setup(
	catalog: FurnitureCatalog,
	inventory_system: FurnitureInventorySystem
) -> bool:
	if _initialized:
		return _reject_setup(REASON_ALREADY_INITIALIZED)
	if catalog == null or inventory_system == null:
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	if not catalog.is_valid() or not inventory_system.is_initialized():
		return _reject_setup(REASON_INVALID_DEPENDENCIES)

	# Ensure the inventory belongs to the same furniture catalog.
	var inventory_snapshot: Dictionary = (
		inventory_system.get_owned_counts_snapshot()
	)
	if inventory_snapshot.size() != catalog.get_furniture_count():
		return _reject_setup(REASON_INVALID_DEPENDENCIES)
	for furniture_id in catalog.get_furniture_ids():
		if not inventory_snapshot.has(furniture_id):
			return _reject_setup(REASON_INVALID_DEPENDENCIES)

	_catalog = catalog
	_inventory_system = inventory_system
	_initialized = true
	_last_rejection_reason = ""
	return true


func is_initialized() -> bool:
	return _initialized


func is_transaction_in_progress() -> bool:
	return _transaction_in_progress


func get_last_rejection_reason() -> String:
	return _last_rejection_reason


func get_purchase_preview(
	furniture_id: String,
	quantity: int = 1
) -> Dictionary:
	var furniture: FurnitureData = null
	var current_level: int = GameState.get_warung_level()
	var current_balance: int = GameState.get_money()
	var owned_count: int = 0
	var unit_cost: int = 0
	var total_cost: int = 0
	var required_level: int = 0
	var max_owned_count: int = 0
	var reason: String = _get_purchase_validation_reason(
		furniture_id,
		quantity
	)

	if _initialized and _catalog.has_furniture(furniture_id):
		furniture = _catalog.get_furniture(furniture_id)
		if furniture != null:
			owned_count = _inventory_system.get_owned_count(furniture_id)
			unit_cost = furniture.purchase_cost
			required_level = furniture.required_business_level
			max_owned_count = furniture.max_owned_count
			if quantity > 0 and quantity <= FurnitureData.MAX_OWNED_COUNT:
				var preview_total_cost: int = unit_cost * quantity
				if preview_total_cost <= FurnitureData.MAX_CURRENCY_AMOUNT:
					total_cost = preview_total_cost

	return {
		"furniture_id": furniture_id,
		"display_name": "" if furniture == null else furniture.display_name,
		"quantity": quantity,
		"unit_cost": unit_cost,
		"total_cost": total_cost,
		"current_balance": current_balance,
		"remaining_balance": maxi(0, current_balance - total_cost),
		"business_level": current_level,
		"required_business_level": required_level,
		"owned_count": owned_count,
		"available_count": (
			0
			if furniture == null
			else _inventory_system.get_available_count(furniture_id)
		),
		"max_owned_count": max_owned_count,
		"can_purchase": reason.is_empty(),
		"reason": reason
	}


func can_purchase(
	furniture_id: String,
	quantity: int = 1
) -> bool:
	return _get_purchase_validation_reason(
		furniture_id,
		quantity
	).is_empty()


func get_purchase_block_reason(
	furniture_id: String,
	quantity: int = 1
) -> String:
	return _get_purchase_validation_reason(
		furniture_id,
		quantity
	)


func try_purchase(
	furniture_id: String,
	quantity: int = 1
) -> bool:
	var reason: String = _get_purchase_validation_reason(
		furniture_id,
		quantity
	)
	if not reason.is_empty():
		return _reject_purchase(furniture_id, reason)

	var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
	if furniture == null:
		return _reject_purchase(furniture_id, REASON_UNKNOWN_FURNITURE)

	var unit_cost: int = furniture.purchase_cost
	if unit_cost < 0 or unit_cost > FurnitureData.MAX_CURRENCY_AMOUNT:
		return _reject_purchase(furniture_id, REASON_INVALID_PRICE)

	var total_cost: int = unit_cost * quantity
	var previous_owned_count: int = _inventory_system.get_owned_count(
		furniture_id
	)
	var target_owned_count: int = previous_owned_count + quantity

	# Validate inventory one final time before touching the economy.
	if not _inventory_system.can_set_owned_count(
		furniture_id,
		target_owned_count
	):
		return _reject_purchase(furniture_id, REASON_MAX_OWNED_REACHED)

	var economy_snapshot: Dictionary = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	if economy_snapshot.is_empty():
		return _reject_purchase(
			furniture_id,
			REASON_ECONOMY_SNAPSHOT_FAILED
		)

	_transaction_in_progress = true

	if total_cost > 0 and not GameState.spend_money(total_cost):
		_transaction_in_progress = false
		return _reject_purchase(furniture_id, REASON_INSUFFICIENT_FUNDS)

	# Inventory is updated only after funds have been reserved.
	if not _inventory_system.grant_owned(furniture_id, quantity):
		var rollback_success: bool = GameState.restore_economy_progress(
			economy_snapshot
		)
		_transaction_in_progress = false
		if not rollback_success:
			push_error(
				"Furniture purchase failed and the economy rollback also failed."
			)
			return _reject_purchase(
				furniture_id,
				REASON_ECONOMY_ROLLBACK_FAILED
			)
		return _reject_purchase(furniture_id, REASON_INVENTORY_UPDATE_FAILED)

	_transaction_in_progress = false
	_last_rejection_reason = ""
	purchase_completed.emit(
		furniture_id,
		quantity,
		total_cost,
		GameState.get_money(),
		_inventory_system.get_owned_count(furniture_id)
	)
	print(
		"[FURNITURE] Purchased ",
		quantity,
		" x ",
		furniture.display_name,
		" for Rp ",
		total_cost,
		". Remaining balance: Rp ",
		GameState.get_money()
	)
	return true


func _get_purchase_validation_reason(
	furniture_id: String,
	quantity: int
) -> String:
	if not _initialized:
		return REASON_NOT_INITIALIZED
	if _transaction_in_progress:
		return REASON_TRANSACTION_BUSY
	if furniture_id.is_empty() or furniture_id.strip_edges() != furniture_id:
		return REASON_UNKNOWN_FURNITURE
	if not _catalog.has_furniture(furniture_id):
		return REASON_UNKNOWN_FURNITURE
	if quantity <= 0 or quantity > FurnitureData.MAX_OWNED_COUNT:
		return REASON_INVALID_QUANTITY

	var furniture: FurnitureData = _catalog.get_furniture(furniture_id)
	if furniture == null or not furniture.is_valid():
		return REASON_UNKNOWN_FURNITURE
	if not furniture.is_available_at_business_level(
		GameState.get_warung_level()
	):
		return REASON_LEVEL_LOCKED
	if (
		furniture.purchase_cost < 0
		or furniture.purchase_cost > FurnitureData.MAX_CURRENCY_AMOUNT
	):
		return REASON_INVALID_PRICE
	# Quantity is capped at MAX_OWNED_COUNT (1000) above. Since the unit
	# price is capped at MAX_CURRENCY_AMOUNT, this product safely fits in
	# a signed 64-bit integer before it is compared with the currency limit.
	var total_cost: int = furniture.purchase_cost * quantity
	if total_cost > FurnitureData.MAX_CURRENCY_AMOUNT:
		return REASON_INVALID_PRICE

	var current_owned_count: int = _inventory_system.get_owned_count(
		furniture_id
	)
	var target_owned_count: int = current_owned_count + quantity
	if target_owned_count > FurnitureData.MAX_OWNED_COUNT:
		return REASON_MAX_OWNED_REACHED
	if (
		furniture.max_owned_count > 0
		and target_owned_count > furniture.max_owned_count
	):
		return REASON_MAX_OWNED_REACHED
	if not _inventory_system.can_set_owned_count(
		furniture_id,
		target_owned_count
	):
		return REASON_MAX_OWNED_REACHED

	if total_cost > 0 and not GameState.can_afford(total_cost):
		return REASON_INSUFFICIENT_FUNDS

	return ""


func _reject_setup(reason: String) -> bool:
	_last_rejection_reason = reason
	setup_rejected.emit(reason)
	return false


func _reject_purchase(furniture_id: String, reason: String) -> bool:
	_last_rejection_reason = reason
	purchase_rejected.emit(furniture_id, reason)
	return false


func _clear_setup_state() -> void:
	_catalog = null
	_inventory_system = null
	_initialized = false
	_transaction_in_progress = false

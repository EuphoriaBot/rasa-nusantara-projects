
class_name ProductUnlockSystem
extends Node

# Signals
signal product_unlocked(
	product_id: String,
	remaining_balance: int
)

signal unlock_rejected(
	product_id: String,
	reason: String
)

# Rejection reasons
const REASON_NONE: String = ""
const REASON_NOT_INITIALIZED: String = "system_not_initialized"
const REASON_PRODUCT_NOT_FOUND: String = "product_not_found"
const REASON_ALREADY_UNLOCKED: String = "already_unlocked"
const REASON_BUSINESS_LEVEL: String = "business_level_required"
const REASON_INSUFFICIENT_FUNDS: String = "insufficient_funds"

# Runtime state
var _catalog: ProductCatalog
var _unlocked_product_ids: Dictionary = {}

var _initialized: bool = false


# Initialize the unlock system.
func setup(catalog: ProductCatalog) -> bool:
	if _initialized or catalog == null:
		return false

	if not catalog.is_valid():
		return false

	_catalog = catalog
	_unlocked_product_ids.clear()

	# Automatically unlock initial products.
	for product in _catalog.get_starting_products():
		_unlocked_product_ids[product.product_id] = true

	_initialized = true

	return true


# Public queries
func is_initialized() -> bool:
	return _initialized


func is_unlocked(product_id: String) -> bool:
	if not _initialized:
		return false

	return _unlocked_product_ids.has(product_id)


func get_unlocked_count() -> int:
	if not _initialized:
		return 0

	return _unlocked_product_ids.size()


func get_locked_count() -> int:
	if not _initialized:
		return 0

	return (
		_catalog.get_product_count()
		- get_unlocked_count()
	)


# Check whether a product can be purchased.
func get_unlock_preview(
	product_id: String
) -> Dictionary:

	var result: Dictionary = {
		"can_unlock": false,
		"reason": REASON_NONE,
		"product_id": product_id,
		"unlock_cost": 0,
		"required_business_level": 1,
		"current_business_level": GameState.get_warung_level(),
		"current_balance": GameState.get_money()
	}

	if not _initialized:
		result["reason"] = REASON_NOT_INITIALIZED
		return result

	if not _catalog.has_product(product_id):
		result["reason"] = REASON_PRODUCT_NOT_FOUND
		return result

	var product: ProductData = (
		_catalog.get_product(product_id)
	)

	if product == null:
		result["reason"] = REASON_PRODUCT_NOT_FOUND
		return result

	result["unlock_cost"] = product.unlock_cost

	result["required_business_level"] = (
		product.required_business_level
	)

	if is_unlocked(product_id):
		result["reason"] = REASON_ALREADY_UNLOCKED
		return result

	# Business level requirement.
	if (
		GameState.get_warung_level()
		< product.required_business_level
	):
		result["reason"] = REASON_BUSINESS_LEVEL
		return result

	# Check available balance.
	if (
		product.unlock_cost > 0
		and not GameState.can_afford(
			product.unlock_cost
		)
	):
		result["reason"] = REASON_INSUFFICIENT_FUNDS
		return result

	result["can_unlock"] = true

	return result


func can_unlock_product(product_id: String) -> bool:
	var preview: Dictionary = (
		get_unlock_preview(product_id)
	)

	return bool(preview["can_unlock"])


# Purchase and unlock a product.
func unlock_product(product_id: String) -> bool:
	var preview: Dictionary = (
		get_unlock_preview(product_id)
	)

	if not preview["can_unlock"]:
		unlock_rejected.emit(
			product_id,
			preview["reason"]
		)

		return false

	var cost: int = int(
		preview["unlock_cost"]
	)

	# Deduct money only when the purchase has a cost.
	if cost > 0:
		if not GameState.spend_money(cost):
			unlock_rejected.emit(
				product_id,
				REASON_INSUFFICIENT_FUNDS
			)

			return false

	# Grant ownership only after successful payment.
	_unlocked_product_ids[product_id] = true

	product_unlocked.emit(
		product_id,
		GameState.get_money()
	)

	return true


# Return unlocked products in catalog order.
func get_unlocked_product_ids() -> Array[String]:
	var result: Array[String] = []

	if not _initialized:
		return result

	for product in _catalog.products:
		if product == null:
			continue

		if is_unlocked(product.product_id):
			result.append(product.product_id)

	return result


# --------------------------------------------------
# Progression persistence
# --------------------------------------------------

# Validate saved ownership without changing runtime state.
func can_restore_product_progress(data: Variant) -> bool:
	if not _initialized or not SaveData.is_valid(data):
		return false

	var snapshot: Dictionary = data
	var product_state: Dictionary = snapshot["products"]
	var saved_ids: Array = product_state["unlocked_ids"]

	for product_id in saved_ids:
		if not _catalog.has_product(str(product_id)):
			return false

	return true


# Restore ownership without charging the player or emitting purchase signals.
# Starting products are always included, including for migrated version-1 saves.
func restore_product_progress(data: Variant) -> bool:
	if not can_restore_product_progress(data):
		return false

	var snapshot: Dictionary = data
	var product_state: Dictionary = snapshot["products"]
	var saved_ids: Array = product_state["unlocked_ids"]
	var restored_lookup: Dictionary = {}

	for product in _catalog.get_starting_products():
		restored_lookup[product.product_id] = true

	for product_id in saved_ids:
		restored_lookup[str(product_id)] = true

	_unlocked_product_ids = restored_lookup
	return true


# Capture product ownership into an independent save snapshot.
func capture_product_progress(
	base_snapshot: Dictionary
) -> Dictionary:
	if not _initialized or not SaveData.is_valid(base_snapshot):
		return {}

	var snapshot: Dictionary = base_snapshot.duplicate(true)
	var product_state: Dictionary = snapshot["products"]
	product_state["unlocked_ids"] = get_unlocked_product_ids()
	snapshot["products"] = product_state

	if not SaveData.is_valid(snapshot):
		return {}

	return snapshot


func get_unlocked_products() -> Array[ProductData]:
	var result: Array[ProductData] = []

	if not _initialized:
		return result

	for product_id in get_unlocked_product_ids():
		var product: ProductData = (
			_catalog.get_product(product_id)
		)

		if product != null:
			result.append(product)

	return result


# Return all recipes that have not been unlocked.
func get_locked_products() -> Array[ProductData]:
	var result: Array[ProductData] = []

	if not _initialized:
		return result

	for product in _catalog.products:
		if product == null:
			continue

		if not is_unlocked(product.product_id):
			result.append(
				product.duplicate() as ProductData
			)

	return result

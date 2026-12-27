
class_name ProductMenuSystem
extends Node

# Signals
signal menu_changed(active_product_ids: Array[String])
signal menu_action_rejected(product_id: String, reason: String)

# Rejection reasons
const REASON_NONE: String = ""
const REASON_NOT_INITIALIZED: String = "system_not_initialized"
const REASON_PRODUCT_NOT_FOUND: String = "product_not_found"
const REASON_PRODUCT_LOCKED: String = "product_locked"
const REASON_ALREADY_ACTIVE: String = "already_active"
const REASON_NOT_ACTIVE: String = "not_active"
const REASON_STATION_UNAVAILABLE: String = "station_unavailable"
const REASON_MENU_CAPACITY: String = "menu_capacity_reached"
const REASON_LAST_ACTIVE_PRODUCT: String = "last_active_product"

# Dependencies
var _catalog: ProductCatalog
var _unlock_system: ProductUnlockSystem

# Runtime configuration
var _active_product_ids: Array[String] = []
var _available_stations: Dictionary = {}

var _max_active_slots: int = 3
var _initialized: bool = false


# --------------------------------------------------
# Initialization
# --------------------------------------------------

func setup(
	catalog: ProductCatalog,
	unlock_system: ProductUnlockSystem,
	available_station_ids: Array[String],
	max_active_slots: int = 3
) -> bool:

	if _initialized:
		return false

	if catalog == null or unlock_system == null:
		return false

	if not catalog.is_valid():
		return false

	if not unlock_system.is_initialized():
		return false

	if max_active_slots <= 0:
		return false

	if available_station_ids.is_empty():
		return false

	# Validate station configuration first.
	var station_lookup: Dictionary = {}

	for station_id in available_station_ids:
		if station_id.strip_edges().is_empty():
			return false

		if station_lookup.has(station_id):
			return false

		station_lookup[station_id] = true

	# Starting products must fit into the menu capacity.
	var starting_products: Array[ProductData] = (
		catalog.get_starting_products()
	)

	var initial_active: Array[String] = []

	for product in starting_products:
		if not unlock_system.is_unlocked(product.product_id):
			continue

		if not station_lookup.has(
			product.production_station_id
		):
			continue

		initial_active.append(product.product_id)

	if initial_active.is_empty():
		return false

	if initial_active.size() > max_active_slots:
		return false

	_catalog = catalog
	_unlock_system = unlock_system

	_available_stations = station_lookup
	_active_product_ids = initial_active

	_max_active_slots = max_active_slots
	_initialized = true

	return true


# --------------------------------------------------
# Public queries
# --------------------------------------------------

func is_initialized() -> bool:
	return _initialized


func is_product_active(product_id: String) -> bool:
	return (
		_initialized
		and _active_product_ids.has(product_id)
	)


func get_active_count() -> int:
	if not _initialized:
		return 0

	return _active_product_ids.size()


func get_max_active_slots() -> int:
	return _max_active_slots


func can_set_max_active_slots(max_active_slots: int) -> bool:
	if not _initialized:
		return false
	if max_active_slots < 1:
		return false
	return _active_product_ids.size() <= max_active_slots


func set_max_active_slots(max_active_slots: int) -> bool:
	if not can_set_max_active_slots(max_active_slots):
		return false
	if _max_active_slots == max_active_slots:
		return true

	_max_active_slots = max_active_slots
	menu_changed.emit(get_active_product_ids())
	return true


func get_remaining_slots() -> int:
	if not _initialized:
		return 0

	return maxi(
		_max_active_slots - _active_product_ids.size(),
		0
	)


func get_active_product_ids() -> Array[String]:
	if not _initialized:
		return []

	return _active_product_ids.duplicate()


# --------------------------------------------------
# Progression persistence
# --------------------------------------------------

# Validate saved active menus using the ownership snapshot.
# Station availability is intentionally not a restore requirement: a saved
# menu selection remains selected if its facility is temporarily unavailable,
# but it will not be orderable until that station is available again.
func can_restore_menu_progress(data: Variant) -> bool:
	if not _initialized or not SaveData.is_valid(data):
		return false

	var snapshot: Dictionary = data
	var product_state: Dictionary = snapshot["products"]
	var unlocked_ids: Array = product_state["unlocked_ids"]
	var active_ids: Array = product_state["active_ids"]

	# Empty active_ids is the migration/default sentinel. Keep the
	# initial menu selection established by setup().
	if active_ids.is_empty():
		return true

	if active_ids.size() > _max_active_slots:
		return false

	var unlocked_lookup: Dictionary = {}
	for product_id in unlocked_ids:
		unlocked_lookup[str(product_id)] = true

	for product_id in active_ids:
		var stable_id: String = str(product_id)

		if not _catalog.has_product(stable_id):
			return false

		if not unlocked_lookup.has(stable_id):
			return false

	return true


# Restore the saved menu selection without triggering gameplay actions.
func restore_menu_progress(data: Variant) -> bool:
	if not can_restore_menu_progress(data):
		return false

	var snapshot: Dictionary = data
	var product_state: Dictionary = snapshot["products"]
	var saved_ids: Array = product_state["active_ids"]

	if saved_ids.is_empty():
		# Version-1 saves did not track active menus. Preserve the
		# initial menu selected by setup().
		return not _active_product_ids.is_empty()

	var restored_ids: Array[String] = []
	for product_id in saved_ids:
		restored_ids.append(str(product_id))

	_active_product_ids = restored_ids
	return true


# Capture active menu IDs into an independent save snapshot.
func capture_menu_progress(
	base_snapshot: Dictionary
) -> Dictionary:
	if not _initialized or not SaveData.is_valid(base_snapshot):
		return {}

	var snapshot: Dictionary = base_snapshot.duplicate(true)
	var product_state: Dictionary = snapshot["products"]
	product_state["active_ids"] = get_active_product_ids()
	snapshot["products"] = product_state

	if not SaveData.is_valid(snapshot):
		return {}

	return snapshot


# --------------------------------------------------
# Activation validation
# --------------------------------------------------

func get_activation_preview(
	product_id: String
) -> Dictionary:

	var result: Dictionary = {
		"can_activate": false,
		"reason": REASON_NONE,
		"product_id": product_id,
		"active_count": get_active_count(),
		"max_active_slots": _max_active_slots,
		"production_station_id": ""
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

	result["production_station_id"] = (
		product.production_station_id
	)

	if not _unlock_system.is_unlocked(product_id):
		result["reason"] = REASON_PRODUCT_LOCKED
		return result

	if is_product_active(product_id):
		result["reason"] = REASON_ALREADY_ACTIVE
		return result

	if not _available_stations.has(
		product.production_station_id
	):
		result["reason"] = REASON_STATION_UNAVAILABLE
		return result

	if get_active_count() >= _max_active_slots:
		result["reason"] = REASON_MENU_CAPACITY
		return result

	result["can_activate"] = true

	return result


func can_activate_product(product_id: String) -> bool:
	var preview: Dictionary = (
		get_activation_preview(product_id)
	)

	return bool(preview["can_activate"])


# --------------------------------------------------
# Menu activation
# --------------------------------------------------

func set_product_active(product_id: String) -> bool:
	var preview: Dictionary = (
		get_activation_preview(product_id)
	)

	if not preview["can_activate"]:
		menu_action_rejected.emit(
			product_id,
			preview["reason"]
		)

		return false

	_active_product_ids.append(product_id)

	menu_changed.emit(
		get_active_product_ids()
	)

	return true


# --------------------------------------------------
# Menu deactivation
# --------------------------------------------------

func can_deactivate_product(product_id: String) -> bool:
	return (
		_initialized
		and is_product_active(product_id)
		and get_active_count() > 1
	)


func deactivate_product(product_id: String) -> bool:
	if not _initialized:
		_reject_menu_action(
			product_id,
			REASON_NOT_INITIALIZED
		)

		return false

	if not _catalog.has_product(product_id):
		_reject_menu_action(
			product_id,
			REASON_PRODUCT_NOT_FOUND
		)

		return false

	if not is_product_active(product_id):
		_reject_menu_action(
			product_id,
			REASON_NOT_ACTIVE
		)

		return false

	# Always keep at least one menu available.
	if get_active_count() <= 1:
		_reject_menu_action(
			product_id,
			REASON_LAST_ACTIVE_PRODUCT
		)

		return false

	_active_product_ids.erase(product_id)

	menu_changed.emit(
		get_active_product_ids()
	)

	return true


# --------------------------------------------------
# Production station availability
# --------------------------------------------------

func set_station_available(
	station_id: String,
	available: bool
) -> bool:

	if not _initialized:
		return false

	if station_id.strip_edges().is_empty():
		return false

	_available_stations[station_id] = available

	# Existing menu selection is preserved.
	# Products become orderable again when
	# their production station becomes available.

	menu_changed.emit(
		get_active_product_ids()
	)

	return true


func is_station_available(station_id: String) -> bool:
	return (
		_initialized
		and bool(
			_available_stations.get(
				station_id,
				false
			)
		)
	)


# --------------------------------------------------
# Customer order eligibility
# --------------------------------------------------

func is_product_orderable(product_id: String) -> bool:
	if not _initialized:
		return false

	if not is_product_active(product_id):
		return false

	if not _unlock_system.is_unlocked(product_id):
		return false

	var product: ProductData = (
		_catalog.get_product(product_id)
	)

	if product == null:
		return false

	return is_station_available(
		product.production_station_id
	)


func get_orderable_products() -> Array[ProductData]:
	var result: Array[ProductData] = []

	if not _initialized:
		return result

	for product_id in _active_product_ids:
		if not is_product_orderable(product_id):
			continue

		var product: ProductData = (
			_catalog.get_product(product_id)
		)

		if product != null:
			result.append(product)

	return result


func get_orderable_product_ids() -> Array[String]:
	var result: Array[String] = []

	if not _initialized:
		return result

	for product_id in _active_product_ids:
		if is_product_orderable(product_id):
			result.append(product_id)

	return result


# --------------------------------------------------
# Internal helpers
# --------------------------------------------------

func _reject_menu_action(
	product_id: String,
	reason: String
) -> void:

	menu_action_rejected.emit(
		product_id,
		reason
	)

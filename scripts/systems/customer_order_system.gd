class_name CustomerOrderSystem
extends Node

const OrderStatus = preload("res://scripts/core/order_status.gd")

# Signals
signal order_generated(order: Dictionary)
signal order_generation_failed(reason: String)
signal order_availability_changed

# Failure reasons
const REASON_NOT_INITIALIZED: String = "system_not_initialized"
const REASON_NO_AVAILABLE_PRODUCTS: String = "no_available_products"

# Dependencies
var _menu_system: ProductMenuSystem

# Random selection
var _rng := RandomNumberGenerator.new()

# Runtime state
var _initialized: bool = false
var _next_order_id: int = 1
var _session_id: String = ""


# --------------------------------------------------
# Initialization
# --------------------------------------------------

func setup(
	menu_system: ProductMenuSystem,
	seed_value: int = 0
) -> bool:

	if _initialized:
		return false

	if menu_system == null:
		return false

	if not menu_system.is_initialized():
		return false

	_menu_system = menu_system

	if not _menu_system.menu_changed.is_connected(
		_on_menu_changed
	):
		_menu_system.menu_changed.connect(
			_on_menu_changed
		)

	if seed_value == 0:
		_rng.randomize()
	else:
		_rng.seed = seed_value

	# The session ID prevents order ID collisions when more than one
	# CustomerOrderSystem instance exists in the same application process.
	_session_id = "%d-%d" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]

	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


# --------------------------------------------------
# Public queries
# --------------------------------------------------

func can_generate_order() -> bool:
	if not _initialized:
		return false

	return not _menu_system.get_orderable_products().is_empty()


func get_next_order_id() -> int:
	return _next_order_id


func get_available_product_ids() -> Array[String]:
	if not _initialized:
		return []

	return _menu_system.get_orderable_product_ids()


# --------------------------------------------------
# Customer order generation
# --------------------------------------------------

func generate_order(
	customer_id: int = -1
) -> Dictionary:

	if not _initialized:
		order_generation_failed.emit(
			REASON_NOT_INITIALIZED
		)
		return {}

	var candidates: Array[ProductData] = (
		_menu_system.get_orderable_products()
	)

	if candidates.is_empty():
		order_generation_failed.emit(
			REASON_NO_AVAILABLE_PRODUCTS
		)
		return {}

	var selected_index: int = _rng.randi_range(
		0,
		candidates.size() - 1
	)

	var product: ProductData = candidates[selected_index]
	if product == null:
		order_generation_failed.emit(
			REASON_NO_AVAILABLE_PRODUCTS
		)
		return {}

	# Freeze all gameplay-relevant product data at order creation.
	# Later catalog edits cannot alter an order already being prepared.
	var order: Dictionary = {
		"session_id": _session_id,
		"order_id": _next_order_id,
		"customer_id": customer_id,
		"product_id": product.product_id,
		"product_name": product.display_name,
		"sale_price": product.sale_price,
		"cooking_duration": product.base_cooking_duration,
		"production_station_id": product.production_station_id,
		"status": OrderStatus.WAITING
	}

	_next_order_id += 1

	order_generated.emit(order.duplicate(true))
	return order


# Notify automation when active menus or station availability change.
func _on_menu_changed(
	_active_product_ids: Array[String]
) -> void:
	order_availability_changed.emit()

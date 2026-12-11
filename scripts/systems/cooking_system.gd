class_name CookingSystem
extends Node

const OrderStatus = preload("res://scripts/core/order_status.gd")

# Signals
signal progress_changed(progress: float)
signal cooking_state_changed(is_cooking: bool)
signal active_order_changed(order: Dictionary)
signal order_completed(order: Dictionary)

# Legacy configuration and player interaction
const BASE_COOKING_DURATION: float = 3.0
const TAP_TIME_REDUCTION: float = 0.5

# Dependencies
@export var customer_system: CustomerSystem

# Runtime state
var _is_cooking: bool = false
var _is_completing: bool = false
var _elapsed_time: float = 0.0
var _cooking_duration: float = BASE_COOKING_DURATION
var _production_speed_multiplier: float = 1.0
var _active_order: Dictionary = {}
var _active_product_id: String = ""


func _ready() -> void:
	set_process(false)

	if customer_system == null:
		push_error(
			"CustomerSystem is not assigned to CookingSystem."
		)


func _process(delta: float) -> void:
	_advance_cooking(delta)


# --------------------------------------------------
# Public queries
# --------------------------------------------------

func is_cooking() -> bool:
	return _is_cooking


func get_progress() -> float:
	if _cooking_duration <= 0.0:
		return 0.0

	return clampf(
		_elapsed_time / _cooking_duration,
		0.0,
		1.0
	)


# Kept for existing upgrade/offline systems that use the legacy base time.
func get_configured_duration() -> float:
	return (
		BASE_COOKING_DURATION
		/ _production_speed_multiplier
	)


func get_current_cooking_duration() -> float:
	if not _is_cooking:
		return 0.0

	return _cooking_duration


func get_active_order() -> Dictionary:
	return _active_order.duplicate(true)


func get_active_product_id() -> String:
	return _active_product_id


func set_production_speed_multiplier(
	multiplier: float
) -> void:
	if not is_finite(multiplier):
		return

	_production_speed_multiplier = maxf(
		multiplier,
		0.01
	)


# --------------------------------------------------
# Cooking operations
# --------------------------------------------------

func try_start_cooking() -> bool:
	if _is_cooking or _is_completing:
		return false

	if customer_system == null:
		return false

	# CustomerSystem reserves the front customer and, when configured,
	# creates the product order for that customer.
	if not customer_system.try_begin_service():
		return false

	var order: Dictionary = customer_system.get_active_order()
	var resolved_duration: float = get_configured_duration()
	var resolved_product_id: String = ""

	if not order.is_empty():
		var duration_value: Variant = order.get(
			"cooking_duration",
			null
		)

		if typeof(duration_value) not in [TYPE_INT, TYPE_FLOAT]:
			customer_system.cancel_active_service()
			return false

		var base_duration: float = float(duration_value)
		if not is_finite(base_duration) or base_duration <= 0.0:
			customer_system.cancel_active_service()
			return false

		resolved_duration = (
			base_duration / _production_speed_multiplier
		)

		resolved_product_id = str(
			order.get("product_id", "")
		)

		if resolved_product_id.strip_edges().is_empty():
			customer_system.cancel_active_service()
			return false

	if (
		not is_finite(resolved_duration)
		or resolved_duration <= 0.0
	):
		customer_system.cancel_active_service()
		return false

	_active_order = order.duplicate(true)
	_active_product_id = resolved_product_id
	_cooking_duration = resolved_duration
	_elapsed_time = 0.0
	_is_cooking = true

	set_process(true)

	active_order_changed.emit(
		_active_order.duplicate(true)
	)
	progress_changed.emit(0.0)
	cooking_state_changed.emit(true)

	return true


func accelerate_cooking() -> void:
	if not _is_cooking or _is_completing:
		return

	_advance_cooking(TAP_TIME_REDUCTION)


# --------------------------------------------------
# Internal production operations
# --------------------------------------------------

func _advance_cooking(amount: float) -> void:
	if not _is_cooking or _is_completing:
		return

	if not is_finite(amount) or amount <= 0.0:
		return

	_elapsed_time = minf(
		_elapsed_time + amount,
		_cooking_duration
	)

	progress_changed.emit(get_progress())

	if _elapsed_time >= _cooking_duration:
		_complete_order()


func _complete_order() -> void:
	if not _is_cooking or _is_completing:
		return

	_is_completing = true
	set_process(false)

	var completed_order: Dictionary = (
		_active_order.duplicate(true)
	)

	var served: bool = customer_system.try_serve_customer()

	if not served:
		customer_system.cancel_active_service()
		push_warning(
			"Cooking completed but customer service failed."
		)

	_is_cooking = false
	_elapsed_time = 0.0
	_active_order.clear()
	_active_product_id = ""

	progress_changed.emit(0.0)
	active_order_changed.emit({})

	_is_completing = false
	cooking_state_changed.emit(false)

	if served and not completed_order.is_empty():
		completed_order["status"] = OrderStatus.COMPLETED
		order_completed.emit(completed_order)

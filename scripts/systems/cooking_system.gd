
class_name CookingSystem
extends Node

# Signals
signal progress_changed(progress: float)
signal cooking_state_changed(is_cooking: bool)

# Configuration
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


func _ready() -> void:
	set_process(false)

	if customer_system == null:
		push_error(
			"CustomerSystem is not assigned to CookingSystem."
		)


func _process(delta: float) -> void:
	_advance_cooking(delta)


# Public getters
func is_cooking() -> bool:
	return _is_cooking


func get_progress() -> float:
	return clampf(
		_elapsed_time / _cooking_duration,
		0.0,
		1.0
	)


func get_configured_duration() -> float:
	return (
		BASE_COOKING_DURATION
		/ _production_speed_multiplier
	)


func set_production_speed_multiplier(
	multiplier: float
) -> void:
	_production_speed_multiplier = maxf(
		multiplier,
		0.01
	)


# Cooking operations
func try_start_cooking() -> bool:
	if _is_cooking or _is_completing:
		return false

	if customer_system == null:
		return false

	# Reserve a customer before starting production.
	if not customer_system.try_begin_service():
		return false

	_cooking_duration = get_configured_duration()
	_elapsed_time = 0.0
	_is_cooking = true

	set_process(true)

	progress_changed.emit(0.0)
	cooking_state_changed.emit(true)

	return true


func accelerate_cooking() -> void:
	if not _is_cooking or _is_completing:
		return

	_advance_cooking(TAP_TIME_REDUCTION)


# Internal operations
func _advance_cooking(amount: float) -> void:
	if not _is_cooking or _is_completing:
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

	var served: bool = (
		customer_system.try_serve_customer()
	)

	if not served:
		push_warning(
			"Cooking completed without a customer."
		)

	_is_cooking = false
	_elapsed_time = 0.0

	progress_changed.emit(0.0)

	_is_completing = false

	cooking_state_changed.emit(false)

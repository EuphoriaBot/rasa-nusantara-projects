class_name ProductionStation
extends Node

const OrderStatus = preload("res://scripts/core/order_status.gd")

# Signals
signal availability_changed(station_id: String, is_unlocked: bool)
signal queue_changed(station_id: String, queued_orders: int)
signal active_order_changed(station_id: String, order: Dictionary)
signal progress_changed(station_id: String, progress: float)
signal cooking_state_changed(station_id: String, is_cooking: bool)
signal order_completed(station_id: String, order: Dictionary)
signal order_rejected(station_id: String, reason: String)

# Configuration
const TAP_TIME_REDUCTION: float = 0.5
const MAX_CURRENCY_AMOUNT: int = 9007199254740991
const DEFAULT_MAX_QUEUE_SIZE: int = 20

const REASON_NOT_INITIALIZED: String = "station_not_initialized"
const REASON_STATION_LOCKED: String = "station_locked"
const REASON_QUEUE_FULL: String = "station_queue_full"
const REASON_INVALID_ORDER: String = "invalid_order"
const REASON_WRONG_STATION: String = "wrong_production_station"
const REASON_DUPLICATE_ORDER: String = "duplicate_order"
const REASON_STATION_BUSY: String = "station_has_pending_orders"

@export_range(1, 100, 1) var max_queue_size: int = DEFAULT_MAX_QUEUE_SIZE

# Configuration snapshot
var _station_data: ProductionStationData
var _initialized: bool = false
var _is_unlocked: bool = false

# Queue and active production state
var _order_queue: Array[Dictionary] = []
var _pending_order_keys: Dictionary = {}
var _active_order: Dictionary = {}
var _active_order_key: String = ""
var _elapsed_time: float = 0.0
var _cooking_duration: float = 0.0
var _production_speed_multiplier: float = 1.0
var _employee_efficiency_multiplier: float = 1.0
var _is_cooking: bool = false
var _is_completing: bool = false


func _ready() -> void:
	set_process(false)


# --------------------------------------------------
# Initialization and station configuration
# --------------------------------------------------

func setup(data: ProductionStationData) -> bool:
	if _initialized:
		return false

	if data == null or not data.is_valid():
		return false

	_station_data = data.duplicate(true) as ProductionStationData
	if _station_data == null:
		return false

	_is_unlocked = _station_data.starts_unlocked
	_initialized = true
	return true


func is_initialized() -> bool:
	return _initialized


func get_station_id() -> String:
	if not _initialized:
		return ""

	return _station_data.station_id


func get_station_data() -> ProductionStationData:
	if not _initialized:
		return null

	return _station_data.duplicate(true) as ProductionStationData


func is_unlocked() -> bool:
	return _initialized and _is_unlocked


func set_unlocked(value: bool) -> bool:
	if not _initialized:
		return false

	if _is_unlocked == value:
		return true

	# A station cannot be locked while it still owns work in progress.
	if not value and has_pending_orders():
		order_rejected.emit(
			get_station_id(),
			REASON_STATION_BUSY
		)
		return false

	_is_unlocked = value
	availability_changed.emit(get_station_id(), _is_unlocked)
	return true


# --------------------------------------------------
# Public state queries
# --------------------------------------------------

func is_cooking() -> bool:
	return _is_cooking


func is_busy() -> bool:
	return _is_cooking


func has_pending_orders() -> bool:
	return _is_cooking or not _order_queue.is_empty()


func get_queue_size() -> int:
	return _order_queue.size()


func get_queued_orders() -> Array[Dictionary]:
	var result: Array[Dictionary] = []

	for order in _order_queue:
		result.append(order.duplicate(true))

	return result


func get_active_order() -> Dictionary:
	return _active_order.duplicate(true)


func get_active_product_id() -> String:
	if _active_order.is_empty():
		return ""

	return str(_active_order.get("product_id", ""))


func get_progress() -> float:
	if not _is_cooking or _cooking_duration <= 0.0:
		return 0.0

	return clampf(_elapsed_time / _cooking_duration, 0.0, 1.0)


func get_current_cooking_duration() -> float:
	if not _is_cooking:
		return 0.0

	return _cooking_duration


func get_configured_duration(base_duration: float) -> float:
	if not is_finite(base_duration) or base_duration <= 0.0:
		return 0.0

	return base_duration / (_production_speed_multiplier * _employee_efficiency_multiplier)


func set_production_speed_multiplier(multiplier: float) -> bool:
	if not is_finite(multiplier) or multiplier <= 0.0:
		return false

	_production_speed_multiplier = maxf(multiplier, 0.01)
	return true


func get_production_speed_multiplier() -> float:
	return _production_speed_multiplier


func set_employee_efficiency_multiplier(multiplier: float) -> bool:
	if not is_finite(multiplier) or multiplier < 1.0 or multiplier > 1.25:
		return false
	_employee_efficiency_multiplier = multiplier
	return true


func get_employee_efficiency_multiplier() -> float:
	return _employee_efficiency_multiplier


# --------------------------------------------------
# Queue operations
# --------------------------------------------------

func can_accept_order(order: Dictionary) -> bool:
	if not _initialized or not _is_unlocked:
		return false

	if order.is_empty():
		return false

	if not _is_valid_order(order):
		return false

	if str(order.get("production_station_id", "")) != get_station_id():
		return false

	if _order_queue.size() >= maxi(max_queue_size, 1):
		return false

	if str(order.get("production_station_id", "")) != get_station_id():
		return false

	return not _pending_order_keys.has(_get_order_key(order))


func queue_order(order: Dictionary) -> bool:
	if not _initialized:
		order_rejected.emit("", REASON_NOT_INITIALIZED)
		return false

	if not _is_unlocked:
		order_rejected.emit(get_station_id(), REASON_STATION_LOCKED)
		return false

	if order.is_empty() or not _is_valid_order(order):
		order_rejected.emit(get_station_id(), REASON_INVALID_ORDER)
		return false

	if str(order.get("production_station_id", "")) != get_station_id():
		order_rejected.emit(get_station_id(), REASON_WRONG_STATION)
		return false

	if _order_queue.size() >= maxi(max_queue_size, 1):
		order_rejected.emit(get_station_id(), REASON_QUEUE_FULL)
		return false

	var order_key: String = _get_order_key(order)
	if _pending_order_keys.has(order_key):
		order_rejected.emit(get_station_id(), REASON_DUPLICATE_ORDER)
		return false

	var queued_order: Dictionary = order.duplicate(true)
	queued_order["status"] = OrderStatus.QUEUED

	_order_queue.append(queued_order)
	_pending_order_keys[order_key] = true
	queue_changed.emit(get_station_id(), _order_queue.size())

	if not _is_cooking and not _is_completing:
		_start_next_order()

	return true


# --------------------------------------------------
# Player interaction and production processing
# --------------------------------------------------

func accelerate_cooking() -> void:
	if not _is_cooking or _is_completing:
		return

	_advance_cooking(TAP_TIME_REDUCTION)


func _process(delta: float) -> void:
	_advance_cooking(delta)


func _start_next_order() -> void:
	if not _initialized or not _is_unlocked:
		return

	if _is_cooking or _is_completing or _order_queue.is_empty():
		return

	var next_order: Dictionary = _order_queue.pop_front()
	var base_duration: float = float(
		next_order.get("cooking_duration", 0.0)
	)
	var resolved_duration: float = get_configured_duration(base_duration)

	if resolved_duration <= 0.0:
		var invalid_key: String = _get_order_key(next_order)
		_pending_order_keys.erase(invalid_key)
		queue_changed.emit(get_station_id(), _order_queue.size())
		order_rejected.emit(get_station_id(), REASON_INVALID_ORDER)
		_start_next_order()
		return

	_active_order = next_order.duplicate(true)
	_active_order["status"] = OrderStatus.PREPARING
	_active_order_key = _get_order_key(_active_order)
	_cooking_duration = resolved_duration
	_elapsed_time = 0.0
	_is_cooking = true

	set_process(true)
	queue_changed.emit(get_station_id(), _order_queue.size())
	active_order_changed.emit(
		get_station_id(),
		_active_order.duplicate(true)
	)
	progress_changed.emit(get_station_id(), 0.0)
	cooking_state_changed.emit(get_station_id(), true)


func _advance_cooking(amount: float) -> void:
	if not _is_cooking or _is_completing:
		return

	if not is_finite(amount) or amount <= 0.0:
		return

	_elapsed_time = minf(
		_elapsed_time + amount,
		_cooking_duration
	)

	progress_changed.emit(get_station_id(), get_progress())

	if _elapsed_time >= _cooking_duration:
		_complete_active_order()


func _complete_active_order() -> void:
	if not _is_cooking or _is_completing:
		return

	_is_completing = true
	set_process(false)

	var completed_order: Dictionary = _active_order.duplicate(true)
	var completed_key: String = _active_order_key
	completed_order["status"] = OrderStatus.COMPLETED

	_is_cooking = false
	_elapsed_time = 0.0
	_cooking_duration = 0.0
	_active_order.clear()
	_active_order_key = ""
	_pending_order_keys.erase(completed_key)

	progress_changed.emit(get_station_id(), 0.0)
	active_order_changed.emit(get_station_id(), {})
	cooking_state_changed.emit(get_station_id(), false)

	_is_completing = false
	order_completed.emit(
		get_station_id(),
		completed_order.duplicate(true)
	)

	# Process the next order only after listeners receive the completed order.
	_start_next_order()


# --------------------------------------------------
# Order validation
# --------------------------------------------------

func _is_valid_order(order: Dictionary) -> bool:
	var order_id: Variant = order.get("order_id")
	if typeof(order_id) != TYPE_INT or int(order_id) <= 0:
		return false

	var session_id: Variant = order.get("session_id")
	if typeof(session_id) != TYPE_STRING:
		return false
	if str(session_id).strip_edges().is_empty():
		return false

	var product_id: Variant = order.get("product_id")
	if typeof(product_id) != TYPE_STRING:
		return false
	if str(product_id).strip_edges().is_empty():
		return false

	var product_name: Variant = order.get("product_name")
	if typeof(product_name) != TYPE_STRING:
		return false
	if str(product_name).strip_edges().is_empty():
		return false

	var sale_price: Variant = order.get("sale_price")
	if typeof(sale_price) != TYPE_INT:
		return false
	if int(sale_price) <= 0 or int(sale_price) > MAX_CURRENCY_AMOUNT:
		return false

	var cooking_duration: Variant = order.get("cooking_duration")
	if typeof(cooking_duration) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	if not is_finite(float(cooking_duration)):
		return false
	if float(cooking_duration) <= 0.0:
		return false

	var station_id: Variant = order.get("production_station_id")
	if typeof(station_id) != TYPE_STRING:
		return false
	if str(station_id).strip_edges().is_empty():
		return false

	if str(order.get("status", "")) != OrderStatus.WAITING:
		return false

	return true


func _get_order_key(order: Dictionary) -> String:
	return "%s:%d" % [
		str(order.get("session_id", "")),
		int(order.get("order_id", 0))
	]

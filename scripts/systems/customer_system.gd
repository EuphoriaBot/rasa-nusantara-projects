class_name CustomerSystem
extends Node

# Signals
signal customer_count_changed(waiting: int, capacity: int)
signal service_ready
signal sale_completed(amount: int)
signal customer_order_registered(customer_id: int, order: Dictionary)
signal customer_order_status_changed(customer_id: int, order: Dictionary)
signal customer_order_removed(customer_id: int, session_id: String, order_id: int)
signal customer_order_accepted(customer_id: int, order: Dictionary)
signal customer_spawned(customer_id: int, behavior_id: String, patience_seconds: float)
signal customer_queue_joined(customer_id: int)
signal customer_abandoned(customer_id: int, behavior_id: String)

# Dependencies
const SalesSystem = preload(
	"res://scripts/systems/sales_system.gd"
)
const OrderStatus = preload(
	"res://scripts/core/order_status.gd"
)

# Configuration
const MAX_QUEUE_SIZE: int = 5
const MAX_CUSTOMER_CAPACITY: int = 105
const ARRIVAL_INTERVAL: float = 3.0
const STARTING_CUSTOMERS: int = 1

# Legacy runtime state
var _waiting_customers: int = STARTING_CUSTOMERS
var _customer_capacity: int = MAX_QUEUE_SIZE
var _customer_arrival_interval: float = ARRIVAL_INTERVAL
var _next_virtual_customer_id: int = 1

# Visual queue dependency
var _visual_queue: CustomerQueueController

# Product-order dependency
var _order_system: CustomerOrderSystem

# Orders are stored independently by customer ID. A second lookup prevents
# the same (session_id, order_id) identity from being assigned twice.
var _orders_by_customer_id: Dictionary = {}
var _customer_id_by_order_key: Dictionary = {}

# Compatibility pointer for the existing single-customer CookingSystem.
# Multi-order tracking is available without changing the current service flow.
var _active_customer_id: int = -1
var _completing_customer_ids: Dictionary = {}

# Node references
@onready var _arrival_timer: Timer = $ArrivalTimer


func _ready() -> void:
	_arrival_timer.timeout.connect(
		_on_arrival_timer_timeout
	)
	_arrival_timer.start(_customer_arrival_interval)


# --------------------------------------------------
# Product order configuration
# --------------------------------------------------

func setup_order_system(
	order_system: CustomerOrderSystem
) -> bool:

	if _order_system != null:
		return false

	if order_system == null:
		return false

	if not order_system.is_initialized():
		return false

	_order_system = order_system

	if not _order_system.order_availability_changed.is_connected(
		_on_order_availability_changed
	):
		_order_system.order_availability_changed.connect(
			_on_order_availability_changed
		)

	return true


func has_product_order_system() -> bool:
	return is_instance_valid(_order_system)


func can_generate_order(allowed_station_ids: Array[String] = []) -> bool:
	if not is_instance_valid(_order_system):
		return false
	return _order_system.can_generate_order(allowed_station_ids)


# Legacy-compatible getter used by CookingSystem. The returned Dictionary is
# always a deep copy so callers cannot mutate CustomerSystem's tracked data.
func get_active_order() -> Dictionary:
	return get_order_for_customer(_active_customer_id)


func has_active_order() -> bool:
	return (
		_active_customer_id > 0
		and _orders_by_customer_id.has(_active_customer_id)
	)


func get_active_order_customer_id() -> int:
	if not has_active_order():
		return -1

	return _active_customer_id


# --------------------------------------------------
# Multi-order tracking API
# --------------------------------------------------

func register_customer_order(order: Dictionary) -> bool:
	if not _is_valid_initial_order_snapshot(order):
		return false

	var customer_id: int = int(order["customer_id"])
	var order_key: String = _make_order_key(order)

	if _orders_by_customer_id.has(customer_id):
		return false

	if _customer_id_by_order_key.has(order_key):
		return false

	var snapshot: Dictionary = order.duplicate(true)
	_orders_by_customer_id[customer_id] = snapshot
	_customer_id_by_order_key[order_key] = customer_id

	customer_order_registered.emit(
		customer_id,
		snapshot.duplicate(true)
	)

	return true


func update_customer_order_status(
	customer_id: int,
	next_status: String
) -> bool:

	if customer_id <= 0:
		return false

	if not _orders_by_customer_id.has(customer_id):
		return false

	var current_order: Dictionary = (
		_orders_by_customer_id[customer_id]
	)

	var current_status: String = str(
		current_order.get("status", "")
	)

	if not _is_valid_status_transition(
		current_status,
		next_status
	):
		return false

	var updated_order: Dictionary = current_order.duplicate(true)
	updated_order["status"] = next_status
	_orders_by_customer_id[customer_id] = updated_order

	customer_order_status_changed.emit(
		customer_id,
		updated_order.duplicate(true)
	)

	return true


func get_order_for_customer(customer_id: int) -> Dictionary:
	if customer_id <= 0:
		return {}

	if not _orders_by_customer_id.has(customer_id):
		return {}

	return _orders_by_customer_id[customer_id].duplicate(true)


func has_order_for_customer(customer_id: int) -> bool:
	return (
		customer_id > 0
		and _orders_by_customer_id.has(customer_id)
	)


func get_order_by_identity(
	session_id: String,
	order_id: int
) -> Dictionary:

	if session_id.strip_edges().is_empty() or order_id <= 0:
		return {}

	var order_key: String = "%s:%d" % [session_id, order_id]
	if not _customer_id_by_order_key.has(order_key):
		return {}

	var customer_id: int = int(
		_customer_id_by_order_key[order_key]
	)

	return get_order_for_customer(customer_id)


func get_tracked_order_count() -> int:
	return _orders_by_customer_id.size()


func get_tracked_orders() -> Array[Dictionary]:
	var result: Array[Dictionary] = []

	for customer_id in _orders_by_customer_id:
		var order: Dictionary = _orders_by_customer_id[customer_id]
		result.append(order.duplicate(true))

	return result


func _is_valid_initial_order_snapshot(
	order: Dictionary
) -> bool:

	if order.is_empty():
		return false

	var session_id: Variant = order.get("session_id")
	if typeof(session_id) != TYPE_STRING:
		return false
	if str(session_id).strip_edges().is_empty():
		return false

	var order_id: Variant = order.get("order_id")
	if typeof(order_id) != TYPE_INT or int(order_id) <= 0:
		return false

	var customer_id: Variant = order.get("customer_id")
	if typeof(customer_id) != TYPE_INT or int(customer_id) <= 0:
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
	if int(sale_price) <= 0 or int(sale_price) > SalesSystem.MAX_CURRENCY_AMOUNT:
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

	return str(order.get("status", "")) == OrderStatus.WAITING


func _is_valid_status_transition(
	current_status: String,
	next_status: String
) -> bool:

	match current_status:
		OrderStatus.WAITING:
			return next_status == OrderStatus.QUEUED
		OrderStatus.QUEUED:
			return next_status == OrderStatus.PREPARING
		OrderStatus.PREPARING:
			return next_status == OrderStatus.COMPLETED
		_:
			return false


func _make_order_key(order: Dictionary) -> String:
	return "%s:%d" % [
		str(order.get("session_id", "")),
		int(order.get("order_id", 0))
	]


func _remove_customer_order(customer_id: int) -> bool:
	if customer_id <= 0:
		return false

	if not _orders_by_customer_id.has(customer_id):
		return false

	var removed_order: Dictionary = (
		_orders_by_customer_id[customer_id]
	)

	var order_key: String = _make_order_key(removed_order)
	_orders_by_customer_id.erase(customer_id)
	_customer_id_by_order_key.erase(order_key)

	if _active_customer_id == customer_id:
		_active_customer_id = -1

	customer_order_removed.emit(
		customer_id,
		str(removed_order.get("session_id", "")),
		int(removed_order.get("order_id", 0))
	)

	return true


# --------------------------------------------------
# Visual queue configuration
# --------------------------------------------------

func setup_visual_queue(
	queue_controller: CustomerQueueController,
	customer_path: Node2D
) -> bool:

	if is_visual_mode():
		return false

	if not is_instance_valid(queue_controller):
		return false

	if not is_instance_valid(customer_path):
		return false

	if not queue_controller.is_node_ready():
		return false

	if not queue_controller.is_empty():
		return false

	if queue_controller.is_busy():
		return false

	if _waiting_customers != STARTING_CUSTOMERS:
		return false

	if not queue_controller.setup(customer_path):
		return false
	if not queue_controller.set_customer_capacity(_customer_capacity):
		return false

	_visual_queue = queue_controller

	if not _visual_queue.customer_spawned.is_connected(_on_visual_customer_spawned):
		_visual_queue.customer_spawned.connect(_on_visual_customer_spawned)
	if not _visual_queue.customer_joined_queue.is_connected(_on_visual_customer_joined_queue):
		_visual_queue.customer_joined_queue.connect(_on_visual_customer_joined_queue)
	if not _visual_queue.customer_abandoned.is_connected(_on_visual_customer_abandoned):
		_visual_queue.customer_abandoned.connect(_on_visual_customer_abandoned)

	_visual_queue.queue_changed.connect(
		_on_visual_queue_changed
	)

	# Spawn the initial customer.
	if not try_add_customer():
		_visual_queue.queue_changed.disconnect(
			_on_visual_queue_changed
		)
		if _visual_queue.customer_spawned.is_connected(_on_visual_customer_spawned):
			_visual_queue.customer_spawned.disconnect(_on_visual_customer_spawned)
		if _visual_queue.customer_joined_queue.is_connected(_on_visual_customer_joined_queue):
			_visual_queue.customer_joined_queue.disconnect(_on_visual_customer_joined_queue)
		if _visual_queue.customer_abandoned.is_connected(_on_visual_customer_abandoned):
			_visual_queue.customer_abandoned.disconnect(_on_visual_customer_abandoned)
		_visual_queue = null
		return false

	return true


func is_visual_mode() -> bool:
	return is_instance_valid(_visual_queue)


func can_set_customer_capacity(capacity: int) -> bool:
	if capacity < 1 or capacity > MAX_CUSTOMER_CAPACITY:
		return false
	if is_visual_mode():
		return _visual_queue.can_set_customer_capacity(capacity)
	return _waiting_customers <= capacity


func set_customer_capacity(capacity: int) -> bool:
	if not can_set_customer_capacity(capacity):
		return false
	if is_visual_mode():
		if not _visual_queue.set_customer_capacity(capacity):
			return false
		_customer_capacity = capacity
		return true
	_customer_capacity = capacity
	_notify_queue_changed()
	return true


func set_customer_arrival_interval(interval_seconds: float) -> bool:
	if not is_finite(interval_seconds):
		return false
	if interval_seconds < 1.0 or interval_seconds > 15.0:
		return false
	if is_equal_approx(_customer_arrival_interval, interval_seconds):
		return true
	_customer_arrival_interval = interval_seconds
	if is_node_ready() and is_instance_valid(_arrival_timer):
		_arrival_timer.start(_customer_arrival_interval)
	return true


func get_customer_arrival_interval() -> float:
	return _customer_arrival_interval


# --------------------------------------------------
# Public customer queries
# --------------------------------------------------

func get_waiting_customers() -> int:
	if is_visual_mode():
		return _visual_queue.get_customer_count()

	return _waiting_customers


func get_capacity() -> int:
	if is_visual_mode():
		return _visual_queue.get_capacity()

	return _customer_capacity


func get_customers_waiting_for_food() -> int:
	if not is_visual_mode():
		return 0

	return _visual_queue.get_waiting_area_count()


func has_customers() -> bool:
	return get_waiting_customers() > 0


func can_start_service() -> bool:
	if is_visual_mode():
		return _visual_queue.can_start_service()

	return has_customers()


# --------------------------------------------------
# Customer arrival
# --------------------------------------------------

func try_add_customer() -> bool:
	if is_visual_mode():
		if _visual_queue.is_full():
			return false

		if _visual_queue.is_busy():
			return false

		var previous_count: int = get_waiting_customers()
		_add_visual_customer()
		return get_waiting_customers() > previous_count

	if _waiting_customers >= _customer_capacity:
		return false

	_waiting_customers += 1
	_notify_queue_changed()
	return true


# --------------------------------------------------
# Customer service and order assignment
# --------------------------------------------------

func _apply_generated_order_icon(customer_id: int, order: Dictionary) -> void:
	if not is_visual_mode() or not is_instance_valid(_visual_queue):
		return

	var icon: Texture2D = order.get("product_icon") as Texture2D
	if icon == null:
		return

	_visual_queue.set_customer_order_icon(customer_id, icon)


func try_begin_service() -> bool:
	if has_active_order():
		return false

	var customer_id: int = -1
	var service_started: bool = false

	if is_visual_mode():
		service_started = _visual_queue.begin_service()
		if not service_started:
			return false

		var front_customer: CustomerNPC = (
			_visual_queue.get_front_customer()
		)

		if not is_instance_valid(front_customer):
			_visual_queue.cancel_service()
			return false

		customer_id = front_customer.get_customer_id()
	else:
		service_started = has_customers()
		if not service_started:
			return false

	# Preserve the old fixed-product behavior until a product-order system
	# is explicitly configured by the gameplay integration.
	if _order_system == null:
		return true

	# Non-visual tests and legacy scenes do not have CustomerNPC instances.
	# Give those customers stable positive IDs as well.
	if customer_id <= 0:
		customer_id = _next_virtual_customer_id

	var unrestricted_station_ids: Array[String] = []
	var generated_order: Dictionary = _order_system.generate_order(
		customer_id,
		unrestricted_station_ids,
		_get_customer_order_preferences(customer_id)
	)

	if generated_order.is_empty():
		if is_visual_mode():
			_visual_queue.cancel_service()
		return false

	if not register_customer_order(generated_order):
		if is_visual_mode():
			_visual_queue.cancel_service()
		return false

	_apply_generated_order_icon(customer_id, generated_order)

	# The legacy CookingSystem starts production immediately, so advance the
	# tracked snapshot through QUEUED to PREPARING. The station manager will
	# use the same transition API when it is integrated in a later step.
	var queued: bool = update_customer_order_status(
		customer_id,
		OrderStatus.QUEUED
	)

	var preparing: bool = queued and update_customer_order_status(
		customer_id,
		OrderStatus.PREPARING
	)

	if not preparing:
		_remove_customer_order(customer_id)
		if is_visual_mode():
			_visual_queue.cancel_service()
		return false

	if not is_visual_mode():
		_next_virtual_customer_id += 1

	_active_customer_id = customer_id
	return true


# Accept the next customer order without tying the customer to the
# single legacy CookingSystem. The customer leaves the order line and waits
# in the waiting area while the order remains tracked by customer ID.
# The returned snapshot stays in WAITING state for the coordinator to
# validate and route into the matching ProductionStation.
func try_accept_next_customer_order(
	allowed_station_ids: Array[String] = []
) -> Dictionary:
	if _order_system == null or not is_visual_mode():
		return {}

	# Do not mix the new station-driven intake path with the legacy
	# single-order CookingSystem compatibility path.
	if has_active_order():
		return {}

	if not _visual_queue.can_start_service():
		return {}

	if not _visual_queue.begin_service():
		return {}

	var customer: CustomerNPC = _visual_queue.get_front_customer()
	if not is_instance_valid(customer):
		_visual_queue.cancel_service()
		return {}

	var customer_id: int = customer.get_customer_id()
	if customer_id <= 0 or has_order_for_customer(customer_id):
		_visual_queue.cancel_service()
		return {}

	var generated_order: Dictionary = _order_system.generate_order(
		customer_id,
		allowed_station_ids,
		customer.get_order_preferences()
	)
	if generated_order.is_empty():
		_visual_queue.cancel_service()
		return {}

	if not register_customer_order(generated_order):
		_visual_queue.cancel_service()
		return {}

	_apply_generated_order_icon(customer_id, generated_order)

	var accepted: bool = await _visual_queue.move_front_customer_to_waiting_area()
	if not accepted:
		_remove_customer_order(customer_id)
		if _visual_queue.is_busy():
			_visual_queue.cancel_service()
		return {}

	var order_snapshot: Dictionary = get_order_for_customer(customer_id)
	customer_order_accepted.emit(
		customer_id,
		order_snapshot.duplicate(true)
	)
	_notify_queue_changed()
	_notify_service_ready()

	return order_snapshot


# Finalizes a station-driven order for its own customer. The incoming
# completion snapshot must match the immutable order stored at intake.
func complete_waiting_customer_order(
	completed_order: Dictionary
) -> bool:
	if not is_visual_mode() or completed_order.is_empty():
		return false

	var customer_id_value: Variant = completed_order.get("customer_id")
	if typeof(customer_id_value) != TYPE_INT:
		return false

	var customer_id: int = int(customer_id_value)
	if customer_id <= 0 or _completing_customer_ids.has(customer_id):
		return false

	var tracked_order: Dictionary = get_order_for_customer(customer_id)
	if tracked_order.is_empty():
		return false

	if str(tracked_order.get("status", "")) != OrderStatus.PREPARING:
		return false

	if not _matches_completed_order_snapshot(
		tracked_order,
		completed_order
	):
		return false

	var validated_completion: Dictionary = tracked_order.duplicate(true)
	validated_completion["status"] = OrderStatus.COMPLETED
	if not SalesSystem.can_sell_product_order(validated_completion):
		return false

	if not _visual_queue.can_complete_waiting_customer(customer_id):
		return false

	_completing_customer_ids[customer_id] = true
	var customer_departed: bool = await _visual_queue.complete_waiting_customer(
		customer_id
	)

	if not customer_departed:
		_completing_customer_ids.erase(customer_id)
		return false

	if not update_customer_order_status(
		customer_id,
		OrderStatus.COMPLETED
	):
		_completing_customer_ids.erase(customer_id)
		push_error("Customer order could not enter COMPLETED after departure.")
		return false

	var final_order: Dictionary = get_order_for_customer(customer_id)
	var earned: int = SalesSystem.sell_product_order(final_order)
	if earned <= 0:
		_completing_customer_ids.erase(customer_id)
		push_error("Completed customer order could not be committed to SalesSystem.")
		return false

	_remove_customer_order(customer_id)
	_completing_customer_ids.erase(customer_id)
	sale_completed.emit(earned)
	_notify_queue_changed()
	_notify_service_ready()
	return true


func _matches_completed_order_snapshot(
	tracked_order: Dictionary,
	completed_order: Dictionary
) -> bool:
	if str(completed_order.get("status", "")) != OrderStatus.COMPLETED:
		return false

	var identity_fields: Array[String] = [
		"session_id",
		"order_id",
		"customer_id",
		"product_id",
		"product_name",
		"sale_price",
		"ingredient_cost",
		"ingredient_cost_ratio",
		"cooking_duration",
		"production_station_id"
	]

	for field_name in identity_fields:
		if not completed_order.has(field_name):
			return false
		if completed_order[field_name] != tracked_order.get(field_name):
			return false

	return true


func cancel_active_service() -> bool:
	if is_visual_mode():
		if _visual_queue.is_busy():
			var front_customer: CustomerNPC = (
				_visual_queue.get_front_customer()
			)

			if is_instance_valid(front_customer):
				if front_customer.get_state() == CustomerNPC.State.ORDERING:
					if not _visual_queue.cancel_service():
						return false

	if _active_customer_id > 0:
		_remove_customer_order(_active_customer_id)
	else:
		_active_customer_id = -1

	return true


func try_serve_customer() -> bool:
	# Product-based service can only be completed from PREPARING. A completed
	# copy is validated before the customer is removed from the visual queue.
	if _order_system != null:
		if not has_active_order():
			return false

		var active_order: Dictionary = get_active_order()
		if str(active_order.get("status", "")) != OrderStatus.PREPARING:
			return false

		var completed_order: Dictionary = active_order.duplicate(true)
		completed_order["status"] = OrderStatus.COMPLETED

		if not SalesSystem.can_sell_product_order(completed_order):
			return false

	if is_visual_mode():
		var customer: CustomerNPC = (
			_visual_queue.get_front_customer()
		)

		if not is_instance_valid(customer):
			return false

		if not _visual_queue.is_busy():
			return false

		if customer.get_state() != CustomerNPC.State.ORDERING:
			return false

		var previous_count: int = get_waiting_customers()
		_complete_visual_service()

		if get_waiting_customers() != previous_count - 1:
			return false

		if _order_system != null:
			if not update_customer_order_status(
				_active_customer_id,
				OrderStatus.COMPLETED
			):
				return false

		return _record_sale()

	# Legacy non-visual queue mode.
	if not has_customers():
		return false

	_waiting_customers -= 1

	if _order_system != null:
		if not update_customer_order_status(
			_active_customer_id,
			OrderStatus.COMPLETED
		):
			_waiting_customers += 1
			return false

	if not _record_sale():
		_waiting_customers += 1
		return false

	_notify_queue_changed()
	return true


# --------------------------------------------------
# Asynchronous visual operations
# --------------------------------------------------

func _add_visual_customer() -> void:
	var added: bool = await _visual_queue.add_customer()
	if not added:
		return

func _complete_visual_service() -> void:
	var completed: bool = (
		await _visual_queue.complete_service()
	)

	if not completed:
		push_error("Visual customer service failed.")


# --------------------------------------------------
# Signal handlers
# --------------------------------------------------

func _get_customer_order_preferences(customer_id: int) -> Dictionary:
	if not is_visual_mode() or customer_id <= 0:
		return {}

	var front_customer: CustomerNPC = _visual_queue.get_front_customer()
	if is_instance_valid(front_customer) and front_customer.get_customer_id() == customer_id:
		return front_customer.get_order_preferences()

	var waiting_customer: CustomerNPC = _visual_queue.get_waiting_customer(customer_id)
	if is_instance_valid(waiting_customer):
		return waiting_customer.get_order_preferences()
	return {}


func _on_visual_customer_spawned(
	customer_id: int,
	behavior_id: String,
	patience_seconds: float
) -> void:
	customer_spawned.emit(customer_id, behavior_id, patience_seconds)


func _on_visual_customer_joined_queue(customer_id: int) -> void:
	if customer_id <= 0:
		return
	customer_queue_joined.emit(customer_id)


func _on_visual_customer_abandoned(
	customer_id: int,
	behavior_id: String
) -> void:
	customer_abandoned.emit(customer_id, behavior_id)


func _on_arrival_timer_timeout() -> void:
	try_add_customer()


func _on_visual_queue_changed(
	_customer_count: int
) -> void:
	_notify_queue_changed()
	_notify_service_ready()


func _on_order_availability_changed() -> void:
	_notify_service_ready()


# --------------------------------------------------
# Notifications and sales
# --------------------------------------------------

func _notify_queue_changed() -> void:
	customer_count_changed.emit(
		get_waiting_customers(),
		get_capacity()
	)


func _notify_service_ready() -> void:
	if can_start_service():
		service_ready.emit()


func _record_sale() -> bool:
	var earned: int = 0

	if _order_system != null:
		var completed_order: Dictionary = get_active_order()
		if str(completed_order.get("status", "")) != OrderStatus.COMPLETED:
			return false

		earned = SalesSystem.sell_product_order(completed_order)
		if earned <= 0:
			return false

		_remove_customer_order(_active_customer_id)
	else:
		var previous_earnings: int = (
			GameState.get_total_earnings()
		)

		SalesSystem.sell_iced_tea()

		earned = (
			GameState.get_total_earnings()
			- previous_earnings
		)

		if earned <= 0:
			return false

	if earned > 0:
		sale_completed.emit(earned)
		return true

	return false

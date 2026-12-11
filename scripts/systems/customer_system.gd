class_name CustomerSystem
extends Node

# Signals
signal customer_count_changed(waiting: int, capacity: int)
signal service_ready
signal sale_completed(amount: int)

# Dependencies
const SalesSystem = preload(
	"res://scripts/systems/sales_system.gd"
)
const OrderStatus = preload(
	"res://scripts/core/order_status.gd"
)

# Configuration
const MAX_QUEUE_SIZE: int = 5
const ARRIVAL_INTERVAL: float = 3.0
const STARTING_CUSTOMERS: int = 1

# Legacy runtime state
var _waiting_customers: int = STARTING_CUSTOMERS

# Visual queue dependency
var _visual_queue: CustomerQueueController

# Product-order dependency and active service snapshot
var _order_system: CustomerOrderSystem
var _active_order: Dictionary = {}

# Node references
@onready var _arrival_timer: Timer = $ArrivalTimer


func _ready() -> void:
	_arrival_timer.timeout.connect(
		_on_arrival_timer_timeout
	)
	_arrival_timer.start(ARRIVAL_INTERVAL)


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
	_active_order.clear()

	if not _order_system.order_availability_changed.is_connected(
		_on_order_availability_changed
	):
		_order_system.order_availability_changed.connect(
			_on_order_availability_changed
		)

	return true


func has_product_order_system() -> bool:
	return is_instance_valid(_order_system)


func get_active_order() -> Dictionary:
	return _active_order.duplicate(true)


func has_active_order() -> bool:
	return not _active_order.is_empty()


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

	_visual_queue = queue_controller
	_visual_queue.setup(customer_path)

	_visual_queue.queue_changed.connect(
		_on_visual_queue_changed
	)

	# Spawn the initial customer.
	if not try_add_customer():
		_visual_queue.queue_changed.disconnect(
			_on_visual_queue_changed
		)
		_visual_queue = null
		return false

	return true


func is_visual_mode() -> bool:
	return is_instance_valid(_visual_queue)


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

	return MAX_QUEUE_SIZE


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

	if _waiting_customers >= MAX_QUEUE_SIZE:
		return false

	_waiting_customers += 1
	_notify_queue_changed()
	return true


# --------------------------------------------------
# Customer service and order assignment
# --------------------------------------------------

func try_begin_service() -> bool:
	if not _active_order.is_empty():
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

	var generated_order: Dictionary = (
		_order_system.generate_order(customer_id)
	)

	if generated_order.is_empty():
		if is_visual_mode():
			_visual_queue.cancel_service()
		return false

	generated_order["status"] = OrderStatus.PREPARING
	_active_order = generated_order.duplicate(true)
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

	_active_order.clear()
	return true


func try_serve_customer() -> bool:
	# A product-based service must have a valid, unpaid order before the
	# customer is allowed to leave the queue.
	var order_ready_for_sale: Dictionary = {}

	if _order_system != null:
		if _active_order.is_empty():
			return false

		# The order remains PREPARING while CookingSystem works. Prepare a
		# completed snapshot for validation, but do not mutate the active
		# order until the customer queue has accepted the service completion.
		if str(_active_order.get("status", "")) != OrderStatus.PREPARING:
			return false

		order_ready_for_sale = _active_order.duplicate(true)
		order_ready_for_sale["status"] = OrderStatus.COMPLETED

		if not SalesSystem.can_sell_product_order(order_ready_for_sale):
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
			_active_order = order_ready_for_sale

		return _record_sale()

	# Legacy non-visual queue mode.
	if not has_customers():
		return false

	_waiting_customers -= 1

	if _order_system != null:
		_active_order = order_ready_for_sale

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
	if added:
		_notify_service_ready()


func _complete_visual_service() -> void:
	var completed: bool = (
		await _visual_queue.complete_service()
	)

	if completed:
		_notify_service_ready()
	else:
		push_error("Visual customer service failed.")


# --------------------------------------------------
# Signal handlers
# --------------------------------------------------

func _on_arrival_timer_timeout() -> void:
	try_add_customer()


func _on_visual_queue_changed(
	_customer_count: int
) -> void:
	_notify_queue_changed()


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
		earned = SalesSystem.sell_product_order(_active_order)
		if earned <= 0:
			return false

		_active_order.clear()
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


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

# Configuration
const MAX_QUEUE_SIZE: int = 5
const ARRIVAL_INTERVAL: float = 3.0
const STARTING_CUSTOMERS: int = 1

# Legacy runtime state
var _waiting_customers: int = STARTING_CUSTOMERS

# Visual queue dependency
var _visual_queue: CustomerQueueController

# Node references
@onready var _arrival_timer: Timer = $ArrivalTimer


func _ready() -> void:
	_arrival_timer.timeout.connect(
		_on_arrival_timer_timeout
	)

	_arrival_timer.start(ARRIVAL_INTERVAL)


# Visual queue configuration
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


# Public queries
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


# Customer arrival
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


# Customer service
func try_begin_service() -> bool:
	if is_visual_mode():
		return _visual_queue.begin_service()

	return has_customers()


func try_serve_customer() -> bool:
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

		# Only CustomerSystem handles the sale.
		_record_sale()

		return true

	# Legacy customer transaction.
	if not has_customers():
		return false

	_waiting_customers -= 1

	_record_sale()

	_notify_queue_changed()

	return true


# Asynchronous visual operations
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


# Signal handlers
func _on_arrival_timer_timeout() -> void:
	try_add_customer()


func _on_visual_queue_changed(
	_customer_count: int
) -> void:
	_notify_queue_changed()


# Notifications
func _notify_queue_changed() -> void:
	customer_count_changed.emit(
		get_waiting_customers(),
		get_capacity()
	)


func _notify_service_ready() -> void:
	if can_start_service():
		service_ready.emit()


func _record_sale() -> void:
	var previous_earnings: int = (
		GameState.get_total_earnings()
	)

	SalesSystem.sell_iced_tea()

	var earned: int = (
		GameState.get_total_earnings()
		- previous_earnings
	)

	if earned > 0:
		sale_completed.emit(earned)

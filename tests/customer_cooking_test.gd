
extends Node2D

const EXPECTED_SALE_PRICE: int = 5000

@onready var _queue: CustomerQueueController = (
	$CustomerQueueController
)

@onready var _customer_path: Node2D = $CustomerPath

@onready var _customer_system: CustomerSystem = (
	$CustomerSystem
)

@onready var _cooking_system: CookingSystem = (
	$CookingSystem
)

var _ready_notifications: int = 0

var _sale_amounts: Array[int] = []

func _ready() -> void:
	# Disable automatic arrivals during testing.
	var arrival_timer: Timer = (
		_customer_system.get_node("ArrivalTimer")
		as Timer
	)

	arrival_timer.stop()

	# Faster NPC movement for testing only.
	_queue.customer_move_speed = 900.0

	var initial_money: int = GameState.get_money()

	_customer_system.service_ready.connect(
		_on_service_ready
	)

	_customer_system.sale_completed.connect(
		_on_sale_completed
	)

	# Enable visual customer mode.
	var configured: bool = (
		_customer_system.setup_visual_queue(
			_queue,
			_customer_path
		)
	)

	assert(configured)
	assert(_customer_system.is_visual_mode())
	assert(_customer_system.get_waiting_customers() == 1)

	print("[PASS] Visual customer mode initialized")

	# Reject cooking while customer is walking.
	var early_cooking: bool = (
		_cooking_system.try_start_cooking()
	)

	assert(not early_cooking)
	assert(not _cooking_system.is_cooking())

	print("[PASS] Cooking blocked during customer arrival")

	# Wait until the customer reaches the counter.
	var arrival_finished: bool = (
		await _wait_for_queue_idle()
	)

	assert(arrival_finished)
	assert(_customer_system.can_start_service())
	assert(_ready_notifications == 1)

	print("[PASS] Customer ready at service counter")

	# Reject sales without an active order.
	var invalid_sale: bool = (
		_customer_system.try_serve_customer()
	)

	assert(not invalid_sale)
	assert(GameState.get_money() == initial_money)

	print("[PASS] Invalid transaction prevention")

	# Add second customer.
	var second_added: bool = (
		_customer_system.try_add_customer()
	)

	assert(second_added)

	var second_arrived: bool = (
		await _wait_for_queue_idle()
	)

	assert(second_arrived)
	assert(_customer_system.get_waiting_customers() == 2)

	print("[PASS] Customer count synchronization")

	# Start first order.
	var first_customer: CustomerNPC = (
		_queue.get_front_customer()
	)

	var cooking_started: bool = (
		_cooking_system.try_start_cooking()
	)

	assert(cooking_started)
	assert(_cooking_system.is_cooking())

	assert(
		first_customer.get_state()
		== CustomerNPC.State.ORDERING
	)

	print("[PASS] Cooking and ordering synchronization")

	# Reject duplicate production.
	var duplicate_started: bool = (
		_cooking_system.try_start_cooking()
	)

	assert(not duplicate_started)

	print("[PASS] Duplicate cooking prevention")

	# Validate tap acceleration.
	_cooking_system.accelerate_cooking()

	assert(_cooking_system.get_progress() > 0.0)

	print("[PASS] Tap acceleration")

	# Finish the first order.
	for i in range(6):
		_cooking_system.accelerate_cooking()

	assert(not _cooking_system.is_cooking())

	assert(
		GameState.get_money()
		== initial_money + EXPECTED_SALE_PRICE
	)

	assert(_customer_system.get_waiting_customers() == 1)

	print("[PASS] Single transaction completed")

	assert(_sale_amounts.size() == 1)
	assert(_sale_amounts[0] == EXPECTED_SALE_PRICE)

	print("[PASS] First sale notification")

	# Validate customer departure.
	assert(is_instance_valid(first_customer))

	assert(
		first_customer.get_state()
		== CustomerNPC.State.LEAVING
	)

	assert(first_customer.is_walking())
	assert(_queue.is_busy())

	assert(not _customer_system.can_start_service())

	print("[PASS] Customer departure state")

	var departure_position: Vector2 = (
		first_customer.global_position
	)

	await get_tree().create_timer(0.15).timeout

	assert(is_instance_valid(first_customer))

	assert(
		first_customer.global_position.distance_to(
			departure_position
		) > 0.0
	)

	assert(
		GameState.get_money()
		== initial_money + EXPECTED_SALE_PRICE
	)

	print("[PASS] Customer exit movement")

	# Prevent extra payment.
	_cooking_system.accelerate_cooking()

	var duplicate_sale: bool = (
		_customer_system.try_serve_customer()
	)

	assert(not duplicate_sale)

	assert(
		GameState.get_money()
		== initial_money + EXPECTED_SALE_PRICE
	)

	print("[PASS] Duplicate payment prevention")

	assert(_sale_amounts.size() == 1)

	print("[PASS] Duplicate sale notification prevention")

	# Wait until the next customer advances.
	var queue_advanced: bool = (
		await _wait_for_queue_idle()
	)

	assert(queue_advanced)
	assert(_customer_system.can_start_service())
	assert(_ready_notifications == 3)

	assert(
		_queue.get_front_customer().get_customer_id() == 2
	)

	print("[PASS] Queue advancement and service notification")

	assert(
		not is_instance_valid(first_customer)
		or first_customer.is_queued_for_deletion()
	)

	print("[PASS] Customer despawn after departure")

	# Validate production speed multiplier.
	_cooking_system.set_production_speed_multiplier(2.0)

	assert(
		is_equal_approx(
			_cooking_system.get_configured_duration(),
			1.5
		)
	)

	print("[PASS] Production speed multiplier")

	# Start the next order.
	var second_order_started: bool = (
		_cooking_system.try_start_cooking()
	)

	assert(second_order_started)

	# Let the order finish without manual taps.
	var second_order_finished: bool = (
		await _wait_for_cooking_idle()
	)

	assert(second_order_finished)

	assert(
		GameState.get_money()
		== initial_money + EXPECTED_SALE_PRICE * 2
	)

	print("[PASS] Automatic cooking progress")

	assert(_sale_amounts.size() == 2)
	assert(_sale_amounts[1] == EXPECTED_SALE_PRICE)

	print("[PASS] Second sale notification")

	# Wait for the final customer to leave.
	var final_departure_finished: bool = (
		await _wait_for_queue_idle()
	)

	assert(final_departure_finished)

	await get_tree().process_frame

	assert(_queue.get_child_count() == 0)
	assert(not _queue.is_busy())

	print("[PASS] Final customer departure cleanup")

	# Validate empty queue.
	assert(_customer_system.get_waiting_customers() == 0)
	assert(_queue.is_empty())

	var empty_cooking: bool = (
		_cooking_system.try_start_cooking()
	)

	assert(not empty_cooking)

	print("[PASS] Empty queue cooking prevention")

	print(
		"[SUCCESS] All CustomerCooking integration tests passed!"
	)


func _on_service_ready() -> void:
	_ready_notifications += 1


func _wait_for_queue_idle() -> bool:
	var deadline: int = Time.get_ticks_msec() + 10000

	while _queue.is_busy():
		if Time.get_ticks_msec() >= deadline:
			return false

		await get_tree().process_frame

	return true


func _wait_for_cooking_idle() -> bool:
	var deadline: int = Time.get_ticks_msec() + 10000

	while _cooking_system.is_cooking():
		if Time.get_ticks_msec() >= deadline:
			return false

		await get_tree().process_frame

	return true

func _on_sale_completed(amount: int) -> void:
	_sale_amounts.append(amount)

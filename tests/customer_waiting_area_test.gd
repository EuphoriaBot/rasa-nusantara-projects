extends Node2D

@onready var _queue: CustomerQueueController = $CustomerQueueController
@onready var _customer_path: Node2D = $CustomerPath


func _ready() -> void:
	_queue.customer_move_speed = 1600.0
	assert(_queue.setup(_customer_path))

	# Populate three customers in the order line.
	for i in range(3):
		var added: bool = await _queue.add_customer()
		assert(added)

	assert(_queue.get_queue_count() == 3)
	assert(_queue.get_waiting_area_count() == 0)
	assert(_queue.get_customer_count() == 3)
	print("[PASS] Queue and waiting-area initialization")

	# First customer places an order and moves out of the order line.
	var first_customer: CustomerNPC = _queue.get_front_customer()
	assert(first_customer.get_customer_id() == 1)
	assert(_queue.begin_service())
	var first_transfer: bool = await _queue.move_front_customer_to_waiting_area()
	assert(first_transfer)

	assert(_queue.get_queue_count() == 2)
	assert(_queue.get_waiting_area_count() == 1)
	assert(_queue.get_customer_count() == 3)
	assert(_queue.get_front_customer().get_customer_id() == 2)
	assert(first_customer.get_state() == CustomerNPC.State.WAITING_FOR_FOOD)
	assert(
		first_customer.global_position.distance_to(
			_get_waiting_slot_position(1)
		) < 0.1
	)
	print("[PASS] Ordered customer moves to waiting area")

	# Second customer can now reach the ordering position independently.
	var second_customer: CustomerNPC = _queue.get_front_customer()
	assert(_queue.begin_service())
	var second_transfer: bool = await _queue.move_front_customer_to_waiting_area()
	assert(second_transfer)
	assert(second_customer.get_state() == CustomerNPC.State.WAITING_FOR_FOOD)
	assert(_queue.get_queue_count() == 1)
	assert(_queue.get_waiting_area_count() == 2)
	assert(_queue.get_customer_count() == 3)
	assert(_queue.get_front_customer().get_customer_id() == 3)
	print("[PASS] Multiple customers wait for separate orders")

	# The third customer also places an order and joins the waiting area.
	# This is required before checking that the waiting slots compact after
	# the second customer leaves. A customer still in the order line must
	# not be treated as a waiting-area customer.	
	var third_customer: CustomerNPC = _queue.get_front_customer()
	assert(is_instance_valid(third_customer))
	assert(third_customer.get_customer_id() == 3)
	assert(_queue.begin_service())
	var third_transfer: bool = await _queue.move_front_customer_to_waiting_area()
	assert(third_transfer)
	assert(_queue.get_queue_count() == 0)
	assert(_queue.get_waiting_area_count() == 3)
	assert(_queue.get_customer_count() == 3)
	assert(third_customer.get_state() == CustomerNPC.State.WAITING_FOR_FOOD)
	print("[PASS] Third customer joins the waiting area")

	# Complete the second customer's order before the first customer's order.
	var second_customer_completed: bool = await _queue.complete_waiting_customer(2)
	assert(second_customer_completed)
	assert(_queue.get_waiting_customer(2) == null)
	assert(_queue.get_waiting_area_count() == 2)
	assert(_queue.get_customer_count() == 2)
	assert(_queue.get_waiting_customer(1) == first_customer)

	var third_waiting_customer: CustomerNPC = _queue.get_waiting_customer(3)
	assert(is_instance_valid(third_waiting_customer))
	assert(third_waiting_customer.get_state() == CustomerNPC.State.WAITING_FOR_FOOD)
	assert(
		third_waiting_customer.global_position.distance_to(
			_get_waiting_slot_position(2)
		) < 0.1
	)
	print("[PASS] Individual completion and waiting-slot compaction")

	# A completed customer cannot be completed or removed twice.
	var duplicate_completion: bool = await _queue.complete_waiting_customer(2)
	assert(not duplicate_completion)
	print("[PASS] Duplicate waiting-customer completion rejected")

	# Complete the first customer's order; the third customer takes slot one.
	var first_customer_completed: bool = await _queue.complete_waiting_customer(1)
	assert(first_customer_completed)
	assert(_queue.get_waiting_area_count() == 1)
	assert(_queue.get_customer_count() == 1)
	assert(
		third_waiting_customer.global_position.distance_to(
			_get_waiting_slot_position(1)
		) < 0.1
	)
	print("[PASS] Waiting-area reflows after customer departure")

	# Total customer capacity includes both the order line and waiting area.
	for i in range(4):
		var added: bool = await _queue.add_customer()
		assert(added)

	assert(_queue.get_queue_count() == 4)
	assert(_queue.get_waiting_area_count() == 1)
	assert(_queue.get_customer_count() == 5)
	assert(_queue.is_full())
	var overflow_added: bool = await _queue.add_customer()
	assert(not overflow_added)
	print("[PASS] Shared five-customer capacity across both areas")

	# Removing one waiting customer frees exactly one total capacity slot.
	var third_customer_completed: bool = await _queue.complete_waiting_customer(3)
	assert(third_customer_completed)
	assert(_queue.get_customer_count() == 4)
	var replacement_added: bool = await _queue.add_customer()
	assert(replacement_added)
	assert(_queue.get_customer_count() == 5)
	print("[PASS] Capacity recovers after waiting customer leaves")

	print("[SUCCESS] All CustomerWaitingArea tests passed!")


func _get_waiting_slot_position(slot: int) -> Vector2:
	var marker: Marker2D = _customer_path.get_node(
		"WaitingSlots/WaitingSlot%d" % slot
	) as Marker2D
	return marker.global_position

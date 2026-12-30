
extends Node2D

@onready var _queue: CustomerQueueController = (
	$CustomerQueueController
)

@onready var _customer_path: Node2D = $CustomerPath
var _joined_customer_ids: Array[int] = []


func _ready() -> void:
	_queue.customer_joined_queue.connect(_on_customer_joined_queue)
	_queue.setup(_customer_path)

	# Faster movement for automated testing only.
	_queue.customer_move_speed = 900.0

	# Test initial state
	assert(_queue.get_customer_count() == 0)
	assert(_queue.get_capacity() == 5)
	assert(_queue.is_empty())
	assert(not _queue.is_full())

	print("[PASS] Initial queue state")

	# Test empty queue protection
	var empty_removal: bool = (
		await _queue.remove_front_customer()
	)

	assert(not empty_removal)

	print("[PASS] Empty queue validation")

	# Fill all queue slots
	for i in range(5):
		var added: bool = await _queue.add_customer()

		assert(added)
		assert(_queue.get_customer_count() == i + 1)
		assert(_joined_customer_ids.size() == i + 1)
		assert(_joined_customer_ids[i] == i + 1)

		var customer: CustomerNPC = (
			_queue.get_customer_at(i)
		)

		assert(customer != null)
		assert(customer.get_customer_id() == i + 1)

		assert(
			customer.get_state()
			== CustomerNPC.State.QUEUEING
		)

		assert(
			customer.global_position.distance_to(
				_get_slot_position(i + 1)
			) < 0.1
		)

		print("[PASS] Customer %d reached slot %d" % [
			i + 1,
			i + 1
		])

	assert(_queue.is_full())

	print("[PASS] Queue capacity reached")

	# Test overflow protection
	var overflow_accepted: bool = (
		await _queue.add_customer()
	)

	assert(not overflow_accepted)
	assert(_queue.get_customer_count() == 5)

	print("[PASS] Queue overflow prevention")

	await get_tree().create_timer(1.0).timeout

	# Validate FIFO
	var first_customer: CustomerNPC = (
		_queue.get_front_customer()
	)

	assert(first_customer.get_customer_id() == 1)

	var removed: bool = (
		await _queue.remove_front_customer()
	)

	assert(removed)
	assert(_queue.get_customer_count() == 4)

	assert(
		_queue.get_front_customer().get_customer_id()
		== 2
	)

	print("[PASS] FIFO customer removal")

	# Validate queue advancement
	for i in range(4):
		var customer: CustomerNPC = (
			_queue.get_customer_at(i)
		)

		assert(customer.get_customer_id() == i + 2)

		assert(
			customer.global_position.distance_to(
				_get_slot_position(i + 1)
			) < 0.1
		)

		assert(
			customer.get_state()
			== CustomerNPC.State.QUEUEING
		)

	print("[PASS] Customer queue advancement")

	# Test new customer after removal
	var replacement_added: bool = (
		await _queue.add_customer()
	)

	assert(replacement_added)
	assert(_queue.get_customer_count() == 5)
	assert(_joined_customer_ids.size() == 6)
	assert(_joined_customer_ids[5] == 6)

	var replacement: CustomerNPC = (
		_queue.get_customer_at(4)
	)

	assert(replacement.get_customer_id() == 6)

	assert(
		replacement.global_position.distance_to(
			_get_slot_position(5)
		) < 0.1
	)

	print("[PASS] Queue recovery")
	print("[PASS] Unique customer ID sequence")

	
	assert(not _queue.is_busy())

	print("[PASS] Controller returned to idle state")

	# Service lifecycle validation
	assert(_queue.can_start_service())

	print("[PASS] Customer ready for service")

	var front_customer: CustomerNPC = (
		_queue.get_front_customer()
	)

	var original_id: int = (
		front_customer.get_customer_id()
	)

	var service_started: bool = (
		_queue.begin_service()
	)

	assert(service_started)
	assert(_queue.is_busy())

	assert(
		front_customer.get_state()
		== CustomerNPC.State.ORDERING
	)

	print("[PASS] Customer ordering state")

	# Duplicate service prevention
	var duplicate_service: bool = (
		_queue.begin_service()
	)

	assert(not duplicate_service)

	print("[PASS] Duplicate service prevention")

	# Cancel service
	var service_cancelled: bool = (
		_queue.cancel_service()
	)

	assert(service_cancelled)
	assert(not _queue.is_busy())
	assert(_queue.can_start_service())

	assert(
		front_customer.get_state()
		== CustomerNPC.State.QUEUEING
	)

	assert(_queue.get_customer_count() == 5)

	print("[PASS] Service cancellation")

	# Restart service
	var service_restarted: bool = (
		_queue.begin_service()
	)

	assert(service_restarted)

	# Complete service
	var service_completed: bool = (
		await _queue.complete_service()
	)

	assert(service_completed)
	assert(_queue.get_customer_count() == 4)

	print("[PASS] Service completion")

	assert(
		_queue.get_front_customer().get_customer_id()
		== original_id + 1
	)

	print("[PASS] Queue advancement after service")

	# Prevent duplicate completion
	var duplicate_completion: bool = (
		await _queue.complete_service()
	)

	assert(not duplicate_completion)
	assert(_queue.get_customer_count() == 4)

	print("[PASS] Duplicate completion prevention")

	assert(not _queue.is_busy())
	assert(_queue.can_start_service())

	print("[PASS] Service recovery")

	print("[SUCCESS] All CustomerQueue tests passed!")


func _get_slot_position(slot: int) -> Vector2:
	var marker: Marker2D = (
		_customer_path.get_node(
			"QueueSlots/QueueSlot%d" % slot
		) as Marker2D
	)

	return marker.global_position


func _on_customer_joined_queue(customer_id: int) -> void:
	_joined_customer_ids.append(customer_id)

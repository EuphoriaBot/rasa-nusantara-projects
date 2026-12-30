
class_name CustomerQueueController
extends Node2D

signal queue_changed(customer_count: int)
signal queue_idle
signal customer_spawned(customer_id: int, behavior_id: String, patience_seconds: float)
signal customer_joined_queue(customer_id: int)
signal customer_abandoned(customer_id: int, behavior_id: String)

const CUSTOMER_NPC_SCENE = preload(
	"res://scenes/customers/customer_npc.tscn"
)

const MAX_QUEUE_LINE_CAPACITY: int = 5
const MAX_WAITING_AREA_SLOTS: int = 100
const MAX_CUSTOMER_CAPACITY: int = 105
const DEFAULT_CUSTOMER_CAPACITY: int = 5
const REQUIRED_MARKER_PATHS: Array[String] = [
	"SpawnPoint",
	"RoadJunction",
	"EntrancePoint",
	"InteriorJunction",
	"QueueApproach",
	"ExitTurn1",
	"ExitTurn2",
	"ExitPoint",
	"QueueSlots/QueueSlot1",
	"QueueSlots/QueueSlot2",
	"QueueSlots/QueueSlot3",
	"QueueSlots/QueueSlot4",
	"QueueSlots/QueueSlot5"
]
const DEFAULT_BEHAVIOR_CATALOG: CustomerBehaviorCatalog = preload(
	"res://data/customer_behaviors/customer_behavior_catalog.tres"
)

@export var customer_move_speed: float = 240.0

var _customer_path: Node2D
var _customer_capacity: int = DEFAULT_CUSTOMER_CAPACITY
# Customers who have not ordered yet.
var _customers: Array[CustomerNPC] = []
# Customers who have ordered and are waiting for their food.
var _waiting_customer_ids: Array[int] = []
var _waiting_customers_by_id: Dictionary = {}
var _next_customer_id: int = 1
var _busy: bool = false
var _behavior_catalog: CustomerBehaviorCatalog = DEFAULT_BEHAVIOR_CATALOG
var _behavior_rng := RandomNumberGenerator.new()
var _pending_abandonments: Dictionary = {}
var _processing_abandonments: bool = false


func _ready() -> void:
	y_sort_enabled = true
	_behavior_rng.randomize()
	queue_idle.connect(_on_queue_idle)


# Configuration
func setup(customer_path: Node2D, report_errors: bool = true) -> bool:
	if not is_instance_valid(customer_path):
		return false
	if _behavior_catalog == null or not _behavior_catalog.is_valid():
		push_error("Customer behavior catalog is invalid.")
		return false

	for marker_path in REQUIRED_MARKER_PATHS:
		var marker: Marker2D = (
			customer_path.get_node_or_null(marker_path)
			as Marker2D
		)
		if marker == null:
			if report_errors:
				push_error("Missing or invalid customer path marker: %s" % marker_path)
			return false

	for slot in range(1, MAX_WAITING_AREA_SLOTS + 1):
		var waiting_marker: Marker2D = customer_path.get_node_or_null(
			"WaitingSlots/WaitingSlot%d" % slot
		) as Marker2D
		if waiting_marker == null:
			if report_errors:
				push_error("Missing or invalid customer waiting marker: WaitingSlot%d" % slot)
			return false

	_customer_path = customer_path
	return true


func can_set_customer_capacity(capacity: int) -> bool:
	if capacity < 1 or capacity > MAX_CUSTOMER_CAPACITY:
		return false
	return get_customer_count() <= capacity


func set_customer_capacity(capacity: int) -> bool:
	if not can_set_customer_capacity(capacity):
		return false
	if _customer_capacity == capacity:
		return true
	_customer_capacity = capacity
	queue_changed.emit(get_customer_count())
	return true


func get_queue_line_capacity() -> int:
	return mini(MAX_QUEUE_LINE_CAPACITY, _customer_capacity)


func setup_behavior_catalog(
	catalog: CustomerBehaviorCatalog,
	seed_value: int = 0
) -> bool:
	if catalog == null or not catalog.is_valid():
		return false
	if _busy or not _customers.is_empty() or not _waiting_customer_ids.is_empty():
		return false

	_behavior_catalog = catalog
	if seed_value == 0:
		_behavior_rng.randomize()
	else:
		_behavior_rng.seed = seed_value
	return true


func get_behavior_catalog() -> CustomerBehaviorCatalog:
	return _behavior_catalog


# Public queries
# Total number of customers currently inside the restaurant flow.
func get_customer_count() -> int:
	return _customers.size() + _waiting_customer_ids.size()


func get_queue_count() -> int:
	return _customers.size()


func get_waiting_area_count() -> int:
	return _waiting_customer_ids.size()


func get_waiting_customer_ids() -> Array[int]:
	return _waiting_customer_ids.duplicate()


func get_waiting_customer(customer_id: int) -> CustomerNPC:
	return _waiting_customers_by_id.get(customer_id) as CustomerNPC


func set_customer_order_icon(customer_id: int, icon: Texture2D) -> bool:
	if customer_id <= 0:
		return false

	for customer in _customers:
		if is_instance_valid(customer) and customer.get_customer_id() == customer_id:
			customer.set_order_icon(icon)
			return true

	var waiting_customer: CustomerNPC = get_waiting_customer(customer_id)
	if is_instance_valid(waiting_customer):
		waiting_customer.set_order_icon(icon)
		return true

	return false


func get_capacity() -> int:
	return _customer_capacity


func is_full() -> bool:
	return get_customer_count() >= _customer_capacity


func is_empty() -> bool:
	return get_customer_count() == 0


func is_busy() -> bool:
	return _busy


func get_customer_at(index: int) -> CustomerNPC:
	if index < 0 or index >= _customers.size():
		return null

	return _customers[index]


func get_front_customer() -> CustomerNPC:
	return get_customer_at(0)


# Customer arrival
func add_customer() -> bool:
	if not is_instance_valid(_customer_path):
		return false

	if is_full() or _busy:
		return false
	if _customers.size() >= get_queue_line_capacity():
		return false

	_busy = true

	var customer := (
		CUSTOMER_NPC_SCENE.instantiate()
		as CustomerNPC
	)

	customer.initialize(_next_customer_id)
	customer.move_speed = customer_move_speed

	var selected_profile: CustomerBehaviorProfile = (
		_behavior_catalog.choose_profile(_behavior_rng)
	)
	if selected_profile == null or not customer.configure_behavior_profile(selected_profile):
		customer.queue_free()
		_busy = false
		queue_changed.emit(get_customer_count())
		queue_idle.emit()
		push_error("Customer behavior catalog could not assign a valid profile.")
		return false

	customer.patience_expired.connect(_on_customer_patience_expired)
	add_child(customer)

	customer.global_position = _get_marker_position(
		"SpawnPoint"
	)

	var target_slot: int = _customers.size() + 1

	var route: PackedVector2Array = (
		_build_arrival_route(target_slot)
	)

	if not customer.walk_to_queue(route):
		customer.queue_free()
		_busy = false
		queue_idle.emit()
		return false

	_customers.append(customer)
	_next_customer_id += 1

	customer_spawned.emit(
		customer.get_customer_id(),
		customer.get_behavior_id(),
		customer.get_patience_seconds()
	)
	queue_changed.emit(get_customer_count())

	await customer.route_completed

	_busy = false
	customer_joined_queue.emit(customer.get_customer_id())
	queue_changed.emit(get_customer_count())
	queue_idle.emit()

	return true


# Customer removal and queue advancement
func remove_front_customer() -> bool:
	if _customers.is_empty() or _busy:
		return false

	var customer: CustomerNPC = get_front_customer()

	var should_walk_out: bool = (
		customer.get_state() == CustomerNPC.State.SERVED
	)

	_busy = true

	# Start departure for served customers.
	if should_walk_out:
		var exit_route: PackedVector2Array = (
			_build_exit_route()
		)

		if not customer.walk_to_exit(exit_route):
			_busy = false
			queue_changed.emit(get_customer_count())
			queue_idle.emit()
			push_error("Failed to start customer departure.")
			return false

	# Remove from the logical queue immediately.
	_customers.pop_front()

	# Preserve direct removal for independent queue tests.
	if not should_walk_out:
		customer.hide()
		customer.queue_free()

	queue_changed.emit(get_customer_count())

	# Wait until the served customer leaves the kiosk.
	if should_walk_out:
		await customer.route_completed

		customer.hide()
		customer.queue_free()

	# Advance the remaining customers.
	for i in range(_customers.size()):
		var target: Vector2 = (
			_get_queue_slot_position(i + 1)
		)

		var route := PackedVector2Array([target])

		var next_customer: CustomerNPC = _customers[i]

		if not next_customer.walk_to_queue(route):
			_busy = false
			queue_changed.emit(get_customer_count())
			queue_idle.emit()
			push_error("Failed to advance customer queue.")
			return false

		await next_customer.route_completed

	_busy = false
	queue_changed.emit(get_customer_count())
	queue_idle.emit()

	return true


# --------------------------------------------------
# Multi-customer order intake and waiting area
# --------------------------------------------------

# Releases the customer currently ordering from the front of the line into
# a dedicated waiting slot. Business capacity counts both the physical order
# line and waiting area; the five-slot line can therefore serve a larger
# total customer capacity as accepted orders move into waiting positions.
func move_front_customer_to_waiting_area() -> bool:
	if not _busy or _customers.is_empty():
		return false

	var customer: CustomerNPC = get_front_customer()
	if not is_instance_valid(customer):
		return false

	if customer.get_state() != CustomerNPC.State.ORDERING:
		return false

	if _waiting_customer_ids.size() >= MAX_WAITING_AREA_SLOTS:
		return false

	var customer_id: int = customer.get_customer_id()
	if customer_id <= 0 or _waiting_customers_by_id.has(customer_id):
		return false

	var waiting_slot: int = _waiting_customer_ids.size() + 1
	var target_position: Vector2 = _get_waiting_slot_position(waiting_slot)
	var route := PackedVector2Array([target_position])

	if not customer.move_to_waiting_area(route):
		return false

	_waiting_customer_ids.append(customer_id)
	_waiting_customers_by_id[customer_id] = customer
	_customers.pop_front()
	queue_changed.emit(get_customer_count())

	# Advance the remaining queue while the ordered customer walks to the
	# waiting area. Both movements are independent.
	var queue_advanced: bool = await _advance_queue_after_front_removal()
	if customer.is_walking():
		await customer.route_completed

	_busy = false
	queue_changed.emit(get_customer_count())
	queue_idle.emit()

	if not queue_advanced:
		push_error("Customer order line failed to advance after order intake.")

	# The transfer is already committed once the customer has been moved
	# into the waiting collection; do not discard the registered order if a
	# later queue animation reports a problem.
	return true


# Called after the corresponding order has been completed and paid.
# Queue movement and customer departure share the queue activity lock so
# simultaneous station completions cannot race waiting-slot compaction.
func can_complete_waiting_customer(customer_id: int) -> bool:
	if customer_id <= 0 or not _waiting_customers_by_id.has(customer_id):
		return false

	var customer: CustomerNPC = get_waiting_customer(customer_id)
	if not is_instance_valid(customer):
		return false

	if customer.get_state() != CustomerNPC.State.WAITING_FOR_FOOD:
		return false

	return not _build_exit_route().is_empty()


func complete_waiting_customer(customer_id: int) -> bool:
	# An order can finish while the next customer is still walking into the
	# waiting area. Wait until that queue operation is fully settled first.
	while _busy:
		await queue_idle

	if not can_complete_waiting_customer(customer_id):
		return false

	var customer: CustomerNPC = get_waiting_customer(customer_id)
	var exit_route: PackedVector2Array = _build_exit_route()
	_busy = true

	if not customer.mark_served():
		_busy = false
		queue_changed.emit(get_customer_count())
		queue_idle.emit()
		return false

	if not customer.walk_to_exit(exit_route):
		_busy = false
		queue_changed.emit(get_customer_count())
		queue_idle.emit()
		return false

	_waiting_customers_by_id.erase(customer_id)
	_waiting_customer_ids.erase(customer_id)
	queue_changed.emit(get_customer_count())

	# Compact the remaining waiting customers into the first available slots.
	await _reposition_waiting_customers()

	if customer.is_walking():
		await customer.route_completed

	customer.hide()
	customer.queue_free()
	_busy = false
	queue_changed.emit(get_customer_count())
	queue_idle.emit()
	return true


func _advance_queue_after_front_removal() -> bool:
	for i in range(_customers.size()):
		var customer: CustomerNPC = _customers[i]
		if not is_instance_valid(customer):
			return false

		var target: Vector2 = _get_queue_slot_position(i + 1)
		var route := PackedVector2Array([target])
		if not customer.walk_to_queue(route):
			return false

		await customer.route_completed

	return true


func _reposition_waiting_customers() -> void:
	var moving_customers: Array[CustomerNPC] = []

	for i in range(_waiting_customer_ids.size()):
		var customer_id: int = _waiting_customer_ids[i]
		var customer: CustomerNPC = get_waiting_customer(customer_id)
		if not is_instance_valid(customer):
			continue

		var target: Vector2 = _get_waiting_slot_position(i + 1)
		if customer.global_position.distance_to(target) < 0.1:
			continue

		var route := PackedVector2Array([target])
		if customer.move_to_waiting_area(route):
			moving_customers.append(customer)

	for customer in moving_customers:
		if customer.is_walking():
			await customer.route_completed


# --------------------------------------------------
# Customer patience and queue abandonment
# --------------------------------------------------

func _on_customer_patience_expired(customer_id: int) -> void:
	if customer_id <= 0:
		return
	_pending_abandonments[customer_id] = true
	if not _busy and not _processing_abandonments:
		call_deferred("_process_pending_abandonments")


func _on_queue_idle() -> void:
	if _pending_abandonments.is_empty():
		return
	if _busy or _processing_abandonments:
		return
	call_deferred("_process_pending_abandonments")


func _process_pending_abandonments() -> void:
	if _busy or _processing_abandonments:
		return

	# Keep the queue lock for the entire batch. Other queue operations wait
	# until every already-expired customer has left and queue positions settle.
	_processing_abandonments = true
	_busy = true
	var queue_changed_during_batch: bool = false
	var abandoned_notifications: Array[Dictionary] = []

	while not _pending_abandonments.is_empty():
		var customer_id: int = int(_pending_abandonments.keys()[0])
		_pending_abandonments.erase(customer_id)

		var customer_index: int = _find_queue_customer_index(customer_id)
		if customer_index < 0:
			continue

		var abandoning_customer: CustomerNPC = _customers[customer_index]
		if not is_instance_valid(abandoning_customer):
			_customers.remove_at(customer_index)
			queue_changed_during_batch = true
			continue
		if abandoning_customer.get_state() != CustomerNPC.State.QUEUEING:
			continue

		var exit_route: PackedVector2Array = _build_exit_route()
		if exit_route.is_empty():
			push_error("Customer abandonment could not build an exit route.")
			continue

		var behavior_id: String = abandoning_customer.get_behavior_id()
		if not abandoning_customer.abandon_queue(exit_route):
			continue

		_customers.remove_at(customer_index)
		queue_changed_during_batch = true

		var repositioning_customers: Array[CustomerNPC] = []
		for index in range(customer_index, _customers.size()):
			var following_customer: CustomerNPC = _customers[index]
			if not is_instance_valid(following_customer):
				continue
			var target_position: Vector2 = _get_queue_slot_position(index + 1)
			if following_customer.global_position.distance_to(target_position) < 0.1:
				continue
			var reposition_route := PackedVector2Array([target_position])
			if following_customer.walk_to_queue(reposition_route):
				repositioning_customers.append(following_customer)
			else:
				push_error("Queue could not reposition a customer after abandonment.")

		queue_changed.emit(get_customer_count())
		if abandoning_customer.is_walking():
			await abandoning_customer.route_completed
		for following_customer in repositioning_customers:
			if is_instance_valid(following_customer) and following_customer.is_walking():
				await following_customer.route_completed

		abandoning_customer.hide()
		abandoning_customer.queue_free()
		abandoned_notifications.append({
			"customer_id": customer_id,
			"behavior_id": behavior_id
		})

	_processing_abandonments = false
	_busy = false
	if queue_changed_during_batch:
		queue_changed.emit(get_customer_count())
	for abandoned_event in abandoned_notifications:
		customer_abandoned.emit(
			int(abandoned_event["customer_id"]),
			str(abandoned_event["behavior_id"])
		)
	queue_idle.emit()


func _find_queue_customer_index(customer_id: int) -> int:
	for index in range(_customers.size()):
		var customer: CustomerNPC = _customers[index]
		if is_instance_valid(customer) and customer.get_customer_id() == customer_id:
			return index
	return -1


# --------------------------------------------------
# Internal route configuration
# --------------------------------------------------
func _build_arrival_route(
	target_slot: int
) -> PackedVector2Array:

	var route := PackedVector2Array()

	var marker_paths: Array[String] = [
		"RoadJunction",
		"EntrancePoint",
		"InteriorJunction",
		"QueueApproach"
	]

	for marker_path in marker_paths:
		route.append(
			_get_marker_position(marker_path)
		)

	for slot in range(MAX_QUEUE_LINE_CAPACITY, target_slot - 1, -1):
		route.append(
			_get_queue_slot_position(slot)
		)

	return route


func _get_queue_slot_position(
	slot: int
) -> Vector2:

	return _get_marker_position(
		"QueueSlots/QueueSlot%d" % slot
	)


func _get_marker_position(
	marker_path: String
) -> Vector2:

	var marker: Marker2D = (
		_customer_path.get_node(marker_path)
		as Marker2D
	)

	return marker.global_position


# Customer service lifecycle
func can_start_service() -> bool:
	if _customers.is_empty() or _busy:
		return false

	var customer: CustomerNPC = get_front_customer()

	if not is_instance_valid(customer):
		return false

	if customer.get_state() != CustomerNPC.State.QUEUEING:
		return false

	return customer.global_position.distance_to(
		_get_queue_slot_position(1)
	) < 0.1


func begin_service() -> bool:
	if not can_start_service():
		return false

	var customer: CustomerNPC = get_front_customer()

	if not customer.begin_order():
		return false

	_busy = true

	return true


func cancel_service() -> bool:
	if _customers.is_empty() or not _busy:
		return false

	var customer: CustomerNPC = get_front_customer()

	if not customer.cancel_order():
		return false

	_busy = false
	queue_idle.emit()

	return true



func complete_service() -> bool:
	if _customers.is_empty() or not _busy:
		return false

	var customer: CustomerNPC = get_front_customer()

	if customer.get_state() != CustomerNPC.State.ORDERING:
		return false

	# Validate the exit route before completing service.
	if _build_exit_route().is_empty():
		cancel_service()
		return false

	if not customer.mark_served():
		return false

	_busy = false

	var removed: bool = await remove_front_customer()

	return removed



func _get_waiting_slot_position(slot: int) -> Vector2:
	if slot < 1 or slot > MAX_WAITING_AREA_SLOTS:
		push_error("Customer waiting slot is outside the supported capacity: %d" % slot)
		return Vector2.ZERO
	var marker_path: String = "WaitingSlots/WaitingSlot%d" % slot
	var marker: Marker2D = _customer_path.get_node_or_null(marker_path) as Marker2D
	if marker == null:
		push_error("Missing customer waiting marker: %s" % marker_path)
		return Vector2.ZERO

	return marker.global_position


func _build_exit_route() -> PackedVector2Array:
	var route := PackedVector2Array()

	var marker_paths: Array[String] = [
		"ExitTurn1",
		"ExitTurn2",
		"InteriorJunction",
		"EntrancePoint",
		"RoadJunction",
		"ExitPoint"
	]

	for marker_path in marker_paths:
		var marker := (
			_customer_path.get_node_or_null(marker_path)
			as Marker2D
		)

		if marker == null:
			push_error(
				"Missing exit marker: %s" % marker_path
			)
			return PackedVector2Array()

		route.append(marker.global_position)

	return route

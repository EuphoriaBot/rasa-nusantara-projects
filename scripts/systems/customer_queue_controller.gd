
class_name CustomerQueueController
extends Node2D

signal queue_changed(customer_count: int)

const CUSTOMER_NPC_SCENE = preload(
	"res://scenes/customers/customer_npc.tscn"
)

const MAX_CAPACITY: int = 5

@export var customer_move_speed: float = 240.0

var _customer_path: Node2D
var _customers: Array[CustomerNPC] = []
var _next_customer_id: int = 1
var _busy: bool = false


func _ready() -> void:
	y_sort_enabled = true


# Configuration
func setup(customer_path: Node2D) -> void:
	_customer_path = customer_path


# Public queries
func get_customer_count() -> int:
	return _customers.size()


func get_capacity() -> int:
	return MAX_CAPACITY


func is_full() -> bool:
	return _customers.size() >= MAX_CAPACITY


func is_empty() -> bool:
	return _customers.is_empty()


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

	_busy = true

	var customer := (
		CUSTOMER_NPC_SCENE.instantiate()
		as CustomerNPC
	)

	customer.initialize(_next_customer_id)
	customer.move_speed = customer_move_speed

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
		return false

	_customers.append(customer)
	_next_customer_id += 1

	queue_changed.emit(_customers.size())

	await customer.route_completed

	_busy = false

	return true


# Customer removal and queue advancement
func remove_front_customer() -> bool:
	if is_empty() or _busy:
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
			push_error("Failed to start customer departure.")
			return false

	# Remove from the logical queue immediately.
	_customers.pop_front()

	# Preserve direct removal for independent queue tests.
	if not should_walk_out:
		customer.hide()
		customer.queue_free()

	queue_changed.emit(_customers.size())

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
			push_error("Failed to advance customer queue.")
			return false

		await next_customer.route_completed

	_busy = false

	return true


# Internal route configuration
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

	for slot in range(MAX_CAPACITY, target_slot - 1, -1):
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
	if is_empty() or _busy:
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
	if is_empty() or not _busy:
		return false

	var customer: CustomerNPC = get_front_customer()

	if not customer.cancel_order():
		return false

	_busy = false

	return true



func complete_service() -> bool:
	if is_empty() or not _busy:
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
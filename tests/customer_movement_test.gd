
extends Node2D

const CUSTOMER_NPC_SCENE = preload(
	"res://scenes/customers/customer_npc.tscn"
)

var _completed_routes: int = 0

@onready var _customer_path: Node2D = $CustomerPath


func _ready() -> void:
	var customer: CustomerNPC = (
		CUSTOMER_NPC_SCENE.instantiate()
		as CustomerNPC
	)

	assert(customer != null)

	customer.initialize(1)
	add_child(customer)

	var spawn: Marker2D = (
		_customer_path.get_node("SpawnPoint")
		as Marker2D
	)

	customer.global_position = spawn.global_position

	customer.route_completed.connect(
		_on_route_completed
	)

	assert(
		customer.get_state()
		== CustomerNPC.State.SPAWNING
	)

	print("[PASS] Initial movement state")

	# Validate empty route
	var empty_route_accepted: bool = (
		customer.walk_to_queue(PackedVector2Array())
	)

	assert(not empty_route_accepted)
	assert(not customer.is_walking())

	print("[PASS] Empty route validation")

	# Prepare customer route
	var route := PackedVector2Array()

	route.append(spawn.global_position)

	var marker_paths: Array[String] = [
		"RoadJunction",
		"EntrancePoint",
		"InteriorJunction",
		"QueueApproach",
		"QueueSlots/QueueSlot5",
		"QueueSlots/QueueSlot4",
		"QueueSlots/QueueSlot3",
		"QueueSlots/QueueSlot2",
		"QueueSlots/QueueSlot1"
	]

	for marker_path in marker_paths:
		var marker: Marker2D = (
			_customer_path.get_node(marker_path)
			as Marker2D
		)

		route.append(marker.global_position)

	assert(route.size() == 10)

	print("[PASS] Waypoint route configuration")

	# Start movement
	var start_position: Vector2 = customer.global_position

	var movement_started: bool = (
		customer.walk_to_queue(route)
	)

	assert(movement_started)
	assert(customer.is_walking())

	print("[PASS] Customer movement started")

	# Prevent duplicate movement
	var duplicate_started: bool = (
		customer.walk_to_queue(route)
	)

	assert(not duplicate_started)

	print("[PASS] Duplicate movement prevention")

	# Validate movement progress
	await get_tree().create_timer(0.25).timeout

	assert(
		customer.global_position.distance_to(
			start_position
		) > 0.0
	)

	print("[PASS] Customer position updated")

	# Wait for the route to finish
	var deadline: int = Time.get_ticks_msec() + 12000

	while customer.is_walking() \
	and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame

	assert(not customer.is_walking())

	var target: Vector2 = route[route.size() - 1]

	assert(
		customer.global_position.distance_to(target)
		< 0.1
	)

	print("[PASS] Customer reached final waypoint")

	assert(
		customer.get_state()
		== CustomerNPC.State.QUEUEING
	)

	print("[PASS] Queueing state transition")

	assert(_completed_routes == 1)

	print("[PASS] Route completed signal")

	# Validate customer remains stationary
	var final_position: Vector2 = customer.global_position

	await get_tree().create_timer(0.5).timeout

	assert(
		customer.global_position.distance_to(
			final_position
		) < 0.1
	)

	assert(_completed_routes == 1)

	print("[PASS] Customer stopped at destination")
	print("[SUCCESS] All CustomerMovement tests passed!")


func _on_route_completed() -> void:
	_completed_routes += 1

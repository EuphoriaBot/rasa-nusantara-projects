
extends Node2D

const CUSTOMER_NPC_SCENE = preload(
	"res://scenes/customers/customer_npc.tscn"
)


func _ready() -> void:
	var customer: CustomerNPC = (
		CUSTOMER_NPC_SCENE.instantiate()
		as CustomerNPC
	)

	assert(customer != null)

	customer.initialize(1)
	customer.move_speed = 120.0

	add_child(customer)

	customer.global_position = Vector2(400, 360)

	var visual: CustomerMotionVisual = (
		customer.get_node("Visual")
		as CustomerMotionVisual
	)

	assert(visual != null)

	var rest_position: Vector2 = visual.position
	var rest_rotation: float = visual.rotation

	# Initial animation state
	assert(not visual.is_motion_active())

	print("[PASS] Initial animation state")

	# Validate body animation
	visual.update_motion(Vector2.RIGHT, 0.1)

	assert(visual.is_motion_active())

	assert(
		not visual.position.is_equal_approx(
			rest_position
		)
	)

	print("[PASS] Walking body animation")

	# Validate facing directions
	var directions: Array[Vector2] = [
		Vector2.RIGHT,
		Vector2.LEFT,
		Vector2.UP,
		Vector2.DOWN
	]

	var expected_facing: Array[int] = [
		CustomerMotionVisual.Facing.RIGHT,
		CustomerMotionVisual.Facing.LEFT,
		CustomerMotionVisual.Facing.UP,
		CustomerMotionVisual.Facing.DOWN
	]

	for i in range(directions.size()):
		visual.update_motion(directions[i], 0.1)

		assert(
			visual.get_facing_direction()
			== expected_facing[i]
		)

	print("[PASS] Four-direction detection")

	# Validate animation reset
	visual.reset_motion()

	assert(not visual.is_motion_active())

	assert(
		visual.position.is_equal_approx(rest_position)
	)

	assert(
		is_equal_approx(
			visual.rotation,
			rest_rotation
		)
	)

	print("[PASS] Visual transform reset")

	# Start actual NPC movement
	var route := PackedVector2Array([
		Vector2(580, 360),
		Vector2(580, 200)
	])

	var started: bool = (
		customer.walk_to_queue(route)
	)

	assert(started)

	await get_tree().create_timer(0.15).timeout

	assert(customer.is_walking())
	assert(visual.is_motion_active())

	assert(
		visual.get_facing_direction()
		== CustomerMotionVisual.Facing.RIGHT
	)

	print("[PASS] Movement animation synchronization")

	var arrived: bool = (
		await _wait_for_route(customer)
	)

	assert(arrived)

	assert(
		customer.get_state()
		== CustomerNPC.State.QUEUEING
	)

	assert(
		visual.get_facing_direction()
		== CustomerMotionVisual.Facing.UP
	)

	assert(
		customer.global_position.is_equal_approx(
			Vector2(580, 200)
		)
	)

	print("[PASS] Waypoint movement preserved")

	assert(not visual.is_motion_active())

	assert(
		visual.position.is_equal_approx(rest_position)
	)

	print("[PASS] Idle animation after arrival")

	# Prepare customer departure
	var ordered: bool = customer.begin_order()
	assert(ordered)

	var served: bool = customer.mark_served()
	assert(served)

	var exit_route := PackedVector2Array([
		Vector2(400, 200),
		Vector2(400, 360)
	])

	var leaving: bool = (
		customer.walk_to_exit(exit_route)
	)

	assert(leaving)

	await get_tree().create_timer(0.15).timeout

	assert(visual.is_motion_active())

	assert(
		visual.get_facing_direction()
		== CustomerMotionVisual.Facing.LEFT
	)

	print("[PASS] Departure animation")

	var departed: bool = (
		await _wait_for_route(customer)
	)

	assert(departed)

	assert(
		customer.get_state()
		== CustomerNPC.State.DESPAWN
	)

	assert(not visual.is_motion_active())

	assert(
		visual.get_facing_direction()
		== CustomerMotionVisual.Facing.DOWN
	)

	print("[PASS] Departure animation cleanup")

	customer.queue_free()

	print("[SUCCESS] All CustomerAnimation tests passed!")


func _wait_for_route(customer: CustomerNPC) -> bool:
	var deadline: int = (
		Time.get_ticks_msec() + 10000
	)

	while customer.is_walking():
		if Time.get_ticks_msec() >= deadline:
			return false

		await get_tree().process_frame

	return true

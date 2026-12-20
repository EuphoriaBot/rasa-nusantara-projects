
extends Node2D

const CUSTOMER_NPC_SCENE = preload(
	"res://scenes/customers/customer_npc.tscn"
)
const ES_TEH_DATA: ProductData = preload(
	"res://data/products/es_teh.tres"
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

	var feedback: CustomerOrderFeedback = (
		customer.get_node("OrderFeedback")
		as CustomerOrderFeedback
	)

	assert(feedback != null)

	# Initial state
	assert(not feedback.visible)

	assert(
		feedback.get_feedback()
		== CustomerOrderFeedback.Feedback.NONE
	)

	print("[PASS] Initial feedback state")

	# Customer arrival
	var route := PackedVector2Array([
		Vector2(520, 360)
	])

	var started: bool = customer.walk_to_queue(route)

	assert(started)
	assert(not feedback.visible)

	print("[PASS] Feedback hidden during movement")

	var arrived: bool = await _wait_for_route(customer)

	assert(arrived)
	assert(feedback.visible)

	assert(
		feedback.get_feedback()
		== CustomerOrderFeedback.Feedback.WAITING
	)

	print("[PASS] Waiting feedback")

	# Queue advancement
	var advance_route := PackedVector2Array([
		Vector2(520, 240)
	])

	var advanced: bool = (
		customer.walk_to_queue(advance_route)
	)

	assert(advanced)
	assert(not feedback.visible)

	var advance_finished: bool = (
		await _wait_for_route(customer)
	)

	assert(advance_finished)
	assert(feedback.visible)

	assert(
		feedback.get_feedback()
		== CustomerOrderFeedback.Feedback.WAITING
	)

	print("[PASS] Queue advancement feedback")

	# Start order with the selected product icon.
	customer.set_order_icon(ES_TEH_DATA.icon)
	assert(feedback.get_product_icon() == ES_TEH_DATA.icon)

	var ordered: bool = customer.begin_order()

	assert(ordered)
	assert(feedback.visible)

	assert(
		feedback.get_feedback()
		== CustomerOrderFeedback.Feedback.ORDER
	)

	print("[PASS] Ordering feedback")

	assert(feedback.get_product_icon() == ES_TEH_DATA.icon)
	print("[PASS] Order feedback retains the selected product icon")


	# Cancel order
	var cancelled: bool = customer.cancel_order()

	assert(cancelled)

	assert(
		feedback.get_feedback()
		== CustomerOrderFeedback.Feedback.WAITING
	)

	print("[PASS] Cancelled order feedback")

	assert(feedback.get_product_icon() == null)
	print("[PASS] Cancelled order clears the previous product icon")


	# Restart and complete order
	var restarted: bool = customer.begin_order()

	assert(restarted)

	var served: bool = customer.mark_served()

	assert(served)
	assert(feedback.visible)

	assert(
		feedback.get_feedback()
		== CustomerOrderFeedback.Feedback.SUCCESS
	)

	print("[PASS] Successful order feedback")

	# Departure
	var exit_route := PackedVector2Array([
		Vector2(820, 240),
		Vector2(820, 360)
	])

	var leaving: bool = (
		customer.walk_to_exit(exit_route)
	)

	assert(leaving)

	assert(
		feedback.get_feedback()
		== CustomerOrderFeedback.Feedback.SUCCESS
	)

	print("[PASS] Departure feedback")

	# Wait until success feedback disappears
	await get_tree().create_timer(
		feedback.success_duration + 0.2
	).timeout

	assert(customer.is_walking())
	assert(not feedback.visible)

	assert(
		feedback.get_feedback()
		== CustomerOrderFeedback.Feedback.NONE
	)

	print("[PASS] Automatic feedback timeout")

	# Wait until departure is completed
	var departed: bool = (
		await _wait_for_route(customer)
	)

	assert(departed)

	assert(
		customer.get_state()
		== CustomerNPC.State.DESPAWN
	)

	assert(not feedback.visible)

	print("[PASS] Feedback cleanup after departure")

	customer.queue_free()

	print("[SUCCESS] All CustomerFeedback tests passed!")


func _wait_for_route(customer: CustomerNPC) -> bool:
	var deadline: int = (
		Time.get_ticks_msec() + 10000
	)

	while customer.is_walking():
		if Time.get_ticks_msec() >= deadline:
			return false

		await get_tree().process_frame

	return true

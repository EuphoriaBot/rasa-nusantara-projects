extends Node2D

const DEFAULT_CATALOG: CustomerBehaviorCatalog = preload(
	"res://data/customer_behaviors/customer_behavior_catalog.tres"
)

@onready var _customer_path: Node2D = $CustomerPath
@onready var _queue: CustomerQueueController = $CustomerQueueController


func _ready() -> void:
	# Profile/catalog validation.
	assert(DEFAULT_CATALOG.is_valid())
	assert(DEFAULT_CATALOG.profiles.size() == 4)
	assert(DEFAULT_CATALOG.get_profile("normal") != null)
	assert(DEFAULT_CATALOG.get_profile("patient") != null)
	assert(DEFAULT_CATALOG.get_profile("impatient") != null)
	assert(DEFAULT_CATALOG.get_profile("food_enthusiast") != null)
	print("[PASS] Four customer behavior profiles are valid and discoverable")

	var rng := RandomNumberGenerator.new()
	rng.seed = 12026
	for index in range(100):
		var selected: CustomerBehaviorProfile = DEFAULT_CATALOG.choose_profile(rng)
		assert(selected != null)
		assert(DEFAULT_CATALOG.get_profile(selected.behavior_id) == selected)
	print("[PASS] Weighted behavior selection only returns catalog profiles")

	var enthusiast: CustomerBehaviorProfile = DEFAULT_CATALOG.get_profile("food_enthusiast")
	var preferences: Dictionary = enthusiast.get_order_preferences()
	assert(preferences["preferred_categories"] == ["food"])
	assert(float(preferences["preference_strength"]) > 0.0)
	preferences["preferred_categories"].append("drink")
	assert(enthusiast.preferred_categories == ["food"])
	var duplicate_catalog := CustomerBehaviorCatalog.new()
	duplicate_catalog.profiles = [
		DEFAULT_CATALOG.get_profile("normal"),
		DEFAULT_CATALOG.get_profile("normal").duplicate() as CustomerBehaviorProfile
	]
	assert(not duplicate_catalog.is_valid())
	print("[PASS] Behavior preferences are isolated and duplicate catalog IDs are rejected")

	# Build a one-profile deterministic catalog with short patience.
	var impatient_profile := CustomerBehaviorProfile.new()
	impatient_profile.behavior_id = "test_impatient"
	impatient_profile.display_name = "Test Impatient"
	impatient_profile.patience_seconds = 0.35
	impatient_profile.spawn_weight = 1
	impatient_profile.shirt_color = Color("#C27D58")
	var test_catalog := CustomerBehaviorCatalog.new()
	test_catalog.profiles = [impatient_profile]
	assert(test_catalog.is_valid())

	_queue.customer_move_speed = 20000.0
	var incomplete_path := Node2D.new()
	add_child(incomplete_path)
	assert(not _queue.setup(incomplete_path, false))
	incomplete_path.queue_free()
	assert(_queue.setup(_customer_path))
	assert(_queue.setup_behavior_catalog(test_catalog, 7))
	assert(not _queue.setup_behavior_catalog(CustomerBehaviorCatalog.new()))

	var spawned_events: Array = []
	var abandoned_events: Array = []
	_queue.customer_spawned.connect(
		func(customer_id: int, behavior_id: String, patience_seconds: float) -> void:
			spawned_events.append([customer_id, behavior_id, patience_seconds])
	)
	_queue.customer_abandoned.connect(
		func(customer_id: int, behavior_id: String) -> void:
			abandoned_events.append([customer_id, behavior_id])
	)

	var added: bool = await _queue.add_customer()
	assert(added)
	assert(_queue.get_queue_count() == 1)
	var customer: CustomerNPC = _queue.get_front_customer()
	assert(is_instance_valid(customer))
	assert(customer.get_behavior_id() == "test_impatient")
	assert(is_equal_approx(customer.get_patience_seconds(), 0.35))
	assert(customer.get_patience_time_left() > 0.0)
	var customer_shirt := customer.get_node("Visual/Shirt") as Polygon2D
	assert(customer_shirt.color == impatient_profile.shirt_color)
	assert(spawned_events.size() == 1)
	print("[PASS] Queue assigns behavior profile, shirt color, and patience to new customers")

	# Beginning service pauses patience; cancellation resumes the remaining time.
	var patience_before_service: float = customer.get_patience_time_left()
	assert(_queue.begin_service())
	await get_tree().create_timer(0.5).timeout
	assert(_queue.get_queue_count() == 1)
	assert(abandoned_events.is_empty())
	assert(is_equal_approx(customer.get_patience_time_left(), patience_before_service))
	assert(_queue.cancel_service())
	print("[PASS] Customer patience pauses during ordering and resumes after cancellation")

	# The resumed timer expires, the impatient customer exits, and the queue recovers.
	while abandoned_events.is_empty():
		await _queue.customer_abandoned
	assert(abandoned_events.size() == 1)
	assert(int(abandoned_events[0][0]) == 1)
	assert(str(abandoned_events[0][1]) == "test_impatient")
	assert(_queue.get_queue_count() == 0)
	assert(_queue.get_customer_count() == 0)
	assert(not _queue.can_start_service())
	assert(not _queue.is_busy())
	print("[PASS] Expired patience removes the customer and restores queue capacity")

	# Queue can accept another customer after an abandonment.
	var replacement_added: bool = await _queue.add_customer()
	assert(replacement_added)
	assert(_queue.get_queue_count() == 1)
	var replacement_customer: CustomerNPC = _queue.get_front_customer()
	assert(replacement_customer.get_customer_id() == 2)
	print("[PASS] Queue accepts replacement customers after abandonment")

	# Once an order is accepted, queue patience no longer applies in the waiting area.
	assert(_queue.begin_service())
	var moved_to_waiting_area: bool = await _queue.move_front_customer_to_waiting_area()
	assert(moved_to_waiting_area)
	assert(_queue.get_queue_count() == 0)
	assert(_queue.get_waiting_area_count() == 1)
	await get_tree().create_timer(0.5).timeout
	assert(_queue.get_waiting_area_count() == 1)
	assert(replacement_customer.get_state() == CustomerNPC.State.WAITING_FOR_FOOD)
	assert(is_equal_approx(replacement_customer.get_patience_time_left(), 0.0))
	var waiting_customer_completed: bool = await _queue.complete_waiting_customer(2)
	assert(waiting_customer_completed)
	assert(_queue.get_customer_count() == 0)
	print("[PASS] Accepted orders are not abandoned by the queue patience timer")

	# Multiple patience expirations are processed as one locked queue batch.
	var third_added: bool = await _queue.add_customer()
	var fourth_added: bool = await _queue.add_customer()
	assert(third_added and fourth_added)
	assert(_queue.get_queue_count() == 2)
	var third_customer: CustomerNPC = _queue.get_customer_at(0)
	var fourth_customer: CustomerNPC = _queue.get_customer_at(1)
	assert(is_instance_valid(third_customer))
	assert(is_instance_valid(fourth_customer))
	third_customer.patience_expired.emit(third_customer.get_customer_id())
	fourth_customer.patience_expired.emit(fourth_customer.get_customer_id())

	var abandonment_deadline: int = Time.get_ticks_msec() + 2000
	while abandoned_events.size() < 3 and Time.get_ticks_msec() < abandonment_deadline:
		await get_tree().create_timer(0.02).timeout
	assert(abandoned_events.size() == 3)
	assert(_queue.get_customer_count() == 0)
	assert(not _queue.is_busy())
	print("[PASS] Concurrent patience expirations are processed safely and queue lock is released once")

	print("[SUCCESS] All CustomerBehaviorSystem tests passed!")

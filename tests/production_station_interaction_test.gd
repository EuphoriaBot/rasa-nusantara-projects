extends Node2D

const STATION_RESOURCES: Array[ProductionStationData] = [
	preload("res://data/stations/drink_counter.tres"),
	preload("res://data/stations/fryer.tres"),
	preload("res://data/stations/stove.tres"),
	preload("res://data/stations/boiling_pot.tres"),
	preload("res://data/stations/grill.tres")
]

const VISUAL_CASES: Array[Dictionary] = [
	{
		"station_id": "fryer",
		"scene": preload("res://scenes/warung/stations/fryer_station_visual.tscn"),
		"data": preload("res://data/stations/fryer.tres"),
		"product_id": "pisang_goreng"
	},
	{
		"station_id": "stove",
		"scene": preload("res://scenes/warung/stations/stove_station_visual.tscn"),
		"data": preload("res://data/stations/stove.tres"),
		"product_id": "nasi_goreng"
	},
	{
		"station_id": "boiling_pot",
		"scene": preload("res://scenes/warung/stations/boiling_pot_station_visual.tscn"),
		"data": preload("res://data/stations/boiling_pot.tres"),
		"product_id": "bakso"
	},
	{
		"station_id": "grill",
		"scene": preload("res://scenes/warung/stations/grill_station_visual.tscn"),
		"data": preload("res://data/stations/grill.tres"),
		"product_id": "sate_lilit"
	}
]

const FOOD_CART_SCENE: PackedScene = preload(
	"res://scenes/warung/food_cart.tscn"
)

var _manager: ProductionStationManager
var _visuals: Dictionary = {}
var _interaction_events: Array[String] = []
var _availability_events: Array[String] = []


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	_manager = ProductionStationManager.new()
	_manager.name = "ProductionStationManager"
	add_child(_manager)
	assert(_manager.setup(STATION_RESOURCES))
	print("[PASS] Station interaction test manager initializes with original progression")

	# Each additional station visual is present in the test scene but hidden
	# and non-interactive while its real progression state is locked.
	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		var packed_scene: PackedScene = test_case["scene"] as PackedScene
		var station_data: ProductionStationData = test_case["data"] as ProductionStationData
		var visual: ProductionStationVisual = (
			packed_scene.instantiate() as ProductionStationVisual
		)
		assert(is_instance_valid(visual))
		add_child(visual)
		await get_tree().process_frame

		assert(visual.configure(station_data))
		assert(visual.bind_station_manager(_manager))
		visual.interaction_requested.connect(_on_interaction_requested)
		visual.availability_changed.connect(_on_availability_changed)
		_visuals[station_id] = visual

		assert(not _manager.is_station_unlocked(station_id))
		assert(not visual.visible)
		assert(not visual.is_station_available())
		assert(not visual.is_interaction_enabled())
		assert(not visual.request_interaction())
		assert(visual.collision_layer == 0)
		assert(not visual.input_pickable)
		assert((visual.get_node("InteractionShape") as CollisionShape2D).disabled)
		print("[PASS] %s stays hidden and rejects interaction while locked" % station_id)

	assert(_interaction_events.is_empty())
	print("[PASS] Locked station taps do not emit interaction events")

	# Unlocking is simulated only for this test fixture. The real Resource
	# progression is not modified and the game still starts with Drink Counter.
	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		var visual: ProductionStationVisual = _visuals[station_id]
		assert(_manager.set_station_unlocked(station_id, true))
		assert(visual.visible)
		assert(visual.is_station_available())
		assert(visual.is_interaction_enabled())
		assert(visual.collision_layer == ProductionStationVisual.INTERACTION_COLLISION_LAYER)
		assert(visual.input_pickable)
		assert(not (visual.get_node("InteractionShape") as CollisionShape2D).disabled)
		var center_viewport_position: Vector2 = (
			visual.get_global_transform_with_canvas() * Vector2.ZERO
		)
		assert(visual.contains_viewport_position(center_viewport_position))
		var pointer_event := InputEventMouseButton.new()
		pointer_event.button_index = MOUSE_BUTTON_LEFT
		pointer_event.pressed = true
		pointer_event.position = center_viewport_position
		var interaction_count_before: int = _interaction_events.size()
		visual._unhandled_input(pointer_event)
		assert(_interaction_events.size() == interaction_count_before + 1)
		assert(_interaction_events.back() == station_id)
		var outside_viewport_position: Vector2 = (
			visual.get_global_transform_with_canvas() * Vector2(300.0, 300.0)
		)
		assert(not visual.contains_viewport_position(outside_viewport_position))
		assert(_availability_events.has("%s:true" % station_id))
		print("[PASS] %s becomes visible, tappable, and has transformed pointer bounds only after unlock" % station_id)

	# An available idle station can be selected, but tapping it does not pull
	# an unrelated customer's order or start a different production line.
	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		var visual: ProductionStationVisual = _visuals[station_id]
		assert(not _manager.get_station(station_id).is_cooking())
		assert(visual.request_interaction())
		assert(_interaction_events.has(station_id))
		assert(not _manager.get_station(station_id).is_cooking())
	print("[PASS] Idle station interaction does not start an unrelated order")

	# Start one long order at each station to make tap acceleration measurable.
	var order_index: int = 1
	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		var product_id: String = str(test_case["product_id"])
		assert(_manager.route_order(_make_order(
			station_id,
			order_index,
			product_id,
			20.0
		)))
		assert(_manager.get_station(station_id).is_cooking())
		order_index += 1

	# A tap on one visual accelerates only its matching station.
	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		var visual: ProductionStationVisual = _visuals[station_id]
		var progress_before: Dictionary = {}
		for other_case in VISUAL_CASES:
			var other_station_id: String = str(other_case["station_id"])
			progress_before[other_station_id] = (
				_manager.get_station(other_station_id).get_progress()
			)

		assert(visual.request_interaction())
		for other_case in VISUAL_CASES:
			var other_station_id: String = str(other_case["station_id"])
			var current_progress: float = (
				_manager.get_station(other_station_id).get_progress()
			)
			if other_station_id == station_id:
				assert(current_progress > float(progress_before[other_station_id]))
			else:
				assert(is_equal_approx(
					current_progress,
					float(progress_before[other_station_id])
				))
		print("[PASS] %s tap accelerates only its own production station" % station_id)

	# Busy facilities cannot be locked; their visuals must remain usable.
	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		var visual: ProductionStationVisual = _visuals[station_id]
		assert(not _manager.set_station_unlocked(station_id, false))
		assert(visual.visible)
		assert(visual.is_interaction_enabled())
	print("[PASS] Busy stations cannot be hidden by an invalid lock transition")

	# Finish the fixture orders and verify that a now-idle station can be locked.
	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		for _tap_index in range(45):
			if not _manager.get_station(station_id).is_cooking():
				break
			assert(_manager.accelerate_station(station_id))
		assert(not _manager.get_station(station_id).is_cooking())
		assert(_manager.set_station_unlocked(station_id, false))
		var visual: ProductionStationVisual = _visuals[station_id]
		assert(not visual.visible)
		assert(not visual.is_interaction_enabled())
		assert(not visual.request_interaction())
		print("[PASS] %s becomes hidden and non-interactive after being locked" % station_id)

	# Existing Level 1 FoodCart remains the visible primary interaction surface.
	var food_cart: FoodCart = FOOD_CART_SCENE.instantiate() as FoodCart
	assert(is_instance_valid(food_cart))
	add_child(food_cart)
	await get_tree().process_frame
	var cart_shape: CollisionShape2D = food_cart.get_node("CollisionShape2D") as CollisionShape2D
	assert(not cart_shape.disabled)
	assert(food_cart.collision_layer != 0)
	assert(food_cart.input_pickable)
	print("[PASS] Existing Level 1 FoodCart interaction remains enabled")

	assert(_manager.is_station_unlocked("drink_counter"))
	assert(_manager.get_unlocked_station_ids() == ["drink_counter"])
	assert(_manager.get_total_active_stations() == 0)
	assert(_manager.get_total_queued_orders() == 0)
	print("[PASS] Test-only unlocks do not alter the original station Resource progression")
	print("[SUCCESS] All ProductionStationInteraction tests passed!")


func _make_order(
	station_id: String,
	order_id: int,
	product_id: String,
	cooking_duration: float
) -> Dictionary:
	return {
		"session_id": "production-station-interaction-test",
		"order_id": order_id,
		"customer_id": order_id,
		"product_id": product_id,
		"product_name": product_id.replace("_", " ").capitalize(),
		"sale_price": 5000,
		"cooking_duration": cooking_duration,
		"production_station_id": station_id,
		"status": "waiting"
	}


func _on_interaction_requested(station_id: String) -> void:
	_interaction_events.append(station_id)


func _on_availability_changed(
	station_id: String,
	is_available: bool
) -> void:
	_availability_events.append("%s:%s" % [station_id, str(is_available)])

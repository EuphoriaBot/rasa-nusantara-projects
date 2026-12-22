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
		"product_id": "pisang_goreng",
		"product_name": "Pisang Goreng",
		"action_label": "MENGGORENG",
		"duration": 8.0
	},
	{
		"station_id": "stove",
		"scene": preload("res://scenes/warung/stations/stove_station_visual.tscn"),
		"data": preload("res://data/stations/stove.tres"),
		"product_id": "nasi_goreng",
		"product_name": "Nasi Goreng",
		"action_label": "MEMASAK",
		"duration": 8.0
	},
	{
		"station_id": "boiling_pot",
		"scene": preload("res://scenes/warung/stations/boiling_pot_station_visual.tscn"),
		"data": preload("res://data/stations/boiling_pot.tres"),
		"product_id": "bakso",
		"product_name": "Bakso",
		"action_label": "MEREBUS",
		"duration": 8.0
	},
	{
		"station_id": "grill",
		"scene": preload("res://scenes/warung/stations/grill_station_visual.tscn"),
		"data": preload("res://data/stations/grill.tres"),
		"product_id": "sate_lilit",
		"product_name": "Sate Lilit",
		"action_label": "MEMANGGANG",
		"duration": 8.0
	}
]

const FOOD_CART_SCENE: PackedScene = preload(
	"res://scenes/warung/food_cart.tscn"
)

var _manager: ProductionStationManager
var _visuals: Dictionary = {}
var _next_order_id: int = 1


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	_manager = ProductionStationManager.new()
	_manager.name = "ProductionStationManager"
	add_child(_manager)

	assert(_manager.setup(STATION_RESOURCES))
	print("[PASS] Progress visual test manager initializes with original station progression")

	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		var packed_scene: PackedScene = test_case["scene"] as PackedScene
		var station_data: ProductionStationData = (
			test_case["data"] as ProductionStationData
		)
		var visual: ProductionStationVisual = (
			packed_scene.instantiate() as ProductionStationVisual
		)

		assert(is_instance_valid(visual))
		add_child(visual)
		await get_tree().process_frame

		assert(visual.configure(station_data))
		assert(visual.bind_station_manager(_manager))
		_visuals[station_id] = visual

		assert(not visual.is_station_available())
		assert(not visual.visible)
		assert(not visual.get_node("VisualRoot/ProductionStatus/StatusPanel").visible)
		print("[PASS] %s progress panel stays hidden while station is locked" % station_id)

		assert(_manager.set_station_unlocked(station_id, true))
		assert(visual.is_station_available())
		assert(visual.visible)
		assert(visual.get_node("VisualRoot/ProductionStatus/StatusPanel").visible)

		var state_label: Label = visual.get_node(
			"VisualRoot/ProductionStatus/StatusPanel/StateLabel"
		) as Label
		assert(state_label.text == "SIAP")
		print("[PASS] %s shows ready state when unlocked and idle" % station_id)

	# Route one order to every visual station. They must all display their own
	# current product and their own progress independently.
	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		var order: Dictionary = _make_order(
			station_id,
			str(test_case["product_id"]),
			str(test_case["product_name"]),
			float(test_case["duration"])
		)
		assert(_manager.route_order(order))

		var visual: ProductionStationVisual = _visuals[station_id]
		var status_panel: Panel = visual.get_node(
			"VisualRoot/ProductionStatus/StatusPanel"
		) as Panel
		var state_label: Label = status_panel.get_node("StateLabel") as Label
		var order_label: Label = status_panel.get_node("OrderLabel") as Label
		var progress_bar: ProgressBar = status_panel.get_node("ProgressBar") as ProgressBar
		var progress_value: Label = status_panel.get_node("ProgressValue") as Label

		assert(progress_bar.visible)
		assert(order_label.visible)
		assert(order_label.text == str(test_case["product_name"]).to_upper())
		assert(state_label.text == str(test_case["action_label"]))
		assert(progress_value.visible)
		print("[PASS] %s shows its active product, cooking state, and progress bar" % station_id)

	# Queue a second order at the fryer while the first is cooking.
	var fryer_order: Dictionary = _make_order(
		"fryer",
		"pisang_goreng",
		"Pisang Goreng Kedua",
		5.0
	)
	assert(_manager.route_order(fryer_order))

	var fryer_visual: ProductionStationVisual = _visuals["fryer"]
	var fryer_queue_label: Label = fryer_visual.get_node(
		"VisualRoot/ProductionStatus/StatusPanel/QueueLabel"
	) as Label
	assert(fryer_queue_label.visible)
	assert(fryer_queue_label.text == "ANTREAN: 1")
	print("[PASS] Queued orders are displayed on the matching station")

	# A tap updates only the selected station's progress presentation.
	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		var visual: ProductionStationVisual = _visuals[station_id]
		var progress_before: Dictionary = {}

		for other_case in VISUAL_CASES:
			var other_station_id: String = str(other_case["station_id"])
			var other_visual: ProductionStationVisual = _visuals[other_station_id]
			var other_bar: ProgressBar = other_visual.get_node(
				"VisualRoot/ProductionStatus/StatusPanel/ProgressBar"
			) as ProgressBar
			progress_before[other_station_id] = other_bar.value

		assert(visual.request_interaction())

		for other_case in VISUAL_CASES:
			var other_station_id: String = str(other_case["station_id"])
			var other_visual: ProductionStationVisual = _visuals[other_station_id]
			var other_bar: ProgressBar = other_visual.get_node(
				"VisualRoot/ProductionStatus/StatusPanel/ProgressBar"
			) as ProgressBar
			if other_station_id == station_id:
				assert(other_bar.value > float(progress_before[other_station_id]))
			else:
				assert(is_equal_approx(
					other_bar.value,
					float(progress_before[other_station_id])
				))
		print("[PASS] %s progress display responds only to its own station tap" % station_id)

	# Complete all active and queued work. The Fryer must process its second
	# order without hiding its status panel between orders.
	for test_case in VISUAL_CASES:
		var station_id: String = str(test_case["station_id"])
		var station: ProductionStation = _manager.get_station(station_id)
		var safety_counter: int = 0

		while station.has_pending_orders() and safety_counter < 60:
			assert(station.is_cooking())
			assert(_manager.accelerate_station(station_id))
			safety_counter += 1

		assert(not station.has_pending_orders())
		assert(not station.is_cooking())

		var visual: ProductionStationVisual = _visuals[station_id]
		var status_panel: Panel = visual.get_node(
			"VisualRoot/ProductionStatus/StatusPanel"
		) as Panel
		var state_label: Label = status_panel.get_node("StateLabel") as Label
		var order_label: Label = status_panel.get_node("OrderLabel") as Label
		var progress_bar: ProgressBar = status_panel.get_node("ProgressBar") as ProgressBar
		var progress_value: Label = status_panel.get_node("ProgressValue") as Label
		var queue_label: Label = status_panel.get_node("QueueLabel") as Label

		assert(not progress_bar.visible)
		assert(not progress_value.visible)
		assert(not order_label.visible)
		assert(not queue_label.visible)
		assert(state_label.text == "SIAP")
		print("[PASS] %s returns to ready presentation after all orders finish" % station_id)

	# The Level 1 cart already owns the Drink Counter progress display. Keep
	# verifying that its existing progress bar responds to the same 0..1 value.
	var food_cart: FoodCart = FOOD_CART_SCENE.instantiate() as FoodCart
	assert(is_instance_valid(food_cart))
	add_child(food_cart)
	await get_tree().process_frame

	food_cart.set_cooking_active(true)
	food_cart.set_cooking_progress(0.42)
	var cart_progress: ProgressBar = food_cart.get_node(
		"CookingProgressBar"
	) as ProgressBar
	assert(cart_progress.visible)
	assert(is_equal_approx(cart_progress.value, 0.42))
	food_cart.set_cooking_active(false)
	assert(not cart_progress.visible)
	print("[PASS] Existing Level 1 FoodCart progress bar remains compatible")

	print("[SUCCESS] All ProductionStationProgressVisual tests passed!")


func _make_order(
	station_id: String,
	product_id: String,
	product_name: String,
	cooking_duration: float
) -> Dictionary:
	var order_id: int = _next_order_id
	_next_order_id += 1
	return {
		"session_id": "production-station-progress-visual-test",
		"order_id": order_id,
		"customer_id": order_id,
		"product_id": product_id,
		"product_name": product_name,
		"sale_price": 5000,
		"cooking_duration": cooking_duration,
		"production_station_id": station_id,
		"status": "waiting"
	}

extends Node2D

const STATION_VISUAL_CASES: Array[Dictionary] = [
	{
		"path": "res://scenes/warung/stations/fryer_station_visual.tscn",
		"station_id": "fryer",
		"resource": preload("res://data/stations/fryer.tres")
	},
	{
		"path": "res://scenes/warung/stations/stove_station_visual.tscn",
		"station_id": "stove",
		"resource": preload("res://data/stations/stove.tres")
	},
	{
		"path": "res://scenes/warung/stations/boiling_pot_station_visual.tscn",
		"station_id": "boiling_pot",
		"resource": preload("res://data/stations/boiling_pot.tres")
	},
	{
		"path": "res://scenes/warung/stations/grill_station_visual.tscn",
		"station_id": "grill",
		"resource": preload("res://data/stations/grill.tres")
	}
]

const FOOD_CART_SCENE: PackedScene = preload(
	"res://scenes/warung/food_cart.tscn"
)


func _ready() -> void:
	await _run_tests()


func _run_tests() -> void:
	var seen_station_ids: Dictionary = {}

	for test_case in STATION_VISUAL_CASES:
		var scene_path: String = str(test_case["path"])
		var packed_scene: PackedScene = load(scene_path) as PackedScene
		assert(packed_scene != null)

		var visual: ProductionStationVisual = (
			packed_scene.instantiate() as ProductionStationVisual
		)
		assert(is_instance_valid(visual))
		add_child(visual)
		await get_tree().process_frame

		var expected_station_id: String = str(test_case["station_id"])
		var station_data: ProductionStationData = test_case["resource"]

		assert(visual.get_station_id() == expected_station_id)
		assert(not seen_station_ids.has(visual.get_station_id()))
		seen_station_ids[visual.get_station_id()] = true
		assert(station_data.station_id == expected_station_id)
		assert(visual.configure(station_data))
		assert(visual.get_display_name() == station_data.display_name)

		var station_label: Label = visual.get_node(
			"VisualRoot/StationSign/StationName"
		) as Label
		assert(station_label.text == station_data.display_name.to_upper())

		var polygon_nodes: Array[Node] = visual.find_children(
			"*",
			"Polygon2D",
			true,
			false
		)
		assert(polygon_nodes.size() >= 12)

		var interaction_shape: CollisionShape2D = (
			visual.get_node("InteractionShape") as CollisionShape2D
		)
		assert(interaction_shape.disabled)
		assert(visual.collision_layer == 0)
		assert(not visual.input_pickable)

		print(
			"[PASS] %s visual matches station data and remains non-interactive"
			% expected_station_id
		)
		visual.queue_free()
		await get_tree().process_frame

	assert(seen_station_ids.size() == STATION_VISUAL_CASES.size())
	print("[PASS] Additional station visual identities are unique")

	var food_cart: FoodCart = FOOD_CART_SCENE.instantiate() as FoodCart
	assert(is_instance_valid(food_cart))
	add_child(food_cart)
	await get_tree().process_frame
	assert(food_cart.get_node_or_null("Visual") != null)
	assert(food_cart.get_node_or_null("Visual/TeaContainer") != null)
	assert(food_cart.get_node_or_null("Visual/MenuSign") != null)
	print("[PASS] Existing Level 1 Drink Counter visual remains intact")

	food_cart.queue_free()
	await get_tree().process_frame

	print("[SUCCESS] All ProductionStationVisual tests passed!")

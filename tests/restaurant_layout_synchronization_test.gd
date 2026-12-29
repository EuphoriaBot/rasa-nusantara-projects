extends Node

const LAYOUT_CATALOG: RestaurantLayoutCatalog = preload(
	"res://data/restaurant_layouts/restaurant_layout_catalog.tres"
)
const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const VISUAL_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)
const VISUAL_CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/business_visual_stage_controller.gd"
)
const LAYOUT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_system.gd"
)
const SYNCHRONIZATION_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_synchronization_system.gd"
)
const CUSTOMER_PATH_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_path.tscn"
)
const FOOD_CART_SCENE: PackedScene = preload(
	"res://scenes/warung/food_cart.tscn"
)
const STATION_VISUAL_SCENES: Dictionary = {
	"fryer": preload("res://scenes/warung/stations/fryer_station_visual.tscn"),
	"stove": preload("res://scenes/warung/stations/stove_station_visual.tscn"),
	"boiling_pot": preload("res://scenes/warung/stations/boiling_pot_station_visual.tscn"),
	"grill": preload("res://scenes/warung/stations/grill_station_visual.tscn")
}

const CUSTOMER_SLOT_PATHS: Array[String] = [
	"QueueSlots/QueueSlot1",
	"QueueSlots/QueueSlot2",
	"QueueSlots/QueueSlot3",
	"QueueSlots/QueueSlot4",
	"QueueSlots/QueueSlot5",
	"WaitingSlots/WaitingSlot1",
	"WaitingSlots/WaitingSlot2",
	"WaitingSlots/WaitingSlot3",
	"WaitingSlots/WaitingSlot4",
	"WaitingSlots/WaitingSlot5",
	"WaitingSlots/WaitingSlot6",
	"WaitingSlots/WaitingSlot7",
	"WaitingSlots/WaitingSlot8",
	"WaitingSlots/WaitingSlot9",
	"WaitingSlots/WaitingSlot10",
	"WaitingSlots/WaitingSlot11",
	"WaitingSlots/WaitingSlot12",
	"WaitingSlots/WaitingSlot13",
	"WaitingSlots/WaitingSlot14",
	"WaitingSlots/WaitingSlot15",
	"WaitingSlots/WaitingSlot16",
	"WaitingSlots/WaitingSlot17",
	"WaitingSlots/WaitingSlot18",
	"WaitingSlots/WaitingSlot19",
	"WaitingSlots/WaitingSlot20",
	"WaitingSlots/WaitingSlot21",
	"WaitingSlots/WaitingSlot22",
	"WaitingSlots/WaitingSlot23",
	"WaitingSlots/WaitingSlot24",
	"WaitingSlots/WaitingSlot25"
]
const STATION_IDS: Array[String] = [
	"drink_counter",
	"fryer",
	"stove",
	"boiling_pot",
	"grill"
]

var _passed: int = 0
var _completed_levels: Array[int] = []
var _rejected_setup_reasons: Array[String] = []


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var environment_root := Node2D.new()
	environment_root.name = "SynchronizationTestEnvironment"
	environment_root.position = Vector2(137.0, -84.0)
	environment_root.rotation = deg_to_rad(17.0)
	environment_root.scale = Vector2(1.15, 0.9)
	add_child(environment_root)

	var visual_controller = VISUAL_CONTROLLER_SCRIPT.new()
	visual_controller.name = "SynchronizationTestVisualController"
	add_child(visual_controller)
	assert(visual_controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))
	_pass("Synchronization test initializes with a transformed Level 1 business stage")

	var layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	layout_system.name = "SynchronizationTestLayoutSystem"
	add_child(layout_system)
	assert(layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		visual_controller,
		1
	))
	_pass("Synchronization uses the active runtime restaurant layout")

	var customer_path: Node2D = CUSTOMER_PATH_SCENE.instantiate() as Node2D
	assert(customer_path != null)
	customer_path.position = Vector2(-75.0, 42.0)
	customer_path.rotation = deg_to_rad(-8.0)
	customer_path.scale = Vector2(0.85, 1.1)
	add_child(customer_path)

	var food_cart: Node2D = FOOD_CART_SCENE.instantiate() as Node2D
	assert(food_cart != null)
	food_cart.position = Vector2(400.0, 260.0)
	add_child(food_cart)

	var station_visuals: Dictionary = {}
	for station_id in STATION_VISUAL_SCENES.keys():
		var station_scene: PackedScene = STATION_VISUAL_SCENES[station_id]
		var station_visual: ProductionStationVisual = (
			station_scene.instantiate() as ProductionStationVisual
		)
		assert(station_visual != null)
		station_visual.position = Vector2(500.0, 350.0)
		add_child(station_visual)
		station_visuals[str(station_id)] = station_visual

	var synchronization_system = SYNCHRONIZATION_SYSTEM_SCRIPT.new()
	synchronization_system.name = "TestRestaurantLayoutSynchronizationSystem"
	add_child(synchronization_system)
	synchronization_system.synchronization_completed.connect(
		_on_synchronization_completed
	)
	synchronization_system.setup_rejected.connect(
		_on_setup_rejected
	)

	assert(synchronization_system.setup(
		layout_system,
		visual_controller,
		customer_path,
		food_cart
	))
	assert(synchronization_system.is_initialized())
	assert(synchronization_system.get_last_synchronized_business_level() == 1)
	assert(_completed_levels == [1])
	_pass("Runtime synchronization initializes customer path and station visuals")

	var active_stage: BusinessVisualStage = visual_controller.get_active_stage()
	assert(_transforms_match(customer_path.global_transform, active_stage.global_transform))
	var entrance_marker: Marker2D = customer_path.get_node("EntrancePoint") as Marker2D
	assert(entrance_marker.global_position.distance_to(
		active_stage.get_customer_entrance_anchor().global_position
	) < 0.01)
	_pass("CustomerPath transform and entrance marker follow the active business stage")

	assert(food_cart.global_transform.is_equal_approx(
		active_stage.get_station_anchor("drink_counter").global_transform
	))
	for station_id in station_visuals.keys():
		var visual: ProductionStationVisual = station_visuals[station_id]
		var anchor: Marker2D = active_stage.get_station_anchor(str(station_id))
		assert(visual.global_transform.is_equal_approx(anchor.global_transform))
	_pass("FoodCart and additional station visuals align with their stage anchors")

	_assert_active_layout_markers(layout_system, visual_controller, customer_path)
	_pass("Level 1 customer route and station anchors remain inside the cart grid")

	for level in range(2, 11):
		assert(visual_controller.apply_business_level(level))
		assert(layout_system.get_active_business_level() == level)
		assert(synchronization_system.get_last_synchronized_business_level() == level)
		assert(_completed_levels.back() == level)

		active_stage = visual_controller.get_active_stage()
		assert(_transforms_match(customer_path.global_transform, active_stage.global_transform))
		assert(entrance_marker.global_position.distance_to(
			active_stage.get_customer_entrance_anchor().global_position
		) < 0.01)
		assert(food_cart.global_transform.is_equal_approx(
			active_stage.get_station_anchor("drink_counter").global_transform
		))

		for station_id in station_visuals.keys():
			var visual: ProductionStationVisual = station_visuals[station_id]
			var anchor: Marker2D = active_stage.get_station_anchor(str(station_id))
			assert(visual.global_transform.is_equal_approx(anchor.global_transform))

		_assert_active_layout_markers(
			layout_system,
			visual_controller,
			customer_path
		)

	assert(_completed_levels == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	_pass("Customer paths, reserved customer cells, station zones, and visuals synchronize across Levels 2–10")

	assert(visual_controller.apply_business_level(10))
	assert(_completed_levels == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	_pass("Reapplying the current business stage does not duplicate synchronization events")

	_test_invalid_customer_path(layout_system, visual_controller)

	print("[SUCCESS] All RestaurantLayoutSynchronization tests passed! (%d checks)" % _passed)


func _assert_active_layout_markers(
	layout_system: RestaurantLayoutSystem,
	visual_controller: BusinessVisualStageController,
	customer_path: Node2D
) -> void:
	var profile: RestaurantLayoutProfileData = layout_system.get_active_profile()
	var stage: BusinessVisualStage = visual_controller.get_active_stage()
	assert(profile != null)
	assert(stage != null)

	var seen_customer_cells: Dictionary = {}
	for marker_path in _get_all_customer_slot_paths(profile.business_level >= 10):
		var marker: Marker2D = customer_path.get_node(NodePath(marker_path)) as Marker2D
		assert(marker != null)
		var local_position: Vector2 = stage.to_local(marker.global_position)
		var cell: Vector2i = profile.local_to_cell(local_position)
		assert(profile.is_cell_in_bounds(cell))
		if profile.furniture_placement_enabled:
			assert(profile.is_cell_reserved(cell))
		assert(not seen_customer_cells.has(cell))
		seen_customer_cells[cell] = marker_path

	for station_id in STATION_IDS:
		var station_anchor: Marker2D = stage.get_station_anchor(station_id)
		assert(station_anchor != null)
		var local_position: Vector2 = stage.to_local(station_anchor.global_position)
		var cell: Vector2i = profile.local_to_cell(local_position)
		assert(profile.is_cell_in_bounds(cell))
		if profile.furniture_placement_enabled:
			assert(profile.is_cell_reserved(cell))

		assert(stage.get_employee_anchor(station_id) != null)


func _test_invalid_customer_path(
	layout_system: RestaurantLayoutSystem,
	visual_controller: BusinessVisualStageController
) -> void:
	var invalid_path := Node2D.new()
	invalid_path.name = "InvalidCustomerPath"
	invalid_path.position = Vector2(73.0, 24.0)
	add_child(invalid_path)
	var original_transform: Transform2D = invalid_path.global_transform

	var rejected_system = SYNCHRONIZATION_SYSTEM_SCRIPT.new()
	rejected_system.name = "RejectedSynchronizationSystem"
	add_child(rejected_system)
	rejected_system.setup_rejected.connect(_on_setup_rejected)

	assert(not rejected_system.setup(
		layout_system,
		visual_controller,
		invalid_path
	))
	assert(not rejected_system.is_initialized())
	assert(_rejected_setup_reasons.size() == 1)
	assert(not _rejected_setup_reasons[0].is_empty())
	assert(invalid_path.global_transform.is_equal_approx(original_transform))
	_pass("Missing customer route markers are rejected without partially changing transforms")


func _on_synchronization_completed(
	business_level: int,
	_layout_id: String,
	customer_marker_count: int,
	station_anchor_count: int,
	_station_visual_count: int
) -> void:
	assert(customer_marker_count == _get_all_customer_slot_paths(business_level >= 10).size())
	assert(station_anchor_count == STATION_IDS.size())
	_completed_levels.append(business_level)


func _on_setup_rejected(reason: String) -> void:
	_rejected_setup_reasons.append(reason)


func _get_all_customer_slot_paths(include_expansion_slots: bool = false) -> Array[String]:
	var result: Array[String] = CUSTOMER_SLOT_PATHS.duplicate()
	if include_expansion_slots:
		for slot in range(26, 101):
			result.append("WaitingSlots/WaitingSlot%d" % slot)
	return result


func _transforms_match(first: Transform2D, second: Transform2D) -> bool:
	return (
		first.x.distance_to(second.x) < 0.01
		and first.y.distance_to(second.y) < 0.01
		and first.origin.distance_to(second.origin) < 0.01
	)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

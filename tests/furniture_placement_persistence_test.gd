extends Node

const CUSTOMER_SCENE: PackedScene = preload(
	"res://scenes/customers/customer_system.tscn"
)
const PRODUCTION_DATA: ProductionUpgradeData = preload(
	"res://data/upgrades/production_equipment.tres"
)
const EMPLOYEE_DATA: EmployeeData = preload(
	"res://data/employees/mas_joko.tres"
)
const FURNITURE_CATALOG: FurnitureCatalog = preload(
	"res://data/furniture/furniture_catalog.tres"
)
const LAYOUT_CATALOG: RestaurantLayoutCatalog = preload(
	"res://data/restaurant_layouts/restaurant_layout_catalog.tres"
)
const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const VISUAL_CATALOG: BusinessVisualStageCatalog = preload(
	"res://data/business_visual_stages/business_visual_stage_catalog.tres"
)

const TEST_FURNITURE_ID: String = "small_dining_table"
const TEST_OWNED_COUNT: int = 2
const TEST_PLACEMENT_ID: String = "persisted_small_table_001"

var _passed: int = 0
var _test_path: String = ""
var _original_economy: Dictionary = {}

var _customer_system: CustomerSystem
var _cooking_system: CookingSystem
var _upgrade_system: UpgradeSystem
var _employee_system: EmployeeSystem
var _session: SaveSession

var _environment_root: Node2D
var _visual_controller: BusinessVisualStageController
var _layout_system: RestaurantLayoutSystem
var _occupancy_system: RestaurantLayoutOccupancySystem
var _placement_system: FurniturePlacementSystem
var _inventory_system: FurnitureInventorySystem
var _visual_system: FurnitureVisualInstanceSystem


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_path = "user://furniture_placement_persistence_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	_original_economy = GameState.capture_economy_progress(
		SaveData.create_default()
	)
	assert(not _original_economy.is_empty())
	assert(GameState.restore_economy_progress(SaveData.create_default()))

	_setup_gameplay_dependencies()
	_session = _create_session()
	assert(
		_session.start_session(
			_upgrade_system,
			_employee_system,
			_test_path
		) == OK
	)
	_pass("SaveSession can start before layout-dependent placement systems exist")

	_setup_furniture_runtime()
	assert(GameState.try_advance_business_level(1, 2))
	assert(GameState.try_advance_business_level(2, 3))
	assert(GameState.try_advance_business_level(3, 4))
	assert(GameState.try_advance_business_level(4, 5))
	assert(_visual_controller.apply_business_level(5))
	assert(_layout_system.get_active_business_level() == 5)
	assert(_session.save_now() == OK)
	_pass("Placement persistence uses the active Level 5 restaurant layout")

	assert(_session.attach_furniture_inventory_system(_inventory_system) == OK)
	assert(_session.has_furniture_inventory_system())
	_pass("Furniture inventory is restored before placement data is attached")

	assert(_visual_system.is_initialized())
	assert(
		_session.attach_furniture_placement_system(_placement_system) == OK
	)
	assert(_session.has_furniture_placement_system())
	_pass("Placement persistence attaches after the visual manager is ready")

	# A malformed second record must reject the whole restore before anything
	# is created in occupancy or the visual tree.
	var malformed_snapshot: Array[Dictionary] = [
		{
			"placement_id": "valid_probe_001",
			"furniture_id": TEST_FURNITURE_ID,
			"cell_x": 1,
			"cell_y": 1,
			"rotation_degrees": 0
		},
		{
			"placement_id": "unknown_probe_002",
			"furniture_id": "unknown_furniture",
			"cell_x": 4,
			"cell_y": 1,
			"rotation_degrees": 0
		}
	]
	assert(not _placement_system.restore_placements(malformed_snapshot))
	assert(_placement_system.get_placement_count() == 0)
	assert(_occupancy_system.get_placement_count() == 0)
	assert(_visual_system.get_visual_instance_count() == 0)
	_pass("Malformed placement snapshots are rejected atomically without partial objects")

	assert(_inventory_system.grant_owned(TEST_FURNITURE_ID, TEST_OWNED_COUNT))
	assert(_placement_system.select_furniture(TEST_FURNITURE_ID))
	assert(_placement_system.rotate_selected(true))
	assert(_placement_system.get_selected_rotation_degrees() == 90)
	var initial_cell: Vector2i = _find_valid_selected_cell()
	assert(initial_cell.x >= 0 and initial_cell.y >= 0)
	assert(_placement_system.set_preview_cell(initial_cell))
	var placed_id: String = _placement_system.place_selected(TEST_PLACEMENT_ID)
	assert(placed_id == TEST_PLACEMENT_ID)
	assert(_placement_system.has_placement(TEST_PLACEMENT_ID))
	assert(_occupancy_system.is_placement_valid(TEST_PLACEMENT_ID))
	assert(_visual_system.has_visual_instance(TEST_PLACEMENT_ID))
	_pass("A rotated furniture placement is represented in placement, occupancy, and visual systems")

	var original_footprint: Vector2i = _placement_system.get_placement(
		TEST_PLACEMENT_ID
	).get("footprint_cells", Vector2i.ZERO)
	assert(original_footprint == Vector2i(1, 2))
	var moved_cell: Vector2i = _find_free_move_cell(
		original_footprint,
		initial_cell
	)
	assert(moved_cell.x >= 0 and moved_cell.y >= 0)
	assert(_placement_system.move_placement(TEST_PLACEMENT_ID, moved_cell))
	_pass("Moved furniture keeps its placement ID, rotated footprint, and new grid coordinate")

	var captured_placements: Array[Dictionary] = (
		_placement_system.get_placement_snapshot()
	)
	assert(captured_placements.size() == 1)
	assert(captured_placements[0]["placement_id"] == TEST_PLACEMENT_ID)
	assert(captured_placements[0]["furniture_id"] == TEST_FURNITURE_ID)
	assert(captured_placements[0]["cell_x"] == moved_cell.x)
	assert(captured_placements[0]["cell_y"] == moved_cell.y)
	assert(captured_placements[0]["rotation_degrees"] == 90)
	_pass("Placement snapshot stores stable IDs, grid coordinates, and rotation")

	# Placement and movement signals should queue a save without requiring a
	# manual save button. Wait for deferred save callbacks to finish.
	await get_tree().process_frame
	await get_tree().process_frame
	var autosaved_result: Dictionary = SaveManager.load_game(_test_path)
	assert(autosaved_result["error"] == OK)
	assert(autosaved_result["data"]["furniture"]["placements"].size() == 1)
	assert(autosaved_result["data"]["furniture"]["placements"][0]["cell_x"] == moved_cell.x)
	assert(autosaved_result["data"]["furniture"]["placements"][0]["cell_y"] == moved_cell.y)
	_pass("Placement and movement signals automatically persist the latest grid position")

	assert(_session.save_now() == OK)
	var disk_result: Dictionary = SaveManager.load_game(_test_path)
	assert(disk_result["error"] == OK)
	var disk_snapshot: Dictionary = disk_result["data"]
	assert(disk_snapshot["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(disk_snapshot["furniture"]["placements"].size() == 1)
	assert(disk_snapshot["furniture"]["placements"][0]["cell_x"] == moved_cell.x)
	assert(disk_snapshot["furniture"]["placements"][0]["cell_y"] == moved_cell.y)
	assert(disk_snapshot["furniture"]["placements"][0]["rotation_degrees"] == 90)
	_pass("SaveSession writes furniture placements and station ownership into the current schema")

	# Simulate a fresh runtime by clearing the in-memory objects while retaining
	# the save file, then create a new SaveSession and late-attach both systems.
	_session.queue_free()
	await get_tree().process_frame
	_session = null
	assert(_placement_system.remove_placement(TEST_PLACEMENT_ID))
	assert(_inventory_system.set_owned_count(TEST_FURNITURE_ID, 0))
	assert(_placement_system.get_placement_count() == 0)
	assert(_visual_system.get_visual_instance_count() == 0)

	_session = _create_session()
	assert(
		_session.start_session(
			_upgrade_system,
			_employee_system,
			_test_path
		) == OK
	)
	assert(_session.attach_furniture_inventory_system(_inventory_system) == OK)
	assert(_inventory_system.get_owned_count(TEST_FURNITURE_ID) == TEST_OWNED_COUNT)
	assert(_session.attach_furniture_placement_system(_placement_system) == OK)
	_pass("A fresh SaveSession restores both furniture ownership and placement records")

	var restored: Dictionary = _placement_system.get_placement(TEST_PLACEMENT_ID)
	assert(not restored.is_empty())
	assert(restored["furniture_id"] == TEST_FURNITURE_ID)
	assert(restored["top_left_cell"] == moved_cell)
	assert(restored["rotation_degrees"] == 90)
	assert(restored["footprint_cells"] == Vector2i(1, 2))
	_pass("Restored placement preserves its furniture identity, cell, rotation, and derived footprint")

	assert(_occupancy_system.is_placement_valid(TEST_PLACEMENT_ID))
	assert(_occupancy_system.get_occupied_cells_for(TEST_PLACEMENT_ID).size() == 2)
	assert(_visual_system.has_visual_instance(TEST_PLACEMENT_ID))
	assert(_inventory_system.get_available_count(TEST_FURNITURE_ID) == 1)
	_pass("Restore rebuilds occupancy, visual art, and remaining available stock")

	# Final cleanup restores test-local runtime state and economy.
	_session.queue_free()
	await get_tree().process_frame
	_session = null
	if _placement_system.has_placement(TEST_PLACEMENT_ID):
		_placement_system.remove_placement(TEST_PLACEMENT_ID)
	_inventory_system.set_owned_count(TEST_FURNITURE_ID, 0)
	assert(GameState.restore_economy_progress(_original_economy))
	_cleanup_test_files()

	print("[SUCCESS] All FurniturePlacementPersistence tests passed! (%d checks)" % _passed)


func _setup_gameplay_dependencies() -> void:
	_customer_system = CUSTOMER_SCENE.instantiate() as CustomerSystem
	add_child(_customer_system)
	var arrival_timer: Timer = _customer_system.get_node_or_null("ArrivalTimer") as Timer
	if arrival_timer != null:
		arrival_timer.stop()

	_cooking_system = CookingSystem.new()
	_cooking_system.customer_system = _customer_system
	add_child(_cooking_system)

	_upgrade_system = UpgradeSystem.new()
	_upgrade_system.cooking_system = _cooking_system
	_upgrade_system.production_data = PRODUCTION_DATA
	add_child(_upgrade_system)

	_employee_system = EmployeeSystem.new()
	_employee_system.employee_data = EMPLOYEE_DATA
	add_child(_employee_system)


func _setup_furniture_runtime() -> void:
	_environment_root = Node2D.new()
	_environment_root.name = "FurniturePlacementPersistenceEnvironment"
	add_child(_environment_root)

	_visual_controller = BusinessVisualStageController.new()
	_visual_controller.name = "FurniturePlacementPersistenceStageController"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		_environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = RestaurantLayoutSystem.new()
	_layout_system.name = "FurniturePlacementPersistenceLayoutSystem"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = RestaurantLayoutOccupancySystem.new()
	_occupancy_system.name = "FurniturePlacementPersistenceOccupancySystem"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	_placement_system = FurniturePlacementSystem.new()
	_placement_system.name = "FurniturePlacementPersistencePlacementSystem"
	add_child(_placement_system)
	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))

	_inventory_system = FurnitureInventorySystem.new()
	_inventory_system.name = "FurniturePlacementPersistenceInventorySystem"
	add_child(_inventory_system)
	assert(_inventory_system.setup(FURNITURE_CATALOG, _placement_system))

	_visual_system = FurnitureVisualInstanceSystem.new()
	_visual_system.name = "FurniturePlacementPersistenceVisualSystem"
	_environment_root.add_child(_visual_system)
	assert(_visual_system.setup(
		FURNITURE_CATALOG,
		_placement_system,
		_layout_system,
		_occupancy_system
	))


func _create_session() -> SaveSession:
	var session := SaveSession.new()
	session.autosave_interval = 60.0
	add_child(session)
	return session


func _find_valid_selected_cell() -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var candidate: Vector2i = Vector2i(x, y)
			if _placement_system.can_place_selected_at(candidate):
				return candidate
	return Vector2i(-1, -1)


func _find_free_move_cell(footprint: Vector2i, excluded_cell: Vector2i) -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y - footprint.y + 1):
		for x in range(dimensions.x - footprint.x + 1):
			var candidate: Vector2i = Vector2i(x, y)
			if candidate == excluded_cell:
				continue
			if not _layout_system.can_place_cells(candidate, footprint):
				continue
			if _occupancy_system.can_place(
				"placement_persistence_move_probe",
				candidate,
				footprint
			):
				return candidate
	return Vector2i(-1, -1)


func _cleanup_test_files() -> void:
	for path in [_test_path, _test_path + ".tmp", _test_path + ".bak"]:
		if FileAccess.file_exists(path):
			var remove_error: Error = DirAccess.remove_absolute(
				ProjectSettings.globalize_path(path)
			)
			assert(remove_error == OK)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

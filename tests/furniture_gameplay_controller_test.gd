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
var _purchase_system: FurniturePurchaseSystem
var _preview: FurniturePlacementPreview
var _visual_system: FurnitureVisualInstanceSystem
var _interaction: FurniturePlacementInteraction
var _controller: FurnitureGameplayController
var _inventory_events: Array[Dictionary] = []
var _purchase_events: Array[Dictionary] = []
var _commit_events: Array[Dictionary] = []
var _move_events: Array[Dictionary] = []
var _remove_events: Array[Dictionary] = []


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_path = "user://furniture_gameplay_controller_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	_original_economy = GameState.capture_economy_progress(SaveData.create_default())
	assert(not _original_economy.is_empty())
	assert(_set_test_economy(0, 0, 1))

	_setup_save_dependencies()
	_session = SaveSession.new()
	_session.name = "FurnitureGameplayControllerTestSaveSession"
	_session.autosave_interval = 60.0
	add_child(_session)
	assert(_session.start_session(_upgrade_system, _employee_system, _test_path) == OK)

	_setup_furniture_runtime()

	var invalid_controller := FurnitureGameplayController.new()
	add_child(invalid_controller)
	assert(not invalid_controller.setup(
		null,
		_inventory_system,
		_purchase_system,
		_placement_system,
		_interaction,
		_session
	))
	assert(not invalid_controller.is_initialized())
	invalid_controller.queue_free()
	_pass("Controller rejects missing dependencies without partial initialization")

	_controller = FurnitureGameplayController.new()
	_controller.name = "FurnitureGameplayControllerUnderTest"
	add_child(_controller)
	assert(_controller.setup(
		FURNITURE_CATALOG,
		_inventory_system,
		_purchase_system,
		_placement_system,
		_interaction,
		_session
	))
	assert(_controller.is_initialized())
	_controller.inventory_changed.connect(_on_controller_inventory_changed)
	_controller.purchase_completed.connect(_on_controller_purchase_completed)
	_controller.placement_committed.connect(_on_controller_placement_committed)
	_controller.furniture_moved.connect(_on_controller_furniture_moved)
	_controller.furniture_removed.connect(_on_controller_furniture_removed)
	assert(not _controller.setup(
		FURNITURE_CATALOG,
		_inventory_system,
		_purchase_system,
		_placement_system,
		_interaction,
		_session
	))
	_pass("Controller initializes once after SaveSession and all runtime dependencies are attached")

	var all_rows: Array[Dictionary] = _controller.get_inventory_rows()
	assert(all_rows.size() == FURNITURE_CATALOG.get_furniture_count())
	assert(_controller.get_furniture_ids().size() == all_rows.size())
	assert(_controller.get_furniture_details("missing_furniture").is_empty())
	_pass("Catalog queries expose all furniture rows in deterministic display order")

	var table_details: Dictionary = _controller.get_furniture_details("small_dining_table")
	assert(not table_details.is_empty())
	assert(not bool(table_details.get("is_unlocked", true)))
	assert(table_details.get("required_business_level") == 2)
	assert(table_details.get("owned_count") == 0)
	assert(not _controller.purchase_furniture("small_dining_table", 1))
	_pass("Level 1 details expose locked furniture and reject purchase")

	assert(_set_test_economy(100000, 0, 2))
	assert(_visual_controller.apply_business_level(2))
	var chair_rows: Array[Dictionary] = _controller.get_inventory_rows("chair")
	assert(chair_rows.size() == 1)
	assert(chair_rows[0].get("furniture_id") == "wooden_chair")
	_pass("Category filtering and current business-level unlock state update after expansion")

	var purchase_preview: Dictionary = _controller.get_purchase_preview(
		"small_dining_table",
		2
	)
	assert(bool(purchase_preview.get("can_purchase", false)))
	assert(purchase_preview.get("total_cost") == 60000)
	assert(_controller.purchase_furniture("small_dining_table", 2))
	assert(GameState.get_money() == 40000)
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	assert(_session.capture_progress()["furniture"]["owned_counts"]["small_dining_table"] == 2)
	assert(_inventory_events.size() == 1)
	assert(_purchase_events.size() == 1)
	_pass("Purchase facade charges the exact amount, grants stock, updates the save snapshot, and relays events")

	assert(not _controller.purchase_furniture("small_dining_table", 20))
	assert(not _controller.get_last_action_error().is_empty())
	assert(GameState.get_money() == 40000)
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	_pass("Rejected purchases preserve money and inventory while exposing an action error")

	_controller.set_placement_input_enabled(false)
	assert(not _controller.begin_placement("small_dining_table"))
	assert(
		_controller.get_last_action_error()
		== FurnitureGameplayController.REASON_PLACEMENT_INPUT_BLOCKED
	)
	_pass("Placement start is rejected while a blocking UI owns input")

	_controller.set_placement_input_enabled(true)
	assert(_controller.begin_placement("small_dining_table"))
	assert(bool(_controller.get_interaction_state().get("is_active", false)))
	_controller.set_placement_input_enabled(false)
	assert(not _controller.get_placement_input_enabled())
	_controller.set_placement_input_enabled(true)
	assert(_controller.get_placement_input_enabled())
	assert(_controller.rotate_selected(true))
	var preview_data: Dictionary = _placement_system.get_preview_data()
	assert(preview_data.get("footprint_cells") == Vector2i(1, 2))
	_pass("Placement facade controls selection, rotation, and input availability")

	var valid_cell: Vector2i = _find_valid_cell()
	assert(valid_cell.x >= 0 and valid_cell.y >= 0)
	var placement_id: String = _controller.confirm_placement_at_world_position(
		_layout_system.cell_to_world(valid_cell)
	)
	assert(not placement_id.is_empty())
	assert(_placement_system.has_placement(placement_id))
	assert(_occupancy_system.has_placement(placement_id))
	assert(_visual_system.has_visual_instance(placement_id))
	assert(_inventory_system.get_placed_count("small_dining_table") == 1)
	assert(_inventory_system.get_available_count("small_dining_table") == 1)
	assert(_controller.get_placement_snapshot().size() == 1)
	assert(_commit_events.size() == 1)
	_pass("Confirmed placement synchronizes placement data, occupancy, visuals, inventory, snapshot, and UI event")

	var moved_cell: Vector2i = _find_move_cell(placement_id, valid_cell)
	assert(moved_cell.x >= 0 and moved_cell.y >= 0)
	assert(_controller.move_placement(placement_id, moved_cell))
	assert(_placement_system.get_placement(placement_id).get("top_left_cell") == moved_cell)
	assert(_session.capture_progress()["furniture"]["placements"].size() == 1)
	assert(_move_events.size() == 1)
	_pass("Move facade updates the live layout, persistence snapshot, and UI event")

	assert(_controller.remove_placement(placement_id))
	assert(not _placement_system.has_placement(placement_id))
	assert(not _occupancy_system.has_placement(placement_id))
	assert(not _visual_system.has_visual_instance(placement_id))
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	assert(_inventory_system.get_available_count("small_dining_table") == 2)
	assert(_session.capture_progress()["furniture"]["placements"].is_empty())
	assert(_remove_events.size() == 1)
	_pass("Removal facade releases occupancy and visuals while preserving ownership and relaying its event")

	_controller.cancel_placement()
	assert(not _controller.get_interaction_state().get("is_active", false))
	_pass("Cancel facade safely clears placement mode")

	_session.save_now()
	assert(SaveManager.load_game(_test_path)["error"] == OK)
	_pass("End-to-end furniture runtime changes remain compatible with SaveSession and SaveData")

	await _cleanup_test_state()
	print("[SUCCESS] All FurnitureGameplayController tests passed! (%d checks)" % _passed)


func _setup_save_dependencies() -> void:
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
	_environment_root.name = "FurnitureGameplayControllerEnvironment"
	add_child(_environment_root)

	_visual_controller = BusinessVisualStageController.new()
	_visual_controller.name = "FurnitureGameplayControllerStage"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		_environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = RestaurantLayoutSystem.new()
	_layout_system.name = "FurnitureGameplayControllerLayout"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = RestaurantLayoutOccupancySystem.new()
	_occupancy_system.name = "FurnitureGameplayControllerOccupancy"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	_placement_system = FurniturePlacementSystem.new()
	_placement_system.name = "FurnitureGameplayControllerPlacement"
	add_child(_placement_system)
	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))

	_inventory_system = FurnitureInventorySystem.new()
	_inventory_system.name = "FurnitureGameplayControllerInventory"
	add_child(_inventory_system)
	assert(_inventory_system.setup(FURNITURE_CATALOG, _placement_system))
	assert(_session.attach_furniture_inventory_system(_inventory_system) == OK)

	_purchase_system = FurniturePurchaseSystem.new()
	_purchase_system.name = "FurnitureGameplayControllerPurchase"
	add_child(_purchase_system)
	assert(_purchase_system.setup(FURNITURE_CATALOG, _inventory_system))

	_visual_system = FurnitureVisualInstanceSystem.new()
	_visual_system.name = "FurnitureGameplayControllerVisuals"
	_environment_root.add_child(_visual_system)
	assert(_visual_system.setup(
		FURNITURE_CATALOG,
		_placement_system,
		_layout_system,
		_occupancy_system
	))
	assert(_session.attach_furniture_placement_system(_placement_system) == OK)

	_preview = FurniturePlacementPreview.new()
	_preview.name = "FurnitureGameplayControllerPreview"
	_environment_root.add_child(_preview)
	assert(_preview.setup(_placement_system, _layout_system))

	_interaction = FurniturePlacementInteraction.new()
	_interaction.name = "FurnitureGameplayControllerInteraction"
	add_child(_interaction)
	assert(_interaction.setup(_placement_system, _preview))


func _find_valid_cell() -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell := Vector2i(x, y)
			if _placement_system.can_place_selected_at(cell):
				return cell
	return Vector2i(-1, -1)


func _find_move_cell(placement_id: String, original_cell: Vector2i) -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell := Vector2i(x, y)
			if cell == original_cell:
				continue
			if _occupancy_system.can_move(placement_id, cell):
				return cell
	return Vector2i(-1, -1)


func _set_test_economy(money: int, total_earnings: int, business_level: int) -> bool:
	var snapshot: Dictionary = SaveData.create_default()
	snapshot["economy"]["money"] = money
	snapshot["economy"]["total_earnings"] = total_earnings
	snapshot["business"]["level"] = business_level
	return GameState.restore_economy_progress(snapshot)


func _cleanup_test_state() -> void:
	if _session != null:
		_session.queue_free()
		await get_tree().process_frame
		_session = null
	assert(GameState.restore_economy_progress(_original_economy))
	var paths: Array[String] = [_test_path, _test_path + ".tmp", _test_path + ".bak"]
	for path in paths:
		if FileAccess.file_exists(path):
			assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK)


func _on_controller_inventory_changed(
	furniture_id: String,
	total_owned_count: int,
	placed_count: int,
	available_count: int
) -> void:
	_inventory_events.append({
		"furniture_id": furniture_id,
		"total_owned_count": total_owned_count,
		"placed_count": placed_count,
		"available_count": available_count
	})


func _on_controller_purchase_completed(
	furniture_id: String,
	quantity: int,
	total_cost: int,
	remaining_balance: int,
	new_owned_count: int
) -> void:
	_purchase_events.append({
		"furniture_id": furniture_id,
		"quantity": quantity,
		"total_cost": total_cost,
		"remaining_balance": remaining_balance,
		"new_owned_count": new_owned_count
	})


func _on_controller_placement_committed(
	placement_id: String,
	furniture_id: String,
	remaining_owned_count: int
) -> void:
	_commit_events.append({
		"placement_id": placement_id,
		"furniture_id": furniture_id,
		"remaining_owned_count": remaining_owned_count
	})


func _on_controller_furniture_moved(
	placement_id: String,
	furniture_id: String,
	previous_cell: Vector2i,
	new_cell: Vector2i
) -> void:
	_move_events.append({
		"placement_id": placement_id,
		"furniture_id": furniture_id,
		"previous_cell": previous_cell,
		"new_cell": new_cell
	})


func _on_controller_furniture_removed(placement_id: String, furniture_id: String) -> void:
	_remove_events.append({
		"placement_id": placement_id,
		"furniture_id": furniture_id
	})


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

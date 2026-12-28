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
var _pending_placement_request: String = ""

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
var _visual_system: FurnitureVisualInstanceSystem
var _preview: FurniturePlacementPreview
var _placement_interaction: FurniturePlacementInteraction
var _controller: FurnitureGameplayController
var _move_interaction: FurnitureMoveInteraction

var _store: FurnitureStorePanel
var _placement_panel: FurniturePlacementModePanel
var _management_panel: FurnitureManagementPanel


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_path = "user://furniture_ui_integration_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	_original_economy = GameState.capture_economy_progress(SaveData.create_default())
	assert(not _original_economy.is_empty())
	assert(_set_test_economy(0, 0, 1))

	_setup_save_dependencies()
	_session = SaveSession.new()
	_session.name = "FurnitureUIIntegrationSaveSession"
	_session.autosave_interval = 60.0
	add_child(_session)
	assert(_session.start_session(_upgrade_system, _employee_system, _test_path) == OK)

	_setup_furniture_runtime()
	_setup_ui_panels()
	_pass("Store, placement, management, movement, and persistence panels configure against one runtime controller")

	# Store remains browsable at Level 1, but purchases remain locked.
	_store.open_panel()
	assert(_store.visible)
	assert(_store.select_furniture("small_dining_table"))
	var level_one_preview: Dictionary = _store.get_selected_purchase_preview()
	assert(not bool(level_one_preview.get("can_purchase", true)))
	_pass("Store exposes Level 5 furniture at Level 1 without allowing a premature purchase")
	_store.close_panel()

	assert(_set_test_economy(100000, 0, 5))
	assert(_visual_controller.apply_business_level(5))
	_store.open_panel()
	_store.refresh_store()
	assert(_store.select_furniture("small_dining_table"))
	assert(bool(_store.get_selected_purchase_preview().get("can_purchase", false)))
	_pass("Business expansion refreshes the same store instance and unlocks the selected furniture at Level 5")

	# Purchase confirmation must not charge until the player confirms.
	_store.set_purchase_quantity(2)
	assert(_store.request_purchase_confirmation())
	assert(GameState.get_money() == 100000)
	assert(_inventory_system.get_owned_count("small_dining_table") == 0)
	_pass("Store purchase confirmation previews the complete transaction without charging")

	assert(_store.cancel_purchase_confirmation())
	assert(GameState.get_money() == 100000)
	assert(_inventory_system.get_owned_count("small_dining_table") == 0)
	_pass("Cancelling store confirmation preserves the economy and furniture inventory")

	assert(_store.request_purchase_confirmation())
	assert(_store.confirm_purchase())
	assert(GameState.get_money() == 40000)
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	assert(
		_session.capture_progress()["furniture"]["owned_counts"]["small_dining_table"]
		== 2
	)
	_pass("Confirmed store purchase updates balance, inventory, and the shared save snapshot")

	# Match main.gd: store asks for placement, closes, then placement starts deferred.
	_controller.set_placement_input_enabled(false)
	assert(_store.request_placement_selected())
	assert(not _store.visible)
	await get_tree().process_frame
	await get_tree().process_frame
	assert(_controller.get_interaction_state().get("is_active", false))
	assert(_placement_panel.is_placement_mode_visible())
	assert(_controller.get_interaction_state().get("furniture_id", "") == "small_dining_table")
	_pass("Store-to-placement handoff closes the store and starts the matching placement mode")

	var placement_cell: Vector2i = _find_valid_placement_cell()
	assert(placement_cell.x >= 0 and placement_cell.y >= 0)
	assert(_preview.update_preview_from_world_position(_layout_system.cell_to_world(placement_cell)))
	_placement_panel.refresh_state()
	assert(_placement_panel.is_confirm_enabled())
	var place_button: Button = _placement_panel.find_child(
		"ConfirmPlacementButton",
		true,
		false
	) as Button
	assert(place_button != null)
	place_button.pressed.emit()
	assert(_placement_system.get_placement_count() == 1)
	var first_placement_id: String = _placement_system.get_placement_ids()[0]
	assert(_visual_system.has_visual_instance(first_placement_id))
	assert(_inventory_system.get_placed_count("small_dining_table") == 1)
	assert(_inventory_system.get_available_count("small_dining_table") == 1)
	_pass("Placement UI commits the selected furniture into placement, occupancy, visuals, and inventory")

	_controller.cancel_placement()
	assert(not _placement_panel.is_placement_mode_visible())
	assert(_placement_system.has_placement(first_placement_id))
	_pass("Cancelling the remaining placement session hides its toolbar without removing placed furniture")

	# The management panel now lists and edits the same object created from the store.
	_management_panel.open_panel()
	assert(_management_panel.visible)
	assert(_management_panel.get_row_count() == 1)
	assert(_management_panel.select_placement(first_placement_id))
	assert(_management_panel.get_selected_placement_id() == first_placement_id)
	_pass("Management UI discovers and selects the furniture created through the store flow")

	var original_cell: Vector2i = _placement_system.get_placement(first_placement_id).get(
		"top_left_cell",
		Vector2i(-1, -1)
	)
	assert(_management_panel.begin_move_selected())
	await get_tree().process_frame
	await get_tree().process_frame
	assert(_move_interaction.is_active())
	assert(_management_panel.is_move_mode_active())

	var clockwise_button: Button = _management_panel.find_child(
		"MoveRotateClockwiseButton",
		true,
		false
	) as Button
	assert(clockwise_button != null)
	clockwise_button.pressed.emit()
	assert(int(_move_interaction.get_state().get("rotation_degrees", -1)) == 90)
	assert(_move_interaction.get_state().get("footprint_cells") == Vector2i(1, 2))
	_pass("Management move toolbar rotates the same placed item and updates its footprint")

	var destination_cell: Vector2i = _find_valid_move_cell(first_placement_id, original_cell)
	assert(destination_cell.x >= 0 and destination_cell.y >= 0)
	assert(_move_interaction.update_preview_from_world_position(
		_layout_system.cell_to_world(destination_cell)
	))

	var destination_world: Vector2 = _layout_system.cell_to_world(destination_cell)
	var destination_viewport: Vector2 = get_viewport().get_canvas_transform() * destination_world
	var lock_event := InputEventMouseButton.new()
	lock_event.button_index = MOUSE_BUTTON_LEFT
	lock_event.pressed = true
	lock_event.position = destination_viewport
	_move_interaction._unhandled_input(lock_event)
	assert(bool(_move_interaction.get_state().get("target_locked", false)))
	assert(_move_interaction.get_state().get("target_cell") == destination_cell)

	var save_position_button: Button = _management_panel.find_child(
		"MoveConfirmButton",
		true,
		false
	) as Button
	assert(save_position_button != null)
	var toolbar_button_center: Vector2 = (
		save_position_button.get_global_transform_with_canvas()
		* (save_position_button.size * 0.5)
	)
	var target_before_toolbar: Vector2i = _move_interaction.get_state().get(
		"target_cell",
		Vector2i(-1, -1)
	)
	var toolbar_motion := InputEventMouseMotion.new()
	toolbar_motion.position = toolbar_button_center
	_move_interaction._unhandled_input(toolbar_motion)
	assert(_move_interaction.get_state().get("target_cell") == target_before_toolbar)
	assert(bool(_move_interaction.get_state().get("target_locked", false)))
	_pass("Move click-lock preserves the chosen grid target while the pointer travels to the toolbar")

	save_position_button.pressed.emit()
	assert(not _move_interaction.is_active())
	assert(not _management_panel.is_move_mode_active())
	var moved_record: Dictionary = _placement_system.get_placement(first_placement_id)
	assert(moved_record.get("top_left_cell") == destination_cell)
	assert(int(moved_record.get("rotation_degrees", -1)) == 90)
	assert(moved_record.get("footprint_cells") == Vector2i(1, 2))
	assert(_visual_system.has_visual_instance(first_placement_id))
	var moved_snapshot: Dictionary = _session.capture_progress()
	assert(moved_snapshot["furniture"]["placements"].size() == 1)
	_pass("Confirmed move updates grid, rotation, occupancy, visual, and persisted placement snapshot")

	# Dismantle is reversible: ownership stays the same and available stock returns.
	_management_panel.select_placement(first_placement_id)
	var remove_button: Button = _management_panel.find_child(
		"RemoveFurnitureButton",
		true,
		false
	) as Button
	if remove_button != null:
		remove_button.pressed.emit()
	else:
		_management_panel.call("_on_remove_pressed")
	assert(_management_panel.find_child("ConfirmationBackdrop", true, false).visible)
	_management_panel.cancel_confirmation()
	assert(_placement_system.has_placement(first_placement_id))
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	_pass("Cancelling dismantle confirmation leaves the furniture and ownership untouched")

	_management_panel.select_placement(first_placement_id)
	_management_panel.call("_on_remove_pressed")
	_management_panel.call("_confirm_pending_action")
	assert(not _placement_system.has_placement(first_placement_id))
	assert(not _visual_system.has_visual_instance(first_placement_id))
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	assert(_inventory_system.get_available_count("small_dining_table") == 2)
	_pass("Confirmed dismantle removes occupancy and art while restoring available stock")

	# Reuse the returned copy and sell it to verify the destructive economy path.
	_management_panel.close_panel()
	_controller.set_placement_input_enabled(true)
	assert(_controller.begin_placement("small_dining_table"))
	var sale_placement_cell: Vector2i = _find_valid_placement_cell()
	assert(sale_placement_cell.x >= 0 and sale_placement_cell.y >= 0)
	assert(_preview.update_preview_from_world_position(
		_layout_system.cell_to_world(sale_placement_cell)
	))
	assert(not _controller.confirm_placement().is_empty())
	var sale_placement_id: String = _placement_system.get_placement_ids()[0]
	_controller.cancel_placement()
	_management_panel.open_panel()
	assert(_management_panel.select_placement(sale_placement_id))
	_pass("A dismantled furniture copy can be placed again and selected for resale")

	var balance_before_sale: int = GameState.get_money()
	var owned_before_sale: int = _inventory_system.get_owned_count("small_dining_table")
	var resale_value: int = int(
		_controller.get_sale_preview(sale_placement_id).get("resale_value", 0)
	)
	assert(resale_value > 0)
	_management_panel.call("_on_sell_pressed")
	assert(_management_panel.find_child("ConfirmationBackdrop", true, false).visible)
	_management_panel.cancel_confirmation()
	assert(GameState.get_money() == balance_before_sale)
	assert(_placement_system.has_placement(sale_placement_id))
	_pass("Cancelling resale confirmation preserves money, inventory, and placement")

	_management_panel.select_placement(sale_placement_id)
	_management_panel.call("_on_sell_pressed")
	_management_panel.call("_confirm_pending_action")
	assert(not _placement_system.has_placement(sale_placement_id))
	assert(not _visual_system.has_visual_instance(sale_placement_id))
	assert(GameState.get_money() == balance_before_sale + resale_value)
	assert(_inventory_system.get_owned_count("small_dining_table") == owned_before_sale - 1)
	assert(_inventory_system.get_available_count("small_dining_table") == owned_before_sale - 1)
	_pass("Confirmed resale removes the placed item, credits the balance, and decrements ownership")

	assert(not _controller.sell_placement(sale_placement_id))
	_pass("A sold placement cannot be sold a second time")

	assert(_session.save_now() == OK)
	var disk_result: Dictionary = SaveManager.load_game(_test_path)
	assert(disk_result.get("error", ERR_FILE_CORRUPT) == OK)
	var disk_snapshot: Dictionary = disk_result.get("data", {})
	assert(SaveData.is_valid(disk_snapshot))
	assert(disk_snapshot["furniture"]["placements"].is_empty())
	assert(disk_snapshot["furniture"]["owned_counts"]["small_dining_table"] == 1)
	_pass("End-to-end store, placement, movement, dismantle, and resale state is valid on disk")

	await _cleanup_test_state()
	print("")
	print("[SUCCESS] All FurnitureUIIntegration tests passed! (%d checks)" % _passed)
	print("")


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
	_environment_root.name = "FurnitureUIIntegrationEnvironment"
	add_child(_environment_root)

	_visual_controller = BusinessVisualStageController.new()
	_visual_controller.name = "FurnitureUIIntegrationStage"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		_environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = RestaurantLayoutSystem.new()
	_layout_system.name = "FurnitureUIIntegrationLayout"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = RestaurantLayoutOccupancySystem.new()
	_occupancy_system.name = "FurnitureUIIntegrationOccupancy"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	_placement_system = FurniturePlacementSystem.new()
	_placement_system.name = "FurnitureUIIntegrationPlacement"
	add_child(_placement_system)
	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))

	_inventory_system = FurnitureInventorySystem.new()
	_inventory_system.name = "FurnitureUIIntegrationInventory"
	add_child(_inventory_system)
	assert(_inventory_system.setup(FURNITURE_CATALOG, _placement_system))
	assert(_session.attach_furniture_inventory_system(_inventory_system) == OK)

	_purchase_system = FurniturePurchaseSystem.new()
	_purchase_system.name = "FurnitureUIIntegrationPurchase"
	add_child(_purchase_system)
	assert(_purchase_system.setup(FURNITURE_CATALOG, _inventory_system))

	_visual_system = FurnitureVisualInstanceSystem.new()
	_visual_system.name = "FurnitureUIIntegrationVisuals"
	_environment_root.add_child(_visual_system)
	assert(_visual_system.setup(
		FURNITURE_CATALOG,
		_placement_system,
		_layout_system,
		_occupancy_system
	))
	assert(_session.attach_furniture_placement_system(_placement_system) == OK)

	_preview = FurniturePlacementPreview.new()
	_preview.name = "FurnitureUIIntegrationPreview"
	_environment_root.add_child(_preview)
	assert(_preview.setup(_placement_system, _layout_system))

	_placement_interaction = FurniturePlacementInteraction.new()
	_placement_interaction.name = "FurnitureUIIntegrationPlacementInteraction"
	add_child(_placement_interaction)
	assert(_placement_interaction.setup(_placement_system, _preview))

	_controller = FurnitureGameplayController.new()
	_controller.name = "FurnitureUIIntegrationController"
	add_child(_controller)
	assert(_controller.setup(
		FURNITURE_CATALOG,
		_inventory_system,
		_purchase_system,
		_placement_system,
		_placement_interaction,
		_session
	))

	_move_interaction = FurnitureMoveInteraction.new()
	_move_interaction.name = "FurnitureUIIntegrationMoveInteraction"
	_environment_root.add_child(_move_interaction)
	assert(_move_interaction.setup(
		_controller,
		_placement_system,
		_layout_system,
		_occupancy_system
	))


func _setup_ui_panels() -> void:
	_store = FurnitureStorePanel.new()
	_store.name = "FurnitureUIIntegrationStore"
	add_child(_store)
	assert(_store.configure(_controller))
	_store.placement_requested.connect(_on_store_placement_requested)

	_placement_panel = FurniturePlacementModePanel.new()
	_placement_panel.name = "FurnitureUIIntegrationPlacementPanel"
	add_child(_placement_panel)
	assert(_placement_panel.configure(_controller))

	_management_panel = FurnitureManagementPanel.new()
	_management_panel.name = "FurnitureUIIntegrationManagement"
	add_child(_management_panel)
	assert(_management_panel.configure(_controller, _move_interaction))

	assert(not _store.visible)
	assert(not _placement_panel.visible)
	assert(not _management_panel.visible)


func _on_store_placement_requested(furniture_id: String) -> void:
	_pending_placement_request = furniture_id
	call_deferred("_begin_pending_placement")


func _begin_pending_placement() -> void:
	if not _pending_placement_request.is_empty() and not _store.visible:
		_controller.set_placement_input_enabled(true)
		_controller.begin_placement(_pending_placement_request)
	_pending_placement_request = ""


func _find_valid_placement_cell() -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell := Vector2i(x, y)
			if _placement_system.can_place_selected_at(cell):
				return cell
	return Vector2i(-1, -1)


func _find_valid_move_cell(placement_id: String, original_cell: Vector2i) -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell := Vector2i(x, y)
			if cell == original_cell:
				continue
			var world_position: Vector2 = _layout_system.cell_to_world(cell)
			if not _move_interaction.update_preview_from_world_position(world_position):
				continue
			var viewport_position: Vector2 = (
				get_viewport().get_canvas_transform() * world_position
			)
			if _move_interaction.is_viewport_position_over_tracking_exclusion(viewport_position):
				continue
			var state: Dictionary = _move_interaction.get_state()
			if (
				str(state.get("placement_id", "")) == placement_id
				and state.get("target_cell") == cell
				and bool(state.get("is_valid", false))
			):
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


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

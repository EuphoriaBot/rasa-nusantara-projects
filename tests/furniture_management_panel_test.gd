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
var _visual_system: FurnitureVisualInstanceSystem
var _preview: FurniturePlacementPreview
var _interaction: FurniturePlacementInteraction
var _controller: FurnitureGameplayController
var _move_interaction: FurnitureMoveInteraction
var _panel: FurnitureManagementPanel


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_path = "user://furniture_management_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	_original_economy = GameState.capture_economy_progress(SaveData.create_default())
	assert(not _original_economy.is_empty())
	assert(GameState.restore_economy_progress(SaveData.create_default()))

	_setup_save_dependencies()
	_session = SaveSession.new()
	_session.name = "FurnitureManagementTestSaveSession"
	_session.autosave_interval = 60.0
	add_child(_session)
	assert(_session.start_session(_upgrade_system, _employee_system, _test_path) == OK)

	_setup_furniture_runtime()
	assert(_set_test_economy(100000, 0, 5))
	assert(_visual_controller.apply_business_level(5))
	_pass("Management runtime attaches to the saved Level 5 Warung Tenda")

	assert(_controller.purchase_furniture("small_dining_table", 2))
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	var placement_id: String = _place_one_table()
	assert(not placement_id.is_empty())
	assert(_visual_system.has_visual_instance(placement_id))
	_pass("A purchased furniture item can be listed after it is placed in the restaurant")

	_panel = FurnitureManagementPanel.new()
	_panel.name = "FurnitureManagementPanelUnderTest"
	add_child(_panel)
	assert(not _panel.configure(null, _move_interaction))
	assert(not _panel.is_configured())
	assert(_panel.configure(_controller, _move_interaction))
	assert(_panel.is_configured())
	assert(not _panel.configure(_controller, _move_interaction))
	_pass("Management panel validates dependencies and configures once")

	_panel.open_panel()
	assert(_panel.visible)
	assert(_panel.get_row_count() == 1)
	assert(_panel.select_placement(placement_id))
	assert(_panel.get_selected_placement_id() == placement_id)
	_pass("Management panel lists placed furniture and exposes selected item details")

	var original_cell: Vector2i = _placement_system.get_placement(
		placement_id
	).get("top_left_cell", Vector2i(-1, -1))
	assert(_panel.begin_move_selected())
	assert(_panel.is_move_mode_active())
	assert(_move_interaction.is_active())
	await get_tree().process_frame

	var move_toolbar: Control = _panel.find_child(
		"FurnitureMoveToolbar",
		true,
		false
	) as Control
	assert(move_toolbar != null)
	assert(move_toolbar.mouse_filter == Control.MOUSE_FILTER_STOP)
	assert(not _move_interaction.is_processing())
	var first_toolbar_size: Vector2 = move_toolbar.size
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	assert(first_toolbar_size.y <= 104.0)
	assert(move_toolbar.position.y >= 0.0)
	assert(move_toolbar.position.y + first_toolbar_size.y <= viewport_size.y + 1.0)
	_pass("Move toolbar keeps a fixed compact height and viewport bounds on first activation")

	var toolbar_center_viewport: Vector2 = (
		move_toolbar.get_global_transform_with_canvas() * (move_toolbar.size * 0.5)
	)
	assert(
		_move_interaction.is_viewport_position_over_tracking_exclusion(
			toolbar_center_viewport
		)
	)
	_pass("Move interaction detects the full toolbar area directly in viewport coordinates")

	# A mouse-motion event over the restaurant must update the grid target.
	var move_cell_for_event: Vector2i = _find_move_cell(placement_id, original_cell)
	assert(move_cell_for_event.x >= 0 and move_cell_for_event.y >= 0)
	var event_world_position: Vector2 = _layout_system.cell_to_world(move_cell_for_event)
	var event_viewport_position: Vector2 = (
		get_viewport().get_canvas_transform() * event_world_position
	)
	var world_motion_event := InputEventMouseMotion.new()
	world_motion_event.position = event_viewport_position
	_move_interaction._unhandled_input(world_motion_event)
	assert(_move_interaction.get_state().get("target_cell") == move_cell_for_event)
	assert(bool(_move_interaction.get_state().get("is_valid", false)))
	_pass("Unhandled mouse motion over the restaurant updates the furniture target")

	var rotate_clockwise_button: Button = _panel.find_child(
		"MoveRotateClockwiseButton",
		true,
		false
	) as Button
	var rotate_counter_clockwise_button: Button = _panel.find_child(
		"MoveRotateCounterClockwiseButton",
		true,
		false
	) as Button
	assert(rotate_clockwise_button != null)
	assert(rotate_counter_clockwise_button != null)
	rotate_clockwise_button.emit_signal("pressed")
	assert(int(_move_interaction.get_state().get("rotation_degrees", -1)) == 90)
	assert(
		_move_interaction.get_state().get("footprint_cells", Vector2i.ZERO)
		== Vector2i(1, 2)
	)
	rotate_counter_clockwise_button.emit_signal("pressed")
	assert(int(_move_interaction.get_state().get("rotation_degrees", -1)) == 0)
	rotate_clockwise_button.emit_signal("pressed")
	_pass("Move toolbar rotates placed furniture and recalculates its multi-cell footprint")

	var destination_cell: Vector2i = _find_move_cell(placement_id, original_cell)
	assert(destination_cell.x >= 0 and destination_cell.y >= 0)
	assert(_move_interaction.update_preview_from_world_position(
		_layout_system.cell_to_world(destination_cell)
	))
	assert(_panel.get_move_status_message().contains("POSISI VALID"))

	# Moving the pointer onto the toolbar must freeze the last valid target.
	var target_before_toolbar: Vector2i = _move_interaction.get_state().get(
		"target_cell",
		Vector2i(-1, -1)
	)
	_move_interaction.set_tracking_enabled(false)
	assert(not bool(_move_interaction.get_state().get("tracking_enabled", true)))
	_move_interaction.set_tracking_enabled(true)
	var state_after_toolbar: Dictionary = _move_interaction.get_state()
	assert(bool(state_after_toolbar.get("tracking_enabled", false)))
	assert(state_after_toolbar.get("target_cell") == target_before_toolbar)
	assert(bool(state_after_toolbar.get("is_valid", false)))
	_pass("Move preview preserves the last valid grid cell while pointer tracking pauses for toolbar confirmation")

	var move_confirm_button: Button = _panel.find_child(
		"MoveConfirmButton",
		true,
		false
	) as Button
	assert(move_confirm_button != null)
	var confirm_button_center: Vector2 = (
		move_confirm_button.get_global_transform_with_canvas()
		* (move_confirm_button.size * 0.5)
	)
	var target_before_confirm_hover: Vector2i = _move_interaction.get_state().get(
		"target_cell",
		Vector2i(-1, -1)
	)
	assert(
		_move_interaction.is_viewport_position_over_tracking_exclusion(
			confirm_button_center
		)
	)
	assert(not _move_interaction.update_preview_from_viewport_position(confirm_button_center))
	assert(
		_move_interaction.get_state().get("target_cell") == target_before_confirm_hover
	)
	_pass("Hovering the actual save-position button cannot replace the selected grid target")

	# A real left-click on the restaurant selects and locks the target cell.
	var destination_viewport_position: Vector2 = (
		get_viewport().get_canvas_transform()
		* _layout_system.cell_to_world(destination_cell)
	)
	var select_target_event := InputEventMouseButton.new()
	select_target_event.button_index = MOUSE_BUTTON_LEFT
	select_target_event.pressed = true
	select_target_event.position = destination_viewport_position
	_move_interaction._unhandled_input(select_target_event)
	assert(bool(_move_interaction.get_state().get("target_locked", false)))
	assert(_move_interaction.get_state().get("target_cell") == destination_cell)
	_pass("Left-clicking a valid restaurant cell selects and locks the move destination")

	# A second click on another valid world cell deliberately replaces the target.
	var alternate_cell: Vector2i = _find_move_cell_excluding(
		placement_id,
		original_cell,
		destination_cell
	)
	assert(alternate_cell.x >= 0 and alternate_cell.y >= 0)
	var alternate_viewport_position: Vector2 = (
		get_viewport().get_canvas_transform()
		* _layout_system.cell_to_world(alternate_cell)
	)
	var reselect_target_event := InputEventMouseButton.new()
	reselect_target_event.button_index = MOUSE_BUTTON_LEFT
	reselect_target_event.pressed = true
	reselect_target_event.position = alternate_viewport_position
	_move_interaction._unhandled_input(reselect_target_event)
	destination_cell = alternate_cell
	assert(_move_interaction.get_state().get("target_cell") == destination_cell)
	assert(bool(_move_interaction.get_state().get("target_locked", false)))
	_pass("A second left-click selects a different valid destination before confirmation")

	# Even if a motion event is delivered while moving to the toolbar, the locked
	# destination must not be overwritten by the toolbar's screen position.
	var toolbar_motion_event := InputEventMouseMotion.new()
	toolbar_motion_event.position = confirm_button_center
	_move_interaction._unhandled_input(toolbar_motion_event)
	assert(_move_interaction.get_state().get("target_cell") == destination_cell)
	assert(bool(_move_interaction.get_state().get("is_valid", false)))
	assert(bool(_move_interaction.get_state().get("target_locked", false)))
	_pass("Locked move destination remains unchanged while the pointer travels to the save button")
	move_confirm_button.emit_signal("pressed")
	assert(not _move_interaction.is_active())
	assert(not _panel.is_move_mode_active())
	var moved_record: Dictionary = _placement_system.get_placement(placement_id)
	assert(moved_record.get("top_left_cell") == destination_cell)
	assert(int(moved_record.get("rotation_degrees", 0)) == 90)
	assert(moved_record.get("footprint_cells") == Vector2i(1, 2))
	assert(_visual_system.has_visual_instance(placement_id))
	var moved_snapshot: Array = _session.capture_progress()["furniture"]["placements"]
	assert(moved_snapshot.size() == 1)
	assert(int(moved_snapshot[0].get("rotation_degrees", 0)) == 90)
	_pass("Confirmed movement and rotation synchronize occupancy, visuals, and save persistence")

	var balance_before_cancel: int = GameState.get_money()
	_panel._on_sell_pressed()
	assert(_panel.find_child("ConfirmationBackdrop", true, false).visible)
	_panel.cancel_confirmation()
	assert(GameState.get_money() == balance_before_cancel)
	assert(_placement_system.has_placement(placement_id))
	_pass("Cancelling the sale confirmation does not change money or remove furniture")

	_panel._on_remove_pressed()
	_panel.cancel_confirmation()
	assert(_placement_system.has_placement(placement_id))
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	_panel._on_remove_pressed()
	_panel.call("_confirm_pending_action")
	assert(not _placement_system.has_placement(placement_id))
	assert(not _visual_system.has_visual_instance(placement_id))
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	assert(_inventory_system.get_available_count("small_dining_table") == 2)
	_pass("Confirmed dismantling removes the visual and returns the item to available stock")

	var second_placement_id: String = _place_one_table()
	assert(not second_placement_id.is_empty())
	_panel.refresh()
	assert(_panel.select_placement(second_placement_id))
	var resale_value: int = int(
		_controller.get_sale_preview(second_placement_id).get("resale_value", 0)
	)
	var balance_before_sale: int = GameState.get_money()
	assert(resale_value > 0)
	_panel._on_sell_pressed()
	assert(_panel.find_child("ConfirmationBackdrop", true, false).visible)
	_panel.call("_confirm_pending_action")

	assert(not _placement_system.has_placement(second_placement_id))
	assert(not _visual_system.has_visual_instance(second_placement_id))
	assert(GameState.get_money() == balance_before_sale + resale_value)
	assert(_inventory_system.get_owned_count("small_dining_table") == 1)
	assert(_inventory_system.get_available_count("small_dining_table") == 1)
	assert(
		_session.capture_progress()["furniture"]["owned_counts"]["small_dining_table"]
		== 1
	)
	_pass("Confirmed sale removes the placed item, credits resale value, and persists reduced ownership")

	assert(not bool(_controller.get_sale_preview(second_placement_id).get("can_sell", false)))
	_pass("A removed placement cannot be sold twice")

	assert(_controller.purchase_furniture("potted_plant", 1))
	var plant_placement_id: String = _place_one_furniture("potted_plant")
	assert(not plant_placement_id.is_empty())
	_panel.refresh()
	assert(_panel.select_placement(plant_placement_id))
	assert(_panel.begin_move_selected())
	assert(not _move_interaction.rotate_moving(true))
	assert(int(_move_interaction.get_state().get("rotation_degrees", -1)) == 0)
	_panel.cancel_move_mode()
	assert(_placement_system.has_placement(plant_placement_id))
	_pass("Non-rotatable decorations can move but reject rotation without changing their placement")

	_session.save_now()
	assert(SaveManager.load_game(_test_path)["error"] == OK)
	_pass("Move, dismantle, and sale remain compatible with SaveData and SaveSession")

	await _cleanup_test_state()
	print("")
	print("[SUCCESS] All FurnitureManagementPanel tests passed! (%d checks)" % _passed)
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
	_environment_root.name = "FurnitureManagementEnvironment"
	add_child(_environment_root)

	_visual_controller = BusinessVisualStageController.new()
	_visual_controller.name = "FurnitureManagementStage"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		_environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = RestaurantLayoutSystem.new()
	_layout_system.name = "FurnitureManagementLayout"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = RestaurantLayoutOccupancySystem.new()
	_occupancy_system.name = "FurnitureManagementOccupancy"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	_placement_system = FurniturePlacementSystem.new()
	_placement_system.name = "FurnitureManagementPlacement"
	add_child(_placement_system)
	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))

	_inventory_system = FurnitureInventorySystem.new()
	_inventory_system.name = "FurnitureManagementInventory"
	add_child(_inventory_system)
	assert(_inventory_system.setup(FURNITURE_CATALOG, _placement_system))
	assert(_session.attach_furniture_inventory_system(_inventory_system) == OK)

	_purchase_system = FurniturePurchaseSystem.new()
	_purchase_system.name = "FurnitureManagementPurchase"
	add_child(_purchase_system)
	assert(_purchase_system.setup(FURNITURE_CATALOG, _inventory_system))

	_visual_system = FurnitureVisualInstanceSystem.new()
	_visual_system.name = "FurnitureManagementVisuals"
	_environment_root.add_child(_visual_system)
	assert(_visual_system.setup(
		FURNITURE_CATALOG,
		_placement_system,
		_layout_system,
		_occupancy_system
	))
	assert(_session.attach_furniture_placement_system(_placement_system) == OK)

	_preview = FurniturePlacementPreview.new()
	_preview.name = "FurnitureManagementPlacementPreview"
	_environment_root.add_child(_preview)
	assert(_preview.setup(_placement_system, _layout_system))

	_interaction = FurniturePlacementInteraction.new()
	_interaction.name = "FurnitureManagementPlacementInteraction"
	add_child(_interaction)
	assert(_interaction.setup(_placement_system, _preview))

	_controller = FurnitureGameplayController.new()
	_controller.name = "FurnitureManagementGameplayController"
	add_child(_controller)
	assert(_controller.setup(
		FURNITURE_CATALOG,
		_inventory_system,
		_purchase_system,
		_placement_system,
		_interaction,
		_session
	))

	_move_interaction = FurnitureMoveInteraction.new()
	_move_interaction.name = "FurnitureManagementMoveInteraction"
	_environment_root.add_child(_move_interaction)
	assert(_move_interaction.setup(
		_controller,
		_placement_system,
		_layout_system,
		_occupancy_system
	))


func _place_one_table() -> String:
	return _place_one_furniture("small_dining_table")


func _place_one_furniture(furniture_id: String) -> String:
	if not _controller.begin_placement(furniture_id):
		return ""
	var cell: Vector2i = _find_valid_placement_cell()
	if cell.x < 0 or cell.y < 0:
		_controller.cancel_placement()
		return ""
	_preview.update_preview_from_world_position(_layout_system.cell_to_world(cell))
	return _controller.confirm_placement()


func _find_valid_placement_cell() -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell: Vector2i = Vector2i(x, y)
			if _placement_system.can_place_selected_at(cell):
				return cell
	return Vector2i(-1, -1)


func _find_move_cell(placement_id: String, original_cell: Vector2i) -> Vector2i:
	# Search using the move preview's current footprint. The selected item may
	# have been rotated, while FurniturePlacementSystem still stores its old
	# footprint until the move is confirmed.
	var move_state: Dictionary = _move_interaction.get_state()
	var footprint: Vector2i = move_state.get(
		"footprint_cells",
		Vector2i.ZERO
	)
	if footprint.x <= 0 or footprint.y <= 0:
		return Vector2i(-1, -1)

	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell: Vector2i = Vector2i(x, y)
			if cell == original_cell:
				continue
			if _occupancy_system.can_move_with_footprint(
				placement_id,
				cell,
				footprint
			):
				return cell
	return Vector2i(-1, -1)


func _set_test_economy(money: int, earnings: int, level: int) -> bool:
	var snapshot: Dictionary = SaveData.create_default()
	snapshot["economy"]["money"] = money
	snapshot["economy"]["total_earnings"] = earnings
	snapshot["business"]["level"] = level
	return GameState.restore_economy_progress(snapshot)


func _find_move_cell_excluding(
	placement_id: String,
	original_cell: Vector2i,
	excluded_cell: Vector2i
) -> Vector2i:
	var footprint: Vector2i = _move_interaction.get_state().get(
		"footprint_cells",
		Vector2i.ZERO
	)
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell := Vector2i(x, y)
			if cell == original_cell or cell == excluded_cell:
				continue
			if _occupancy_system.can_move_with_footprint(
				placement_id,
				cell,
				footprint
			):
				return cell
	return Vector2i(-1, -1)


func _cleanup_test_state() -> void:
	_panel.close_panel()
	if _session != null:
		_session.queue_free()
		await get_tree().process_frame
		_session = null
	assert(GameState.restore_economy_progress(_original_economy))
	for path in [_test_path, _test_path + ".tmp", _test_path + ".bak"]:
		if FileAccess.file_exists(path):
			assert(
				DirAccess.remove_absolute(
					ProjectSettings.globalize_path(path)
				) == OK
			)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

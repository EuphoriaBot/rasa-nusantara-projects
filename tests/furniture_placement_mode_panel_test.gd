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
var _panel: FurniturePlacementModePanel


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_path = "user://furniture_placement_mode_%s_%s.json" % [
		OS.get_process_id(),
		Time.get_ticks_usec()
	]
	_original_economy = GameState.capture_economy_progress(SaveData.create_default())
	assert(not _original_economy.is_empty())
	assert(GameState.restore_economy_progress(SaveData.create_default()))

	_setup_save_dependencies()
	_session = SaveSession.new()
	_session.name = "FurniturePlacementModeTestSaveSession"
	_session.autosave_interval = 60.0
	add_child(_session)
	assert(_session.start_session(_upgrade_system, _employee_system, _test_path) == OK)

	_setup_furniture_runtime()

	_panel = FurniturePlacementModePanel.new()
	_panel.name = "FurniturePlacementModePanelUnderTest"
	add_child(_panel)

	assert(not _panel.is_configured())
	assert(not _panel.configure(null))
	_pass("Placement mode panel rejects missing controller without partial configuration")

	assert(_panel.configure(_controller))
	assert(_panel.is_configured())
	assert(not _panel.configure(_controller))
	assert(not _panel.visible)
	_pass("Placement mode panel configures once and remains hidden outside placement mode")

	assert(_inventory_system.grant_owned("small_dining_table", 2))
	assert(not _controller.begin_placement("small_dining_table"))
	assert(not _panel.visible)
	_pass("Level 1 cannot activate placement mode even when furniture is owned")

	assert(_set_test_economy(100000, 0, 2))
	assert(_visual_controller.apply_business_level(2))
	assert(_controller.begin_placement("small_dining_table"))
	assert(_panel.visible)
	_panel.refresh_state()
	assert(_panel.get_selected_title() == "Meja Makan Kecil")
	_pass("Starting placement displays the selected furniture and available stock")

	var rotate_right_button: Button = _panel.find_child(
		"RotateRightButton",
		true,
		false
	) as Button
	var rotate_left_button: Button = _panel.find_child(
		"RotateLeftButton",
		true,
		false
	) as Button
	assert(rotate_right_button != null)
	assert(rotate_left_button != null)
	assert(_panel.is_rotate_enabled())

	rotate_right_button.pressed.emit()
	_panel.refresh_state()
	assert(_placement_system.get_selected_rotation_degrees() == 90)
	assert(_panel.get_rotation_display().contains("90"))
	rotate_left_button.pressed.emit()
	assert(_placement_system.get_selected_rotation_degrees() == 0)
	_pass("Touch rotation buttons update the selected furniture orientation in both directions")

	_controller.set_placement_input_enabled(false)
	_panel.refresh_state()
	assert(not _panel.is_confirm_enabled())
	assert(not _panel.is_rotate_enabled())
	assert(_panel.get_status_message().contains("dijeda"))
	var disabled_confirm_id: String = _controller.confirm_placement()
	assert(disabled_confirm_id.is_empty())
	assert(
		_controller.get_last_action_error()
		== FurnitureGameplayController.REASON_PLACEMENT_INPUT_BLOCKED
	)
	_pass("Blocking UI disables rotate and confirm while preserving a clear paused status")

	_controller.set_placement_input_enabled(true)
	_panel.refresh_state()
	assert(_panel.is_rotate_enabled())

	var outside_world: Vector2 = Vector2(-5000.0, -5000.0)
	assert(not _preview.update_preview_from_world_position(outside_world))
	_panel.refresh_state()
	assert(not _panel.is_confirm_enabled())
	assert(_panel.get_status_message().contains("TIDAK VALID"))
	_pass("Invalid out-of-bounds preview disables the confirm action")

	var valid_cell: Vector2i = _find_valid_cell()
	assert(valid_cell.x >= 0 and valid_cell.y >= 0)
	assert(_preview.update_preview_from_world_position(
		_layout_system.cell_to_world(valid_cell)
	))
	_panel.refresh_state()
	assert(_panel.is_confirm_enabled())
	assert(_panel.get_status_message().contains("POSISI VALID"))
	_pass("Valid grid preview enables the primary placement action and exposes coordinates")

	_panel.find_child("PlacementToolbar", true, false).emit_signal("mouse_entered")
	assert(not _preview.is_mouse_tracking_enabled())
	_panel.find_child("PlacementToolbar", true, false).emit_signal("mouse_exited")
	assert(_preview.is_mouse_tracking_enabled())
	assert(_preview.update_preview_from_world_position(
		_layout_system.cell_to_world(valid_cell)
	))
	_panel.refresh_state()
	assert(_panel.is_confirm_enabled())
	_pass("Pointer hover over the toolbar freezes the world preview and resumes tracking on exit")

	var touch_event := InputEventScreenTouch.new()
	touch_event.pressed = true
	touch_event.position = (
		get_viewport().get_canvas_transform()
		* _layout_system.cell_to_world(valid_cell)
	)
	_interaction.call("_unhandled_input", touch_event)
	assert(not _preview.is_mouse_tracking_enabled())
	assert(
		_placement_system.get_preview_data().get("top_left_cell")
		== valid_cell
	)
	_panel.refresh_state()
	assert(_panel.is_confirm_enabled())
	_pass("Touch input positions the furniture ghost on the tapped restaurant cell without auto-placing")

	var confirm_button: Button = _panel.find_child(
		"ConfirmPlacementButton",
		true,
		false
	) as Button
	assert(confirm_button != null)
	confirm_button.pressed.emit()
	assert(_placement_system.get_placement_count() == 1)
	assert(_inventory_system.get_placed_count("small_dining_table") == 1)
	assert(_inventory_system.get_available_count("small_dining_table") == 1)
	assert(_panel.visible)
	_panel.refresh_state()
	_pass("Confirm button places furniture and keeps the toolbar active while stock remains")

	var cancel_button: Button = _panel.find_child(
		"CancelPlacementButton",
		true,
		false
	) as Button
	assert(cancel_button != null)
	cancel_button.pressed.emit()
	assert(not _panel.visible)
	assert(not bool(_controller.get_interaction_state().get("is_active", false)))
	assert(_placement_system.get_placement_count() == 1)
	_pass("Cancel button exits placement mode without removing placed furniture")

	assert(_controller.begin_placement("small_dining_table"))
	assert(_panel.visible)
	assert(_controller.get_placement_input_enabled())
	_panel.refresh_state()
	assert(not _panel.is_confirm_enabled() or _panel.is_rotate_enabled())
	_controller.cancel_placement()
	assert(not _panel.visible)
	_pass("Placement mode can be reopened and cleanly hidden after programmatic cancellation")

	assert(_inventory_system.grant_owned("potted_plant", 1))
	assert(_controller.begin_placement("potted_plant"))
	_panel.refresh_state()
	assert(not _panel.is_rotate_enabled())
	_pass("Rotation controls stay disabled for catalog items that cannot rotate")
	_controller.cancel_placement()

	await _cleanup_test_state()
	print("")
	print("[SUCCESS] All FurniturePlacementModePanel tests passed! (%d checks)" % _passed)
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
	_environment_root.name = "FurniturePlacementModeEnvironment"
	add_child(_environment_root)

	_visual_controller = BusinessVisualStageController.new()
	_visual_controller.name = "FurniturePlacementModeStage"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		_environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = RestaurantLayoutSystem.new()
	_layout_system.name = "FurniturePlacementModeLayout"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = RestaurantLayoutOccupancySystem.new()
	_occupancy_system.name = "FurniturePlacementModeOccupancy"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	_placement_system = FurniturePlacementSystem.new()
	_placement_system.name = "FurniturePlacementModePlacement"
	add_child(_placement_system)
	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))

	_inventory_system = FurnitureInventorySystem.new()
	_inventory_system.name = "FurniturePlacementModeInventory"
	add_child(_inventory_system)
	assert(_inventory_system.setup(FURNITURE_CATALOG, _placement_system))
	assert(_session.attach_furniture_inventory_system(_inventory_system) == OK)

	_purchase_system = FurniturePurchaseSystem.new()
	_purchase_system.name = "FurniturePlacementModePurchase"
	add_child(_purchase_system)
	assert(_purchase_system.setup(FURNITURE_CATALOG, _inventory_system))

	_visual_system = FurnitureVisualInstanceSystem.new()
	_visual_system.name = "FurniturePlacementModeVisuals"
	_environment_root.add_child(_visual_system)
	assert(_visual_system.setup(
		FURNITURE_CATALOG,
		_placement_system,
		_layout_system,
		_occupancy_system
	))
	assert(_session.attach_furniture_placement_system(_placement_system) == OK)

	_preview = FurniturePlacementPreview.new()
	_preview.name = "FurniturePlacementModePreview"
	_environment_root.add_child(_preview)
	assert(_preview.setup(_placement_system, _layout_system))

	_interaction = FurniturePlacementInteraction.new()
	_interaction.name = "FurniturePlacementModeInteraction"
	add_child(_interaction)
	assert(_interaction.setup(_placement_system, _preview))

	_controller = FurnitureGameplayController.new()
	_controller.name = "FurniturePlacementModeGameplayController"
	add_child(_controller)
	assert(_controller.setup(
		FURNITURE_CATALOG,
		_inventory_system,
		_purchase_system,
		_placement_system,
		_interaction,
		_session
	))


func _find_valid_cell() -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell := Vector2i(x, y)
			if _placement_system.can_place_selected_at(cell):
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
	var paths: Array[String] = [
		_test_path,
		_test_path + ".tmp",
		_test_path + ".bak"
	]
	for path in paths:
		if FileAccess.file_exists(path):
			assert(
				DirAccess.remove_absolute(
					ProjectSettings.globalize_path(path)
				) == OK
			)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

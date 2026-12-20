extends Node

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

const VISUAL_CONTROLLER_SCRIPT: Script = preload(
	"res://scripts/systems/business_visual_stage_controller.gd"
)
const LAYOUT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_system.gd"
)
const OCCUPANCY_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_occupancy_system.gd"
)
const PLACEMENT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_placement_system.gd"
)
const PREVIEW_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_placement_preview.gd"
)
const VISUAL_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_visual_instance_system.gd"
)
const INTERACTION_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_placement_interaction.gd"
)

var _passed: int = 0
var _failure_reasons: Array[String] = []


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var environment_root: Node2D = Node2D.new()
	environment_root.name = "FurniturePlacementInteractionEnvironment"
	add_child(environment_root)

	var visual_controller = VISUAL_CONTROLLER_SCRIPT.new()
	visual_controller.name = "InteractionTestStageController"
	add_child(visual_controller)
	assert(visual_controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	var layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	layout_system.name = "InteractionTestLayoutSystem"
	add_child(layout_system)
	assert(layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		visual_controller,
		1
	))

	var occupancy_system = OCCUPANCY_SYSTEM_SCRIPT.new()
	occupancy_system.name = "InteractionTestOccupancySystem"
	add_child(occupancy_system)
	assert(occupancy_system.setup(layout_system))

	var placement_system = PLACEMENT_SYSTEM_SCRIPT.new()
	placement_system.name = "InteractionTestPlacementSystem"
	add_child(placement_system)
	assert(placement_system.setup(
		FURNITURE_CATALOG,
		layout_system,
		occupancy_system
	))

	var preview = PREVIEW_SCRIPT.new()
	preview.name = "InteractionTestPreview"
	add_child(preview)
	assert(preview.setup(placement_system, layout_system))

	var visual_system = VISUAL_SYSTEM_SCRIPT.new()
	visual_system.name = "InteractionTestVisualSystem"
	environment_root.add_child(visual_system)
	assert(visual_system.setup(
		FURNITURE_CATALOG,
		placement_system,
		layout_system,
		occupancy_system
	))

	var interaction = INTERACTION_SCRIPT.new()
	interaction.name = "FurniturePlacementInteraction"
	add_child(interaction)
	interaction.placement_failed.connect(_on_placement_failed)
	assert(interaction.setup(placement_system, preview))
	assert(interaction.is_initialized())
	_pass("Interaction controller initializes after placement and preview systems")
	assert(not interaction.setup(placement_system, preview))
	_pass("Interaction controller rejects duplicate initialization")

	assert(not interaction.begin_placement("small_dining_table"))
	assert(not interaction.is_interaction_active())
	_pass("Level 1 refuses to start furniture placement")

	assert(visual_controller.apply_business_level(2))
	assert(not interaction.begin_placement("small_dining_table"))
	_pass("Furniture selection is rejected when no owned copy is available")

	assert(placement_system.set_owned_count("small_dining_table", 2))
	assert(interaction.begin_placement("small_dining_table"))
	assert(interaction.is_interaction_active())
	assert(preview.is_mouse_tracking_enabled())
	_pass("Owned furniture selection activates interaction and mouse-tracked preview")

	var initial_rotation: int = placement_system.get_selected_rotation_degrees()
	var rotate_event: InputEventKey = InputEventKey.new()
	rotate_event.pressed = true
	rotate_event.keycode = KEY_R
	interaction._unhandled_input(rotate_event)
	assert(placement_system.get_selected_rotation_degrees() == 90)
	assert(placement_system.get_preview_data().get("footprint_cells") == Vector2i(1, 2))
	assert(initial_rotation == 0)
	_pass("R rotates selected furniture clockwise and updates its footprint")

	var counter_rotate_event: InputEventKey = InputEventKey.new()
	counter_rotate_event.pressed = true
	counter_rotate_event.keycode = KEY_Q
	interaction._unhandled_input(counter_rotate_event)
	assert(placement_system.get_selected_rotation_degrees() == 0)
	assert(placement_system.get_preview_data().get("footprint_cells") == Vector2i(2, 1))
	_pass("Q rotates selected furniture counter-clockwise")

	# Restore the vertical footprint for the remaining placement checks.
	interaction._unhandled_input(rotate_event)
	assert(placement_system.get_selected_rotation_degrees() == 90)

	var reserved_cell: Vector2i = _find_reserved_cell(layout_system)
	assert(reserved_cell.x >= 0)
	var placement_count_before_invalid: int = placement_system.get_placement_count()
	assert(interaction.confirm_placement_at_world_position(
		layout_system.cell_to_world(reserved_cell)
	).is_empty())
	assert(placement_system.get_placement_count() == placement_count_before_invalid)
	assert(_failure_reasons.has(FurniturePlacementSystem.REASON_RESERVED))
	_pass("Invalid reserved-zone click is rejected without changing occupancy")

	var first_cell: Vector2i = _find_valid_cell(placement_system, layout_system)
	assert(first_cell.x >= 0)
	var first_placement_id: String = interaction.confirm_placement_at_world_position(
		layout_system.cell_to_world(first_cell)
	)
	assert(not first_placement_id.is_empty())
	assert(placement_system.has_placement(first_placement_id))
	assert(visual_system.has_visual_instance(first_placement_id))
	assert(interaction.is_interaction_active())
	assert(placement_system.get_available_owned_count("small_dining_table") == 1)
	_pass("Valid click places furniture, creates its visual, and keeps interaction active while stock remains")

	var second_cell: Vector2i = _find_valid_cell(placement_system, layout_system)
	assert(second_cell.x >= 0)
	var second_placement_id: String = interaction.confirm_placement_at_world_position(
		layout_system.cell_to_world(second_cell)
	)
	assert(not second_placement_id.is_empty())
	assert(second_placement_id != first_placement_id)
	assert(placement_system.get_placement_count() == 2)
	assert(not interaction.is_interaction_active())
	assert(not preview.is_mouse_tracking_enabled())
	assert(not placement_system.has_selection())
	_pass("Using the final owned copy automatically exits placement mode")

	assert(placement_system.remove_placement(first_placement_id))
	assert(placement_system.get_available_owned_count("small_dining_table") == 1)
	assert(placement_system.set_owned_count("potted_plant", 1))
	assert(interaction.begin_placement("potted_plant"))
	var right_click_event: InputEventMouseButton = InputEventMouseButton.new()
	right_click_event.pressed = true
	right_click_event.button_index = MOUSE_BUTTON_RIGHT
	interaction._unhandled_input(right_click_event)
	assert(not interaction.is_interaction_active())
	assert(not placement_system.has_selection())
	_pass("Right-click cancels placement and clears selection without removing placed furniture")

	assert(interaction.begin_placement("potted_plant"))
	var escape_event: InputEventKey = InputEventKey.new()
	escape_event.pressed = true
	escape_event.keycode = KEY_ESCAPE
	interaction._unhandled_input(escape_event)
	assert(not interaction.is_interaction_active())
	_pass("Escape cancels the active placement mode")

	assert(placement_system.set_owned_count("potted_plant", 1))
	assert(interaction.begin_placement("potted_plant"))
	interaction.set_input_enabled(false)
	var rotation_before_disabled_input: int = placement_system.get_selected_rotation_degrees()
	var ignored_rotate_event: InputEventKey = InputEventKey.new()
	ignored_rotate_event.pressed = true
	ignored_rotate_event.keycode = KEY_R
	interaction._unhandled_input(ignored_rotate_event)
	assert(placement_system.get_selected_rotation_degrees() == rotation_before_disabled_input)
	assert(interaction.is_interaction_active())
	_pass("Input can be disabled while preserving the active selection")

	interaction.set_input_enabled(true)
	interaction.cancel_placement()
	assert(not interaction.is_interaction_active())
	_pass("Programmatic cancel is available to future UI controls")

	print("[SUCCESS] All FurniturePlacementInteraction tests passed! (%d checks)" % _passed)


func _find_valid_cell(
	placement_system: FurniturePlacementSystem,
	layout_system: RestaurantLayoutSystem
) -> Vector2i:
	var dimensions: Vector2i = layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell: Vector2i = Vector2i(x, y)
			if placement_system.can_place_selected_at(cell):
				return cell
	return Vector2i(-1, -1)


func _find_reserved_cell(layout_system: RestaurantLayoutSystem) -> Vector2i:
	var dimensions: Vector2i = layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell: Vector2i = Vector2i(x, y)
			if layout_system.is_cell_reserved(cell):
				return cell
	return Vector2i(-1, -1)


func _on_placement_failed(_furniture_id: String, reason: String) -> void:
	_failure_reasons.append(reason)


func _pass(description: String) -> void:
	_passed += 1
	print("[PASS] %s" % description)

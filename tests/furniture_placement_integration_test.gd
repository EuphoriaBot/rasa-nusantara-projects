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

const TEST_FURNITURE_ID: String = "small_dining_table"
const TEST_OWNED_COUNT: int = 2

var _passed: int = 0
var _visual_controller: BusinessVisualStageController
var _layout_system: RestaurantLayoutSystem
var _occupancy_system: RestaurantLayoutOccupancySystem
var _placement_system: FurniturePlacementSystem
var _preview: FurniturePlacementPreview
var _visual_system: FurnitureVisualInstanceSystem
var _interaction: FurniturePlacementInteraction


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	assert(FURNITURE_CATALOG != null and FURNITURE_CATALOG.is_valid())
	assert(LAYOUT_CATALOG != null and BUSINESS_CATALOG != null)
	assert(VISUAL_CATALOG != null and VISUAL_CATALOG.is_valid())

	var environment_root: Node2D = Node2D.new()
	environment_root.name = "FurniturePlacementIntegrationEnvironment"
	environment_root.position = Vector2(137.0, -84.0)
	environment_root.rotation = deg_to_rad(17.0)
	environment_root.scale = Vector2(1.15, 0.9)
	add_child(environment_root)

	_visual_controller = VISUAL_CONTROLLER_SCRIPT.new() as BusinessVisualStageController
	_visual_controller.name = "FurniturePlacementIntegrationStageController"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = LAYOUT_SYSTEM_SCRIPT.new() as RestaurantLayoutSystem
	_layout_system.name = "FurniturePlacementIntegrationLayoutSystem"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = OCCUPANCY_SYSTEM_SCRIPT.new() as RestaurantLayoutOccupancySystem
	_occupancy_system.name = "FurniturePlacementIntegrationOccupancySystem"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	_placement_system = PLACEMENT_SYSTEM_SCRIPT.new() as FurniturePlacementSystem
	_placement_system.name = "FurniturePlacementIntegrationPlacementSystem"
	add_child(_placement_system)
	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))
	assert(_placement_system.set_owned_count(TEST_FURNITURE_ID, TEST_OWNED_COUNT))

	_preview = PREVIEW_SCRIPT.new() as FurniturePlacementPreview
	_preview.name = "FurniturePlacementIntegrationPreview"
	add_child(_preview)
	assert(_preview.setup(_placement_system, _layout_system))

	_visual_system = VISUAL_SYSTEM_SCRIPT.new() as FurnitureVisualInstanceSystem
	_visual_system.name = "FurniturePlacementIntegrationVisuals"
	environment_root.add_child(_visual_system)
	assert(_visual_system.setup(
		FURNITURE_CATALOG,
		_placement_system,
		_layout_system,
		_occupancy_system
	))

	_interaction = INTERACTION_SCRIPT.new() as FurniturePlacementInteraction
	_interaction.name = "FurniturePlacementIntegrationInteraction"
	add_child(_interaction)
	assert(_interaction.setup(_placement_system, _preview))
	_pass("All four placement layers initialize together against the real restaurant catalogs")

	assert(_layout_system.get_active_business_level() == 1)
	assert(not _interaction.begin_placement(TEST_FURNITURE_ID))
	assert(not _interaction.is_interaction_active())
	assert(_occupancy_system.get_placement_count() == 0)
	_pass("Level 1 blocks the full placement flow without creating occupancy or visuals")

	assert(_visual_controller.apply_business_level(2))
	assert(_layout_system.get_active_business_level() == 2)
	assert(_interaction.begin_placement(TEST_FURNITURE_ID))
	assert(_interaction.is_interaction_active())
	assert(_preview.is_mouse_tracking_enabled())
	_pass("Upgrading to Level 2 activates owned-furniture selection and preview tracking")

	var reserved_cell: Vector2i = _find_reserved_cell()
	assert(reserved_cell.x >= 0 and reserved_cell.y >= 0)
	var reserved_world_position: Vector2 = _layout_system.cell_to_world(reserved_cell)
	assert(not _preview.update_preview_from_world_position(reserved_world_position))
	assert(_preview.is_preview_visible())
	assert(not bool(_preview.get_preview_state().get("is_valid", true)))
	assert(_interaction.confirm_placement_at_world_position(reserved_world_position).is_empty())
	assert(_occupancy_system.get_placement_count() == 0)
	assert(_visual_system.get_visual_instance_count() == 0)
	assert(
		_interaction.get_last_failure_reason()
		== FurniturePlacementSystem.REASON_RESERVED
	)
	_pass("Invalid reserved-zone preview is rejected before occupancy or visual creation")

	assert(_interaction.rotate_selected(true))
	assert(_placement_system.get_selected_rotation_degrees() == 90)
	assert(
		_placement_system.get_preview_data().get("footprint_cells")
		== Vector2i(1, 2)
	)
	var first_cell: Vector2i = _find_valid_selected_cell()
	assert(first_cell.x >= 0 and first_cell.y >= 0)
	var first_world_position: Vector2 = _layout_system.cell_to_world(first_cell)
	assert(_preview.update_preview_from_world_position(first_world_position))
	assert(_preview.get_preview_state().get("footprint_cells") == Vector2i(1, 2))
	assert(bool(_preview.get_preview_state().get("is_valid", false)))
	_pass("Rotation updates the shared preview footprint and validates a free vertical placement")

	var first_placement_id: String = _interaction.confirm_placement_at_world_position(
		first_world_position
	)
	assert(not first_placement_id.is_empty())
	assert(_placement_system.has_placement(first_placement_id))
	assert(_occupancy_system.has_placement(first_placement_id))
	assert(_occupancy_system.get_occupied_cells_for(first_placement_id).size() == 2)
	assert(_visual_system.has_visual_instance(first_placement_id))
	assert(_visual_system.get_visual_instance_count() == 1)
	assert(_placement_system.get_available_owned_count(TEST_FURNITURE_ID) == 1)
	_pass("One confirmed placement atomically appears in placement data, occupancy, visual, and stock")

	var first_visual: FurnitureVisualInstance = _visual_system.get_visual_instance(
		first_placement_id
	)
	assert(first_visual != null)
	assert(first_visual.get_visual_mode() == "custom_scene")
	assert(first_visual.get_node_or_null("FurnitureArt/Art") is Sprite2D)
	assert(absf(first_visual.rotation_degrees - 90.0) < 0.01)
	assert(first_visual.position.distance_to(
		_expected_visual_center(first_cell, Vector2i(1, 2))
	) < 0.01)
	_pass("Visual instance uses the final pixel-art scene with rotated footprint and expected center")

	var reserved_move_cell: Vector2i = _find_reserved_cell()
	var previous_record: Dictionary = _placement_system.get_placement(first_placement_id)
	var previous_cell: Vector2i = previous_record.get("top_left_cell", Vector2i(-1, -1))
	assert(not _placement_system.move_placement(first_placement_id, reserved_move_cell))
	assert(
		_placement_system.get_placement(first_placement_id).get("top_left_cell")
		== previous_cell
	)
	var moved_cell: Vector2i = _find_clear_cell(
		Vector2i(1, 2),
		previous_cell
	)
	assert(moved_cell.x >= 0 and moved_cell.y >= 0)
	assert(_placement_system.move_placement(first_placement_id, moved_cell))
	assert(_occupancy_system.get_placement(first_placement_id).get("top_left_cell") == moved_cell)
	assert(first_visual.position.distance_to(
		_expected_visual_center(moved_cell, Vector2i(1, 2))
	) < 0.01)
	_pass("Movement rejects blocked destinations and synchronizes both occupancy and existing art")

	assert(_placement_system.remove_placement(first_placement_id))
	assert(not _occupancy_system.has_placement(first_placement_id))
	assert(not _visual_system.has_visual_instance(first_placement_id))
	assert(_placement_system.get_available_owned_count(TEST_FURNITURE_ID) == TEST_OWNED_COUNT)
	_pass("Removal releases footprint cells, deletes its visual, and restores available stock")

	_interaction.cancel_placement()
	assert(not _interaction.is_interaction_active())
	assert(not _placement_system.has_selection())
	assert(not _preview.is_preview_visible())
	_pass("Cancelling placement clears selection and preview without affecting unrelated objects")

	assert(_interaction.begin_placement(TEST_FURNITURE_ID))
	var second_cell: Vector2i = _find_valid_selected_cell()
	assert(second_cell.x >= 0 and second_cell.y >= 0)
	var second_id: String = _interaction.confirm_placement_at_world_position(
		_layout_system.cell_to_world(second_cell)
	)
	assert(not second_id.is_empty())
	assert(_interaction.is_interaction_active())
	assert(_placement_system.get_available_owned_count(TEST_FURNITURE_ID) == 1)

	var third_cell: Vector2i = _find_valid_selected_cell()
	assert(third_cell.x >= 0 and third_cell.y >= 0)
	assert(third_cell != second_cell)
	var third_id: String = _interaction.confirm_placement_at_world_position(
		_layout_system.cell_to_world(third_cell)
	)
	assert(not third_id.is_empty())
	assert(third_id != second_id)
	assert(not _interaction.is_interaction_active())
	assert(not _placement_system.has_selection())
	assert(not _preview.is_mouse_tracking_enabled())
	assert(not _preview.is_preview_visible())
	assert(_placement_system.get_available_owned_count(TEST_FURNITURE_ID) == 0)
	assert(_occupancy_system.get_placement_count() == 2)
	assert(_visual_system.get_visual_instance_count() == 2)
	_pass("Repeated placement consumes stock exactly and automatically exits after the final owned copy")

	assert(_placement_system.remove_placement(second_id))
	assert(_placement_system.remove_placement(third_id))
	assert(_occupancy_system.get_placement_count() == 0)
	assert(_visual_system.get_visual_instance_count() == 0)
	assert(_placement_system.get_available_owned_count(TEST_FURNITURE_ID) == TEST_OWNED_COUNT)
	_pass("Integration cleanup leaves no occupancy or orphan visuals and restores all owned copies")

	print("[SUCCESS] All FurniturePlacementIntegration tests passed! (%d checks)" % _passed)


func _find_valid_selected_cell() -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var candidate: Vector2i = Vector2i(x, y)
			if _placement_system.can_place_selected_at(candidate):
				return candidate
	return Vector2i(-1, -1)


func _find_reserved_cell() -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var candidate: Vector2i = Vector2i(x, y)
			if _layout_system.is_cell_reserved(candidate):
				return candidate
	return Vector2i(-1, -1)


func _find_clear_cell(footprint: Vector2i, excluded_cell: Vector2i) -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y - footprint.y + 1):
		for x in range(dimensions.x - footprint.x + 1):
			var candidate: Vector2i = Vector2i(x, y)
			if candidate == excluded_cell:
				continue
			if not _layout_system.can_place_cells(candidate, footprint):
				continue
			if _occupancy_system.can_place(
				"placement_integration_move_probe",
				candidate,
				footprint
			):
				return candidate
	return Vector2i(-1, -1)


func _expected_visual_center(top_left_cell: Vector2i, footprint: Vector2i) -> Vector2:
	var cell_size: Vector2i = _layout_system.get_cell_size()
	return _layout_system.cell_to_local(top_left_cell) + Vector2(
		float((footprint.x - 1) * cell_size.x) * 0.5,
		float((footprint.y - 1) * cell_size.y) * 0.5
	)


func _pass(description: String) -> void:
	_passed += 1
	print("[PASS] %s" % description)

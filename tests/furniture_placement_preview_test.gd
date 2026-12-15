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

var _passed: int = 0
var _visual_controller: BusinessVisualStageController
var _layout_system: RestaurantLayoutSystem
var _occupancy_system: RestaurantLayoutOccupancySystem
var _placement_system: FurniturePlacementSystem
var _preview: FurniturePlacementPreview


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var environment_root := Node2D.new()
	environment_root.name = "PreviewTestEnvironment"
	environment_root.position = Vector2(137.0, -84.0)
	environment_root.rotation = deg_to_rad(17.0)
	environment_root.scale = Vector2(1.15, 0.9)
	add_child(environment_root)

	_visual_controller = VISUAL_CONTROLLER_SCRIPT.new() as BusinessVisualStageController
	_visual_controller.name = "PreviewTestVisualController"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = LAYOUT_SYSTEM_SCRIPT.new() as RestaurantLayoutSystem
	_layout_system.name = "PreviewTestLayoutSystem"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = OCCUPANCY_SYSTEM_SCRIPT.new() as RestaurantLayoutOccupancySystem
	_occupancy_system.name = "PreviewTestOccupancySystem"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	_placement_system = PLACEMENT_SYSTEM_SCRIPT.new() as FurniturePlacementSystem
	_placement_system.name = "PreviewTestPlacementSystem"
	add_child(_placement_system)
	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))
	assert(_placement_system.set_owned_count("small_dining_table", 2))
	_pass("Preview test initializes against the real furniture and restaurant systems")

	_preview = PREVIEW_SCRIPT.new() as FurniturePlacementPreview
	_preview.name = "FurniturePlacementPreview"
	add_child(_preview)
	assert(not _preview.setup(null, _layout_system))
	assert(not _preview.is_initialized())
	assert(_preview.setup(_placement_system, _layout_system))
	assert(_preview.is_initialized())
	assert(not _preview.setup(_placement_system, _layout_system))
	assert(not _preview.is_preview_visible())
	_pass("Preview renderer validates dependencies and initializes only once")

	assert(not _placement_system.select_furniture("small_dining_table"))
	assert(not _preview.is_preview_visible())
	_pass("Preview remains hidden while Level 1 does not allow furniture placement")

	assert(_visual_controller.apply_business_level(2))
	assert(_placement_system.select_furniture("small_dining_table"))
	var horizontal_cell: Vector2i = _find_free_footprint(Vector2i(2, 1))
	assert(horizontal_cell.x >= 0 and horizontal_cell.y >= 0)
	var horizontal_world_position: Vector2 = _layout_system.cell_to_world(horizontal_cell)
	assert(_preview.update_preview_from_world_position(horizontal_world_position))
	var state: Dictionary = _preview.get_preview_state()
	assert(_preview.is_preview_visible())
	assert(state["furniture_id"] == "small_dining_table")
	assert(state["top_left_cell"] == horizontal_cell)
	assert(state["footprint_cells"] == Vector2i(2, 1))
	assert(state["is_valid"])
	_pass("Valid placement preview snaps to the selected grid cell and reports a valid footprint")

	var preview_rect: Rect2 = _preview.get_preview_rect_local()
	assert(preview_rect.position.is_equal_approx(Vector2(-0.5, -0.5)))
	assert(preview_rect.size.is_equal_approx(Vector2(2.0, 1.0)))
	assert(_preview.global_position.is_equal_approx(horizontal_world_position))
	var expected_x_axis: Vector2 = (
		_layout_system.cell_to_world(horizontal_cell + Vector2i.RIGHT)
		- horizontal_world_position
	)
	assert(_preview.global_transform.x.is_equal_approx(expected_x_axis))
	_pass("Preview bounds and transform follow the grid even when the restaurant stage is rotated and scaled")

	assert(_placement_system.rotate_selected())
	var vertical_cell: Vector2i = _find_free_footprint(Vector2i(1, 2))
	assert(vertical_cell.x >= 0 and vertical_cell.y >= 0)
	var vertical_world_position: Vector2 = _layout_system.cell_to_world(vertical_cell)
	assert(_preview.update_preview_from_world_position(vertical_world_position))
	state = _preview.get_preview_state()
	assert(state["rotation_degrees"] == 90)
	assert(state["footprint_cells"] == Vector2i(1, 2))
	assert(_preview.get_preview_rect_local().size.is_equal_approx(Vector2(1.0, 2.0)))
	_pass("Rotating furniture updates the visible ghost footprint without changing occupancy")

	var reserved_cell: Vector2i = _find_reserved_cell()
	assert(reserved_cell.x >= 0 and reserved_cell.y >= 0)
	assert(not _preview.update_preview_from_world_position(
		_layout_system.cell_to_world(reserved_cell)
	))
	state = _preview.get_preview_state()
	assert(_preview.is_preview_visible())
	assert(not state["is_valid"])
	assert(state["reason"] == FurniturePlacementSystem.REASON_RESERVED)
	_pass("Invalid reserved-zone preview stays visible and is marked invalid")

	assert(not _preview.update_preview_from_world_position(Vector2(-100000.0, -100000.0)))
	state = _preview.get_preview_state()
	assert(_preview.is_preview_visible())
	assert(not state["is_valid"])
	assert(state["reason"] == FurniturePlacementSystem.REASON_OUT_OF_BOUNDS)
	assert(_preview.global_position.is_equal_approx(Vector2(-100000.0, -100000.0)))
	_pass("Out-of-bounds preview follows the pointer instead of jumping to world origin")

	_preview.set_mouse_tracking_enabled(true)
	assert(_preview.is_mouse_tracking_enabled())
	_preview.set_mouse_tracking_enabled(false)
	assert(not _preview.is_mouse_tracking_enabled())
	_pass("Mouse tracking can be enabled and disabled for later placement-input integration")

	_preview.clear_preview()
	assert(not _preview.is_preview_visible())
	assert(_placement_system.has_selection())
	_pass("Clearing the preview hides only its visual and preserves the furniture selection")

	assert(_preview.update_preview_from_world_position(vertical_world_position))
	assert(_preview.is_preview_visible())
	assert(_visual_controller.apply_business_level(3))
	state = _preview.get_preview_state()
	assert(_preview.is_preview_visible())
	assert(state["top_left_cell"] == _layout_system.world_to_cell(vertical_world_position))
	_pass("Preview resynchronizes with the new active layout after a business-stage change")

	_placement_system.clear_selection()
	assert(not _preview.is_preview_visible())
	assert(_preview.get_preview_state().is_empty())
	_pass("Clearing furniture selection automatically hides and resets the ghost")

	print("[SUCCESS] All FurniturePlacementPreview tests passed! (%d checks)" % _passed)


func _find_free_footprint(footprint: Vector2i) -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y - footprint.y + 1):
		for x in range(dimensions.x - footprint.x + 1):
			var candidate: Vector2i = Vector2i(x, y)
			if not _layout_system.can_place_cells(candidate, footprint):
				continue
			var is_free: bool = true
			for cell_y in range(candidate.y, candidate.y + footprint.y):
				for cell_x in range(candidate.x, candidate.x + footprint.x):
					if _occupancy_system.is_cell_occupied(Vector2i(cell_x, cell_y)):
						is_free = false
						break
				if not is_free:
					break
			if is_free:
				return candidate
	return Vector2i(-1, -1)


func _find_reserved_cell() -> Vector2i:
	var profile: RestaurantLayoutProfileData = _layout_system.get_active_profile()
	var zone_groups: Array = [
		profile.reserved_customer_zones,
		profile.reserved_station_zones,
		profile.reserved_structure_zones
	]
	for zones in zone_groups:
		for zone: Rect2 in zones:
			var cell: Vector2i = profile.local_to_cell(zone.get_center())
			if profile.is_cell_in_bounds(cell) and profile.is_cell_reserved(cell):
				return cell
	return Vector2i(-1, -1)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

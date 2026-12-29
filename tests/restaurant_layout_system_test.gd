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

var _passed: int = 0
var _captured_layout_levels: Array[int] = []
var _captured_rejected_levels: Array[int] = []
var _captured_setup_rejections: Array[String] = []


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	assert(LAYOUT_CATALOG.validate_against_business_catalog(
		BUSINESS_CATALOG,
		VISUAL_CATALOG
	).is_empty())

	var environment_root := Node2D.new()
	environment_root.name = "TestBusinessEnvironment"
	environment_root.position = Vector2(137.0, -84.0)
	environment_root.rotation = deg_to_rad(17.0)
	environment_root.scale = Vector2(1.15, 0.9)
	add_child(environment_root)

	var visual_controller = VISUAL_CONTROLLER_SCRIPT.new()
	visual_controller.name = "TestBusinessVisualStageController"
	add_child(visual_controller)
	assert(visual_controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))
	_pass("Test visual controller initializes with the saved Level 1 stage")

	var layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	layout_system.name = "TestRestaurantLayoutSystem"
	add_child(layout_system)
	layout_system.layout_changed.connect(_on_layout_changed)
	layout_system.layout_change_rejected.connect(_on_layout_change_rejected)

	assert(layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		visual_controller,
		1
	))
	assert(layout_system.is_initialized())
	assert(layout_system.get_active_business_level() == 1)
	assert(layout_system.get_active_layout_id() == "cart")
	assert(layout_system.get_active_display_name() == "Gerobak Dorong")
	assert(_captured_layout_levels == [1])
	_pass("Runtime layout system initializes from the saved Level 1 business")

	var level_one_profile: RestaurantLayoutProfileData = (
		layout_system.get_active_profile()
	)
	assert(level_one_profile != null)
	assert(not layout_system.is_furniture_placement_enabled())
	assert(not layout_system.can_place_cells(Vector2i.ZERO, Vector2i.ONE))
	assert(layout_system.get_grid_dimensions() == Vector2i(27, 12))
	_pass("Level 1 keeps furniture placement disabled and exposes its cart grid")

	# Grid coordinates are local to the active business stage, while world
	# helpers account for the stage parent transform.
	var sample_cell := Vector2i(3, 2)
	var sample_local: Vector2 = layout_system.cell_to_local(sample_cell)
	assert(layout_system.local_to_cell(sample_local) == sample_cell)
	var sample_world: Vector2 = layout_system.cell_to_world(sample_cell)
	assert(layout_system.world_to_cell(sample_world) == sample_cell)
	_pass("Local and world grid conversion respect the active stage transform")

	assert(layout_system.is_cell_in_bounds(Vector2i.ZERO))
	assert(not layout_system.is_cell_in_bounds(Vector2i(-1, 0)))
	assert(not layout_system.is_cell_in_bounds(
		layout_system.get_grid_dimensions()
	))
	assert(layout_system.is_cell_reserved(Vector2i(-1, 0)))
	_pass("Runtime grid bounds and out-of-bounds reservation are enforced")

	# The active layout follows the visual stage controller's committed stage
	# changes. Level 2 through Level 10 should update exactly once each.
	for level in range(2, 11):
		assert(visual_controller.apply_business_level(level))
		assert(layout_system.get_active_business_level() == level)
		var profile: RestaurantLayoutProfileData = (
			layout_system.get_active_profile()
		)
		assert(profile != null)
		assert(profile.business_level == level)
		assert(profile.layout_id == visual_controller.get_active_visual_stage_id())
		assert(layout_system.is_furniture_placement_enabled() == (level >= 5))
		assert(layout_system.get_grid_dimensions() == profile.grid_dimensions)
		assert(layout_system.get_grid_bounds() == profile.get_grid_bounds())

	assert(_captured_layout_levels == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	_pass("Layout profile follows every visual stage from Level 2 through Level 10")

	var active_profile: RestaurantLayoutProfileData = (
		layout_system.get_active_profile()
	)
	var placeable_cell: Vector2i = _find_placeable_cell(active_profile)
	assert(placeable_cell.x >= 0 and placeable_cell.y >= 0)
	assert(layout_system.is_cell_in_buildable_zone(placeable_cell))
	assert(not layout_system.is_cell_reserved(placeable_cell))
	assert(layout_system.can_place_cells(placeable_cell, Vector2i.ONE))
	_pass("Runtime layout exposes valid buildable cells for higher business levels")

	var reserved_cell: Vector2i = _find_reserved_cell(active_profile)
	assert(reserved_cell.x >= 0 and reserved_cell.y >= 0)
	assert(layout_system.is_cell_reserved(reserved_cell))
	assert(not layout_system.can_place_cells(reserved_cell, Vector2i.ONE))
	_pass("Customer, station, and structure reservations block furniture placement")

	var isolated_profile: RestaurantLayoutProfileData = (
		layout_system.get_active_profile()
	)
	isolated_profile.grid_dimensions = Vector2i.ONE
	isolated_profile.buildable_zones.clear()
	assert(
		layout_system.get_active_profile().grid_dimensions
		== active_profile.grid_dimensions
	)
	_pass("Runtime profile queries return isolated Resource copies")

	# Applying the same visual level is a no-op for layout notifications.
	assert(visual_controller.apply_business_level(10))
	assert(_captured_layout_levels == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	_pass("Reapplying the active visual stage does not duplicate layout changes")

	# Phase 2 upgrades keep the final restaurant layout; only property chunks grow.
	assert(visual_controller.apply_business_level(11))
	assert(layout_system.apply_business_level(11))
	assert(layout_system.apply_business_level(50))
	assert(layout_system.get_active_business_level() == 10)
	assert(layout_system.get_active_layout_id() == "premium_restaurant")
	assert(_captured_layout_levels == [1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	assert(not layout_system.apply_business_level(51))
	assert(_captured_rejected_levels == [51])
	_pass("Level 11-50 reuse the same restaurant layout while invalid level 51 is rejected")

	_test_invalid_setup(environment_root)

	print("[SUCCESS] All RestaurantLayoutSystem tests passed! (%d checks)" % _passed)


func _test_invalid_setup(_existing_environment: Node2D) -> void:
	var mismatched_environment := Node2D.new()
	mismatched_environment.name = "MismatchedBusinessEnvironment"
	add_child(mismatched_environment)

	var level_two_controller = VISUAL_CONTROLLER_SCRIPT.new()
	level_two_controller.name = "LevelTwoVisualController"
	add_child(level_two_controller)
	assert(level_two_controller.setup(
		mismatched_environment,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		2
	))

	var mismatched_layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	mismatched_layout_system.name = "MismatchedRestaurantLayoutSystem"
	add_child(mismatched_layout_system)
	assert(not mismatched_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		level_two_controller,
		1
	))
	assert(not mismatched_layout_system.is_initialized())
	_pass("Mismatched saved level and visual stage are rejected without partial setup")

	var invalid_catalog := RestaurantLayoutCatalog.new()
	var invalid_layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	invalid_layout_system.name = "InvalidCatalogRestaurantLayoutSystem"
	add_child(invalid_layout_system)
	invalid_layout_system.setup_rejected.connect(_on_setup_rejected)
	assert(not invalid_layout_system.setup(
		invalid_catalog,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		level_two_controller,
		2
	))
	assert(not invalid_layout_system.is_initialized())
	assert(_captured_setup_rejections.size() == 1)
	assert(not _captured_setup_rejections[0].is_empty())
	_pass("Invalid layout catalog is reported through setup rejection without partial initialization")


func _on_setup_rejected(reason: String) -> void:
	_captured_setup_rejections.append(reason)


func _find_placeable_cell(
	profile: RestaurantLayoutProfileData
) -> Vector2i:
	for y in range(profile.grid_dimensions.y):
		for x in range(profile.grid_dimensions.x):
			var cell := Vector2i(x, y)
			if profile.can_place_cells(cell, Vector2i.ONE):
				return cell
	return Vector2i(-1, -1)


func _find_reserved_cell(
	profile: RestaurantLayoutProfileData
) -> Vector2i:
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


func _on_layout_changed(
	business_level: int,
	_layout_id: String,
	_display_name: String
) -> void:
	_captured_layout_levels.append(business_level)


func _on_layout_change_rejected(
	business_level: int,
	_reason: String
) -> void:
	_captured_rejected_levels.append(business_level)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

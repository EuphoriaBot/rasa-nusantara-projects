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

var _passed: int = 0


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var catalog_validation_error: String = LAYOUT_CATALOG.validate_against_business_catalog(
		BUSINESS_CATALOG,
		VISUAL_CATALOG
	)
	assert(catalog_validation_error.is_empty(), catalog_validation_error)
	_pass("Restaurant layout catalog matches all ten business and visual stages")

	assert(LAYOUT_CATALOG.get_profile_count() == 10)
	_pass("Ten layout profiles are registered in contiguous business-level order")

	var level_one: RestaurantLayoutProfileData = (
		LAYOUT_CATALOG.get_profile_for_level(1)
	)
	assert(level_one != null)
	assert(not level_one.furniture_placement_enabled)
	assert(level_one.buildable_zones.is_empty())
	assert(level_one.cell_size == Vector2i(32, 32))
	_pass("Level 1 keeps furniture placement disabled for the original cart business")

	for level in range(5, 11):
		var profile: RestaurantLayoutProfileData = (
			LAYOUT_CATALOG.get_profile_for_level(level)
		)
		assert(profile != null)
		assert(profile.furniture_placement_enabled)
		assert(not profile.buildable_zones.is_empty())
		assert(profile.cell_size == Vector2i(32, 32))
		assert(profile.validate().is_empty())
		_pass("Level %d has valid furniture zones and a 32-unit grid" % level)

	var level_two: RestaurantLayoutProfileData = (
		LAYOUT_CATALOG.get_profile_for_level(5)
	)
	var sample_cell := Vector2i(4, 2)
	var sample_local_position: Vector2 = level_two.cell_to_local(sample_cell)
	assert(level_two.local_to_cell(sample_local_position) == sample_cell)
	_pass("Grid cell-to-local and local-to-cell conversion are reversible")

	assert(level_two.is_cell_in_bounds(Vector2i.ZERO))
	assert(not level_two.is_cell_in_bounds(Vector2i(-1, 0)))
	assert(not level_two.is_cell_in_bounds(
		level_two.grid_dimensions
	))
	_pass("Grid bounds reject negative and out-of-range cells")

	var found_placeable_cell: bool = false
	for y in range(level_two.grid_dimensions.y):
		for x in range(level_two.grid_dimensions.x):
			if level_two.can_place_cells(Vector2i(x, y), Vector2i.ONE):
				found_placeable_cell = true
				break
		if found_placeable_cell:
			break
	assert(found_placeable_cell)
	_pass("Level 5 exposes at least one valid furniture placement cell")

	var found_reserved_customer_cell: bool = false
	for zone in level_two.reserved_customer_zones:
		var center_cell: Vector2i = level_two.local_to_cell(zone.get_center())
		if level_two.is_cell_reserved(center_cell):
			found_reserved_customer_cell = true
			break
	assert(found_reserved_customer_cell)
	_pass("Customer queue and waiting areas reserve their grid cells")

	var found_reserved_station_cell: bool = false
	for zone in level_two.reserved_station_zones:
		var center_cell: Vector2i = level_two.local_to_cell(zone.get_center())
		if level_two.is_cell_reserved(center_cell):
			found_reserved_station_cell = true
			break
	assert(found_reserved_station_cell)
	_pass("Production station footprints reserve their grid cells")

	assert(not level_one.can_place_cells(Vector2i.ZERO, Vector2i.ONE))
	assert(not level_two.can_place_cells(Vector2i.ZERO, Vector2i.ZERO))
	assert(not level_two.can_place_cells(
		Vector2i(level_two.grid_dimensions.x - 1, 0),
		Vector2i(2, 1)
	))
	_pass("Furniture placement rejects locked, empty, and out-of-bounds footprints")

	var isolated_profile: RestaurantLayoutProfileData = (
		LAYOUT_CATALOG.get_profile_for_level(5)
	)
	isolated_profile.grid_dimensions = Vector2i(1, 1)
	isolated_profile.buildable_zones.clear()
	assert(LAYOUT_CATALOG.get_profile_for_level(5).grid_dimensions != Vector2i(1, 1))
	_pass("Layout catalog lookups return isolated Resource copies")

	assert(LAYOUT_CATALOG.get_profile_by_id("restaurant").business_level == 8)
	assert(LAYOUT_CATALOG.get_profile_for_level(99) == null)
	assert(LAYOUT_CATALOG.get_profile_by_id("missing") == null)
	_pass("Layout lookup by level and ID safely handles missing entries")

	_test_invalid_profiles()
	_test_invalid_catalogs()

	print("[SUCCESS] All RestaurantLayoutProfile tests passed! (%d checks)" % _passed)


func _test_invalid_profiles() -> void:
	var invalid_cell := LAYOUT_CATALOG.get_profile_for_level(5)
	invalid_cell.cell_size = Vector2i.ZERO
	assert(not invalid_cell.validate().is_empty())
	_pass("Invalid cell size is rejected")

	var invalid_zone := LAYOUT_CATALOG.get_profile_for_level(5)
	invalid_zone.buildable_zones = [Rect2(10000, 10000, 32, 32)]
	assert(not invalid_zone.validate().is_empty())
	_pass("Buildable zones outside the grid are rejected")

	var unaligned_zone := LAYOUT_CATALOG.get_profile_for_level(5)
	unaligned_zone.buildable_zones = [Rect2(-415, -208, 832, 352)]
	assert(not unaligned_zone.validate().is_empty())
	_pass("Buildable zones that do not align to the grid are rejected")

	var disabled_with_zone := LAYOUT_CATALOG.get_profile_for_level(1)
	disabled_with_zone.buildable_zones = [Rect2(-432, -224, 32, 32)]
	assert(not disabled_with_zone.validate().is_empty())
	_pass("Level 1 cannot expose furniture zones while placement is locked")


func _test_invalid_catalogs() -> void:
	var empty_catalog := RestaurantLayoutCatalog.new()
	assert(not empty_catalog.validate().is_empty())
	_pass("Empty layout catalogs are rejected")

	var duplicate_catalog := RestaurantLayoutCatalog.new()
	duplicate_catalog.profiles = [
		LAYOUT_CATALOG.get_profile_for_level(1),
		LAYOUT_CATALOG.get_profile_for_level(1)
	]
	assert(not duplicate_catalog.validate().is_empty())
	_pass("Duplicate and skipped business layout levels are rejected")

	var mismatch_catalog := RestaurantLayoutCatalog.new()
	mismatch_catalog.profiles = LAYOUT_CATALOG.profiles.duplicate(true)
	mismatch_catalog.profiles[1].layout_id = "street_warung_mismatch"
	assert(not mismatch_catalog.validate_against_business_catalog(
		BUSINESS_CATALOG,
		VISUAL_CATALOG
	).is_empty())
	_pass("Layout IDs that do not match the business stage catalog are rejected")


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

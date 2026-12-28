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
const OCCUPANCY_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_layout_occupancy_system.gd"
)

var _passed: int = 0
var _rejected_ids: Array[String] = []
var _validity_changes: Array[String] = []
var _layout_revalidation_levels: Array[int] = []
var _move_events: int = 0

var _visual_controller: Node
var _layout_system: Node
var _occupancy_system: Node


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var environment_root := Node2D.new()
	environment_root.name = "OccupancyTestEnvironment"
	add_child(environment_root)

	_visual_controller = VISUAL_CONTROLLER_SCRIPT.new()
	_visual_controller.name = "OccupancyTestVisualController"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	_layout_system.name = "OccupancyTestLayoutSystem"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))
	_pass("Occupancy test initializes against the real business layout catalogs")

	var uninitialized_manager: Node = OCCUPANCY_SYSTEM_SCRIPT.new()
	add_child(uninitialized_manager)
	assert(not uninitialized_manager.setup(null))
	assert(not uninitialized_manager.is_initialized())
	_pass("Occupancy manager rejects missing or uninitialized layout dependencies")
	uninitialized_manager.queue_free()

	_occupancy_system = OCCUPANCY_SYSTEM_SCRIPT.new()
	_occupancy_system.name = "RestaurantLayoutOccupancySystem"
	add_child(_occupancy_system)
	_occupancy_system.placement_rejected.connect(_on_placement_rejected)
	_occupancy_system.placement_validity_changed.connect(_on_validity_changed)
	_occupancy_system.layout_revalidated.connect(_on_layout_revalidated)
	_occupancy_system.placement_moved.connect(_on_placement_moved)
	assert(_occupancy_system.setup(_layout_system))
	assert(_occupancy_system.is_initialized())
	_pass("Occupancy manager initializes and subscribes to layout changes")

	# Level 1 is a gerobak. Its profile intentionally disallows furniture.
	assert(_layout_system.get_active_business_level() == 1)
	assert(not _occupancy_system.can_place(
		"level_one_table",
		Vector2i(3, 3),
		Vector2i.ONE
	))
	assert(not _occupancy_system.try_place(
		"level_one_table",
		Vector2i(3, 3),
		Vector2i.ONE
	))
	assert(_occupancy_system.get_placement_count() == 0)
	_pass("Level 1 cart rejects furniture placement without creating occupancy")

	# Level 5 (Warung Tenda) unlocks furniture placement. Occupancy is then tested
	# against the actual profile buildable and reserved zones.
	assert(_visual_controller.apply_business_level(5))
	assert(_layout_system.get_active_business_level() == 5)
	assert(_layout_system.is_furniture_placement_enabled())
	_pass("Occupancy follows the active Level 5 layout")

	var multi_cell: Vector2i = _find_free_footprint(Vector2i(2, 2))
	assert(multi_cell.x >= 0 and multi_cell.y >= 0)
	assert(_occupancy_system.can_place(
		"large_table",
		multi_cell,
		Vector2i(2, 2)
	))
	assert(_occupancy_system.try_place(
		"large_table",
		multi_cell,
		Vector2i(2, 2)
	))
	assert(_occupancy_system.get_placement_count() == 1)
	assert(_occupancy_system.get_active_placement_count() == 1)
	assert(_occupancy_system.get_occupied_cell_count() == 4)
	assert(_occupancy_system.get_occupied_cells_for("large_table").size() == 4)
	for cell in _occupancy_system.get_occupied_cells_for("large_table"):
		assert(_occupancy_system.is_cell_occupied(cell))
		assert(_occupancy_system.get_occupant_at_cell(cell) == "large_table")
	_pass("Multi-cell furniture footprints occupy every covered grid cell")

	var large_table_record: Dictionary = _occupancy_system.get_placement("large_table")
	large_table_record["top_left_cell"] = Vector2i.ZERO
	large_table_record["footprint_cells"] = Vector2i.ONE
	assert(
		_occupancy_system.get_placement("large_table")["top_left_cell"]
		== multi_cell
	)
	_pass("Placement queries return isolated copies of tracked records")

	var overlap_cell: Vector2i = multi_cell + Vector2i(1, 1)
	assert(not _occupancy_system.can_place(
		"overlapping_chair",
		overlap_cell,
		Vector2i.ONE
	))
	assert(not _occupancy_system.try_place(
		"overlapping_chair",
		overlap_cell,
		Vector2i.ONE
	))
	assert(_occupancy_system.get_occupant_at_cell(overlap_cell) == "large_table")
	_pass("Overlapping furniture placements are rejected without corrupting occupancy")

	var second_cell: Vector2i = _find_free_footprint(Vector2i.ONE)
	assert(second_cell.x >= 0 and second_cell.y >= 0)
	assert(_occupancy_system.try_place(
		"small_table",
		second_cell,
		Vector2i.ONE
	))
	assert(_occupancy_system.is_cell_occupied(second_cell))
	_pass("A separate furniture object can occupy an available adjacent area")

	assert(not _occupancy_system.try_move("large_table", second_cell))
	assert(_occupancy_system.is_cell_occupied(multi_cell))
	assert(_occupancy_system.get_occupant_at_cell(multi_cell) == "large_table")
	assert(_occupancy_system.is_cell_occupied(second_cell))
	assert(_occupancy_system.get_occupant_at_cell(second_cell) == "small_table")
	_pass("Blocked furniture moves roll back and preserve both original footprints")

	var destination_cell: Vector2i = _find_free_footprint(Vector2i(2, 2))
	assert(destination_cell.x >= 0 and destination_cell.y >= 0)
	assert(_occupancy_system.try_move("large_table", destination_cell))
	assert(_move_events == 1)
	assert(not _occupancy_system.is_cell_occupied(multi_cell))
	assert(_occupancy_system.is_cell_occupied(destination_cell))
	assert(_occupancy_system.get_occupant_at_cell(destination_cell) == "large_table")
	_pass("Valid furniture moves release the old footprint and occupy the new footprint")

	assert(_occupancy_system.remove_placement("large_table"))
	assert(not _occupancy_system.has_placement("large_table"))
	for cell in _cells_for(destination_cell, Vector2i(2, 2)):
		assert(not _occupancy_system.is_cell_occupied(cell))
	assert(_occupancy_system.get_placement_count() == 1)
	_pass("Removing furniture releases every cell while preserving other objects")

	# Invalid IDs, dimensions, reserved zones, and out-of-bounds footprints are
	# rejected before any cell is reserved.
	var rejected_before: int = _rejected_ids.size()
	assert(not _occupancy_system.try_place("", second_cell, Vector2i.ONE))
	assert(not _occupancy_system.try_place("Bad ID", second_cell, Vector2i.ONE))
	assert(not _occupancy_system.try_place("zero_footprint", second_cell, Vector2i.ZERO))
	assert(not _occupancy_system.try_place("huge_footprint", second_cell, Vector2i(32, 32)))
	assert(not _occupancy_system.try_place("outside_grid", Vector2i(-1, 0), Vector2i.ONE))
	assert(_rejected_ids.size() == rejected_before + 5)
	_pass("Malformed IDs, invalid footprints, and out-of-bounds placements are rejected")

	var reserved_cell: Vector2i = _find_reserved_cell()
	assert(reserved_cell.x >= 0 and reserved_cell.y >= 0)
	assert(not _occupancy_system.try_place(
		"reserved_zone_object",
		reserved_cell,
		Vector2i.ONE
	))
	_pass("Customer, station, and structure reserved cells reject furniture")

	assert(not _occupancy_system.try_place(
		"small_table",
		_find_free_footprint(Vector2i.ONE),
		Vector2i.ONE
	))
	_pass("Duplicate furniture IDs cannot create a second placement")

	# Find a cell that is placeable on Level 5 but invalid in the larger Level 7 layout.
	# Occupancy deliberately preserves cell coordinates across business transformations.
	var migration_cell: Vector2i = _find_level_migration_cell()
	assert(migration_cell.x >= 0 and migration_cell.y >= 0)
	assert(_layout_system.can_place_cells(migration_cell, Vector2i.ONE))
	assert(_occupancy_system.try_place(
		"migration_table",
		migration_cell,
		Vector2i.ONE
	))
	assert(_visual_controller.apply_business_level(7))
	assert(_layout_system.get_active_business_level() == 7)
	assert(_occupancy_system.has_placement("migration_table"))
	assert(not _occupancy_system.is_placement_valid("migration_table"))
	assert(not _occupancy_system.is_cell_occupied(migration_cell))
	assert(_occupancy_system.get_invalid_placement_count() >= 1)
	assert(_occupancy_system.get_active_placement_count() == 1)
	assert(_validity_changes.has("migration_table:false"))
	assert(_layout_revalidation_levels == [5, 7])
	_pass("Each layout upgrade revalidates occupancy, retaining and invalidating furniture as required")

	var recovered_destination: Vector2i = _find_free_footprint(Vector2i.ONE)
	assert(recovered_destination.x >= 0 and recovered_destination.y >= 0)
	assert(_occupancy_system.try_move("migration_table", recovered_destination))
	assert(_occupancy_system.is_placement_valid("migration_table"))
	assert(_occupancy_system.get_occupant_at_cell(recovered_destination) == "migration_table")
	assert(_validity_changes.has("migration_table:true"))
	_pass("Invalidated furniture can be repositioned and reactivated in the new layout")

	assert(_occupancy_system.remove_placement("migration_table"))
	assert(_occupancy_system.remove_placement("small_table"))
	assert(_occupancy_system.get_placement_count() == 0)
	assert(_occupancy_system.get_occupied_cell_count() == 0)
	_pass("Placement cleanup releases all tracked objects and occupied cells")

	var clear_cell: Vector2i = _find_free_footprint(Vector2i.ONE)
	assert(clear_cell.x >= 0 and clear_cell.y >= 0)
	assert(_occupancy_system.try_place("clear_probe_a", clear_cell, Vector2i.ONE))
	var another_cell: Vector2i = _find_free_footprint(Vector2i.ONE)
	assert(another_cell.x >= 0 and another_cell.y >= 0)
	assert(_occupancy_system.try_place("clear_probe_b", another_cell, Vector2i.ONE))
	_occupancy_system.clear_all_placements()
	assert(_occupancy_system.get_placement_count() == 0)
	assert(_occupancy_system.get_occupied_cell_count() == 0)
	_pass("Clear-all operation resets placement records and occupancy atomically")

	print("[SUCCESS] All RestaurantLayoutOccupancy tests passed! (%d checks)" % _passed)


func _find_level_migration_cell() -> Vector2i:
	var level_five: RestaurantLayoutProfileData = LAYOUT_CATALOG.get_profile_for_level(5)
	var level_seven: RestaurantLayoutProfileData = LAYOUT_CATALOG.get_profile_for_level(7)
	if level_five == null or level_seven == null:
		return Vector2i(-1, -1)
	for y in range(level_five.grid_dimensions.y):
		for x in range(level_five.grid_dimensions.x):
			var candidate := Vector2i(x, y)
			if not level_five.can_place_cells(candidate, Vector2i.ONE):
				continue
			if level_seven.can_place_cells(candidate, Vector2i.ONE):
				continue
			if _occupancy_system.is_cell_occupied(candidate):
				continue
			return candidate
	return Vector2i(-1, -1)


func _find_free_footprint(footprint_cells: Vector2i) -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y - footprint_cells.y + 1):
		for x in range(dimensions.x - footprint_cells.x + 1):
			var top_left := Vector2i(x, y)
			if not _layout_system.can_place_cells(top_left, footprint_cells):
				continue
			var free: bool = true
			for cell in _cells_for(top_left, footprint_cells):
				if _occupancy_system.is_cell_occupied(cell):
					free = false
					break
			if free:
				return top_left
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


func _cells_for(top_left: Vector2i, footprint: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(top_left.y, top_left.y + footprint.y):
		for x in range(top_left.x, top_left.x + footprint.x):
			cells.append(Vector2i(x, y))
	return cells


func _on_placement_rejected(object_id: String, _reason: String) -> void:
	_rejected_ids.append(object_id)


func _on_validity_changed(object_id: String, is_valid: bool, _reason: String) -> void:
	_validity_changes.append("%s:%s" % [object_id, str(is_valid)])


func _on_layout_revalidated(
	business_level: int,
	_active_count: int,
	_invalid_count: int
) -> void:
	_layout_revalidation_levels.append(business_level)


func _on_placement_moved(
	_object_id: String,
	_previous: Vector2i,
	_current: Vector2i
) -> void:
	_move_events += 1


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

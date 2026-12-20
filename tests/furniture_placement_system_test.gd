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

var _passed: int = 0
var _visual_controller: Node
var _layout_system: Node
var _occupancy_system: Node
var _placement_system: Node
var _selection_rejections: Array[String] = []
var _placement_rejections: Array[String] = []
var _placed_events: int = 0
var _moved_events: int = 0
var _removed_events: int = 0


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var environment_root := Node2D.new()
	environment_root.name = "FurniturePlacementTestEnvironment"
	add_child(environment_root)

	_visual_controller = VISUAL_CONTROLLER_SCRIPT.new()
	_visual_controller.name = "FurniturePlacementTestVisualController"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	_layout_system.name = "FurniturePlacementTestLayoutSystem"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = OCCUPANCY_SYSTEM_SCRIPT.new()
	_occupancy_system.name = "FurniturePlacementTestOccupancySystem"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	var uninitialized_manager: Node = PLACEMENT_SYSTEM_SCRIPT.new()
	add_child(uninitialized_manager)
	assert(not uninitialized_manager.setup(null, _layout_system, _occupancy_system))
	assert(not uninitialized_manager.is_initialized())
	_pass("Setup rejects a missing catalog without partially initializing")

	_placement_system = PLACEMENT_SYSTEM_SCRIPT.new()
	_placement_system.name = "FurniturePlacementSystem"
	add_child(_placement_system)
	_placement_system.selection_rejected.connect(_on_selection_rejected)
	_placement_system.placement_rejected.connect(_on_placement_rejected)
	_placement_system.furniture_placed.connect(_on_furniture_placed)
	_placement_system.furniture_moved.connect(_on_furniture_moved)
	_placement_system.furniture_removed.connect(_on_furniture_removed)

	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))
	assert(_placement_system.is_initialized())
	assert(not _placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))
	_pass("Placement manager initializes once against catalog, layout, and occupancy")

	assert(_placement_system.set_owned_count("small_dining_table", 2))
	assert(not _placement_system.set_owned_count("unknown_furniture", 1))
	assert(not _placement_system.set_owned_count("small_dining_table", -1))
	assert(not _placement_system.set_owned_count("small_dining_table", 11))
	_pass("Ownership adapter validates IDs, non-negative counts, max count, and placed count")

	assert(_layout_system.get_active_business_level() == 1)
	assert(not _placement_system.select_furniture("small_dining_table"))
	assert(not _placement_system.has_selection())
	assert(_selection_rejections.has(
		FurniturePlacementSystem.REASON_PLACEMENT_DISABLED
	))
	_pass("Level 1 cart blocks furniture selection even when an item is owned")

	assert(_visual_controller.apply_business_level(2))
	assert(_layout_system.get_active_business_level() == 2)
	assert(_placement_system.select_furniture("small_dining_table"))
	assert(_placement_system.has_selection())
	assert(_placement_system.get_selected_rotation_degrees() == 0)
	_pass("Furniture selection becomes available after upgrading to a buildable level")

	assert(_placement_system.rotate_selected())
	assert(_placement_system.get_selected_rotation_degrees() == 90)
	var rotated_preview: Dictionary = _placement_system.get_preview_data()
	assert(rotated_preview["footprint_cells"] == Vector2i(1, 2))
	assert(_placement_system.rotate_selected(false))
	assert(_placement_system.get_selected_rotation_degrees() == 0)
	assert(not _placement_system.select_furniture("unknown_furniture"))
	_pass("Furniture rotation swaps non-square footprints and rejects unknown IDs")

	var first_cell: Vector2i = _find_free_footprint(Vector2i(2, 1))
	assert(first_cell.x >= 0 and first_cell.y >= 0)
	assert(_placement_system.set_preview_cell(first_cell))
	var preview: Dictionary = _placement_system.get_preview_data()
	assert(preview["is_valid"])
	assert(preview["footprint_cells"] == Vector2i(2, 1))
	assert(_placement_system.can_place_selected_at(first_cell))
	_pass("Preview validation accepts a clear buildable multi-cell footprint")

	var first_id: String = _placement_system.place_selected("table_instance_one")
	assert(first_id == "table_instance_one")
	assert(_placement_system.has_placement(first_id))
	assert(_occupancy_system.has_placement(first_id))
	assert(_placement_system.get_placement_count() == 1)
	assert(_placement_system.get_placed_count_for_furniture("small_dining_table") == 1)
	assert(_placement_system.get_available_owned_count("small_dining_table") == 1)
	assert(_occupancy_system.get_occupied_cells_for(first_id).size() == 2)
	assert(_placed_events == 1)
	var first_record: Dictionary = _placement_system.get_placement(first_id)
	assert(first_record["furniture_id"] == "small_dining_table")
	assert(first_record["rotation_degrees"] == 0)
	assert(first_record["footprint_cells"] == Vector2i(2, 1))
	_pass("Successful placement records metadata and reserves all footprint cells")

	var second_cell: Vector2i = _find_free_footprint(Vector2i(2, 1))
	assert(second_cell.x >= 0 and second_cell.y >= 0)
	assert(_placement_system.set_preview_cell(second_cell))
	var second_id: String = _placement_system.place_selected("table_instance_two")
	assert(second_id == "table_instance_two")
	assert(_placement_system.get_available_owned_count("small_dining_table") == 0)
	assert(not _placement_system.set_preview_cell(_find_free_footprint(Vector2i(2, 1))))
	assert(
		_placement_system.get_preview_data()["reason"]
		== FurniturePlacementSystem.REASON_NO_OWNED_COPY
	)
	assert(_placement_system.place_selected().is_empty())
	_pass("Placement cannot exceed owned stock and rejects attempts to place a third copy")

	assert(not _placement_system.move_placement(
		first_id,
		second_cell
	))
	assert(_occupancy_system.is_placement_valid(first_id))
	var moved_cell: Vector2i = _find_free_footprint(Vector2i(2, 1))
	assert(moved_cell.x >= 0 and moved_cell.y >= 0)
	assert(_placement_system.move_placement(first_id, moved_cell))
	assert(_moved_events == 1)
	assert(
		_placement_system.get_placement(first_id)["top_left_cell"]
		== moved_cell
	)
	_pass("Furniture movement rejects overlap and commits valid moves through occupancy")

	assert(_placement_system.remove_placement(first_id))
	assert(not _placement_system.has_placement(first_id))
	assert(_placement_system.get_available_owned_count("small_dining_table") == 1)
	assert(_removed_events == 1)
	assert(not _placement_system.remove_placement(first_id))
	_pass("Removing placed furniture releases occupancy and restores one available copy")

	var plant_count: int = 12
	assert(_placement_system.set_owned_count("potted_plant", plant_count))
	assert(_placement_system.select_furniture("potted_plant"))
	assert(not _placement_system.rotate_selected())
	assert(_placement_system.get_selected_rotation_degrees() == 0)
	var reserved_cell: Vector2i = _find_reserved_cell()
	assert(reserved_cell.x >= 0 and reserved_cell.y >= 0)
	assert(not _placement_system.set_preview_cell(reserved_cell))
	assert(
		_placement_system.get_preview_data()["reason"]
		== FurniturePlacementSystem.REASON_RESERVED
	)
	assert(not _placement_system.set_preview_cell(Vector2i(-1, 0)))
	assert(
		_placement_system.get_preview_data()["reason"]
		== FurniturePlacementSystem.REASON_OUT_OF_BOUNDS
	)
	_pass("Non-rotatable items, reserved zones, and out-of-bounds previews are rejected")

	var duplicate_cell: Vector2i = _find_free_footprint(Vector2i.ONE)
	assert(duplicate_cell.x >= 0 and duplicate_cell.y >= 0)
	assert(_placement_system.set_preview_cell(duplicate_cell))
	assert(_placement_system.place_selected("plant_instance_one") == "plant_instance_one")
	assert(_placement_system.set_preview_cell(duplicate_cell) == false)
	assert(
		_placement_system.get_preview_data()["reason"]
		== FurniturePlacementSystem.REASON_OCCUPIED
	)
	var generated_cell: Vector2i = _find_free_footprint(Vector2i.ONE)
	assert(generated_cell.x >= 0 and generated_cell.y >= 0)
	assert(_placement_system.set_preview_cell(generated_cell))
	var generated_id: String = _placement_system.place_selected()
	assert(generated_id.begins_with("furniture_instance_"))
	assert(_placement_system.has_placement(generated_id))
	assert(_placement_system.remove_placement(generated_id))
	_pass("Preview detects occupied cells and generated placement IDs are unique")

	assert(not _placement_system.set_owned_count(
		"potted_plant",
		_placement_system.get_placed_count_for_furniture("potted_plant") - 1
	))
	var malformed_id_cell: Vector2i = _find_free_footprint(Vector2i.ONE)
	assert(malformed_id_cell.x >= 0 and malformed_id_cell.y >= 0)
	assert(_placement_system.set_preview_cell(malformed_id_cell))
	assert(_placement_system.place_selected("Invalid ID").is_empty())
	assert(_placement_rejections.has(
		FurniturePlacementSystem.REASON_INVALID_PLACEMENT_ID
	))
	_pass("Ownership cannot be reduced below placed copies and malformed placement IDs are rejected")

	_placement_system.clear_selection()
	assert(not _placement_system.has_selection())
	assert(
		_placement_system.get_preview_data()["reason"]
		== "no_furniture_selected"
	)
	_pass("Clearing selection resets preview state cleanly")

	print("[SUCCESS] All FurniturePlacementSystem tests passed! (%d checks)" % _passed)


func _find_free_footprint(footprint_cells: Vector2i) -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y - footprint_cells.y + 1):
		for x in range(dimensions.x - footprint_cells.x + 1):
			var top_left: Vector2i = Vector2i(x, y)
			if not _layout_system.can_place_cells(top_left, footprint_cells):
				continue
			var free: bool = true
			for cell_y in range(top_left.y, top_left.y + footprint_cells.y):
				for cell_x in range(top_left.x, top_left.x + footprint_cells.x):
					if _occupancy_system.is_cell_occupied(Vector2i(cell_x, cell_y)):
						free = false
						break
				if not free:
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


func _on_selection_rejected(_furniture_id: String, reason: String) -> void:
	_selection_rejections.append(reason)


func _on_placement_rejected(
	_furniture_id: String,
	_top_left_cell: Vector2i,
	reason: String
) -> void:
	_placement_rejections.append(reason)


func _on_furniture_placed(
	_placement_id: String,
	_furniture_id: String,
	_top_left: Vector2i,
	_footprint: Vector2i,
	_rotation: int
) -> void:
	_placed_events += 1


func _on_furniture_moved(
	_placement_id: String,
	_furniture_id: String,
	_previous: Vector2i,
	_current: Vector2i
) -> void:
	_moved_events += 1


func _on_furniture_removed(_placement_id: String, _furniture_id: String) -> void:
	_removed_events += 1


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

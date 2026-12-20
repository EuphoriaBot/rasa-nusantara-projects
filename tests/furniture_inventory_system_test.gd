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
const INVENTORY_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/furniture_inventory_system.gd"
)

var _passed: int = 0
var _visual_controller: Node
var _layout_system: Node
var _occupancy_system: Node
var _placement_system: Node
var _inventory_system: Node
var _ownership_events: Array[Dictionary] = []
var _rejection_reasons: Array[String] = []


func _ready() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var environment_root := Node2D.new()
	environment_root.name = "FurnitureInventoryTestEnvironment"
	add_child(environment_root)

	_visual_controller = VISUAL_CONTROLLER_SCRIPT.new()
	_visual_controller.name = "FurnitureInventoryTestVisualController"
	add_child(_visual_controller)
	assert(_visual_controller.setup(
		environment_root,
		VISUAL_CATALOG,
		BUSINESS_CATALOG,
		1
	))

	_layout_system = LAYOUT_SYSTEM_SCRIPT.new()
	_layout_system.name = "FurnitureInventoryTestLayoutSystem"
	add_child(_layout_system)
	assert(_layout_system.setup(
		LAYOUT_CATALOG,
		BUSINESS_CATALOG,
		VISUAL_CATALOG,
		_visual_controller,
		1
	))

	_occupancy_system = OCCUPANCY_SYSTEM_SCRIPT.new()
	_occupancy_system.name = "FurnitureInventoryTestOccupancySystem"
	add_child(_occupancy_system)
	assert(_occupancy_system.setup(_layout_system))

	_placement_system = PLACEMENT_SYSTEM_SCRIPT.new()
	_placement_system.name = "FurnitureInventoryTestPlacementSystem"
	add_child(_placement_system)
	assert(_placement_system.setup(
		FURNITURE_CATALOG,
		_layout_system,
		_occupancy_system
	))

	var invalid_inventory: Node = INVENTORY_SYSTEM_SCRIPT.new()
	add_child(invalid_inventory)
	assert(not invalid_inventory.setup(null, _placement_system))
	assert(not invalid_inventory.is_initialized())
	_pass("Inventory setup rejects missing dependencies without partial initialization")

	_inventory_system = INVENTORY_SYSTEM_SCRIPT.new()
	_inventory_system.name = "FurnitureInventorySystem"
	add_child(_inventory_system)
	_inventory_system.ownership_changed.connect(_on_ownership_changed)
	_inventory_system.ownership_rejected.connect(_on_ownership_rejected)
	assert(_inventory_system.setup(FURNITURE_CATALOG, _placement_system))
	assert(_inventory_system.is_initialized())
	assert(not _inventory_system.setup(FURNITURE_CATALOG, _placement_system))
	_pass("Inventory initializes once against the furniture catalog and placement adapter")

	assert(_inventory_system.get_owned_count("small_dining_table") == 0)
	assert(_inventory_system.get_available_count("small_dining_table") == 0)
	assert(not _inventory_system.has_available_copy("small_dining_table"))
	assert(_inventory_system.get_owned_counts_snapshot().size() == FURNITURE_CATALOG.get_furniture_count())
	_pass("New inventory begins with zero owned copies and exposes an independent snapshot")

	assert(not _inventory_system.grant_owned("missing_furniture", 1))
	assert(not _inventory_system.grant_owned("small_dining_table", 0))
	assert(not _inventory_system.grant_owned("small_dining_table", -1))
	assert(_rejection_reasons.has(FurnitureInventorySystem.REASON_UNKNOWN_FURNITURE))
	assert(_rejection_reasons.has(FurnitureInventorySystem.REASON_INVALID_COUNT))
	_pass("Unknown furniture and invalid grant quantities are rejected")

	assert(_inventory_system.grant_owned("small_dining_table", 2))
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	assert(_inventory_system.get_available_count("small_dining_table") == 2)
	assert(_placement_system.get_owned_count("small_dining_table") == 2)
	assert(_ownership_events.size() == 1)
	_pass("Grant updates inventory totals, available stock, placement adapter, and signals")

	assert(not _inventory_system.grant_owned("small_dining_table", 9))
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	assert(
		_inventory_system.get_last_rejection_reason()
		== FurnitureInventorySystem.REASON_MAX_OWNED_REACHED
	)
	_pass("Per-item ownership limits are enforced without changing existing stock")

	assert(not _placement_system.select_furniture("small_dining_table"))
	assert(_visual_controller.apply_business_level(2))
	assert(_placement_system.select_furniture("small_dining_table"))
	var first_cell: Vector2i = _find_free_footprint(Vector2i(2, 1))
	assert(first_cell.x >= 0 and first_cell.y >= 0)
	assert(_placement_system.set_preview_cell(first_cell))
	var placed_id: String = _placement_system.place_selected("inventory_test_table")
	assert(placed_id == "inventory_test_table")
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	assert(_inventory_system.get_placed_count("small_dining_table") == 1)
	assert(_inventory_system.get_available_count("small_dining_table") == 1)
	assert(_inventory_system.has_available_copy("small_dining_table"))
	assert(_ownership_events.size() == 2)
	_pass("Placed furniture remains owned while available stock decreases")

	var below_placed_snapshot: Dictionary = {
		"small_dining_table": 0
	}
	assert(not _inventory_system.can_restore_owned_counts(below_placed_snapshot))
	assert(not _inventory_system.restore_owned_counts(below_placed_snapshot))
	assert(_inventory_system.get_owned_count("small_dining_table") == 2)
	_pass("Restore cannot reduce ownership below the number of placed copies")

	assert(not _inventory_system.remove_unplaced_owned("small_dining_table", 2))
	assert(
		_inventory_system.get_last_rejection_reason()
		== FurnitureInventorySystem.REASON_CANNOT_REMOVE_PLACED
	)
	assert(_inventory_system.remove_unplaced_owned("small_dining_table", 1))
	assert(_inventory_system.get_owned_count("small_dining_table") == 1)
	assert(_inventory_system.get_available_count("small_dining_table") == 0)
	assert(not _inventory_system.has_available_copy("small_dining_table"))
	_pass("Only unplaced copies can be removed from inventory")

	assert(_placement_system.remove_placement(placed_id))
	assert(_inventory_system.get_owned_count("small_dining_table") == 1)
	assert(_inventory_system.get_placed_count("small_dining_table") == 0)
	assert(_inventory_system.get_available_count("small_dining_table") == 1)
	_pass("Removing a placed item returns it to available stock without changing ownership")

	var snapshot: Dictionary = _inventory_system.get_owned_counts_snapshot()
	assert(snapshot.get("small_dining_table", -1) == 1)
	snapshot["small_dining_table"] = 3
	assert(_inventory_system.get_owned_count("small_dining_table") == 1)
	assert(_inventory_system.restore_owned_counts(snapshot))
	assert(_inventory_system.get_owned_count("small_dining_table") == 3)
	assert(_inventory_system.get_available_count("small_dining_table") == 3)
	_pass("Inventory snapshots are copied and valid snapshots restore all counts")

	var before_invalid_restore: Dictionary = _inventory_system.get_owned_counts_snapshot()
	var invalid_snapshot: Dictionary = before_invalid_restore.duplicate(true)
	invalid_snapshot["unknown_furniture"] = 1
	assert(not _inventory_system.can_restore_owned_counts(invalid_snapshot))
	assert(not _inventory_system.restore_owned_counts(invalid_snapshot))
	assert(_inventory_system.get_owned_counts_snapshot() == before_invalid_restore)
	_pass("Unknown IDs in a restore snapshot are rejected without partial changes")

	invalid_snapshot = before_invalid_restore.duplicate(true)
	invalid_snapshot["small_dining_table"] = 11
	assert(not _inventory_system.can_restore_owned_counts(invalid_snapshot))
	assert(not _inventory_system.restore_owned_counts(invalid_snapshot))
	assert(_inventory_system.get_owned_count("small_dining_table") == 3)
	_pass("Restore validates per-item maximums before applying any count")

	var whole_number_float_snapshot: Dictionary = before_invalid_restore.duplicate(true)
	whole_number_float_snapshot["small_dining_table"] = 2.0
	assert(_inventory_system.can_restore_owned_counts(whole_number_float_snapshot))
	_pass("Restore accepts whole-number JSON values decoded as floats")

	var bad_type_snapshot: Dictionary = before_invalid_restore.duplicate(true)
	bad_type_snapshot["small_dining_table"] = 1.5
	assert(not _inventory_system.can_restore_owned_counts(bad_type_snapshot))
	_pass("Restore rejects fractional ownership values")

	print("[SUCCESS] All FurnitureInventorySystem tests passed! (%d checks)" % _passed)

func _find_free_footprint(footprint: Vector2i) -> Vector2i:
	var dimensions: Vector2i = _layout_system.get_grid_dimensions()
	for y in range(dimensions.y):
		for x in range(dimensions.x):
			var cell := Vector2i(x, y)
			if not _layout_system.can_place_cells(cell, footprint):
				continue
			var blocked: bool = false
			for offset_y in range(footprint.y):
				for offset_x in range(footprint.x):
					var test_cell := cell + Vector2i(offset_x, offset_y)
					if (
						_layout_system.is_cell_reserved(test_cell)
						or _occupancy_system.is_cell_occupied(test_cell)
					):
						blocked = true
						break
				if blocked:
					break
			if not blocked:
				return cell
	return Vector2i(-1, -1)


func _on_ownership_changed(
	furniture_id: String,
	total_owned_count: int,
	available_owned_count: int
) -> void:
	_ownership_events.append({
		"furniture_id": furniture_id,
		"total_owned_count": total_owned_count,
		"available_owned_count": available_owned_count
	})


func _on_ownership_rejected(_furniture_id: String, reason: String) -> void:
	_rejection_reasons.append(reason)


func _pass(description: String) -> void:
	_passed += 1
	print("[PASS] ", description)

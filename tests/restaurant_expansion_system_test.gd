extends Node2D

const GRID_DATA: RestaurantExpansionGridData = preload(
	"res://data/expansion/restaurant_expansion_grid.tres"
)

var _passed: int = 0


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	assert(GRID_DATA.is_valid())
	assert(_has_expected_grid_dimensions(GRID_DATA))
	assert(GRID_DATA.get_chunk_world_size() == Vector2i(512, 512))
	_pass("Expansion grid uses the existing 32-unit cell standard and 16x16-cell chunks")

	var property_root := Node2D.new()
	property_root.name = "ExpansionPropertyRoot"
	property_root.position = Vector2(140.0, -72.0)
	property_root.rotation = 0.12
	property_root.scale = Vector2(1.25, 1.25)
	add_child(property_root)

	var expansion_system := RestaurantExpansionSystem.new()
	expansion_system.name = "RestaurantExpansionSystem"
	add_child(expansion_system)
	assert(not expansion_system.setup(null, property_root))
	assert(not expansion_system.is_initialized())
	assert(expansion_system.setup(GRID_DATA, property_root))
	assert(not expansion_system.setup(GRID_DATA, property_root))
	_pass("Expansion system validates dependencies and initializes only once")

	assert(expansion_system.get_core_chunk_count() == 8)
	assert(expansion_system.get_total_property_chunk_count() == 8)
	assert(expansion_system.is_core_chunk(Vector2i(0, 0)))
	assert(expansion_system.is_core_chunk(Vector2i(3, 1)))
	assert(not expansion_system.is_core_chunk(Vector2i(4, 0)))
	var core_bounds: Rect2 = expansion_system.get_core_bounds_local()
	assert(core_bounds == Rect2(-1024.0, -512.0, 2048.0, 1024.0))
	var level_5_building_bounds := Rect2(-610.0, -455.0, 1220.0, 805.0)
	assert(core_bounds.encloses(level_5_building_bounds))
	_pass("Existing restaurant footprint is enclosed by a stable 4x2 core property region")

	var chunk_coordinate := Vector2i(-2, 3)
	var chunk_local_origin: Vector2 = GRID_DATA.get_chunk_local_origin(chunk_coordinate)
	var sample_world_position: Vector2 = property_root.to_global(
		chunk_local_origin + Vector2(256.0, 256.0)
	)
	assert(
		expansion_system.world_to_chunk_coordinate(sample_world_position)
		== chunk_coordinate
	)
	assert(expansion_system.get_chunk_world_polygon(chunk_coordinate).size() == 4)
	_pass("World-to-chunk mapping respects the property root transform")

	assert(not expansion_system.can_claim_chunk(Vector2i(0, 0), "garden"))
	assert(not expansion_system.claim_chunk(Vector2i(0, 0), "garden"))
	assert(not expansion_system.can_claim_chunk(Vector2i(4, 0), "unknown_area"))
	assert(not expansion_system.can_claim_chunk(Vector2i(10, 10), "garden"))
	_pass("Core chunks, unsupported types, and disconnected expansion chunks are rejected")

	assert(expansion_system.can_claim_chunk(Vector2i(4, 0), "dining_area"))
	assert(expansion_system.claim_chunk(Vector2i(4, 0), "dining_area"))
	assert(expansion_system.has_expansion_chunk(Vector2i(4, 0)))
	assert(not expansion_system.claim_chunk(Vector2i(4, 0), "dining_area"))
	assert(expansion_system.claim_chunk(Vector2i(5, 0), "kitchen"))
	assert(expansion_system.claim_chunk(Vector2i(5, 1), "garden"))
	assert(not expansion_system.can_claim_chunk(Vector2i(6, 2), "parking"))
	assert(expansion_system.get_expansion_chunk_count() == 3)
	assert(expansion_system.get_total_property_chunk_count() == 11)
	_pass("Adjacent chunks can be added as a connected property without duplicate ownership")

	var claimed_record: Dictionary = expansion_system.get_expansion_chunk(Vector2i(4, 0))
	assert(claimed_record.get("chunk_id", "") == "expansion_p4_p0")
	assert(claimed_record.get("chunk_type", "") == "dining_area")
	var records: Array[Dictionary] = expansion_system.get_owned_expansion_chunks()
	assert(records.size() == 3)
	assert(int(records[0]["chunk_y"]) <= int(records[1]["chunk_y"]))
	_pass("Expansion records expose stable IDs and deterministic ordering")

	var snapshot: Dictionary = expansion_system.create_snapshot()
	assert(int(snapshot.get("version", 0)) == RestaurantExpansionSystem.SNAPSHOT_VERSION)
	var snapshot_records_value: Variant = snapshot.get("records", [])
	assert(typeof(snapshot_records_value) == TYPE_ARRAY)
	var snapshot_records: Array = snapshot_records_value
	assert(snapshot_records.size() == 3)

	var restored_root := Node2D.new()
	add_child(restored_root)
	var restored_system := RestaurantExpansionSystem.new()
	add_child(restored_system)
	assert(restored_system.setup(GRID_DATA, restored_root))
	assert(restored_system.restore_snapshot(snapshot))
	assert(restored_system.get_expansion_chunk_count() == 3)
	assert(restored_system.has_expansion_chunk(Vector2i(5, 1)))
	_pass("Runtime expansion snapshot restores connected chunk records")

	var invalid_snapshot: Dictionary = snapshot.duplicate(true)
	var invalid_records: Array = invalid_snapshot["records"]
	var first_invalid_record: Dictionary = invalid_records[0]
	invalid_records.append(first_invalid_record.duplicate(true))
	invalid_snapshot["records"] = invalid_records
	assert(not restored_system.restore_snapshot(invalid_snapshot))
	assert(restored_system.get_expansion_chunk_count() == 3)

	var disconnected_snapshot: Dictionary = {
		"version": RestaurantExpansionSystem.SNAPSHOT_VERSION,
		"records": [
			{"chunk_x": 20, "chunk_y": 20, "chunk_type": "garden"}
		]
	}
	assert(not restored_system.restore_snapshot(disconnected_snapshot))
	assert(restored_system.get_expansion_chunk_count() == 3)
	_pass("Invalid or disconnected snapshots are rejected without replacing active expansion state")

	var json_parsed_snapshot: Variant = JSON.parse_string(JSON.stringify(snapshot))
	var json_restore_root := Node2D.new()
	add_child(json_restore_root)
	var json_restore_system := RestaurantExpansionSystem.new()
	add_child(json_restore_system)
	assert(json_restore_system.setup(GRID_DATA, json_restore_root))
	assert(json_restore_system.restore_snapshot(json_parsed_snapshot))
	assert(json_restore_system.get_expansion_chunk_count() == 3)
	_pass("Expansion snapshots survive JSON numeric serialization round trips")

	print("[SUCCESS] All RestaurantExpansionSystem tests passed! (%d checks)" % _passed)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

func _has_expected_grid_dimensions(grid_data: RestaurantExpansionGridData) -> bool:
	if grid_data.cell_size != Vector2i(32, 32):
		return false
	if grid_data.chunk_dimensions_cells != Vector2i(16, 16):
		return false
	return true

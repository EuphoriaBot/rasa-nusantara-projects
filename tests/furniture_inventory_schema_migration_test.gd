extends Node

var _passed: int = 0


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	var current: Dictionary = SaveData.create_default()
	assert(SaveData.is_valid(current))
	assert(current["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(current["furniture"]["owned_counts"].is_empty())
	assert(current["furniture"]["placements"].is_empty())
	assert(current["employees"]["station_assignments"].is_empty())
	assert(current["restaurant_reputation"]["total_reviews"] == 0)
	assert(current["restaurant_expansion"]["records"].is_empty())
	_pass("Current schema defaults include furniture, placements, stations, employee assignments, reputation, and empty property expansion")

	# Version 3 already stores inventory ownership but not physical placements.
	var version_three: Dictionary = current.duplicate(true)
	version_three["schema_version"] = 3
	version_three["furniture"]["owned_counts"] = {"wooden_chair": 2}
	version_three["furniture"].erase("placements")
	version_three.erase("stations")
	version_three.erase("restaurant_reputation")
	version_three.erase("restaurant_expansion")
	version_three["employees"].erase("station_assignments")
	var migrated_three: Dictionary = SaveData.migrate(version_three)
	assert(migrated_three["error"] == OK)
	assert(migrated_three["migrated"])
	assert(migrated_three["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_three["data"]["furniture"]["owned_counts"]["wooden_chair"] == 2)
	assert(migrated_three["data"]["furniture"]["placements"].is_empty())
	assert(migrated_three["data"]["stations"]["unlocked_ids"] == ["drink_counter"])
	_pass("Version 3 migration preserves inventory and adds placements plus station defaults")

	# Version 2 contains products but predates furniture inventory.
	var version_two: Dictionary = current.duplicate(true)
	version_two["schema_version"] = 2
	version_two.erase("furniture")
	version_two.erase("stations")
	version_two.erase("restaurant_reputation")
	version_two.erase("restaurant_expansion")
	version_two["employees"].erase("station_assignments")
	version_two["products"]["unlocked_ids"] = ["es_teh", "es_jeruk"]
	version_two["products"]["active_ids"] = ["es_teh"]
	var migrated_two: Dictionary = SaveData.migrate(version_two)
	assert(migrated_two["error"] == OK)
	assert(migrated_two["migrated"])
	assert(migrated_two["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_two["data"]["products"]["unlocked_ids"] == ["es_teh", "es_jeruk"])
	assert(migrated_two["data"]["products"]["active_ids"] == ["es_teh"])
	assert(migrated_two["data"]["furniture"]["owned_counts"].is_empty())
	assert(migrated_two["data"]["furniture"]["placements"].is_empty())
	assert(migrated_two["data"]["stations"]["unlocked_ids"] == ["drink_counter"])
	_pass("Version 2 migration preserves products and adds furniture and station defaults")

	# Version 1 migrates through all intermediate schemas without mutation.
	var version_one: Dictionary = current.duplicate(true)
	version_one["schema_version"] = 1
	version_one.erase("products")
	version_one.erase("furniture")
	version_one.erase("stations")
	version_one.erase("restaurant_reputation")
	version_one.erase("restaurant_expansion")
	version_one["employees"].erase("station_assignments")
	version_one["economy"]["money"] = 75000
	version_one["economy"]["total_earnings"] = 125000
	var migrated_one: Dictionary = SaveData.migrate(version_one)
	assert(migrated_one["error"] == OK)
	assert(migrated_one["migrated"])
	assert(migrated_one["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_one["data"]["economy"]["money"] == 75000)
	assert(migrated_one["data"]["products"]["unlocked_ids"].is_empty())
	assert(migrated_one["data"]["furniture"]["owned_counts"].is_empty())
	assert(migrated_one["data"]["furniture"]["placements"].is_empty())
	assert(migrated_one["data"]["stations"]["unlocked_ids"] == ["drink_counter"])
	assert(migrated_one["data"]["restaurant_reputation"]["total_reviews"] == 0)
	assert(migrated_one["data"]["restaurant_expansion"]["records"].is_empty())
	assert(version_one["schema_version"] == 1)
	assert(not version_one.has("products"))
	assert(not version_one.has("furniture"))
	assert(not version_one.has("stations"))
	assert(not version_one.has("restaurant_reputation"))
	assert(not version_one.has("restaurant_expansion"))
	_pass("Version 1 migration reaches the current schema without mutating the original save")

	# Station ownership remains part of the current schema and must preserve the starter facility.
	var station_snapshot: Dictionary = current.duplicate(true)
	station_snapshot["stations"]["unlocked_ids"] = ["drink_counter", "fryer"]
	assert(SaveData.is_valid(station_snapshot))
	station_snapshot["stations"]["unlocked_ids"] = ["fryer"]
	assert(not SaveData.is_valid(station_snapshot))
	station_snapshot = current.duplicate(true)
	station_snapshot["stations"]["unlocked_ids"] = ["drink_counter", "fryer", "fryer"]
	assert(not SaveData.is_valid(station_snapshot))
	_pass("Station unlock ownership is validated in the current save schema")

	var invalid: Dictionary = current.duplicate(true)
	invalid["furniture"]["owned_counts"] = {"wooden_chair": -1}
	assert(not SaveData.is_valid(invalid))
	_pass("Negative furniture ownership counts are rejected")

	invalid = current.duplicate(true)
	invalid["furniture"]["owned_counts"] = {"wooden_chair": 2}
	invalid["furniture"]["placements"] = [
		{"placement_id": "chair_001", "furniture_id": "wooden_chair", "cell_x": 1, "cell_y": 1, "rotation_degrees": 0},
		{"placement_id": "chair_002", "furniture_id": "wooden_chair", "cell_x": 2, "cell_y": 1, "rotation_degrees": 90},
		{"placement_id": "chair_003", "furniture_id": "wooden_chair", "cell_x": 3, "cell_y": 1, "rotation_degrees": 0}
	]
	assert(not SaveData.is_valid(invalid))
	_pass("Placed furniture cannot exceed the owned quantity")

	invalid = current.duplicate(true)
	invalid["furniture"]["placements"] = [
		{"placement_id": "bad-id", "furniture_id": "wooden_chair", "cell_x": 1, "cell_y": 1, "rotation_degrees": 0}
	]
	assert(not SaveData.is_valid(invalid))
	_pass("Malformed placement IDs are rejected")

	invalid = current.duplicate(true)
	invalid["furniture"]["placements"] = [
		{"placement_id": "chair_001", "furniture_id": "wooden_chair", "cell_x": 1.5, "cell_y": 1, "rotation_degrees": 0}
	]
	assert(not SaveData.is_valid(invalid))
	_pass("Fractional placement coordinates are rejected")

	invalid = current.duplicate(true)
	invalid["furniture"]["placements"] = [
		{"placement_id": "chair_001", "furniture_id": "wooden_chair", "cell_x": 1, "cell_y": 1, "rotation_degrees": 45}
	]
	assert(not SaveData.is_valid(invalid))
	_pass("Unsupported furniture rotations are rejected")

	invalid = current.duplicate(true)
	invalid["furniture"]["owned_counts"] = {"wooden_chair": 1}
	invalid["furniture"]["placements"] = [
		{"placement_id": "chair_001", "furniture_id": "wooden_chair", "cell_x": 1, "cell_y": 1, "rotation_degrees": 0},
		{"placement_id": "chair_001", "furniture_id": "wooden_chair", "cell_x": 2, "cell_y": 1, "rotation_degrees": 0}
	]
	assert(not SaveData.is_valid(invalid))
	_pass("Duplicate placement IDs are rejected")

	invalid = current.duplicate(true)
	invalid["furniture"].erase("placements")
	assert(not SaveData.is_valid(invalid))
	_pass("Current schema requires the physical placement section")

	var future: Dictionary = current.duplicate(true)
	future["schema_version"] = SaveData.SCHEMA_VERSION + 1
	assert(SaveData.migrate(future)["error"] == ERR_FILE_UNRECOGNIZED)
	_pass("Future schema versions remain protected from downgrade")

	print("[SUCCESS] All FurniturePlacementSchemaMigration tests passed! (%d checks)" % _passed)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

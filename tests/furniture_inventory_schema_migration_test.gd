extends Node

var _passed: int = 0


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	var current: Dictionary = SaveData.create_default()
	assert(SaveData.is_valid(current))
	assert(current["schema_version"] == 3)
	assert(current["furniture"]["owned_counts"].is_empty())
	_pass("Version 3 defaults include an empty furniture ownership section")

	# A version-2 save contains the product progression introduced earlier,
	# but does not yet contain furniture ownership.
	var version_two: Dictionary = current.duplicate(true)
	version_two["schema_version"] = 2
	version_two.erase("furniture")
	version_two["products"]["unlocked_ids"] = ["es_teh", "es_jeruk"]
	version_two["products"]["active_ids"] = ["es_teh"]

	var migrated_two: Dictionary = SaveData.migrate(version_two)
	assert(migrated_two["error"] == OK)
	assert(migrated_two["migrated"])
	assert(migrated_two["data"]["schema_version"] == 3)
	assert(migrated_two["data"]["products"]["unlocked_ids"] == ["es_teh", "es_jeruk"])
	assert(migrated_two["data"]["products"]["active_ids"] == ["es_teh"])
	assert(migrated_two["data"]["furniture"]["owned_counts"].is_empty())
	_pass("Version 2 migration preserves product progression and adds empty furniture ownership")

	# Version 1 had no required product or furniture sections.
	var version_one: Dictionary = current.duplicate(true)
	version_one["schema_version"] = 1
	version_one.erase("products")
	version_one.erase("furniture")
	version_one["economy"]["money"] = 75000
	version_one["economy"]["total_earnings"] = 125000

	var migrated_one: Dictionary = SaveData.migrate(version_one)
	assert(migrated_one["error"] == OK)
	assert(migrated_one["migrated"])
	assert(migrated_one["data"]["schema_version"] == 3)
	assert(migrated_one["data"]["economy"]["money"] == 75000)
	assert(migrated_one["data"]["products"]["unlocked_ids"].is_empty())
	assert(migrated_one["data"]["furniture"]["owned_counts"].is_empty())
	assert(version_one["schema_version"] == 1)
	assert(not version_one.has("products"))
	assert(not version_one.has("furniture"))
	_pass("Version 1 migration reaches version 3 without mutating the original save")

	var invalid: Dictionary = current.duplicate(true)
	invalid["furniture"]["owned_counts"] = {"wooden_chair": -1}
	assert(not SaveData.is_valid(invalid))
	_pass("Negative furniture ownership counts are rejected")

	invalid = current.duplicate(true)
	invalid["furniture"]["owned_counts"] = {"wooden_chair": 1001}
	assert(not SaveData.is_valid(invalid))
	_pass("Furniture ownership above the safe maximum is rejected")

	invalid = current.duplicate(true)
	invalid["furniture"]["owned_counts"] = {"Wooden Chair": 2}
	assert(not SaveData.is_valid(invalid))
	_pass("Malformed furniture IDs are rejected")

	invalid = current.duplicate(true)
	invalid["furniture"]["owned_counts"] = {"wooden_chair": 1.5}
	assert(not SaveData.is_valid(invalid))
	_pass("Fractional furniture ownership counts are rejected")

	invalid = current.duplicate(true)
	invalid.erase("furniture")
	assert(not SaveData.is_valid(invalid))
	_pass("Current schema requires the furniture ownership section")

	var future: Dictionary = current.duplicate(true)
	future["schema_version"] = SaveData.SCHEMA_VERSION + 1
	assert(SaveData.migrate(future)["error"] == ERR_FILE_UNRECOGNIZED)
	_pass("Future schema versions remain protected from downgrade")

	print("[SUCCESS] All FurnitureInventorySchemaMigration tests passed! (%d checks)" % _passed)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

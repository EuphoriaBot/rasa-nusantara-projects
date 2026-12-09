extends Node


func _ready() -> void:
	var current: Dictionary = SaveData.create_default()

	assert(SaveData.is_valid(current))
	assert(current["schema_version"] == SaveData.SCHEMA_VERSION)

	print("[PASS] Current schema default validation")

	# Build a valid version-1 payload using the former save structure.
	var legacy: Dictionary = current.duplicate(true)
	legacy["schema_version"] = SaveData.LEGACY_SCHEMA_VERSION
	legacy.erase("products")
	legacy["economy"]["money"] = 75000
	legacy["economy"]["total_earnings"] = 125000

	var migrated: Dictionary = SaveData.migrate(legacy)

	assert(migrated["error"] == OK)
	assert(migrated["migrated"])
	assert(
		migrated["data"]["schema_version"]
		== SaveData.SCHEMA_VERSION
	)
	assert(migrated["data"]["economy"]["money"] == 75000)
	assert(migrated["data"]["products"]["unlocked_ids"].is_empty())
	assert(migrated["data"]["products"]["active_ids"].is_empty())

	# Migration must not mutate the input dictionary.
	assert(legacy["schema_version"] == SaveData.LEGACY_SCHEMA_VERSION)
	assert(not legacy.has("products"))

	print("[PASS] Version-1 to version-2 migration")

	# Invalid legacy data must not be normalized into a valid save.
	var invalid_legacy: Dictionary = legacy.duplicate(true)
	invalid_legacy["economy"]["money"] = -1

	var invalid_result: Dictionary = SaveData.migrate(invalid_legacy)
	assert(invalid_result["error"] == ERR_INVALID_DATA)

	print("[PASS] Invalid legacy save rejection")

	# Duplicate and malformed product IDs are rejected.
	var invalid_current: Dictionary = current.duplicate(true)
	invalid_current["products"]["unlocked_ids"] = ["es_teh", "es_teh"]
	assert(not SaveData.is_valid(invalid_current))

	invalid_current = current.duplicate(true)
	invalid_current["products"]["unlocked_ids"] = ["Es_Teh"]
	assert(not SaveData.is_valid(invalid_current))

	print("[PASS] Product ID validation")

	# Active products must be included in unlocked products.
	invalid_current = current.duplicate(true)
	invalid_current["products"]["active_ids"] = ["es_teh"]
	assert(not SaveData.is_valid(invalid_current))

	print("[PASS] Active menu ownership validation")

	# Future versions must remain untouched and unsupported.
	var future: Dictionary = current.duplicate(true)
	future["schema_version"] = SaveData.SCHEMA_VERSION + 1

	var future_result: Dictionary = SaveData.migrate(future)
	assert(future_result["error"] == ERR_FILE_UNRECOGNIZED)

	print("[PASS] Future schema protection")

	print("[SUCCESS] All SaveSchemaMigration tests passed!")

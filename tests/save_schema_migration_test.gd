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
	legacy.erase("furniture")
	legacy.erase("stations")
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
	assert(migrated["data"]["stations"]["unlocked_ids"] == ["drink_counter"])
	assert(migrated["data"]["furniture"]["placements"].is_empty())

	# Migration must not mutate the input dictionary.
	assert(legacy["schema_version"] == SaveData.LEGACY_SCHEMA_VERSION)
	assert(not legacy.has("products"))
	assert(not legacy.has("furniture"))
	assert(not legacy.has("stations"))

	print("[PASS] Version-1 to current-schema migration")

	# Version-4 saves gain only the original Drink Counter by default.
	var version_four: Dictionary = current.duplicate(true)
	version_four["schema_version"] = 4
	version_four.erase("stations")
	var migrated_v4: Dictionary = SaveData.migrate(version_four)
	assert(migrated_v4["error"] == OK)
	assert(migrated_v4["migrated"])
	assert(migrated_v4["data"]["schema_version"] == 5)
	assert(migrated_v4["data"]["stations"]["unlocked_ids"] == ["drink_counter"])
	assert(not version_four.has("stations"))
	print("[PASS] Version-4 migration adds the starting production station")

	# A v4 snapshot that already carries station ownership is preserved.
	version_four = current.duplicate(true)
	version_four["schema_version"] = 4
	version_four["stations"] = {"unlocked_ids": ["drink_counter", "fryer"]}
	migrated_v4 = SaveData.migrate(version_four)
	assert(migrated_v4["error"] == OK)
	assert(migrated_v4["data"]["stations"]["unlocked_ids"] == ["drink_counter", "fryer"])
	print("[PASS] Version-4 migration preserves existing station ownership")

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

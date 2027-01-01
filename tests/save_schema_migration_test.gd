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
	legacy.erase("restaurant_reputation")
	legacy.erase("restaurant_expansion")
	legacy.erase("restaurant_expansion_buildings")
	legacy["employees"].erase("station_assignments")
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
	version_four.erase("restaurant_reputation")
	version_four.erase("restaurant_expansion")
	version_four.erase("restaurant_expansion_buildings")
	version_four["employees"].erase("station_assignments")
	var migrated_v4: Dictionary = SaveData.migrate(version_four)
	assert(migrated_v4["error"] == OK)
	assert(migrated_v4["migrated"])
	assert(migrated_v4["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_v4["data"]["stations"]["unlocked_ids"] == ["drink_counter"])
	assert(not version_four.has("stations"))
	print("[PASS] Version-4 migration adds the starting production station")

	# A v4 snapshot that already carries station ownership is preserved.
	version_four = current.duplicate(true)
	version_four["schema_version"] = 4
	version_four["employees"].erase("station_assignments")
	version_four["stations"] = {"unlocked_ids": ["drink_counter", "fryer"]}
	migrated_v4 = SaveData.migrate(version_four)
	assert(migrated_v4["error"] == OK)
	assert(migrated_v4["data"]["stations"]["unlocked_ids"] == ["drink_counter", "fryer"])
	print("[PASS] Version-4 migration preserves existing station ownership")

	# Version-5 saves gain an employee assignment map without changing the
	# existing hired roster or station ownership.
	var version_five: Dictionary = current.duplicate(true)
	version_five["schema_version"] = SaveData.PRODUCTION_STATION_SCHEMA_VERSION
	version_five["employees"]["hired_ids"] = ["mas_joko"]
	version_five["employees"].erase("station_assignments")
	version_five.erase("restaurant_reputation")
	version_five.erase("restaurant_expansion")
	version_five.erase("restaurant_expansion_buildings")
	version_five["stations"]["unlocked_ids"] = ["drink_counter", "grill"]
	var migrated_v5: Dictionary = SaveData.migrate(version_five)
	assert(migrated_v5["error"] == OK)
	assert(migrated_v5["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_v5["data"]["employees"]["hired_ids"] == ["mas_joko"])
	assert(migrated_v5["data"]["employees"]["station_assignments"].is_empty())
	assert(migrated_v5["data"]["stations"]["unlocked_ids"] == ["drink_counter", "grill"])
	print("[PASS] Version-5 migration adds employee station assignments")

	# An existing assignment extension is retained when a v5 save is migrated.
	version_five["employees"]["station_assignments"] = {"mas_joko": "grill"}
	migrated_v5 = SaveData.migrate(version_five)
	assert(migrated_v5["error"] == OK)
	assert(migrated_v5["data"]["employees"]["station_assignments"]["mas_joko"] == "grill")
	print("[PASS] Version-5 migration preserves existing employee station assignment data")

	# Version-6 saves gain an unrated reputation section without losing progression.
	var version_six: Dictionary = current.duplicate(true)
	version_six["schema_version"] = SaveData.EMPLOYEE_STATION_ASSIGNMENT_SCHEMA_VERSION
	version_six.erase("restaurant_reputation")
	version_six.erase("restaurant_expansion")
	version_six.erase("restaurant_expansion_buildings")
	version_six["economy"]["money"] = 42000
	version_six["employees"]["hired_ids"] = ["mas_joko"]
	version_six["employees"]["station_assignments"] = {"mas_joko": "drink_counter"}
	var migrated_v6: Dictionary = SaveData.migrate(version_six)
	assert(migrated_v6["error"] == OK)
	assert(migrated_v6["migrated"])
	assert(migrated_v6["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_v6["data"]["economy"]["money"] == 42000)
	assert(migrated_v6["data"]["employees"]["hired_ids"] == ["mas_joko"])
	assert(migrated_v6["data"]["employees"]["station_assignments"]["mas_joko"] == "drink_counter")
	assert(migrated_v6["data"]["restaurant_reputation"]["recent_scores"].is_empty())
	assert(migrated_v6["data"]["restaurant_reputation"]["total_reviews"] == 0)
	assert(migrated_v6["data"]["restaurant_reputation"]["processed_order_keys"].is_empty())
	assert(migrated_v6["data"]["restaurant_expansion"]["records"].is_empty())
	assert(not version_six.has("restaurant_reputation"))
	print("[PASS] Version-6 migration adds reputation and expansion defaults while preserving player progress")

	# Version-7 saves gain an empty owned-land section without receiving free chunks.
	var version_seven: Dictionary = current.duplicate(true)
	version_seven["schema_version"] = SaveData.RESTAURANT_REPUTATION_SCHEMA_VERSION
	version_seven.erase("restaurant_expansion")
	version_seven.erase("restaurant_expansion_buildings")
	version_seven["economy"]["money"] = 88000
	version_seven["restaurant_reputation"]["recent_scores"] = [88]
	version_seven["restaurant_reputation"]["total_reviews"] = 1
	version_seven["restaurant_reputation"]["processed_order_keys"] = ["legacy-session:1"]
	var migrated_v7: Dictionary = SaveData.migrate(version_seven)
	assert(migrated_v7["error"] == OK)
	assert(migrated_v7["migrated"])
	assert(migrated_v7["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_v7["data"]["economy"]["money"] == 88000)
	assert(migrated_v7["data"]["restaurant_reputation"]["recent_scores"] == [88])
	assert(migrated_v7["data"]["restaurant_expansion"]["version"] == 1)
	assert(migrated_v7["data"]["restaurant_expansion"]["records"].is_empty())
	assert(migrated_v7["data"]["restaurant_expansion_buildings"]["records"].is_empty())
	assert(not version_seven.has("restaurant_expansion"))
	assert(not version_seven.has("restaurant_expansion_buildings"))
	print("[PASS] Version-7 migration adds empty expansion ownership and building defaults while preserving reputation")

	# Version-8 saves gain an empty building placement section without receiving free buildings.
	var version_eight: Dictionary = current.duplicate(true)
	version_eight["schema_version"] = SaveData.RESTAURANT_EXPANSION_SCHEMA_VERSION
	version_eight["restaurant_expansion"]["records"] = [{
		"chunk_id": "expansion_p4_p0",
		"chunk_x": 4,
		"chunk_y": 0,
		"chunk_type": "dining_area",
		"purchase_cost": 250000
	}]
	version_eight.erase("restaurant_expansion_buildings")
	version_eight["economy"]["money"] = 99000
	var migrated_v8: Dictionary = SaveData.migrate(version_eight)
	assert(migrated_v8["error"] == OK)
	assert(migrated_v8["migrated"])
	assert(migrated_v8["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_v8["data"]["economy"]["money"] == 99000)
	assert(migrated_v8["data"]["restaurant_expansion"]["records"].size() == 1)
	assert(migrated_v8["data"]["restaurant_expansion_buildings"]["records"].is_empty())
	assert(not version_eight.has("restaurant_expansion_buildings"))
	print("[PASS] Version-8 migration adds empty building placement data and preserves purchased land")

	# Version-9 business progression is mapped into the approved ten-stage curve.
	# Existing economy, unlocks, reputation, purchased land, and placed buildings
	# must remain unchanged, and the source dictionary must not be mutated.
	var legacy_level_map: Array[int] = [1, 5, 7, 8, 10]
	for old_level in range(1, 6):
		var version_nine: Dictionary = current.duplicate(true)
		version_nine["schema_version"] = SaveData.RESTAURANT_BUILDING_PLACEMENT_SCHEMA_VERSION
		version_nine["business"]["level"] = old_level
		version_nine["economy"]["money"] = 1234567
		version_nine["economy"]["total_earnings"] = 7654321
		version_nine["restaurant_reputation"]["recent_scores"] = [88, 92]
		version_nine["restaurant_reputation"]["total_reviews"] = 2
		version_nine["restaurant_reputation"]["processed_order_keys"] = ["legacy:1", "legacy:2"]
		version_nine["restaurant_expansion"]["records"] = [{
			"chunk_id": "expansion_p4_p0",
			"chunk_x": 4,
			"chunk_y": 0,
			"chunk_type": "dining_area",
			"purchase_cost": 250000
		}]
		version_nine["restaurant_expansion_buildings"]["records"] = [{
			"placement_id": "building_000001",
			"building_id": "dining_hall",
			"chunk_x": 4,
			"chunk_y": 0,
			"cell_x": 2,
			"cell_y": 2,
			"footprint_x": 12,
			"footprint_y": 10,
			"rotation_degrees": 0,
			"purchase_cost": 1500000
		}]
		var migrated_v9: Dictionary = SaveData.migrate(version_nine)
		assert(migrated_v9["error"] == OK)
		assert(migrated_v9["migrated"])
		assert(migrated_v9["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
		assert(migrated_v9["data"]["business"]["level"] == legacy_level_map[old_level - 1])
		assert(migrated_v9["data"]["economy"]["money"] == 1234567)
		assert(migrated_v9["data"]["economy"]["total_earnings"] == 7654321)
		assert(migrated_v9["data"]["restaurant_reputation"]["recent_scores"] == [88, 92])
		assert(migrated_v9["data"]["restaurant_reputation"]["total_reviews"] == 2)
		assert(migrated_v9["data"]["restaurant_expansion"]["records"].size() == 1)
		assert(migrated_v9["data"]["restaurant_expansion_buildings"]["records"].size() == 1)
		assert(migrated_v9["data"]["restaurant_expansion_buildings"]["records"][0]["purchase_cost"] == 1500000)
		assert(version_nine["schema_version"] == SaveData.RESTAURANT_BUILDING_PLACEMENT_SCHEMA_VERSION)
		assert(version_nine["business"]["level"] == old_level)
	print("[PASS] Version-9 migration maps all five legacy levels to 1/5/7/8/10 without losing progress")

	var invalid_v9_level: Dictionary = current.duplicate(true)
	invalid_v9_level["schema_version"] = SaveData.RESTAURANT_BUILDING_PLACEMENT_SCHEMA_VERSION
	invalid_v9_level["business"]["level"] = 6
	assert(SaveData.migrate(invalid_v9_level)["error"] == ERR_INVALID_DATA)
	print("[PASS] Version-9 migration rejects business levels outside the former five-stage range")


	# Version-10 saves already use the ten-stage identity map. Version 11 adds
	# the automatic expansion watermark without changing owned land or buildings.
	var version_ten: Dictionary = current.duplicate(true)
	version_ten["schema_version"] = SaveData.BUSINESS_PROGRESSION_V2_SCHEMA_VERSION
	version_ten["business"]["level"] = 8
	version_ten["business"].erase("automatic_expansion_level")
	version_ten["economy"]["money"] = 4567890
	version_ten["economy"]["total_earnings"] = 12345678
	version_ten["restaurant_expansion"]["records"] = [{
		"chunk_id": "expansion_p4_p0",
		"chunk_x": 4,
		"chunk_y": 0,
		"chunk_type": "dining_area",
		"purchase_cost": 250000
	}]
	version_ten["restaurant_expansion_buildings"]["records"] = [{
		"placement_id": "building_000001",
		"building_id": "dining_hall",
		"chunk_x": 4,
		"chunk_y": 0,
		"cell_x": 2,
		"cell_y": 2,
		"footprint_x": 12,
		"footprint_y": 10,
		"rotation_degrees": 0,
		"purchase_cost": 1500000
	}]
	var migrated_v10: Dictionary = SaveData.migrate(version_ten)
	assert(migrated_v10["error"] == OK)
	assert(migrated_v10["migrated"])
	assert(migrated_v10["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_v10["data"]["business"]["level"] == 8)
	assert(migrated_v10["data"]["business"]["automatic_expansion_level"] == 10)
	assert(migrated_v10["data"]["economy"]["money"] == 4567890)
	assert(migrated_v10["data"]["economy"]["total_earnings"] == 12345678)
	assert(migrated_v10["data"]["restaurant_expansion"]["records"].size() == 1)
	assert(migrated_v10["data"]["restaurant_expansion"]["records"][0]["purchase_cost"] == 250000)
	assert(migrated_v10["data"]["restaurant_expansion_buildings"]["records"].size() == 1)
	assert(migrated_v10["data"]["restaurant_expansion_buildings"]["records"][0]["purchase_cost"] == 1500000)
	assert(not version_ten["business"].has("automatic_expansion_level"))
	print("[PASS] Version-10 migration adds the expansion watermark and preserves economy, owned land, and placed buildings")

	# Version-11 saves receive a fresh accounting ledger. Historical lifetime
	# earnings and balance remain intact; unknown historic ingredient costs are
	# deliberately not fabricated.
	var version_eleven: Dictionary = current.duplicate(true)
	version_eleven["schema_version"] = SaveData.AUTOMATIC_RESTAURANT_EXPANSION_SCHEMA_VERSION
	version_eleven.erase("financial_accounting")
	version_eleven["economy"]["money"] = 7654321
	version_eleven["economy"]["total_earnings"] = 98765432
	version_eleven["business"]["level"] = 13
	version_eleven["business"]["automatic_expansion_level"] = 13
	var migrated_v11: Dictionary = SaveData.migrate(version_eleven)
	assert(migrated_v11["error"] == OK)
	assert(migrated_v11["migrated"])
	assert(migrated_v11["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_v11["data"]["economy"]["money"] == 7654321)
	assert(migrated_v11["data"]["economy"]["total_earnings"] == 98765432)
	assert(migrated_v11["data"]["business"]["level"] == 13)
	assert(migrated_v11["data"]["business"]["automatic_expansion_level"] == 13)
	assert(migrated_v11["data"]["financial_accounting"]["gross_revenue"] == 0)
	assert(migrated_v11["data"]["financial_accounting"]["ingredient_expenses"] == 0)
	assert(version_eleven["schema_version"] == SaveData.AUTOMATIC_RESTAURANT_EXPANSION_SCHEMA_VERSION)
	assert(not version_eleven.has("financial_accounting"))
	assert(migrated_v11["data"]["financial_accounting"]["recent_transactions"].is_empty())
	assert(migrated_v11["data"]["financial_accounting"]["product_totals"].is_empty())
	print("[PASS] Version-11 migration adds financial accounting without changing legacy progress")

	# Version-12 saves keep all accounting aggregates and gain an initially empty
	# recent-transaction history and product totals. Historical detail is not guessed.
	var version_twelve: Dictionary = current.duplicate(true)
	version_twelve["schema_version"] = SaveData.FINANCIAL_ACCOUNTING_SCHEMA_VERSION
	version_twelve["financial_accounting"].erase("recent_transactions")
	version_twelve["financial_accounting"].erase("product_totals")
	version_twelve["financial_accounting"]["gross_revenue"] = 125000
	version_twelve["financial_accounting"]["ingredient_expenses"] = 50000
	version_twelve["financial_accounting"]["other_income"] = 7500
	version_twelve["financial_accounting"]["other_expenses"] = 12000
	version_twelve["financial_accounting"]["completed_orders"] = 5
	version_twelve["financial_accounting"]["processed_order_keys"] = ["legacy-sale:1"]
	var migrated_v12: Dictionary = SaveData.migrate(version_twelve)
	assert(migrated_v12["error"] == OK)
	assert(migrated_v12["migrated"])
	assert(migrated_v12["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_v12["data"]["financial_accounting"]["gross_revenue"] == 125000)
	assert(migrated_v12["data"]["financial_accounting"]["ingredient_expenses"] == 50000)
	assert(migrated_v12["data"]["financial_accounting"]["other_income"] == 7500)
	assert(migrated_v12["data"]["financial_accounting"]["other_expenses"] == 12000)
	assert(migrated_v12["data"]["financial_accounting"]["completed_orders"] == 5)
	assert(migrated_v12["data"]["financial_accounting"]["processed_order_keys"] == ["legacy-sale:1"])
	assert(migrated_v12["data"]["financial_accounting"]["recent_transactions"].is_empty())
	assert(migrated_v12["data"]["financial_accounting"]["product_totals"].is_empty())
	assert(not version_twelve["financial_accounting"].has("recent_transactions"))
	print("[PASS] Version-12 migration preserves accounting totals and adds empty analytics history")

	# Version-13 saves migrate the former shared equipment level to every station.
	# This preserves the same production multiplier after the upgrade system splits.
	var version_thirteen: Dictionary = current.duplicate(true)
	version_thirteen["schema_version"] = SaveData.FINANCIAL_ANALYTICS_SCHEMA_VERSION
	version_thirteen["upgrades"]["production_equipment"] = 42
	version_thirteen["upgrades"].erase("production_stations")
	var migrated_v13: Dictionary = SaveData.migrate(version_thirteen)
	assert(migrated_v13["error"] == OK)
	assert(migrated_v13["migrated"])
	assert(migrated_v13["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_v13["data"]["upgrades"]["production_equipment"] == 42)
	for station_id in SaveData.PRODUCTION_STATION_UPGRADE_IDS:
		assert(migrated_v13["data"]["upgrades"]["production_stations"][station_id] == 42)
	assert(not version_thirteen["upgrades"].has("production_stations"))
	print("[PASS] Version-13 migration carries the legacy equipment level to all five independent stations")

	# Version-14 saves preserve current employee assignments and initialize
	# individual development progress at Level 1 without inventing experience.
	var version_fourteen: Dictionary = current.duplicate(true)
	version_fourteen["schema_version"] = SaveData.INDIVIDUAL_PRODUCTION_UPGRADE_SCHEMA_VERSION
	version_fourteen["employees"]["hired_ids"] = ["mas_joko"]
	version_fourteen["employees"]["station_assignments"] = {"mas_joko": "drink_counter"}
	version_fourteen["employees"].erase("employee_progress")
	version_fourteen["employees"].erase("processed_order_keys")
	version_fourteen["economy"]["money"] = 654321
	var migrated_v14: Dictionary = SaveData.migrate(version_fourteen)
	assert(migrated_v14["error"] == OK)
	assert(migrated_v14["migrated"])
	assert(migrated_v14["data"]["schema_version"] == SaveData.SCHEMA_VERSION)
	assert(migrated_v14["data"]["employees"]["hired_ids"] == ["mas_joko"])
	assert(migrated_v14["data"]["employees"]["station_assignments"]["mas_joko"] == "drink_counter")
	assert(migrated_v14["data"]["employees"]["employee_progress"]["mas_joko"]["total_experience"] == 0)
	assert(migrated_v14["data"]["employees"]["processed_order_keys"].is_empty())
	assert(migrated_v14["data"]["economy"]["money"] == 654321)
	print("[PASS] Version-14 migration adds employee experience while preserving roster, assignments, and economy")

	var invalid_employee_development: Dictionary = current.duplicate(true)
	invalid_employee_development["employees"]["hired_ids"] = ["mas_joko"]
	invalid_employee_development["employees"]["employee_progress"] = {"mas_joko": {"total_experience": -1}}
	assert(not SaveData.is_valid(invalid_employee_development))
	invalid_employee_development = current.duplicate(true)
	invalid_employee_development["employees"]["hired_ids"] = ["mas_joko"]
	invalid_employee_development["employees"]["employee_progress"] = {}
	assert(not SaveData.is_valid(invalid_employee_development))
	invalid_employee_development = current.duplicate(true)
	invalid_employee_development["employees"]["processed_order_keys"] = ["session:1", "session:1"]
	assert(not SaveData.is_valid(invalid_employee_development))
	print("[PASS] Invalid employee experience maps and duplicate processed-order keys are rejected")

	var invalid_station_upgrades: Dictionary = current.duplicate(true)
	invalid_station_upgrades["upgrades"]["production_stations"]["grill"] = 0
	assert(not SaveData.is_valid(invalid_station_upgrades))
	invalid_station_upgrades = current.duplicate(true)
	invalid_station_upgrades["upgrades"]["production_stations"].erase("stove")
	assert(not SaveData.is_valid(invalid_station_upgrades))
	invalid_station_upgrades = current.duplicate(true)
	invalid_station_upgrades["upgrades"]["production_stations"]["unknown_station"] = 2
	assert(not SaveData.is_valid(invalid_station_upgrades))
	print("[PASS] Invalid or incomplete individual station upgrade maps are rejected")

	# Invalid analytics transactions are rejected.
	var invalid_financial_analytics: Dictionary = current.duplicate(true)
	invalid_financial_analytics["financial_accounting"]["recent_transactions"] = [{
		"type": "sale",
		"label": "Sate Lilit",
		"amount": 25000,
		"ingredient_cost": 10000,
		"cash_delta": 123,
		"timestamp": 1,
		"product_id": "sate_lilit",
		"order_key": "session:1"
	}]
	assert(not SaveData.is_valid(invalid_financial_analytics))
	print("[PASS] Invalid financial transaction analytics are rejected")

	# Invalid reputation data is rejected rather than silently normalized.
	var invalid_reputation: Dictionary = current.duplicate(true)
	invalid_reputation["restaurant_reputation"]["recent_scores"] = [101]
	invalid_reputation["restaurant_reputation"]["total_reviews"] = 1
	invalid_reputation["restaurant_reputation"]["processed_order_keys"] = ["session:1"]
	assert(not SaveData.is_valid(invalid_reputation))
	invalid_reputation = current.duplicate(true)
	invalid_reputation["restaurant_reputation"]["total_reviews"] = -1
	assert(not SaveData.is_valid(invalid_reputation))
	invalid_reputation = current.duplicate(true)
	invalid_reputation["restaurant_reputation"]["recent_scores"] = [88, 90]
	invalid_reputation["restaurant_reputation"]["total_reviews"] = 2
	invalid_reputation["restaurant_reputation"]["processed_order_keys"] = ["session:1", "session:1"]
	assert(not SaveData.is_valid(invalid_reputation))
	print("[PASS] Restaurant reputation save validation rejects invalid scores, counts, and duplicate order identities")

	# Expansion ownership must use unique, connected, supported chunk records.
	var expansion_save: Dictionary = current.duplicate(true)
	expansion_save["restaurant_expansion"]["records"] = [{
		"chunk_id": "expansion_p4_p0",
		"chunk_x": 4,
		"chunk_y": 0,
		"chunk_type": "dining_area",
		"purchase_cost": 250000
	}]
	assert(SaveData.is_valid(expansion_save))
	var expansion_round_trip: Variant = JSON.parse_string(JSON.stringify(expansion_save))
	assert(SaveData.is_valid(expansion_round_trip))
	print("[PASS] Restaurant expansion ownership validates after JSON serialization round trip")

	var invalid_expansion: Dictionary = expansion_save.duplicate(true)
	invalid_expansion["restaurant_expansion"]["records"].append(
		invalid_expansion["restaurant_expansion"]["records"][0].duplicate(true)
	)
	assert(not SaveData.is_valid(invalid_expansion))
	invalid_expansion = expansion_save.duplicate(true)
	invalid_expansion["restaurant_expansion"]["records"][0]["chunk_type"] = "unknown_area"
	assert(not SaveData.is_valid(invalid_expansion))
	invalid_expansion = expansion_save.duplicate(true)
	invalid_expansion["restaurant_expansion"]["records"][0]["purchase_cost"] = -1
	assert(not SaveData.is_valid(invalid_expansion))
	invalid_expansion = expansion_save.duplicate(true)
	invalid_expansion["restaurant_expansion"]["records"][0]["chunk_x"] = 20
	invalid_expansion["restaurant_expansion"]["records"][0]["chunk_y"] = 20
	invalid_expansion["restaurant_expansion"]["records"][0]["chunk_id"] = "expansion_p20_p20"
	assert(not SaveData.is_valid(invalid_expansion))
	print("[PASS] Restaurant expansion rejects duplicate, unsupported, invalid-cost, and disconnected land records")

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

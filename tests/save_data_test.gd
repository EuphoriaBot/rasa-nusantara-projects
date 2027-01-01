
extends Node


func _ready() -> void:
	var data: Dictionary = SaveData.create_default()

	# Test 1: Default save
	assert(SaveData.is_valid(data))

	print("[PASS] Default save data validation")

	# Test 2: Default economy
	assert(data["economy"]["money"] == 0)
	assert(data["economy"]["total_earnings"] == 0)
	assert(data["financial_accounting"]["gross_revenue"] == 0)
	assert(data["financial_accounting"]["ingredient_expenses"] == 0)
	assert(data["financial_accounting"]["other_income"] == 0)
	assert(data["financial_accounting"]["other_expenses"] == 0)
	assert(data["financial_accounting"]["completed_orders"] == 0)

	print("[PASS] Default economy values")

	# Test 3: Default progression
	assert(data["business"]["level"] == 1)
	assert(data["business"]["automatic_expansion_level"] == 10)
	assert(data["schema_version"] == SaveData.SCHEMA_VERSION)

	assert(
		data["upgrades"]["production_equipment"] == 1
	)
	assert(data["upgrades"]["production_stations"] == {
		"drink_counter": 1,
		"fryer": 1,
		"stove": 1,
		"boiling_pot": 1,
		"grill": 1
	})

	assert(data["employees"]["hired_ids"].is_empty())
	assert(data["employees"]["station_assignments"].is_empty())
	assert(data["employees"]["employee_progress"].is_empty())
	assert(data["employees"]["processed_order_keys"].is_empty())
	assert(data["stations"]["unlocked_ids"] == ["drink_counter"])
	assert(data["restaurant_reputation"]["recent_scores"].is_empty())
	assert(data["restaurant_reputation"]["total_reviews"] == 0)
	assert(data["restaurant_reputation"]["processed_order_keys"].is_empty())
	assert(data["restaurant_expansion"]["version"] == 1)
	assert(data["restaurant_expansion"]["records"].is_empty())
	assert(data["restaurant_expansion_buildings"]["version"] == 1)
	assert(data["restaurant_expansion_buildings"]["records"].is_empty())

	print("[PASS] Default progression values")

	var invalid_financial: Dictionary = data.duplicate(true)
	invalid_financial["financial_accounting"]["ingredient_expenses"] = 1
	assert(not SaveData.is_valid(invalid_financial))
	invalid_financial = data.duplicate(true)
	invalid_financial["financial_accounting"]["other_expenses"] = -1
	assert(not SaveData.is_valid(invalid_financial))
	invalid_financial = data.duplicate(true)
	invalid_financial["financial_accounting"]["processed_order_keys"] = ["sale:1", "sale:1"]
	assert(not SaveData.is_valid(invalid_financial))
	print("[PASS] Financial accounting snapshot validation")

	# Test 4: Independent save instances
	var second: Dictionary = SaveData.create_default()

	second["economy"]["money"] = 50000

	assert(data["economy"]["money"] == 0)

	print("[PASS] Independent save data instances")

	# Test 5: Valid player progression
	data["economy"]["money"] = 250000
	data["economy"]["total_earnings"] = 475000
	data["business"]["level"] = 2
	data["upgrades"]["production_equipment"] = 4
	data["upgrades"]["production_stations"]["drink_counter"] = 4
	data["employees"]["hired_ids"] = ["mas_joko"]
	data["employees"]["employee_progress"] = {"mas_joko": {"total_experience": 0}}
	data["employees"]["station_assignments"] = {"mas_joko": "drink_counter"}
	data["saved_at_unix"] = 1796450000

	assert(SaveData.is_valid(data))

	print("[PASS] Valid player progression")

	var expansion_progression: Dictionary = data.duplicate(true)
	expansion_progression["business"]["level"] = 50
	expansion_progression["business"]["automatic_expansion_level"] = 50
	assert(SaveData.is_valid(expansion_progression))
	expansion_progression["business"]["level"] = 51
	assert(not SaveData.is_valid(expansion_progression))
	expansion_progression = data.duplicate(true)
	expansion_progression["business"]["automatic_expansion_level"] = 51
	assert(not SaveData.is_valid(expansion_progression))
	print("[PASS] Save schema accepts Level 50 and rejects levels above the progression cap")

	# Test 6: JSON serialization
	var json_text: String = JSON.stringify(data)

	var restored: Variant = JSON.parse_string(
		json_text
	)

	assert(SaveData.is_valid(restored))

	assert(
		int(restored["economy"]["money"]) == 250000
	)

	assert(
		int(restored["upgrades"]["production_equipment"])
		== 4
	)

	assert(
		restored["employees"]["hired_ids"]
		== ["mas_joko"]
	)
	assert(
		restored["employees"]["station_assignments"]["mas_joko"]
		== "drink_counter"
	)

	print("[PASS] JSON serialization round trip")

	# Test 7: Invalid root data
	assert(not SaveData.is_valid(null))
	assert(not SaveData.is_valid([]))
	assert(not SaveData.is_valid("invalid"))

	print("[PASS] Invalid root data rejection")

	# Test 8: Unsupported schema version
	var invalid: Dictionary = data.duplicate(true)

	invalid["schema_version"] = 999

	assert(not SaveData.is_valid(invalid))

	print("[PASS] Unsupported schema rejection")

	# Test 9: Missing required section
	invalid = data.duplicate(true)
	invalid.erase("economy")

	assert(not SaveData.is_valid(invalid))

	print("[PASS] Missing section rejection")

	# Test 10: Negative money
	invalid = data.duplicate(true)
	invalid["economy"]["money"] = -5000

	assert(not SaveData.is_valid(invalid))

	print("[PASS] Negative money rejection")

	# Test 11: Invalid number type
	invalid = data.duplicate(true)
	invalid["economy"]["money"] = "5000"

	assert(not SaveData.is_valid(invalid))

	print("[PASS] Invalid number type rejection")

	# Test 12: Fractional money
	invalid = data.duplicate(true)
	invalid["economy"]["money"] = 5000.5

	assert(not SaveData.is_valid(invalid))

	print("[PASS] Fractional money rejection")

	# Test 13: Invalid progression
	invalid = data.duplicate(true)
	invalid["upgrades"]["production_equipment"] = 0

	assert(not SaveData.is_valid(invalid))

	print("[PASS] Invalid progression rejection")

	# Test 14: Invalid employee ID
	invalid = data.duplicate(true)
	invalid["employees"]["hired_ids"] = [""]

	assert(not SaveData.is_valid(invalid))

	print("[PASS] Invalid employee ID rejection")

	# Test 15: Duplicate employees
	invalid = data.duplicate(true)

	invalid["employees"]["hired_ids"] = [
		"mas_joko",
		"mas_joko"
	]

	assert(not SaveData.is_valid(invalid))

	print("[PASS] Duplicate employee rejection")

	# Employee station assignments must reference hired employees and unlocked stations.
	invalid = data.duplicate(true)
	invalid["employees"]["station_assignments"] = {"unknown_employee": "drink_counter"}
	assert(not SaveData.is_valid(invalid))

	invalid = data.duplicate(true)
	invalid["employees"]["station_assignments"] = {"mas_joko": "grill"}
	assert(not SaveData.is_valid(invalid))

	invalid = data.duplicate(true)
	invalid["stations"]["unlocked_ids"] = ["drink_counter", "grill"]
	invalid["employees"]["station_assignments"] = {"mas_joko": "Grill"}
	assert(not SaveData.is_valid(invalid))
	print("[PASS] Employee station assignment validation")

	# Test 16: Invalid timestamp
	invalid = data.duplicate(true)
	invalid["saved_at_unix"] = -1

	assert(not SaveData.is_valid(invalid))

	print("[PASS] Invalid timestamp rejection")

	# Test 17: Unsafe integer
	invalid = data.duplicate(true)

	invalid["economy"]["money"] = (
		SaveData.MAX_SAFE_INTEGER + 1
	)

	assert(not SaveData.is_valid(invalid))

	print("[PASS] Unsafe integer rejection")

	# Test 18: Extensible save structure
	var extended: Dictionary = data.duplicate(true)
	extended["furniture"]["custom_extension"] = {
		"legacy_label": "wooden_table"
	}

	assert(SaveData.is_valid(extended))
	assert(extended["furniture"]["owned_counts"].is_empty())
	assert(extended["furniture"]["placements"].is_empty())

	print("[PASS] Extensible save structure")

	# Production-station ownership is part of the current save schema.
	var station_save: Dictionary = data.duplicate(true)
	station_save["stations"]["unlocked_ids"] = ["drink_counter", "fryer"]
	assert(SaveData.is_valid(station_save))

	station_save = data.duplicate(true)
	station_save["stations"]["unlocked_ids"] = ["fryer"]
	assert(not SaveData.is_valid(station_save))

	station_save = data.duplicate(true)
	station_save["stations"]["unlocked_ids"] = ["drink_counter", "fryer", "fryer"]
	assert(not SaveData.is_valid(station_save))

	station_save = data.duplicate(true)
	station_save["stations"]["unlocked_ids"] = ["Drink_Counter"]
	assert(not SaveData.is_valid(station_save))

	station_save = data.duplicate(true)
	station_save.erase("stations")
	assert(not SaveData.is_valid(station_save))

	print("[PASS] Production station ownership validation")

	var reputation_save: Dictionary = data.duplicate(true)
	reputation_save["restaurant_reputation"]["recent_scores"] = [88, 92]
	reputation_save["restaurant_reputation"]["total_reviews"] = 2
	reputation_save["restaurant_reputation"]["processed_order_keys"] = ["session:1", "session:2"]
	assert(SaveData.is_valid(reputation_save))

	# JSON parsers can return integer-valued JSON numbers as floats. A persisted
	# reputation record must remain valid after a real serialization round trip.
	var reputation_json: String = JSON.stringify(reputation_save)
	var reputation_round_trip: Variant = JSON.parse_string(reputation_json)
	assert(typeof(reputation_round_trip) == TYPE_DICTIONARY)
	assert(SaveData.is_valid(reputation_round_trip))
	assert(
		SaveData.is_valid_json_integer(
			reputation_round_trip["restaurant_reputation"]["total_reviews"],
			0
		)
	)
	print("[PASS] Restaurant reputation validates after JSON serialization round trip")

	reputation_save["restaurant_reputation"]["recent_scores"] = [101, 92]
	assert(not SaveData.is_valid(reputation_save))
	reputation_save = data.duplicate(true)
	reputation_save["restaurant_reputation"]["recent_scores"] = [88, 92]
	reputation_save["restaurant_reputation"]["total_reviews"] = 2
	reputation_save["restaurant_reputation"]["processed_order_keys"] = ["session:1", "session:1"]
	assert(not SaveData.is_valid(reputation_save))
	print("[PASS] Restaurant reputation persistence validation")

	var expansion_save: Dictionary = SaveData.create_default()
	expansion_save["restaurant_expansion"]["records"] = [{
		"chunk_id": "expansion_p4_p0",
		"chunk_x": 4,
		"chunk_y": 0,
		"chunk_type": "garden",
		"purchase_cost": 200000
	}]
	var expansion_json: String = JSON.stringify(expansion_save)
	var expansion_round_trip: Variant = JSON.parse_string(expansion_json)
	assert(SaveData.is_valid(expansion_round_trip))
	assert(int(expansion_round_trip["restaurant_expansion"]["records"][0]["purchase_cost"]) == 200000)
	print("[PASS] Restaurant expansion ownership validates after JSON serialization round trip")

	var buildings_save: Dictionary = SaveData.create_default()
	buildings_save["restaurant_expansion"]["records"] = [{
		"chunk_id": "expansion_p4_p0",
		"chunk_x": 4,
		"chunk_y": 0,
		"chunk_type": "dining_area",
		"purchase_cost": 250000
	}]
	buildings_save["restaurant_expansion_buildings"]["records"] = [{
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
	var buildings_round_trip: Variant = JSON.parse_string(JSON.stringify(buildings_save))
	assert(SaveData.is_valid(buildings_round_trip))
	assert(buildings_round_trip["restaurant_expansion_buildings"]["records"].size() == 1)
	print("[PASS] Expansion building placements validate after JSON serialization round trip")

	var invalid_buildings: Dictionary = buildings_save.duplicate(true)
	invalid_buildings["restaurant_expansion_buildings"]["records"][0]["cell_x"] = 8
	assert(not SaveData.is_valid(invalid_buildings))
	invalid_buildings = buildings_save.duplicate(true)
	invalid_buildings["restaurant_expansion_buildings"]["records"][0]["building_id"] = "kitchen_annex"
	assert(not SaveData.is_valid(invalid_buildings))
	invalid_buildings = buildings_save.duplicate(true)
	invalid_buildings["restaurant_expansion_buildings"]["records"][0]["chunk_x"] = 5
	assert(not SaveData.is_valid(invalid_buildings))
	print("[PASS] Expansion building validation rejects out-of-bounds, wrong-land, and unowned placements")

	invalid_buildings = buildings_save.duplicate(true)
	var overlapping_record: Dictionary = invalid_buildings["restaurant_expansion_buildings"]["records"][0].duplicate(true)
	overlapping_record["placement_id"] = "building_000002"
	invalid_buildings["restaurant_expansion_buildings"]["records"].append(overlapping_record)
	assert(not SaveData.is_valid(invalid_buildings))

	invalid_buildings = buildings_save.duplicate(true)
	invalid_buildings["restaurant_expansion_buildings"]["records"][0]["rotation_degrees"] = 45
	assert(not SaveData.is_valid(invalid_buildings))

	invalid_buildings = buildings_save.duplicate(true)
	invalid_buildings["restaurant_expansion_buildings"]["records"][0]["purchase_cost"] = 0
	assert(not SaveData.is_valid(invalid_buildings))
	print("[PASS] Expansion building validation rejects overlapping records, invalid rotation, and non-positive costs")

	invalid_buildings = buildings_save.duplicate(true)
	invalid_buildings["restaurant_expansion_buildings"]["records"][0]["placement_id"] = "building_custom"
	assert(not SaveData.is_valid(invalid_buildings))

	invalid_buildings = buildings_save.duplicate(true)
	invalid_buildings["restaurant_expansion_buildings"]["records"][0]["footprint_x"] = 16
	invalid_buildings["restaurant_expansion_buildings"]["records"][0]["footprint_y"] = 16
	assert(not SaveData.is_valid(invalid_buildings))
	print("[PASS] Expansion building validation enforces deterministic IDs and footprint limits")

	print("[SUCCESS] All SaveData tests passed!")

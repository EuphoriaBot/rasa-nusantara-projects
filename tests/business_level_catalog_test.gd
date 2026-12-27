extends Node

const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)


func _ready() -> void:
	# Test 1: Catalog initialization.
	assert(BUSINESS_CATALOG != null)
	assert(BUSINESS_CATALOG.is_valid())
	print("[PASS] Business level catalog initializes with valid progression data")

	# Test 2: Five ordered progression levels.
	assert(BUSINESS_CATALOG.get_level_count() == 5)
	assert(BUSINESS_CATALOG.get_max_level() == 5)
	for expected_level in range(1, 6):
		assert(BUSINESS_CATALOG.has_level(expected_level))
		assert(BUSINESS_CATALOG.get_level_data(expected_level).level == expected_level)
	print("[PASS] Five business levels are contiguous and ordered")

	# Test 3: Level 1 preserves current gameplay capacity.
	var level_one: BusinessLevelData = BUSINESS_CATALOG.get_level_data(1)
	assert(level_one.display_name == "Gerobak Kecil")
	assert(level_one.business_type == "cart")
	assert(level_one.visual_stage_id == "cart")
	assert(level_one.upgrade_cost == 0)
	assert(level_one.required_total_earnings == 0)
	assert(level_one.max_customer_capacity == 5)
	assert(level_one.max_employee_capacity == 1)
	assert(level_one.max_active_menu_slots == 3)
	print("[PASS] Level 1 matches the existing cart gameplay baseline")

	# Test 4: Business identity transitions.
	assert(BUSINESS_CATALOG.get_level_data(2).display_name == "Warung Tenda")
	assert(BUSINESS_CATALOG.get_level_data(3).display_name == "Warung Makan")
	assert(BUSINESS_CATALOG.get_level_data(4).display_name == "Rumah Makan")
	assert(BUSINESS_CATALOG.get_level_data(5).display_name == "Restoran Nusantara")
	print("[PASS] Business identity progresses from cart to restaurant")

	# Test 5: Requirements increase without affecting existing business runtime.
	var previous_cost: int = 0
	var previous_earnings: int = 0
	for level_data in BUSINESS_CATALOG.get_all_levels():
		if level_data.level > 1:
			assert(level_data.upgrade_cost > previous_cost)
			assert(level_data.required_total_earnings > previous_earnings)
		previous_cost = level_data.upgrade_cost
		previous_earnings = level_data.required_total_earnings
	print("[PASS] Upgrade costs and lifetime earnings requirements increase")

	# Test 6: Capacity grows with business progression.
	var previous_customers: int = 0
	var previous_employees: int = 0
	var previous_menu_slots: int = 0
	for level_data in BUSINESS_CATALOG.get_all_levels():
		assert(level_data.max_customer_capacity >= previous_customers)
		assert(level_data.max_employee_capacity >= previous_employees)
		assert(level_data.max_active_menu_slots >= previous_menu_slots)
		previous_customers = level_data.max_customer_capacity
		previous_employees = level_data.max_employee_capacity
		previous_menu_slots = level_data.max_active_menu_slots
	print("[PASS] Customer, employee, and menu capacities never decrease")
	assert(BUSINESS_CATALOG.get_level_data(1).max_customer_capacity == 5)
	assert(BUSINESS_CATALOG.get_level_data(2).max_customer_capacity == 8)
	assert(BUSINESS_CATALOG.get_level_data(3).max_customer_capacity == 12)
	assert(BUSINESS_CATALOG.get_level_data(4).max_customer_capacity == 18)
	assert(BUSINESS_CATALOG.get_level_data(5).max_customer_capacity == 25)
	assert(BUSINESS_CATALOG.get_level_data(1).max_active_menu_slots == 3)
	assert(BUSINESS_CATALOG.get_level_data(2).max_active_menu_slots == 5)
	assert(BUSINESS_CATALOG.get_level_data(3).max_active_menu_slots == 7)
	assert(BUSINESS_CATALOG.get_level_data(4).max_active_menu_slots == 9)
	assert(BUSINESS_CATALOG.get_level_data(5).max_active_menu_slots == 12)
	assert(BUSINESS_CATALOG.get_max_customer_capacity() == 25)
	assert(BUSINESS_CATALOG.get_max_active_menu_slots() == 12)
	print("[PASS] Business customer and menu capacity values match Levels 1–5")

	# Test 7: Current station gates remain aligned with business levels.
	assert(BUSINESS_CATALOG.get_level_data(1).unlocked_feature_ids.has("basic_counter"))
	assert(BUSINESS_CATALOG.get_level_data(2).unlocked_feature_ids.has("fryer_access"))
	assert(BUSINESS_CATALOG.get_level_data(2).unlocked_feature_ids.has("stove_access"))
	assert(BUSINESS_CATALOG.get_level_data(3).unlocked_feature_ids.has("boiling_pot_access"))
	assert(BUSINESS_CATALOG.get_level_data(3).unlocked_feature_ids.has("grill_access"))
	print("[PASS] Planned station access features align with existing level requirements")

	# Test 8: Future customization and customer features are represented.
	assert(BUSINESS_CATALOG.get_level_data(2).unlocked_feature_ids.has("furniture_placement"))
	assert(BUSINESS_CATALOG.get_level_data(3).unlocked_feature_ids.has("basic_decoration"))
	assert(BUSINESS_CATALOG.get_level_data(5).unlocked_feature_ids.has("vip_customers"))
	assert(BUSINESS_CATALOG.get_level_data(5).unlocked_feature_ids.has("online_delivery"))
	print("[PASS] Future furniture, decoration, VIP, and delivery feature IDs are represented")

	# Test 9: Next-level lookup and maximum-level behavior.
	assert(BUSINESS_CATALOG.get_next_level_data(1).level == 2)
	assert(BUSINESS_CATALOG.get_next_level_data(4).level == 5)
	assert(BUSINESS_CATALOG.get_next_level_data(5) == null)
	assert(BUSINESS_CATALOG.get_level_data(0) == null)
	assert(BUSINESS_CATALOG.get_level_data(99) == null)
	print("[PASS] Next-level and unknown-level lookup")

	# Test 10: Resource lookup isolation.
	var modified_level: BusinessLevelData = BUSINESS_CATALOG.get_level_data(2)
	modified_level.display_name = "Changed Name"
	modified_level.unlocked_feature_ids.append("unexpected_feature")
	var original_level: BusinessLevelData = BUSINESS_CATALOG.get_level_data(2)
	assert(original_level.display_name == "Warung Tenda")
	assert(not original_level.unlocked_feature_ids.has("unexpected_feature"))
	print("[PASS] Business level lookup returns isolated Resource copies")

	# Test 11: Empty and missing-resource catalogs are rejected.
	var candidate := BusinessLevelCatalog.new()
	assert(not candidate.is_valid())
	candidate.levels.append(null)
	assert(not candidate.is_valid())
	print("[PASS] Empty and missing-resource catalogs are rejected")

	# Test 12: Invalid level identity and capacity are rejected.
	var invalid_level: BusinessLevelData = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.level = 0
	assert(not invalid_level.is_valid())
	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.max_customer_capacity = 0
	assert(not invalid_level.is_valid())
	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.max_employee_capacity = 0
	assert(not invalid_level.is_valid())
	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.max_active_menu_slots = 0
	assert(not invalid_level.is_valid())
	print("[PASS] Invalid level identity and business capacities are rejected")

	# Test 13: Invalid economy requirements are rejected.
	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.upgrade_cost = -1
	assert(not invalid_level.is_valid())
	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.required_total_earnings = -1
	assert(not invalid_level.is_valid())
	print("[PASS] Invalid upgrade cost and total earnings requirements are rejected")

	# Test 14: Feature ID validation and duplicate protection.
	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.unlocked_feature_ids.append("Not Valid")
	assert(not invalid_level.is_valid())
	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.unlocked_feature_ids.append("fryer_access")
	assert(not invalid_level.is_valid())
	print("[PASS] Malformed and duplicate feature IDs are rejected")

	# Test 15: Duplicate and skipped levels are rejected.
	candidate = BusinessLevelCatalog.new()
	candidate.levels = BUSINESS_CATALOG.get_all_levels()
	candidate.levels[1].level = 1
	assert(not candidate.is_valid())
	candidate = BusinessLevelCatalog.new()
	candidate.levels = BUSINESS_CATALOG.get_all_levels()
	candidate.levels[1].level = 3
	assert(not candidate.is_valid())
	print("[PASS] Duplicate and skipped business levels are rejected")

	# Test 16: Duplicate visual stage IDs and decreasing progression are rejected.
	candidate = BusinessLevelCatalog.new()
	candidate.levels = BUSINESS_CATALOG.get_all_levels()
	candidate.levels[1].visual_stage_id = "cart"
	assert(not candidate.is_valid())
	candidate = BusinessLevelCatalog.new()
	candidate.levels = BUSINESS_CATALOG.get_all_levels()
	candidate.levels[2].max_customer_capacity = 4
	assert(not candidate.is_valid())
	print("[PASS] Duplicate visual stages and decreasing capacities are rejected")

	# Test 17: Feature progression preserves previously unlocked features.
	candidate = BusinessLevelCatalog.new()
	candidate.levels = BUSINESS_CATALOG.get_all_levels()
	candidate.levels[1].unlocked_feature_ids.erase("basic_counter")
	assert(not candidate.is_valid())
	print("[PASS] Previously unlocked business features cannot disappear")

	print("[SUCCESS] All BusinessLevelCatalog tests passed!")

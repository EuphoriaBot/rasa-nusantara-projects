extends Node

const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const EXPECTED_NAMES: Array[String] = [
	"Gerobak Dorong",
	"Gerobak Motor",
	"Lapak Kaki Lima",
	"Kios Kuliner",
	"Warung Tenda",
	"Food Truck Hub",
	"Kedai Permanen",
	"Rumah Makan",
	"Restoran Keluarga",
	"Restoran Nusantara"
]
const EXPECTED_TYPES: Array[String] = [
	"cart", "motor_cart", "street_food_stall", "food_kiosk", "street_warung",
	"food_truck_hub", "permanent_eatery", "restaurant", "family_restaurant",
	"premium_restaurant"
]
const EXPECTED_CUSTOMERS: Array[int] = [5, 6, 7, 8, 8, 10, 12, 18, 22, 25]
const EXPECTED_EMPLOYEES: Array[int] = [1, 1, 1, 2, 2, 2, 3, 5, 6, 8]
const EXPECTED_MENU_SLOTS: Array[int] = [3, 3, 4, 4, 5, 6, 7, 9, 10, 12]


func _ready() -> void:
	assert(BUSINESS_CATALOG != null)
	assert(BUSINESS_CATALOG.is_valid())
	print("[PASS] Business level catalog initializes with valid progression data")

	assert(BUSINESS_CATALOG.get_level_count() == 50)
	assert(BUSINESS_CATALOG.get_max_level() == 50)
	for expected_level in range(1, 51):
		assert(BUSINESS_CATALOG.has_level(expected_level))
		assert(BUSINESS_CATALOG.get_level_data(expected_level).level == expected_level)
	print("[PASS] Fifty business levels are contiguous and ordered")

	var level_one: BusinessLevelData = BUSINESS_CATALOG.get_level_data(1)
	assert(level_one.display_name == "Gerobak Dorong")
	assert(level_one.business_type == "cart")
	assert(level_one.visual_stage_id == "cart")
	assert(level_one.upgrade_cost == 0)
	assert(level_one.required_total_earnings == 0)
	assert(level_one.max_customer_capacity == 5)
	assert(level_one.max_employee_capacity == 1)
	assert(level_one.max_active_menu_slots == 3)
	print("[PASS] Level 1 preserves the original cart gameplay baseline")

	for index in range(10):
		var level_data: BusinessLevelData = BUSINESS_CATALOG.get_level_data(index + 1)
		assert(level_data.display_name == EXPECTED_NAMES[index])
		assert(level_data.business_type == EXPECTED_TYPES[index])
		assert(level_data.max_customer_capacity == EXPECTED_CUSTOMERS[index])
		assert(level_data.max_employee_capacity == EXPECTED_EMPLOYEES[index])
		assert(level_data.max_active_menu_slots == EXPECTED_MENU_SLOTS[index])
	print("[PASS] Ten business identities and capacities match the progression design")

	var previous_cost: int = 0
	var previous_earnings: int = 0
	for level_data in BUSINESS_CATALOG.get_all_levels():
		if level_data.level > 1:
			assert(level_data.upgrade_cost > previous_cost)
			assert(level_data.required_total_earnings > previous_earnings)
		previous_cost = level_data.upgrade_cost
		previous_earnings = level_data.required_total_earnings
	print("[PASS] Upgrade costs and lifetime earnings requirements increase")

	var previous_customers: int = 0
	var previous_employees: int = 0
	var previous_slots: int = 0
	for level_data in BUSINESS_CATALOG.get_all_levels():
		assert(level_data.max_customer_capacity >= previous_customers)
		assert(level_data.max_employee_capacity >= previous_employees)
		assert(level_data.max_active_menu_slots >= previous_slots)
		previous_customers = level_data.max_customer_capacity
		previous_employees = level_data.max_employee_capacity
		previous_slots = level_data.max_active_menu_slots
	assert(BUSINESS_CATALOG.get_max_customer_capacity() == 105)
	assert(BUSINESS_CATALOG.get_max_active_menu_slots() == 20)
	print("[PASS] Customer, employee, and menu capacities never decrease")

	assert(BUSINESS_CATALOG.get_level_data(1).unlocked_feature_ids.has("basic_counter"))
	assert(not BUSINESS_CATALOG.get_level_data(2).unlocked_feature_ids.has("fryer_access"))
	assert(BUSINESS_CATALOG.get_level_data(5).unlocked_feature_ids.has("fryer_access"))
	assert(BUSINESS_CATALOG.get_level_data(5).unlocked_feature_ids.has("stove_access"))
	assert(BUSINESS_CATALOG.get_level_data(7).unlocked_feature_ids.has("boiling_pot_access"))
	assert(BUSINESS_CATALOG.get_level_data(7).unlocked_feature_ids.has("grill_access"))
	assert(BUSINESS_CATALOG.get_level_data(10).unlocked_feature_ids.has("vip_customers"))
	assert(BUSINESS_CATALOG.get_level_data(10).unlocked_feature_ids.has("online_delivery"))
	for progression_level in BUSINESS_CATALOG.get_all_levels():
		assert(not progression_level.unlocked_feature_ids.has("restaurant_expansion"))
		assert(not progression_level.unlocked_feature_ids.has("additional_restaurant_area"))
	print("[PASS] Business progression does not expose manual land-purchase or additional-area unlocks")
	print("[PASS] Station, furniture, VIP, and delivery unlocks align with the new stages")

	assert(BUSINESS_CATALOG.get_next_level_data(1).level == 2)
	assert(BUSINESS_CATALOG.get_next_level_data(9).level == 10)
	assert(BUSINESS_CATALOG.get_next_level_data(10).level == 11)
	assert(BUSINESS_CATALOG.get_next_level_data(49).level == 50)
	assert(BUSINESS_CATALOG.get_next_level_data(50) == null)
	assert(BUSINESS_CATALOG.get_level_data(0) == null)
	assert(BUSINESS_CATALOG.get_level_data(51) == null)
	assert(BUSINESS_CATALOG.get_level_data(99) == null)
	for expansion_level in range(11, 51):
		var expansion_data: BusinessLevelData = BUSINESS_CATALOG.get_level_data(expansion_level)
		assert(expansion_data.business_type == "premium_restaurant")
		assert(expansion_data.visual_stage_id == "premium_restaurant")
		assert(expansion_data.display_name == "Restoran Nusantara")
	assert(BUSINESS_CATALOG.get_level_data(11).unlocked_feature_ids.has("automatic_restaurant_expansion"))
	assert(BUSINESS_CATALOG.get_level_data(13).unlocked_feature_ids.has("regional_pavilion_expansion"))
	assert(BUSINESS_CATALOG.get_level_data(16).unlocked_feature_ids.has("vip_dining_expansion"))
	assert(BUSINESS_CATALOG.get_level_data(36).unlocked_feature_ids.has("rooftop_dining_expansion"))
	assert(BUSINESS_CATALOG.get_level_data(50).unlocked_feature_ids.has("grand_culinary_estate"))
	print("[PASS] Level 11-50 keep the same restaurant identity and expose automatic expansion milestones")

	var modified_level: BusinessLevelData = BUSINESS_CATALOG.get_level_data(2)
	modified_level.display_name = "Changed Name"
	modified_level.unlocked_feature_ids.append("unexpected_feature")
	var original_level: BusinessLevelData = BUSINESS_CATALOG.get_level_data(2)
	assert(original_level.display_name == "Gerobak Motor")
	assert(not original_level.unlocked_feature_ids.has("unexpected_feature"))
	print("[PASS] Business level lookup returns isolated Resource copies")

	var candidate := BusinessLevelCatalog.new()
	assert(not candidate.is_valid())
	candidate.levels.append(null)
	assert(not candidate.is_valid())
	print("[PASS] Empty and missing-resource catalogs are rejected")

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

	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.upgrade_cost = -1
	assert(not invalid_level.is_valid())
	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.required_total_earnings = -1
	assert(not invalid_level.is_valid())
	print("[PASS] Invalid economy requirements are rejected")

	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.unlocked_feature_ids.append("Not Valid")
	assert(not invalid_level.is_valid())
	invalid_level = BUSINESS_CATALOG.get_level_data(2)
	invalid_level.unlocked_feature_ids.append("basic_counter")
	assert(not invalid_level.is_valid())
	print("[PASS] Malformed and duplicate feature IDs are rejected")

	candidate = BusinessLevelCatalog.new()
	candidate.levels = BUSINESS_CATALOG.get_all_levels()
	candidate.levels[1].level = 1
	assert(not candidate.is_valid())
	candidate = BusinessLevelCatalog.new()
	candidate.levels = BUSINESS_CATALOG.get_all_levels()
	candidate.levels[1].level = 3
	assert(not candidate.is_valid())
	print("[PASS] Duplicate and skipped business levels are rejected")

	candidate = BusinessLevelCatalog.new()
	candidate.levels = BUSINESS_CATALOG.get_all_levels()
	candidate.levels[1].visual_stage_id = "cart"
	assert(not candidate.is_valid())
	candidate = BusinessLevelCatalog.new()
	candidate.levels = BUSINESS_CATALOG.get_all_levels()
	candidate.levels[2].max_customer_capacity = 4
	assert(not candidate.is_valid())
	print("[PASS] Duplicate visual stages and decreasing capacities are rejected")

	candidate = BusinessLevelCatalog.new()
	candidate.levels = BUSINESS_CATALOG.get_all_levels()
	candidate.levels[1].unlocked_feature_ids.erase("basic_counter")
	assert(not candidate.is_valid())
	print("[PASS] Previously unlocked business features cannot disappear")

	print("[SUCCESS] All BusinessLevelCatalog tests passed!")

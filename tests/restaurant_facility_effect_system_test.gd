extends Node

const FACILITY_EFFECT_SYSTEM_SCRIPT: Script = preload(
	"res://scripts/systems/restaurant_facility_effect_system.gd"
)


func _ready() -> void:
	_run_tests()


func _run_tests() -> void:
	var invalid_system: RestaurantFacilityEffectSystem = (
		FACILITY_EFFECT_SYSTEM_SCRIPT.new() as RestaurantFacilityEffectSystem
	)
	add_child(invalid_system)
	assert(not invalid_system.setup(0))
	assert(not invalid_system.is_initialized())
	assert(not invalid_system.setup(51))
	invalid_system.queue_free()
	print("[PASS] Facility effect setup rejects business levels outside 1-50")

	var effect_system: RestaurantFacilityEffectSystem = (
		FACILITY_EFFECT_SYSTEM_SCRIPT.new() as RestaurantFacilityEffectSystem
	)
	add_child(effect_system)
	assert(effect_system.setup(1))
	assert(effect_system.is_initialized())
	assert(not effect_system.setup(1))
	assert(effect_system.get_current_business_level() == 1)
	assert(is_equal_approx(effect_system.get_production_speed_multiplier(), 1.0))
	assert(effect_system.get_customer_satisfaction_bonus() == 0)
	print("[PASS] Facility effects initialize deterministically from the saved level")

	var level_11: Dictionary = (
		FACILITY_EFFECT_SYSTEM_SCRIPT.calculate_effects_for_level(11)
	)
	assert(not level_11.is_empty())
	assert(is_equal_approx(float(level_11["production_speed_multiplier"]), 1.0))
	assert(int(level_11["customer_satisfaction_bonus"]) == 0)
	print("[PASS] Early restaurant levels do not receive locked facility bonuses")

	var level_12: Dictionary = (
		FACILITY_EFFECT_SYSTEM_SCRIPT.calculate_effects_for_level(12)
	)
	assert(is_equal_approx(float(level_12["production_speed_bonus"]), 0.03))
	assert(is_equal_approx(float(level_12["production_speed_multiplier"]), 1.03))

	var level_21: Dictionary = (
		FACILITY_EFFECT_SYSTEM_SCRIPT.calculate_effects_for_level(21)
	)
	assert(is_equal_approx(float(level_21["production_speed_bonus"]), 0.07))
	assert(int(level_21["customer_satisfaction_bonus"]) == 2)
	print("[PASS] Kitchen, logistics, and guest facilities grant their configured milestone effects")

	var level_50: Dictionary = (
		FACILITY_EFFECT_SYSTEM_SCRIPT.calculate_effects_for_level(50)
	)
	assert(is_equal_approx(float(level_50["production_speed_bonus"]), 0.15))
	assert(is_equal_approx(float(level_50["production_speed_multiplier"]), 1.15))
	assert(int(level_50["customer_satisfaction_bonus"]) == 8)
	assert(level_50["production_speed_sources"].size() == 5)
	assert(level_50["guest_experience_sources"].size() == 12)
	print("[PASS] Grand Culinary Estate effects respect the 15% and 8-point caps")

	assert(effect_system.refresh_for_business_level(21))
	assert(effect_system.get_current_business_level() == 21)
	assert(is_equal_approx(effect_system.get_production_speed_multiplier(), 1.07))
	assert(effect_system.get_customer_satisfaction_bonus() == 2)
	assert(not effect_system.refresh_for_business_level(20))
	assert(not effect_system.refresh_for_business_level(51))
	print("[PASS] Facility effects update monotonically and reject progression rollback")

	var snapshot: Dictionary = effect_system.get_effect_snapshot()
	snapshot["production_speed_multiplier"] = 99.0
	assert(is_equal_approx(effect_system.get_production_speed_multiplier(), 1.07))
	print("[PASS] Facility effect snapshots are isolated copies")

	effect_system.queue_free()
	print("[SUCCESS] All RestaurantFacilityEffectSystem tests passed!")

extends Node

const PRODUCTION_DATA: ProductionUpgradeData = preload(
    "res://data/upgrades/production_equipment.tres"
)


func _ready() -> void:
	assert(PRODUCTION_DATA != null)
	assert(PRODUCTION_DATA.base_cost == 25000)
	assert(is_equal_approx(PRODUCTION_DATA.cost_growth, 1.10))
	assert(is_equal_approx(PRODUCTION_DATA.speed_bonus_per_level, 0.10))
	assert(PRODUCTION_DATA.max_level == 100)
	print("[PASS] Production equipment uses the balanced 1.10 cost-growth curve")

	var expected_milestones: Dictionary = {
		2: [25000, 27500],
		5: [116025, 36603],
		10: [339488, 58949],
		15: [699377, 94937],
		20: [1278979, 152898],
		30: [3715775, 396577],
		40: [10036197, 1028619],
		50: [26429741, 2667974],
		75: [288817130, 28906713],
		100: [3131707346, 0]
	}

	for target_level_variant in expected_milestones.keys():
		var target_level: int = int(target_level_variant)
		var expected_values: Array = expected_milestones[target_level]
		var cumulative_spend: int = 0
		for current_level in range(1, target_level):
			var upgrade_cost: int = PRODUCTION_DATA.get_cost(current_level)
			assert(upgrade_cost > 0)
			cumulative_spend += upgrade_cost
		assert(
			cumulative_spend == int(expected_values[0]),
            "Cumulative equipment spend mismatch at level %d: %d"
			% [target_level, cumulative_spend]
		)
		assert(
			PRODUCTION_DATA.get_cost(target_level) == int(expected_values[1]),
			"Next equipment cost mismatch at level %d" % target_level
		)
		print("[PASS] Production equipment cost curve reconciles at level %d" % target_level)

	assert(is_equal_approx(PRODUCTION_DATA.get_speed_multiplier(1), 1.0))
	assert(is_equal_approx(PRODUCTION_DATA.get_speed_multiplier(50), 5.9))
	assert(is_equal_approx(PRODUCTION_DATA.get_speed_multiplier(100), 10.9))
	print("[PASS] Production speed milestones remain unchanged")

	var total_spend: int = 0
	for current_level in range(1, PRODUCTION_DATA.max_level):
		total_spend += PRODUCTION_DATA.get_cost(current_level)
	assert(total_spend == 3131707346)
	assert(PRODUCTION_DATA.get_cost(100) == 0)
	print("[PASS] Full level 1-100 equipment investment is bounded and max level is respected")
	print("[SUCCESS] All ProductionUpgradeBalance tests passed!")

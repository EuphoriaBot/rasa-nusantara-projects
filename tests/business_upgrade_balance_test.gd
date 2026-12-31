extends Node

const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
    "res://data/business_levels/business_level_catalog.tres"
)

const BASE_EXPANSION_COST: int = 5650000
const EXPANSION_INCREMENT: int = 300000
const BASE_LIFETIME_EARNINGS: int = 15000000
const EARNINGS_BUFFER_MULTIPLIER: float = 1.75
const EARNINGS_ROUNDING_STEP: int = 100000


func _ready() -> void:
    if BUSINESS_CATALOG == null or not BUSINESS_CATALOG.is_valid():
        push_error("[FAIL] Business catalog is missing or invalid.")
        return

    _test_original_transformation_phase_is_unchanged()
    _test_expansion_cost_curve()
    _test_lifetime_earnings_curve()
    _test_full_progression_totals()
    print("[SUCCESS] All BusinessUpgradeBalance tests passed!")


func _test_original_transformation_phase_is_unchanged() -> void:
    var expected_costs: Array[int] = [
        0, 50000, 85000, 120000, 150000, 300000, 500000, 1500000, 3000000, 5000000
    ]
    var expected_earnings: Array[int] = [
        0, 100000, 175000, 250000, 300000, 600000, 1000000, 4000000, 8000000, 12500000
    ]
    for level in range(1, 11):
        var data: BusinessLevelData = BUSINESS_CATALOG.get_level_data(level)
        assert(data != null)
        assert(data.upgrade_cost == expected_costs[level - 1])
        assert(data.required_total_earnings == expected_earnings[level - 1])
    print("[PASS] Business Transformation Levels 1-10 retain their original economy")


func _test_expansion_cost_curve() -> void:
    var cumulative_spend: int = 0
    var previous_cost: int = 0
    for level in range(11, 51):
        var data: BusinessLevelData = BUSINESS_CATALOG.get_level_data(level)
        assert(data != null)
        var expected_cost: int = BASE_EXPANSION_COST + (level - 11) * EXPANSION_INCREMENT
        assert(data.upgrade_cost == expected_cost, "Unexpected upgrade cost at business level %d" % level)
        assert(data.upgrade_cost > previous_cost, "Business upgrade costs must remain increasing")
        if level >= 12:
            var old_linear_cost: int = 5650000 + (level - 11) * 650000
            assert(data.upgrade_cost < old_linear_cost, "Balanced cost should be below the old curve at level %d" % level)
        cumulative_spend += data.upgrade_cost
        previous_cost = data.upgrade_cost
    assert(cumulative_spend == 460000000)
    print("[PASS] Levels 11-50 use the predictable Rp300k incremental cost curve")


func _test_lifetime_earnings_curve() -> void:
    var cumulative_spend: int = 0
    var previous_requirement: int = 0
    for level in range(11, 51):
        var data: BusinessLevelData = BUSINESS_CATALOG.get_level_data(level)
        assert(data != null)
        cumulative_spend += data.upgrade_cost
        var expected_requirement: int = BASE_LIFETIME_EARNINGS
        if level > 11:
            expected_requirement += ceili(
                float(cumulative_spend) * EARNINGS_BUFFER_MULTIPLIER
                / float(EARNINGS_ROUNDING_STEP)
            ) * EARNINGS_ROUNDING_STEP
        assert(
            data.required_total_earnings == expected_requirement,
            "Lifetime earnings gate mismatch at level %d: expected %d, got %d"
            % [level, expected_requirement, data.required_total_earnings]
        )
        assert(data.required_total_earnings >= previous_requirement)
        previous_requirement = data.required_total_earnings
    assert(previous_requirement == 820000000)
    print("[PASS] Lifetime earnings gates track cumulative expansion investment with a 1.75x buffer")


func _test_full_progression_totals() -> void:
    var total_spend: int = 0
    for level in range(2, 51):
        var data: BusinessLevelData = BUSINESS_CATALOG.get_level_data(level)
        assert(data != null)
        total_spend += data.upgrade_cost
    assert(total_spend == 470705000)
    var final_data: BusinessLevelData = BUSINESS_CATALOG.get_level_data(50)
    assert(final_data != null)
    assert(final_data.required_total_earnings == 820000000)
    print("[PASS] Full business upgrade spend is Rp470.705M and Level 50 requires Rp820M lifetime earnings")

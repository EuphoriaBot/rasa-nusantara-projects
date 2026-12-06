
extends Node


func _ready() -> void:
	var result: Dictionary

	# Test 1: Zero offline duration.
	result = OfflineEarningsCalculator.calculate(
		0, true, 5000, 3.0, 3.0
	)

	_expect(result, 0, 0)

	print("[PASS] Zero offline duration")

	# Test 2: No employee.
	result = OfflineEarningsCalculator.calculate(
		7200, false, 5000, 3.0, 3.0
	)

	_expect(result, 0, 0)

	print("[PASS] Employee requirement")

	# Test 3: Default earnings calculation.
	result = OfflineEarningsCalculator.calculate(
		7200, true, 5000, 3.0, 3.0
	)

	_expect(result, 120, 600000)

	print("[PASS] Default offline earnings")

	# Test 4: Maximum offline duration.
	result = OfflineEarningsCalculator.calculate(
		43200, true, 5000, 3.0, 3.0
	)

	assert(result["capped_seconds"] == 28800)

	_expect(result, 480, 2400000)

	print("[PASS] Maximum offline duration")

	# Test 5: Production bottleneck.
	result = OfflineEarningsCalculator.calculate(
		3600, true, 5000, 6.0, 3.0
	)

	assert(
		is_equal_approx(
			result["effective_interval"],
			6.0
		)
	)

	_expect(result, 30, 150000)

	print("[PASS] Production bottleneck")

	# Test 6: Customer arrival bottleneck.
	result = OfflineEarningsCalculator.calculate(
		3600, true, 5000, 3.0, 6.0
	)

	_expect(result, 30, 150000)

	print("[PASS] Customer arrival bottleneck")

	# Test 7: Faster production with limited demand.
	result = OfflineEarningsCalculator.calculate(
		3600, true, 5000, 1.5, 3.0
	)

	_expect(result, 60, 300000)

	print("[PASS] Demand-limited production")

	# Test 8: Custom offline efficiency.
	result = OfflineEarningsCalculator.calculate(
		7200, true, 5000, 3.0, 3.0, 0.25
	)

	_expect(result, 600, 3000000)

	print("[PASS] Custom offline efficiency")

	# Test 9: Incomplete order rounding.
	result = OfflineEarningsCalculator.calculate(
		59, true, 5000, 3.0, 3.0
	)

	_expect(result, 0, 0)

	result = OfflineEarningsCalculator.calculate(
		60, true, 5000, 3.0, 3.0
	)

	_expect(result, 1, 5000)

	print("[PASS] Completed order rounding")

	# Test 10: Negative duration rejection.
	result = OfflineEarningsCalculator.calculate(
		-100, true, 5000, 3.0, 3.0
	)

	assert(result["error"] == ERR_INVALID_PARAMETER)

	print("[PASS] Negative duration validation")

	# Test 11: Invalid price rejection.
	for price in [0, -5000]:
		result = OfflineEarningsCalculator.calculate(
			3600, true, price, 3.0, 3.0
		)

		assert(
			result["error"] == ERR_INVALID_PARAMETER
		)

	print("[PASS] Invalid price validation")

	# Test 12: Invalid interval rejection.
	for interval in [0.0, -1.0, INF, NAN]:
		result = OfflineEarningsCalculator.calculate(
			3600, true, 5000, interval, 3.0
		)

		assert(
			result["error"] == ERR_INVALID_PARAMETER
		)

		result = OfflineEarningsCalculator.calculate(
			3600, true, 5000, 3.0, interval
		)

		assert(
			result["error"] == ERR_INVALID_PARAMETER
		)

	print("[PASS] Invalid interval validation")

	# Test 13: Efficiency validation.
	for efficiency in [-0.1, 1.1, INF, NAN]:
		result = OfflineEarningsCalculator.calculate(
			3600,
			true,
			5000,
			3.0,
			3.0,
			efficiency
		)

		assert(
			result["error"] == ERR_INVALID_PARAMETER
		)

	result = OfflineEarningsCalculator.calculate(
		3600, true, 5000, 3.0, 3.0, 0.0
	)

	_expect(result, 0, 0)

	print("[PASS] Efficiency validation")

	# Test 14: Unsafe earnings rejection.
	result = OfflineEarningsCalculator.calculate(
		28800,
		true,
		9007199254740991,
		0.1,
		0.1,
		1.0
	)

	assert(result["error"] == ERR_INVALID_DATA)

	print("[PASS] Unsafe earnings protection")

	# Test 15: Economy isolation.
	var money_before: int = GameState.get_money()

	var earnings_before: int = (
		GameState.get_total_earnings()
	)

	result = OfflineEarningsCalculator.calculate(
		7200, true, 5000, 3.0, 3.0
	)

	_expect(result, 120, 600000)

	assert(GameState.get_money() == money_before)

	assert(
		GameState.get_total_earnings()
		== earnings_before
	)

	print("[PASS] Economy isolation")

	# Test 16: Deterministic calculation.
	var first: Dictionary = (
		OfflineEarningsCalculator.calculate(
			7200, true, 5000, 3.0, 3.0
		)
	)

	var second: Dictionary = (
		OfflineEarningsCalculator.calculate(
			7200, true, 5000, 3.0, 3.0
		)
	)

	assert(first == second)

	print("[PASS] Deterministic calculation")

	print(
		"[SUCCESS] All OfflineEarnings tests passed!"
	)


func _expect(
	result: Dictionary,
	orders: int,
	earnings: int
) -> void:

	assert(result["error"] == OK)
	assert(result["completed_orders"] == orders)
	assert(result["earnings"] == earnings)

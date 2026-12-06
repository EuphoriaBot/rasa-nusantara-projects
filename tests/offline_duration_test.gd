
extends Node

const BASE_TIMESTAMP: int = 1796450000


func _ready() -> void:
	var result: Dictionary

	# Test 1: Zero elapsed duration.
	result = OfflineDurationValidator.calculate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP
	)

	_expect(result, "valid", 0, 0)

	print("[PASS] Zero elapsed duration")

	# Test 2: Normal offline duration.
	result = OfflineDurationValidator.calculate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 7200
	)

	_expect(result, "valid", 7200, 7200)

	print("[PASS] Normal offline duration")

	# Test 3: Exact maximum duration.
	result = OfflineDurationValidator.calculate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 28800
	)

	_expect(result, "valid", 28800, 28800)

	assert(not result["was_capped"])

	print("[PASS] Exact maximum duration")

	# Test 4: Maximum duration cap.
	result = OfflineDurationValidator.calculate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 43200
	)

	_expect(result, "capped", 43200, 28800)

	assert(result["was_capped"])

	print("[PASS] Maximum duration cap")

	# Test 5: Extended offline period.
	result = OfflineDurationValidator.calculate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + 604800
	)

	_expect(result, "capped", 604800, 28800)

	print("[PASS] Extended offline period")

	# Test 6: Backward device clock movement.
	result = OfflineDurationValidator.calculate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP - 3600
	)

	_expect(result, "clock_rollback", 0, 0)

	assert(result["clock_rollback"])

	print("[PASS] Clock rollback detection")

	# Test 7: Missing previous timestamp.
	result = OfflineDurationValidator.calculate(
		0,
		BASE_TIMESTAMP
	)

	_expect(result, "no_baseline", 0, 0)

	print("[PASS] Missing timestamp baseline")

	# Test 8: Negative timestamp rejection.
	result = OfflineDurationValidator.calculate(
		-1,
		BASE_TIMESTAMP
	)

	_expect_invalid(result)

	print("[PASS] Negative timestamp rejection")

	# Test 9: Invalid current timestamp.
	for current in [0, -1]:
		result = OfflineDurationValidator.calculate(
			BASE_TIMESTAMP,
			current
		)

		_expect_invalid(result)

	print("[PASS] Current timestamp validation")

	# Test 10: Invalid timestamp types.
	for invalid in [null, true, "1796450000", [], {}]:
		result = OfflineDurationValidator.calculate(
			invalid,
			BASE_TIMESTAMP
		)

		_expect_invalid(result)

		result = OfflineDurationValidator.calculate(
			BASE_TIMESTAMP,
			invalid
		)

		_expect_invalid(result)

	print("[PASS] Invalid timestamp type rejection")

	# Test 11: Invalid floating-point timestamps.
	for invalid in [1796450000.5, INF, -INF, NAN]:
		result = OfflineDurationValidator.calculate(
			invalid,
			BASE_TIMESTAMP
		)

		_expect_invalid(result)

		result = OfflineDurationValidator.calculate(
			BASE_TIMESTAMP,
			invalid
		)

		_expect_invalid(result)

	print("[PASS] Invalid floating-point rejection")

	# Test 12: JSON-compatible timestamps.
	var json_text: String = JSON.stringify({
		"saved_at_unix": BASE_TIMESTAMP
	})

	var decoded: Variant = JSON.parse_string(
		json_text
	)

	assert(decoded is Dictionary)

	result = OfflineDurationValidator.calculate(
		decoded["saved_at_unix"],
		float(BASE_TIMESTAMP + 3600)
	)

	_expect(result, "valid", 3600, 3600)

	print("[PASS] JSON timestamp compatibility")

	# Test 13: Unsafe timestamp rejection.
	for invalid in [
		9007199254740992,
		9007199254740992.0
	]:
		result = OfflineDurationValidator.calculate(
			invalid,
			BASE_TIMESTAMP
		)

		_expect_invalid(result)

		result = OfflineDurationValidator.calculate(
			BASE_TIMESTAMP,
			invalid
		)

		_expect_invalid(result)

	print("[PASS] Unsafe timestamp protection")

	# Test 14: Device clock integration.
	var now: int = floori(
		Time.get_unix_time_from_system()
	)

	result = (
		OfflineDurationValidator
		.calculate_from_system_clock(now - 60)
	)

	assert(result["error"] == OK)
	assert(result["status"] == "valid")
	assert(result["elapsed_seconds"] >= 60)
	assert(result["elapsed_seconds"] <= 65)

	print("[PASS] Device clock integration")

	# Test 15: Offline calculator integration.
	var duration: Dictionary = (
		OfflineDurationValidator.calculate(
			BASE_TIMESTAMP,
			BASE_TIMESTAMP + 43200
		)
	)

	var earnings: Dictionary = (
		OfflineEarningsCalculator.calculate(
			duration["capped_seconds"],
			true,
			5000,
			3.0,
			3.0
		)
	)

	assert(earnings["error"] == OK)
	assert(earnings["completed_orders"] == 480)
	assert(earnings["earnings"] == 2400000)

	print("[PASS] Offline calculator integration")

	# Test 16: Clock rollback reward prevention.
	duration = OfflineDurationValidator.calculate(
		BASE_TIMESTAMP,
		BASE_TIMESTAMP - 7200
	)

	earnings = OfflineEarningsCalculator.calculate(
		duration["capped_seconds"],
		true,
		5000,
		3.0,
		3.0
	)

	assert(earnings["error"] == OK)
	assert(earnings["earnings"] == 0)

	print("[PASS] Clock rollback reward prevention")

	# Test 17: Deterministic duration.
	var first: Dictionary = (
		OfflineDurationValidator.calculate(
			BASE_TIMESTAMP,
			BASE_TIMESTAMP + 7200
		)
	)

	var second: Dictionary = (
		OfflineDurationValidator.calculate(
			BASE_TIMESTAMP,
			BASE_TIMESTAMP + 7200
		)
	)

	assert(first == second)

	print("[PASS] Deterministic duration")

	print(
		"[SUCCESS] All OfflineDuration tests passed!"
	)


func _expect(
	result: Dictionary,
	status: String,
	elapsed: int,
	capped: int
) -> void:

	assert(result["error"] == OK)
	assert(result["status"] == status)
	assert(result["elapsed_seconds"] == elapsed)
	assert(result["capped_seconds"] == capped)


func _expect_invalid(
	result: Dictionary
) -> void:

	assert(result["error"] == ERR_INVALID_PARAMETER)
	assert(result["status"] == "invalid")
	assert(result["elapsed_seconds"] == 0)
	assert(result["capped_seconds"] == 0)

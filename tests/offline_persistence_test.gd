
extends Node

const BASE_TIMESTAMP: int = 1796450000
const END_TIMESTAMP: int = BASE_TIMESTAMP + 7200

const STARTING_MONEY: int = 75000
const STARTING_EARNINGS: int = 100000
const EXPECTED_REWARD: int = 600000

var _should_fail: bool = false
var _committed_snapshot: Dictionary = {}


func _ready() -> void:
	var money_before: int = GameState.get_money()

	var earnings_before: int = (
		GameState.get_total_earnings()
	)

	var original: Dictionary = _make_snapshot()

	var data: Dictionary
	var result: Dictionary

	# Test 1: Legacy save compatibility.
	data = OfflineRewardPersistence.read(original)

	assert(data["error"] == OK)
	assert(data["accounted_until_unix"] == 0)
	assert(data["pending"].is_empty())

	print("[PASS] Legacy save compatibility")

	# Test 2: Stage a pending reward.
	var estimate: Dictionary = _estimate(
		BASE_TIMESTAMP,
		END_TIMESTAMP
	)

	result = OfflineRewardPersistence.stage_reward(
		original,
		BASE_TIMESTAMP,
		END_TIMESTAMP,
		estimate
	)

	assert(result["error"] == OK)

	var pending_snapshot: Dictionary = (
		result["snapshot"]
	)

	data = OfflineRewardPersistence.read(
		pending_snapshot
	)

	assert(data["error"] == OK)
	assert(data["pending"]["earnings"] == EXPECTED_REWARD)
	assert(data["pending"]["completed_orders"] == 120)
	assert(data["accounted_until_unix"] == END_TIMESTAMP)

	print("[PASS] Pending reward persistence")

	# Test 3: Original snapshot isolation.
	assert(not original.has("offline_reward"))

	assert(
		original["economy"]["money"]
		== STARTING_MONEY
	)

	assert(
		pending_snapshot["economy"]["money"]
		== STARTING_MONEY
	)

	print("[PASS] Original snapshot isolation")

	# Test 4: JSON round-trip.
	var serialized: String = JSON.stringify(
		pending_snapshot
	)

	var decoded: Variant = JSON.parse_string(
		serialized
	)

	assert(decoded is Dictionary)

	var restored_snapshot: Dictionary = decoded

	data = OfflineRewardPersistence.read(
		restored_snapshot
	)

	assert(data["error"] == OK)
	assert(data["pending"]["earnings"] == EXPECTED_REWARD)

	assert(
		typeof(data["pending"]["earnings"])
		== TYPE_INT
	)

	print("[PASS] JSON round-trip compatibility")

	# Test 5: Existing reward protection.
	result = OfflineRewardPersistence.stage_reward(
		pending_snapshot,
		BASE_TIMESTAMP,
		END_TIMESTAMP,
		estimate
	)

	assert(result["error"] == ERR_ALREADY_IN_USE)

	print("[PASS] Existing pending reward protection")

	# Test 6: Invalid persisted reward.
	var corrupted: Dictionary = (
		pending_snapshot.duplicate(true)
	)

	corrupted["offline_reward"]["pending"]["earnings"] = -1

	data = OfflineRewardPersistence.read(corrupted)

	assert(data["error"] == ERR_INVALID_DATA)

	corrupted = pending_snapshot.duplicate(true)

	corrupted["offline_reward"]["pending"]["to_unix"] += 1

	data = OfflineRewardPersistence.read(corrupted)

	assert(data["error"] == ERR_INVALID_DATA)

	print("[PASS] Invalid persisted reward protection")

	# Test 7: Prepare an atomic claim candidate.
	var prepared: Dictionary = (
		OfflineRewardPersistence.prepare_claim(
			restored_snapshot
		)
	)

	assert(prepared["error"] == OK)

	var claim_candidate: Dictionary = (
		prepared["snapshot"]
	)

	assert(
		claim_candidate["offline_reward"]["pending"].is_empty()
	)

	assert(
		not restored_snapshot["offline_reward"]["pending"].is_empty()
	)

	assert(
		claim_candidate["economy"]["money"]
		== STARTING_MONEY
	)

	print("[PASS] Atomic claim preparation")

	# Test 8: Failed claim preserves pending reward.
	var claim := OfflineRewardClaim.new()

	var error: Error = claim.configure(
		prepared["estimate"]
	)

	assert(error == OK)

	_should_fail = true

	result = claim.try_claim(
		claim_candidate,
		_commit_mock
	)

	assert(result["error"] == ERR_FILE_CANT_WRITE)
	assert(claim.has_pending_reward())
	assert(_committed_snapshot.is_empty())

	data = OfflineRewardPersistence.read(
		restored_snapshot
	)

	assert(data["pending"]["earnings"] == EXPECTED_REWARD)

	print("[PASS] Failed claim preserves pending reward")

	# Test 9: Successful atomic claim.
	_should_fail = false

	result = claim.try_claim(
		claim_candidate,
		_commit_mock
	)

	assert(result["error"] == OK)

	assert(
		result["credited_amount"]
		== EXPECTED_REWARD
	)

	assert(
		_committed_snapshot["economy"]["money"]
		== 675000
	)

	assert(
		_committed_snapshot["economy"]["total_earnings"]
		== 700000
	)

	data = OfflineRewardPersistence.read(
		_committed_snapshot
	)

	assert(data["error"] == OK)
	assert(data["pending"].is_empty())
	assert(data["accounted_until_unix"] == END_TIMESTAMP)

	print("[PASS] Successful atomic claim snapshot")

	# Test 10: Claimed reward cannot be restored
	# from the newly committed snapshot.
	result = OfflineRewardPersistence.prepare_claim(
		_committed_snapshot
	)

	assert(result["error"] == ERR_UNAVAILABLE)

	print("[PASS] Claimed reward removal")

	# Test 11: Previously accounted time protection.
	var baseline: int = (
		OfflineRewardPersistence.get_baseline(
			_committed_snapshot,
			BASE_TIMESTAMP
		)
	)

	assert(baseline == END_TIMESTAMP)

	result = OfflineRewardPersistence.stage_reward(
		_committed_snapshot,
		BASE_TIMESTAMP,
		END_TIMESTAMP,
		estimate
	)

	assert(result["error"] == ERR_INVALID_DATA)

	print("[PASS] Previously accounted time protection")

	# Test 12: A new eligible offline period.
	var next_timestamp: int = END_TIMESTAMP + 3600

	var next_estimate: Dictionary = _estimate(
		END_TIMESTAMP,
		next_timestamp
	)

	result = OfflineRewardPersistence.stage_reward(
		_committed_snapshot,
		BASE_TIMESTAMP,
		next_timestamp,
		next_estimate
	)

	assert(result["error"] == OK)

	data = OfflineRewardPersistence.read(
		result["snapshot"]
	)

	assert(data["pending"]["earnings"] == 300000)
	assert(data["pending"]["completed_orders"] == 60)
	assert(data["accounted_until_unix"] == next_timestamp)

	print("[PASS] New offline period eligibility")

	# Test 13: Zero reward without automation.
	var no_employee: Dictionary = _estimate(
		BASE_TIMESTAMP,
		END_TIMESTAMP,
		false
	)

	result = OfflineRewardPersistence.stage_reward(
		original,
		BASE_TIMESTAMP,
		END_TIMESTAMP,
		no_employee
	)

	assert(result["error"] == OK)

	data = OfflineRewardPersistence.read(
		result["snapshot"]
	)

	assert(data["pending"].is_empty())
	assert(data["accounted_until_unix"] == END_TIMESTAMP)

	print("[PASS] Zero reward persistence")

	# Test 14: Clock rollback protection.
	var rollback_estimate: Dictionary = _estimate(
		END_TIMESTAMP,
		END_TIMESTAMP - 3600
	)

	result = OfflineRewardPersistence.stage_reward(
		_committed_snapshot,
		END_TIMESTAMP,
		END_TIMESTAMP - 3600,
		rollback_estimate
	)

	assert(result["error"] == OK)

	data = OfflineRewardPersistence.read(
		result["snapshot"]
	)

	assert(data["pending"].is_empty())
	assert(data["accounted_until_unix"] == END_TIMESTAMP)

	print("[PASS] Clock rollback accounting protection")


	# Test 15: Pending reward survives autosave.
	var fresh_snapshot: Dictionary = _make_snapshot()

	fresh_snapshot["economy"]["money"] = 100000
	fresh_snapshot["economy"]["total_earnings"] = 125000

	fresh_snapshot["upgrades"]["production_equipment"] = 2

	result = OfflineRewardPersistence.carry_forward(
		fresh_snapshot,
		pending_snapshot
	)

	assert(result["error"] == OK)

	var combined: Dictionary = result["snapshot"]

	assert(combined["economy"]["money"] == 100000)
	assert(combined["economy"]["total_earnings"] == 125000)

	assert(
		combined["upgrades"]["production_equipment"] == 2
	)

	data = OfflineRewardPersistence.read(combined)

	assert(data["error"] == OK)

	assert(
		data["pending"]["earnings"] == EXPECTED_REWARD
	)

	assert(
		data["accounted_until_unix"] == END_TIMESTAMP
	)

	assert(not fresh_snapshot.has("offline_reward"))

	print("[PASS] Pending reward autosave preservation")

	# Test 16: Claimed reward cannot reappear
	# from an outdated gameplay snapshot.
	result = OfflineRewardPersistence.carry_forward(
		pending_snapshot,
		_committed_snapshot
	)

	assert(result["error"] == OK)

	data = OfflineRewardPersistence.read(
		result["snapshot"]
	)

	assert(data["error"] == OK)
	assert(data["pending"].is_empty())

	assert(
		data["accounted_until_unix"] == END_TIMESTAMP
	)

	print("[PASS] Stale pending reward prevention")

	# Test 17: Legacy save compatibility.
	result = OfflineRewardPersistence.carry_forward(
		fresh_snapshot,
		original
	)

	assert(result["error"] == OK)

	data = OfflineRewardPersistence.read(
		result["snapshot"]
	)

	assert(data["error"] == OK)
	assert(data["pending"].is_empty())
	assert(data["accounted_until_unix"] == 0)

	print("[PASS] Legacy autosave compatibility")

	# Test 18: Invalid persisted data protection.
	var invalid_saved: Dictionary = (
		pending_snapshot.duplicate(true)
	)

	invalid_saved["offline_reward"]["pending"]["earnings"] = -1

	result = OfflineRewardPersistence.carry_forward(
		fresh_snapshot,
		invalid_saved
	)

	assert(result["error"] == ERR_INVALID_DATA)
	assert(result["snapshot"].is_empty())

	print("[PASS] Invalid autosave reward protection")


	# Test 19: Runtime economy isolation.
	assert(GameState.get_money() == money_before)

	assert(
		GameState.get_total_earnings()
		== earnings_before
	)

	print("[PASS] Runtime economy isolation")

	print(
		"[SUCCESS] All OfflinePersistence tests passed!"
	)


# Create isolated save data.
func _make_snapshot() -> Dictionary:
	var snapshot: Dictionary = (
		SaveData.create_default()
	)

	snapshot["economy"]["money"] = STARTING_MONEY

	snapshot["economy"]["total_earnings"] = (
		STARTING_EARNINGS
	)

	return snapshot


# Generate an estimate using real offline systems.
func _estimate(
	saved: int,
	current: int,
	has_automation: bool = true
) -> Dictionary:

	var duration: Dictionary = (
		OfflineDurationValidator.calculate(
			saved,
			current
		)
	)

	var estimate: Dictionary = (
		OfflineEarningsCalculator.calculate(
			duration["capped_seconds"],
			has_automation,
			5000,
			3.0,
			3.0
		)
	)

	estimate["elapsed_seconds"] = (
		duration["elapsed_seconds"]
	)

	estimate["capped_seconds"] = (
		duration["capped_seconds"]
	)

	return estimate


# Simulate a synchronous save transaction.
func _commit_mock(candidate: Dictionary) -> Error:
	if _should_fail:
		return ERR_FILE_CANT_WRITE

	_committed_snapshot = candidate.duplicate(true)

	return OK

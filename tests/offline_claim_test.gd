
extends Node

const EXPECTED_REWARD: int = 600000
const STARTING_MONEY: int = 75000
const STARTING_EARNINGS: int = 100000

var _commit_attempts: int = 0
var _should_fail: bool = false
var _committed_snapshot: Dictionary = {}

var _reentrant_claim: OfflineRewardClaim
var _reentrant_snapshot: Dictionary = {}
var _nested_error: int = OK


func _ready() -> void:
	var money_before: int = GameState.get_money()
	var earnings_before: int = (
		GameState.get_total_earnings()
	)

	var claim := OfflineRewardClaim.new()
	var snapshot: Dictionary = _make_snapshot()

	var estimate: Dictionary = (
		OfflineEarningsCalculator.calculate(
			7200,
			true,
			5000,
			3.0,
			3.0
		)
	)

	var result: Dictionary
	var error: Error

	# Test 1: Empty reward state.
	assert(
		claim.get_state()
		== OfflineRewardClaim.State.EMPTY
	)

	assert(not claim.has_pending_reward())
	assert(claim.get_pending_amount() == 0)

	result = claim.try_claim(
		snapshot,
		_commit_mock
	)

	assert(result["error"] == ERR_UNAVAILABLE)
	assert(_commit_attempts == 0)

	print("[PASS] Empty reward state")

	# Test 2: Zero reward.
	error = claim.configure({
		"error": OK,
		"earnings": 0
	})

	assert(error == OK)
	assert(not claim.has_pending_reward())

	print("[PASS] Zero reward handling")

	# Test 3: Invalid reward rejection.
	for invalid in [-5000, 1.5, "5000", null, true]:
		error = claim.configure({
			"error": OK,
			"earnings": invalid
		})

		assert(error == ERR_INVALID_DATA)

	error = claim.configure({
		"error": ERR_INVALID_PARAMETER,
		"earnings": EXPECTED_REWARD
	})

	assert(error == ERR_INVALID_DATA)
	assert(not claim.has_pending_reward())

	print("[PASS] Invalid reward validation")

	# Test 4: Configure a valid reward.
	error = claim.configure(estimate)

	assert(error == OK)
	assert(claim.has_pending_reward())

	assert(
		claim.get_pending_amount()
		== EXPECTED_REWARD
	)

	assert(
		claim.get_state()
		== OfflineRewardClaim.State.PENDING
	)

	error = claim.configure(estimate)

	assert(error == ERR_ALREADY_IN_USE)

	print("[PASS] Pending reward initialization")

	# Test 5: Invalid economy snapshot.
	result = claim.try_claim(
		{},
		_commit_mock
	)

	assert(result["error"] == ERR_INVALID_DATA)
	assert(claim.has_pending_reward())
	assert(_commit_attempts == 0)

	print("[PASS] Invalid snapshot protection")

	# Test 6: Missing commit operation.
	result = claim.try_claim(
		snapshot,
		Callable()
	)

	assert(
		result["error"]
		== ERR_INVALID_PARAMETER
	)

	assert(claim.has_pending_reward())

	print("[PASS] Commit dependency validation")

	# Test 7: Invalid commit response.
	result = claim.try_claim(
		snapshot,
		_invalid_commit
	)

	assert(result["error"] == ERR_INVALID_DATA)
	assert(claim.has_pending_reward())

	print("[PASS] Invalid commit response protection")

	# Test 8: Failed transaction and retry.
	_should_fail = true

	result = claim.try_claim(
		snapshot,
		_commit_mock
	)

	assert(
		result["error"]
		== ERR_FILE_CANT_WRITE
	)

	assert(result["credited_amount"] == 0)
	assert(claim.has_pending_reward())
	assert(_committed_snapshot.is_empty())
	assert(_commit_attempts == 1)

	assert(
		claim.get_pending_amount()
		== EXPECTED_REWARD
	)

	assert(
		snapshot["economy"]["money"]
		== STARTING_MONEY
	)

	print("[PASS] Failed transaction recovery")

	# Test 9: Successful transaction.
	_should_fail = false

	result = claim.try_claim(
		snapshot,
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
	assert(_committed_snapshot["financial_accounting"]["other_income"] == EXPECTED_REWARD)
	assert(_committed_snapshot["financial_accounting"]["recent_transactions"].size() == 1)
	assert(_committed_snapshot["financial_accounting"]["recent_transactions"][0]["label"] == "Pendapatan offline")
	assert(_committed_snapshot["financial_accounting"]["recent_transactions"][0]["cash_delta"] == EXPECTED_REWARD)

	assert(
		result["snapshot"]
		== _committed_snapshot
	)

	assert(
		snapshot["economy"]["money"]
		== STARTING_MONEY
	)

	assert(
		snapshot["economy"]["total_earnings"]
		== STARTING_EARNINGS
	)

	assert(
		claim.get_state()
		== OfflineRewardClaim.State.CLAIMED
	)

	assert(not claim.has_pending_reward())
	assert(claim.get_pending_amount() == 0)

	print("[PASS] Successful reward transaction")

	# Test 10: Duplicate claim prevention.
	for _attempt in range(10):
		result = claim.try_claim(
			_committed_snapshot,
			_commit_mock
		)

		assert(
			result["error"]
			== ERR_ALREADY_IN_USE
		)

		assert(result["credited_amount"] == 0)

	assert(_commit_attempts == 2)

	error = claim.configure(estimate)

	assert(error == ERR_ALREADY_IN_USE)

	print("[PASS] Duplicate claim prevention")

	# Test 11: Reentrant claim protection.
	_reentrant_claim = OfflineRewardClaim.new()
	_reentrant_snapshot = _make_snapshot()

	error = _reentrant_claim.configure(
		estimate
	)

	assert(error == OK)

	result = _reentrant_claim.try_claim(
		_reentrant_snapshot,
		_reentrant_commit
	)

	assert(result["error"] == OK)
	assert(_nested_error == ERR_BUSY)

	assert(
		_reentrant_claim.get_state()
		== OfflineRewardClaim.State.CLAIMED
	)

	print("[PASS] Concurrent claim protection")

	# Test 12: Unsafe balance protection.
	var overflow_claim := OfflineRewardClaim.new()

	error = overflow_claim.configure(estimate)

	assert(error == OK)

	var unsafe_snapshot: Dictionary = (
		_make_snapshot()
	)

	unsafe_snapshot["economy"]["money"] = (
		OfflineRewardClaim.MAX_SAFE_INTEGER
	)

	unsafe_snapshot["economy"]["total_earnings"] = (
		OfflineRewardClaim.MAX_SAFE_INTEGER
	)

	var attempts_before: int = _commit_attempts

	result = overflow_claim.try_claim(
		unsafe_snapshot,
		_commit_mock
	)

	assert(result["error"] == ERR_INVALID_DATA)
	assert(overflow_claim.has_pending_reward())
	assert(_commit_attempts == attempts_before)

	print("[PASS] Unsafe balance protection")

	# Test 13: Economy isolation.
	assert(
		GameState.get_money()
		== money_before
	)

	assert(
		GameState.get_total_earnings()
		== earnings_before
	)

	print("[PASS] Economy isolation")

	print(
		"[SUCCESS] All OfflineClaim tests passed!"
	)


# Create an isolated economy snapshot.
func _make_snapshot() -> Dictionary:
	var snapshot: Dictionary = (
		SaveData.create_default()
	)

	snapshot["economy"]["money"] = STARTING_MONEY

	snapshot["economy"]["total_earnings"] = (
		STARTING_EARNINGS
	)

	return snapshot


# Simulate a successful or failed commit.
func _commit_mock(
	candidate: Dictionary
) -> Error:

	_commit_attempts += 1

	if _should_fail:
		return ERR_FILE_CANT_WRITE

	_committed_snapshot = candidate.duplicate(true)

	return OK


# Simulate an invalid commit response.
func _invalid_commit(
	_candidate: Dictionary
) -> Variant:

	return "invalid_response"


# Attempt another claim during an active transaction.
func _reentrant_commit(
	candidate: Dictionary
) -> Error:

	var nested_result: Dictionary = (
		_reentrant_claim.try_claim(
			_reentrant_snapshot,
			_commit_mock
		)
	)

	_nested_error = nested_result["error"]

	return _commit_mock(candidate)

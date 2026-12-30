
class_name OfflineRewardClaim
extends RefCounted

# Claim lifecycle
enum State {
	EMPTY,
	PENDING,
	CLAIMING,
	CLAIMED
}

# Numeric safety
const MAX_SAFE_INTEGER: int = 9007199254740991

# Runtime state
var _state: State = State.EMPTY
var _reward_amount: int = 0


# Public getters
func get_state() -> State:
	return _state


func has_pending_reward() -> bool:
	return _state == State.PENDING


func get_pending_amount() -> int:
	if not has_pending_reward():
		return 0

	return _reward_amount


# Initialize a reward from a valid estimate.
func configure(estimate: Dictionary) -> Error:
	if _state != State.EMPTY:
		return ERR_ALREADY_IN_USE

	if estimate.get("error", FAILED) != OK:
		return ERR_INVALID_DATA

	var amount: Variant = estimate.get(
		"earnings", null
	)

	if typeof(amount) != TYPE_INT:
		return ERR_INVALID_DATA

	var reward: int = int(amount)

	if reward < 0 or reward > MAX_SAFE_INTEGER:
		return ERR_INVALID_DATA

	# No completed offline earnings.
	if reward == 0:
		return OK

	_reward_amount = reward
	_state = State.PENDING

	return OK


# Prepare and commit an offline reward transaction.
# The commit operation must be synchronous.
func try_claim(
	snapshot: Dictionary,
	commit_operation: Callable
) -> Dictionary:

	# Prevent concurrent or repeated claims.
	if _state == State.CLAIMING:
		return _make_result(ERR_BUSY)

	if _state == State.CLAIMED:
		return _make_result(ERR_ALREADY_IN_USE)

	if _state != State.PENDING:
		return _make_result(ERR_UNAVAILABLE)

	if not commit_operation.is_valid():
		return _make_result(ERR_INVALID_PARAMETER)

	# Validate the current economy snapshot.
	if not SaveData.is_valid(snapshot):
		return _make_result(ERR_INVALID_DATA)

	var economy: Dictionary = snapshot["economy"]

	var current_money: int = int(
		economy["money"]
	)

	var total_earnings: int = int(
		economy["total_earnings"]
	)

	# Prevent unsafe integer additions.
	if current_money > MAX_SAFE_INTEGER - _reward_amount:
		return _make_result(ERR_INVALID_DATA)

	if total_earnings > MAX_SAFE_INTEGER - _reward_amount:
		return _make_result(ERR_INVALID_DATA)

	# Prepare a separate transaction snapshot.
	var candidate: Dictionary = (
		snapshot.duplicate(true)
	)

	candidate["economy"]["money"] = (
		current_money + _reward_amount
	)

	candidate["economy"]["total_earnings"] = (
		total_earnings + _reward_amount
	)

	# Existing offline reward calculations are still gross/legacy estimates.
	# Until the dedicated offline-economy milestone, classify the reward as
	# other income rather than inventing recipe-level ingredient expenses.
	var accounting: Dictionary = candidate.get("financial_accounting", {}).duplicate(true)
	var other_income: int = int(accounting.get("other_income", 0))
	if other_income > MAX_SAFE_INTEGER - _reward_amount:
		return _make_result(ERR_INVALID_DATA)
	accounting["other_income"] = other_income + _reward_amount
	var recent_transactions: Array = accounting.get("recent_transactions", []).duplicate(true)
	recent_transactions.push_front({
		"type": "other_income",
		"label": "Pendapatan offline",
		"amount": _reward_amount,
		"ingredient_cost": 0,
		"cash_delta": _reward_amount,
		"timestamp": int(Time.get_unix_time_from_system()),
		"product_id": "",
		"order_key": ""
	})
	while recent_transactions.size() > SaveData.MAX_FINANCIAL_RECENT_TRANSACTIONS:
		recent_transactions.pop_back()
	accounting["recent_transactions"] = recent_transactions
	candidate["financial_accounting"] = accounting

	# Validate the prepared transaction.
	if not SaveData.is_valid(candidate):
		return _make_result(ERR_INVALID_DATA)

	# Lock the claim before calling the transaction.
	_state = State.CLAIMING

	var commit_error: Variant = (
		commit_operation.call(
			candidate.duplicate(true)
		)
	)

	# Reject an invalid transaction response.
	if typeof(commit_error) != TYPE_INT:
		_state = State.PENDING

		return _make_result(ERR_INVALID_DATA)

	# Failed transactions remain available.
	if int(commit_error) != OK:
		_state = State.PENDING

		return _make_result(
			int(commit_error)
		)

	# Only mark as claimed after successful commit.
	var credited_amount: int = _reward_amount

	_reward_amount = 0
	_state = State.CLAIMED

	return _make_result(
		OK,
		credited_amount,
		candidate
	)


# Standard claim result.
func _make_result(
	error: int,
	credited_amount: int = 0,
	snapshot: Dictionary = {}
) -> Dictionary:

	return {
		"error": error,
		"credited_amount": credited_amount,
		"snapshot": snapshot
	}

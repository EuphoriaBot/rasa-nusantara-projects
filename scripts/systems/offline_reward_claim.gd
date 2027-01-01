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
var _estimate: Dictionary = {}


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
	var amount: Variant = estimate.get("earnings", null)
	if typeof(amount) != TYPE_INT:
		return ERR_INVALID_DATA
	var reward: int = int(amount)
	if reward < 0 or reward > MAX_SAFE_INTEGER:
		return ERR_INVALID_DATA
	if reward == 0:
		return OK

	var accounting_mode: String = str(
		estimate.get("accounting_mode", OfflineRewardPersistence.ACCOUNTING_MODE_LEGACY)
	)
	if accounting_mode not in [
		OfflineRewardPersistence.ACCOUNTING_MODE_LEGACY,
		OfflineRewardPersistence.ACCOUNTING_MODE_OFFLINE_SALES
	]:
		return ERR_INVALID_DATA
	if accounting_mode == OfflineRewardPersistence.ACCOUNTING_MODE_OFFLINE_SALES:
		if not _is_valid_offline_sales_estimate(estimate, reward):
			return ERR_INVALID_DATA

	_reward_amount = reward
	_estimate = estimate.duplicate(true)
	_state = State.PENDING
	return OK


# Prepare and commit an offline reward transaction.
# The commit operation must be synchronous.
func try_claim(
	snapshot: Dictionary,
	commit_operation: Callable
) -> Dictionary:
	if _state == State.CLAIMING:
		return _make_result(ERR_BUSY)
	if _state == State.CLAIMED:
		return _make_result(ERR_ALREADY_IN_USE)
	if _state != State.PENDING:
		return _make_result(ERR_UNAVAILABLE)
	if not commit_operation.is_valid():
		return _make_result(ERR_INVALID_PARAMETER)
	if not SaveData.is_valid(snapshot):
		return _make_result(ERR_INVALID_DATA)

	var candidate: Dictionary = snapshot.duplicate(true)
	var transaction_error: Error
	if str(_estimate.get("accounting_mode", OfflineRewardPersistence.ACCOUNTING_MODE_LEGACY)) == OfflineRewardPersistence.ACCOUNTING_MODE_OFFLINE_SALES:
		transaction_error = _apply_offline_sales(candidate, _estimate)
	else:
		transaction_error = _apply_legacy_income(candidate)
	if transaction_error != OK:
		return _make_result(transaction_error)
	if not SaveData.is_valid(candidate):
		return _make_result(ERR_INVALID_DATA)

	_state = State.CLAIMING
	var commit_error: Variant = commit_operation.call(candidate.duplicate(true))
	if typeof(commit_error) != TYPE_INT:
		_state = State.PENDING
		return _make_result(ERR_INVALID_DATA)
	if int(commit_error) != OK:
		_state = State.PENDING
		return _make_result(int(commit_error))

	var credited_amount: int = _reward_amount
	_reward_amount = 0
	_estimate.clear()
	_state = State.CLAIMED
	return _make_result(OK, credited_amount, candidate)


func _apply_legacy_income(candidate: Dictionary) -> Error:
	var economy: Dictionary = candidate.get("economy", {}).duplicate(true)
	var current_money: int = int(economy.get("money", -1))
	var total_earnings: int = int(economy.get("total_earnings", -1))
	if current_money < 0 or total_earnings < 0:
		return ERR_INVALID_DATA
	if current_money > MAX_SAFE_INTEGER - _reward_amount:
		return ERR_INVALID_DATA
	if total_earnings > MAX_SAFE_INTEGER - _reward_amount:
		return ERR_INVALID_DATA
	economy["money"] = current_money + _reward_amount
	economy["total_earnings"] = total_earnings + _reward_amount
	candidate["economy"] = economy

	# Previously staged rewards retain their historic classification as other
	# income. New v26.3 rewards use the offline-sales accounting path below.
	var accounting: Dictionary = candidate.get("financial_accounting", {}).duplicate(true)
	var other_income: int = int(accounting.get("other_income", 0))
	if other_income > MAX_SAFE_INTEGER - _reward_amount:
		return ERR_INVALID_DATA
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
	return OK


func _apply_offline_sales(candidate: Dictionary, estimate: Dictionary) -> Error:
	if not _is_valid_offline_sales_estimate(estimate, _reward_amount):
		return ERR_INVALID_DATA

	var gross_revenue: int = int(estimate["gross_revenue"])
	var ingredient_cost: int = int(estimate["ingredient_cost"])
	var net_profit: int = int(estimate["net_profit"])
	var completed_orders: int = int(estimate["completed_orders"])
	if net_profit != _reward_amount or gross_revenue - ingredient_cost != net_profit:
		return ERR_INVALID_DATA

	var economy: Dictionary = candidate.get("economy", {}).duplicate(true)
	var current_money: int = int(economy.get("money", -1))
	var total_earnings: int = int(economy.get("total_earnings", -1))
	if current_money < 0 or total_earnings < 0:
		return ERR_INVALID_DATA
	if current_money > MAX_SAFE_INTEGER - net_profit:
		return ERR_INVALID_DATA
	if total_earnings > MAX_SAFE_INTEGER - gross_revenue:
		return ERR_INVALID_DATA
	economy["money"] = current_money + net_profit
	economy["total_earnings"] = total_earnings + gross_revenue
	candidate["economy"] = economy

	var accounting: Dictionary = candidate.get("financial_accounting", {}).duplicate(true)
	var current_gross: int = int(accounting.get("gross_revenue", 0))
	var current_ingredients: int = int(accounting.get("ingredient_expenses", 0))
	var current_orders: int = int(accounting.get("completed_orders", 0))
	if (
		current_gross > MAX_SAFE_INTEGER - gross_revenue
		or current_ingredients > MAX_SAFE_INTEGER - ingredient_cost
		or current_orders > MAX_SAFE_INTEGER - completed_orders
	):
		return ERR_INVALID_DATA

	var product_totals_value: Variant = accounting.get("product_totals", {})
	if typeof(product_totals_value) != TYPE_DICTIONARY:
		return ERR_INVALID_DATA
	var product_totals: Dictionary = product_totals_value.duplicate(true)
	var recent_transactions_value: Variant = accounting.get("recent_transactions", [])
	if typeof(recent_transactions_value) != TYPE_ARRAY:
		return ERR_INVALID_DATA
	var recent_transactions: Array = recent_transactions_value.duplicate(true)
	var processed_keys_value: Variant = accounting.get("processed_order_keys", [])
	if typeof(processed_keys_value) != TYPE_ARRAY:
		return ERR_INVALID_DATA
	var processed_keys: Array = processed_keys_value.duplicate()
	var transaction_timestamp: int = int(Time.get_unix_time_from_system())
	var breakdown: Array = estimate["product_breakdown"]
	var from_unix: int = int(estimate.get("from_unix", 0))
	var to_unix: int = int(estimate.get("to_unix", 0))
	for item_value in breakdown:
		if typeof(item_value) != TYPE_DICTIONARY:
			return ERR_INVALID_DATA
		var item: Dictionary = item_value
		var product_id: String = str(item.get("product_id", ""))
		var product_name: String = str(item.get("product_name", ""))
		var product_orders: int = int(item.get("completed_orders", 0))
		var product_gross: int = int(item.get("gross_revenue", 0))
		var product_ingredients: int = int(item.get("ingredient_cost", 0))
		var product_net: int = int(item.get("net_profit", 0))
		if (
			product_id.strip_edges().is_empty() or product_id.length() > 64
			or product_name.strip_edges().is_empty() or product_name.length() > 120
			or product_orders <= 0
		):
			return ERR_INVALID_DATA
		var prior_value: Variant = product_totals.get(product_id, {
			"product_name": product_name,
			"completed_orders": 0,
			"gross_revenue": 0,
			"ingredient_expenses": 0
		})
		if typeof(prior_value) != TYPE_DICTIONARY:
			return ERR_INVALID_DATA
		var prior: Dictionary = prior_value.duplicate(true)
		var prior_orders: int = int(prior.get("completed_orders", 0))
		var prior_gross: int = int(prior.get("gross_revenue", 0))
		var prior_ingredients: int = int(prior.get("ingredient_expenses", 0))
		if (
			prior_orders > MAX_SAFE_INTEGER - product_orders
			or prior_gross > MAX_SAFE_INTEGER - product_gross
			or prior_ingredients > MAX_SAFE_INTEGER - product_ingredients
		):
			return ERR_INVALID_DATA
		prior["product_name"] = product_name
		prior["completed_orders"] = prior_orders + product_orders
		prior["gross_revenue"] = prior_gross + product_gross
		prior["ingredient_expenses"] = prior_ingredients + product_ingredients
		product_totals[product_id] = prior

		var offline_order_key: String = "offline_%d_%d_%s" % [from_unix, to_unix, product_id]
		if offline_order_key.length() > 320 or processed_keys.has(offline_order_key):
			return ERR_INVALID_DATA
		processed_keys.append(offline_order_key)
		while processed_keys.size() > SaveData.MAX_FINANCIAL_PROCESSED_ORDER_KEYS:
			processed_keys.pop_front()
		var transaction_label: String = ("Offline • " + product_name).left(120)
		recent_transactions.push_front({
			"type": "sale",
			"label": transaction_label,
			"amount": product_gross,
			"ingredient_cost": product_ingredients,
			"cash_delta": product_net,
			"timestamp": transaction_timestamp,
			"product_id": product_id,
			"order_key": offline_order_key
		})

	accounting["gross_revenue"] = current_gross + gross_revenue
	accounting["ingredient_expenses"] = current_ingredients + ingredient_cost
	accounting["completed_orders"] = current_orders + completed_orders
	accounting["processed_order_keys"] = processed_keys
	accounting["product_totals"] = product_totals
	while recent_transactions.size() > SaveData.MAX_FINANCIAL_RECENT_TRANSACTIONS:
		recent_transactions.pop_back()
	accounting["recent_transactions"] = recent_transactions
	candidate["financial_accounting"] = accounting
	return OK


func _is_valid_offline_sales_estimate(
	estimate: Dictionary,
	expected_net_profit: int
) -> bool:
	var gross: Variant = estimate.get("gross_revenue")
	var ingredients: Variant = estimate.get("ingredient_cost")
	var net: Variant = estimate.get("net_profit")
	var orders: Variant = estimate.get("completed_orders")
	var breakdown: Variant = estimate.get("product_breakdown")
	if (
		typeof(gross) != TYPE_INT or typeof(ingredients) != TYPE_INT
		or typeof(net) != TYPE_INT or typeof(orders) != TYPE_INT
		or typeof(breakdown) != TYPE_ARRAY
	):
		return false
	if (
		int(gross) <= 0 or int(gross) > MAX_SAFE_INTEGER
		or int(ingredients) < 0 or int(ingredients) > MAX_SAFE_INTEGER
		or int(net) <= 0 or int(net) > MAX_SAFE_INTEGER
		or int(gross) - int(ingredients) != int(net)
		or int(net) != expected_net_profit or int(orders) <= 0
		or int(orders) > MAX_SAFE_INTEGER or breakdown.is_empty()
	):
		return false
	var order_total: int = 0
	var gross_total: int = 0
	var ingredient_total: int = 0
	for item_value in breakdown:
		if typeof(item_value) != TYPE_DICTIONARY:
			return false
		var item: Dictionary = item_value
		var product_id_value: Variant = item.get("product_id")
		var product_name_value: Variant = item.get("product_name")
		if typeof(product_id_value) != TYPE_STRING or typeof(product_name_value) != TYPE_STRING:
			return false
		var product_id: String = str(product_id_value)
		var product_name: String = str(product_name_value)
		if product_id.strip_edges().is_empty() or product_id.length() > 64:
			return false
		if product_name.strip_edges().is_empty() or product_name.length() > 120:
			return false
		if item.has("production_station_id"):
			var station_id_value: Variant = item.get("production_station_id")
			if (
				typeof(station_id_value) != TYPE_STRING
				or str(station_id_value) not in SaveData.PRODUCTION_STATION_UPGRADE_IDS
			):
				return false
		for field in ["completed_orders", "sale_price", "ingredient_cost_per_order", "gross_revenue", "ingredient_cost", "net_profit"]:
			var field_value: Variant = item.get(field)
			if typeof(field_value) != TYPE_INT or int(field_value) < 0 or int(field_value) > MAX_SAFE_INTEGER:
				return false
		var product_orders: int = int(item["completed_orders"])
		var sale_price: int = int(item["sale_price"])
		var ingredient_per_order: int = int(item["ingredient_cost_per_order"])
		var product_gross: int = int(item["gross_revenue"])
		var product_ingredients: int = int(item["ingredient_cost"])
		var product_net: int = int(item["net_profit"])
		if (
			product_orders <= 0 or sale_price <= 0
			or ingredient_per_order > sale_price
			or product_orders > floori(float(MAX_SAFE_INTEGER) / float(sale_price))
			or (ingredient_per_order > 0 and product_orders > floori(float(MAX_SAFE_INTEGER) / float(ingredient_per_order)))
		):
			return false
		if (
			product_gross != product_orders * sale_price
			or product_ingredients != product_orders * ingredient_per_order
			or product_gross - product_ingredients != product_net
			or product_net <= 0
		):
			return false
		if (
			order_total > MAX_SAFE_INTEGER - product_orders
			or gross_total > MAX_SAFE_INTEGER - product_gross
			or ingredient_total > MAX_SAFE_INTEGER - product_ingredients
		):
			return false
		order_total += product_orders
		gross_total += product_gross
		ingredient_total += product_ingredients
	return (
		order_total == int(orders)
		and gross_total == int(gross)
		and ingredient_total == int(ingredients)
	)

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

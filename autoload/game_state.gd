extends Node

signal money_changed(new_balance: int)
signal business_level_changed(new_level: int)
signal financial_accounting_changed(summary: Dictionary)

const STARTING_MONEY: int = 0
const STARTING_LEVEL: int = 1
const MAX_SAFE_INTEGER: int = 9007199254740991
const MAX_FINANCIAL_PROCESSED_ORDER_KEYS: int = 100
const MAX_FINANCIAL_RECENT_TRANSACTIONS: int = 50

var _money: int = STARTING_MONEY
var _total_earnings: int = 0
var _warung_level: int = STARTING_LEVEL
var _financial_accounting: Dictionary = {
	"gross_revenue": 0,
	"ingredient_expenses": 0,
	"other_income": 0,
	"other_expenses": 0,
	"completed_orders": 0,
	"processed_order_keys": [],
	"recent_transactions": [],
	"product_totals": {}
}


func get_money() -> int:
	return _money


func get_total_earnings() -> int:
	return _total_earnings


func get_warung_level() -> int:
	return _warung_level


func get_financial_accounting() -> Dictionary:
	var summary: Dictionary = _financial_accounting.duplicate(true)
	var gross_revenue: int = int(summary.get("gross_revenue", 0))
	var ingredient_expenses: int = int(summary.get("ingredient_expenses", 0))
	var other_income: int = int(summary.get("other_income", 0))
	var other_expenses: int = int(summary.get("other_expenses", 0))
	var total_expenses: int = ingredient_expenses + other_expenses
	summary["total_expenses"] = total_expenses
	summary["net_profit"] = gross_revenue + other_income - total_expenses
	summary["total_income"] = gross_revenue + other_income
	return summary


func get_total_expenses() -> int:
	return int(_financial_accounting.get("ingredient_expenses", 0)) + int(
		_financial_accounting.get("other_expenses", 0)
	)


func get_net_profit() -> int:
	return (
		int(_financial_accounting.get("gross_revenue", 0))
		+ int(_financial_accounting.get("other_income", 0))
		- get_total_expenses()
	)


func has_processed_financial_order(order_key: String) -> bool:
	if order_key.strip_edges().is_empty():
		return false
	return _financial_accounting.get("processed_order_keys", []).has(order_key)


# Advance the business by exactly one catalog level.
# Purchases must be committed through BusinessProgressionSystem.
func try_advance_business_level(
	expected_current_level: int,
	new_level: int
) -> bool:
	if expected_current_level != _warung_level:
		return false
	if new_level != _warung_level + 1:
		return false

	_warung_level = new_level
	business_level_changed.emit(_warung_level)
	return true


# Generic non-sale income (for example, furniture resale and legacy income).
# Product sales must use record_product_sale so ingredient cost is accounted for.
func add_money(
	amount: int,
	source_label: String = "Pendapatan lainnya"
) -> void:
	if amount <= 0:
		return
	var safe_label: String = _sanitize_transaction_label(source_label, "Pendapatan lainnya")
	var other_income: int = int(_financial_accounting.get("other_income", 0))
	var gross_revenue: int = int(_financial_accounting.get("gross_revenue", 0))
	if (
		_money > MAX_SAFE_INTEGER - amount
		or _total_earnings > MAX_SAFE_INTEGER - amount
		or other_income > MAX_SAFE_INTEGER - amount
		or gross_revenue > MAX_SAFE_INTEGER - (other_income + amount)
	):
		return

	_money += amount
	_total_earnings += amount
	_financial_accounting["other_income"] = other_income + amount
	_append_financial_transaction(
		"other_income", safe_label, amount, 0, amount, "", ""
	)
	money_changed.emit(_money)
	financial_accounting_changed.emit(get_financial_accounting())


# Record a completed product sale as gross revenue minus ingredient cost.
# The order identity is persisted to protect against replay after a reload.
func record_product_sale(
	gross_revenue: int,
	ingredient_cost: int,
	order_key: String,
	product_id: String = "unknown_product",
	product_name: String = "Produk"
) -> bool:
	var safe_product_id: String = product_id.strip_edges().to_lower()
	var safe_product_name: String = _sanitize_transaction_label(product_name, "Produk")
	if safe_product_id.is_empty():
		safe_product_id = "unknown_product"
	if safe_product_id.length() > 64:
		return false
	if (
		gross_revenue <= 0
		or gross_revenue > MAX_SAFE_INTEGER
		or ingredient_cost < 0
		or ingredient_cost > gross_revenue
		or order_key.strip_edges().is_empty()
		or order_key.length() > 320
		or has_processed_financial_order(order_key)
	):
		return false

	var net_credit: int = gross_revenue - ingredient_cost
	var current_gross: int = int(_financial_accounting.get("gross_revenue", 0))
	var current_ingredients: int = int(_financial_accounting.get("ingredient_expenses", 0))
	var current_orders: int = int(_financial_accounting.get("completed_orders", 0))
	var current_other_income: int = int(_financial_accounting.get("other_income", 0))
	var current_other_expenses: int = int(_financial_accounting.get("other_expenses", 0))
	var product_totals_value: Variant = _financial_accounting.get("product_totals", {})
	if typeof(product_totals_value) != TYPE_DICTIONARY:
		product_totals_value = {}
	var product_totals: Dictionary = product_totals_value.duplicate(true)
	var product_total_value: Variant = product_totals.get(safe_product_id, {
		"product_name": safe_product_name,
		"completed_orders": 0,
		"gross_revenue": 0,
		"ingredient_expenses": 0
	})
	if typeof(product_total_value) != TYPE_DICTIONARY:
		product_total_value = {
			"product_name": safe_product_name,
			"completed_orders": 0,
			"gross_revenue": 0,
			"ingredient_expenses": 0
		}
	var product_total: Dictionary = product_total_value.duplicate(true)
	if (
		_money > MAX_SAFE_INTEGER - net_credit
		or _total_earnings > MAX_SAFE_INTEGER - gross_revenue
		or current_other_income > MAX_SAFE_INTEGER - current_gross - gross_revenue
		or current_other_expenses > MAX_SAFE_INTEGER - current_ingredients - ingredient_cost
		or current_orders >= MAX_SAFE_INTEGER
		or int(product_total.get("completed_orders", 0)) >= MAX_SAFE_INTEGER
		or int(product_total.get("gross_revenue", 0)) > MAX_SAFE_INTEGER - gross_revenue
		or int(product_total.get("ingredient_expenses", 0)) > MAX_SAFE_INTEGER - ingredient_cost
	):
		return false

	var processed_keys: Array = _financial_accounting.get(
		"processed_order_keys", []
	).duplicate()
	processed_keys.append(order_key)
	while processed_keys.size() > MAX_FINANCIAL_PROCESSED_ORDER_KEYS:
		processed_keys.pop_front()

	_money += net_credit
	_total_earnings += gross_revenue
	_financial_accounting["gross_revenue"] = current_gross + gross_revenue
	_financial_accounting["ingredient_expenses"] = current_ingredients + ingredient_cost
	_financial_accounting["completed_orders"] = current_orders + 1
	_financial_accounting["processed_order_keys"] = processed_keys
	product_total["product_name"] = safe_product_name
	product_total["completed_orders"] = int(product_total.get("completed_orders", 0)) + 1
	product_total["gross_revenue"] = int(product_total.get("gross_revenue", 0)) + gross_revenue
	product_total["ingredient_expenses"] = int(product_total.get("ingredient_expenses", 0)) + ingredient_cost
	product_totals[safe_product_id] = product_total
	_financial_accounting["product_totals"] = product_totals
	_append_financial_transaction(
		"sale",
		safe_product_name,
		gross_revenue,
		ingredient_cost,
		net_credit,
		safe_product_id,
		order_key
	)
	money_changed.emit(_money)
	financial_accounting_changed.emit(get_financial_accounting())
	return true




func can_afford(amount: int) -> bool:
	return amount > 0 and _money >= amount


func spend_money(
	amount: int,
	expense_label: String = "Pengeluaran bisnis"
) -> bool:
	if not can_afford(amount):
		return false

	var other_expenses: int = int(_financial_accounting.get("other_expenses", 0))
	var ingredient_expenses: int = int(_financial_accounting.get("ingredient_expenses", 0))
	if ingredient_expenses > MAX_SAFE_INTEGER - other_expenses - amount:
		return false

	_money -= amount
	_financial_accounting["other_expenses"] = other_expenses + amount
	_append_financial_transaction(
		"other_expense",
		_sanitize_transaction_label(expense_label, "Pengeluaran bisnis"),
		amount,
		0,
		-amount,
		"",
		""
	)
	money_changed.emit(_money)
	financial_accounting_changed.emit(get_financial_accounting())
	return true


func _append_financial_transaction(
	transaction_type: String,
	label: String,
	amount: int,
	ingredient_cost: int,
	cash_delta: int,
	product_id: String,
	order_key: String
) -> void:
	var transactions_value: Variant = _financial_accounting.get("recent_transactions", [])
	if typeof(transactions_value) != TYPE_ARRAY:
		transactions_value = []
	var transactions: Array = transactions_value.duplicate(true)
	transactions.push_front({
		"type": transaction_type,
		"label": label,
		"amount": amount,
		"ingredient_cost": ingredient_cost,
		"cash_delta": cash_delta,
		"timestamp": int(Time.get_unix_time_from_system()),
		"product_id": product_id,
		"order_key": order_key
	})
	while transactions.size() > MAX_FINANCIAL_RECENT_TRANSACTIONS:
		transactions.pop_back()
	_financial_accounting["recent_transactions"] = transactions


func _sanitize_transaction_label(value: String, fallback: String) -> String:
	var normalized: String = value.strip_edges()
	if normalized.is_empty():
		normalized = fallback
	if normalized.length() > 120:
		normalized = normalized.left(120)
	return normalized


# Persistence operations.
func capture_economy_progress(base_snapshot: Dictionary) -> Dictionary:
	if not SaveData.is_valid(base_snapshot):
		return {}

	var snapshot: Dictionary = base_snapshot.duplicate(true)
	snapshot["economy"]["money"] = _money
	snapshot["economy"]["total_earnings"] = _total_earnings
	snapshot["business"]["level"] = _warung_level
	snapshot["financial_accounting"] = _financial_accounting.duplicate(true)

	if not SaveData.is_valid(snapshot):
		return {}
	return snapshot


func restore_economy_progress(data: Variant) -> bool:
	# Validate before modifying runtime state.
	if not SaveData.is_valid(data):
		return false

	var snapshot: Dictionary = data
	var restored_money: int = int(snapshot["economy"]["money"])
	var restored_earnings: int = int(snapshot["economy"]["total_earnings"])
	var restored_level: int = int(snapshot["business"]["level"])
	var restored_accounting: Dictionary = snapshot["financial_accounting"].duplicate(true)
	var previous_money: int = _money
	var previous_level: int = _warung_level
	var previous_accounting: Dictionary = _financial_accounting.duplicate(true)

	_money = restored_money
	_total_earnings = restored_earnings
	_warung_level = restored_level
	_financial_accounting = restored_accounting

	if previous_money != _money:
		money_changed.emit(_money)
	if previous_level != _warung_level:
		business_level_changed.emit(_warung_level)
	if previous_accounting != _financial_accounting:
		financial_accounting_changed.emit(get_financial_accounting())
	return true

extends Node

const PRODUCT_DATA: ProductData = preload("res://data/products/es_teh.tres")


func _ready() -> void:
	var original: Dictionary = GameState.capture_economy_progress(SaveData.create_default())
	assert(not original.is_empty())

	var defaults: Dictionary = SaveData.create_default()
	assert(GameState.restore_economy_progress(defaults))
	var initial: Dictionary = GameState.get_financial_accounting()
	assert(int(initial["gross_revenue"]) == 0)
	assert(int(initial["total_expenses"]) == 0)
	assert(int(initial["net_profit"]) == 0)
	print("[PASS] Financial ledger initializes with zeroed totals")

	assert(PRODUCT_DATA.get_ingredient_cost() == 2000)
	print("[PASS] Starting product exposes configurable 40% ingredient cost estimate")

	var sale_key: String = "financial-test:%d" % Time.get_ticks_usec()
	assert(GameState.record_product_sale(25000, 10000, sale_key))
	var after_sale: Dictionary = GameState.get_financial_accounting()
	assert(GameState.get_money() == 15000)
	assert(GameState.get_total_earnings() == 25000)
	assert(int(after_sale["gross_revenue"]) == 25000)
	assert(int(after_sale["ingredient_expenses"]) == 10000)
	assert(int(after_sale["total_expenses"]) == 10000)
	assert(int(after_sale["net_profit"]) == 15000)
	assert(int(after_sale["completed_orders"]) == 1)
	print("[PASS] Sale accounting separates gross revenue, ingredients, and net profit")

	assert(not GameState.record_product_sale(25000, 10000, sale_key))
	assert(GameState.get_money() == 15000)
	assert(int(GameState.get_financial_accounting()["completed_orders"]) == 1)
	print("[PASS] Financial order identity prevents duplicate sale accounting")

	assert(GameState.spend_money(3000))
	var after_expense: Dictionary = GameState.get_financial_accounting()
	assert(int(after_expense["other_expenses"]) == 3000)
	assert(int(after_expense["total_expenses"]) == 13000)
	assert(int(after_expense["net_profit"]) == 12000)
	print("[PASS] Existing purchases contribute to other expenses")

	GameState.add_money(2000)
	var after_income: Dictionary = GameState.get_financial_accounting()
	assert(int(after_income["other_income"]) == 2000)
	assert(int(after_income["net_profit"]) == 14000)
	print("[PASS] Non-sale credits are classified as other income")

	var captured: Dictionary = GameState.capture_economy_progress(defaults)
	assert(SaveData.is_valid(captured))
	var decoded: Variant = JSON.parse_string(JSON.stringify(captured))
	assert(decoded is Dictionary)
	assert(SaveData.is_valid(decoded))
	assert(GameState.restore_economy_progress(SaveData.create_default()))
	assert(GameState.restore_economy_progress(decoded))
	var restored: Dictionary = GameState.get_financial_accounting()
	assert(int(restored["gross_revenue"]) == 25000)
	assert(int(restored["ingredient_expenses"]) == 10000)
	assert(int(restored["other_income"]) == 2000)
	assert(int(restored["other_expenses"]) == 3000)
	assert(int(restored["net_profit"]) == 14000)
	assert(GameState.has_processed_financial_order(sale_key))
	print("[PASS] Financial accounting survives save snapshot JSON round trip")

	var invalid: Dictionary = captured.duplicate(true)
	invalid["financial_accounting"]["ingredient_expenses"] = 25001
	assert(not SaveData.is_valid(invalid))
	invalid = captured.duplicate(true)
	invalid["financial_accounting"]["processed_order_keys"] = ["duplicate", "duplicate"]
	assert(not SaveData.is_valid(invalid))
	print("[PASS] Invalid financial snapshots are rejected")

	assert(GameState.restore_economy_progress(original))
	print("[PASS] Original runtime economy restored")
	print("[SUCCESS] All FinancialAccounting tests passed!")

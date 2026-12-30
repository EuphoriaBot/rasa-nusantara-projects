extends Node

const CurrencyFormatter = preload("res://scripts/utils/currency_formatter.gd")

@onready var _panel: FinancialAnalyticsPanel = $FinancialAnalyticsPanel


func _ready() -> void:
	await get_tree().process_frame
	var original: Dictionary = GameState.capture_economy_progress(SaveData.create_default())
	assert(not original.is_empty())
	assert(_panel.setup())
	print("[PASS] Financial analytics panel configures against the persistent GameState ledger")

	var defaults: Dictionary = SaveData.create_default()
	assert(GameState.restore_economy_progress(defaults))
	var sale_key_one: String = "analytics-test:%d:1" % Time.get_ticks_usec()
	var sale_key_two: String = "analytics-test:%d:2" % Time.get_ticks_usec()
	assert(GameState.record_product_sale(25000, 10000, sale_key_one, "sate_lilit", "Sate Lilit"))
	assert(GameState.record_product_sale(5000, 2000, sale_key_two, "es_teh", "Es Teh"))
	assert(GameState.spend_money(3000, "Pembelian perlengkapan"))
	GameState.add_money(1500, "Pendapatan tambahan")
	print("[PASS] Analytics refreshes after sales, expenses, and other income")

	var snapshot: Dictionary = _panel.get_financial_snapshot()
	assert(int(snapshot["gross_revenue"]) == 30000)
	assert(int(snapshot["ingredient_expenses"]) == 12000)
	assert(int(snapshot["other_income"]) == 1500)
	assert(int(snapshot["other_expenses"]) == 3000)
	assert(int(snapshot["total_expenses"]) == 15000)
	assert(int(snapshot["net_profit"]) == 16500)
	assert(int(snapshot["completed_orders"]) == 2)
	assert(snapshot["product_totals"].size() == 2)
	assert(_panel.get_recent_transaction_count() == 4)
	assert(_panel.get_product_row_count() == 2)
	print("[PASS] Dashboard summary, recent transaction history, and product totals are accurate")

	assert(_panel.get_net_profit_text() == CurrencyFormatter.format_rupiah(16500))
	assert(_panel.get_margin_text() == "52.4%")
	print("[PASS] Dashboard formats net profit and margin consistently")

	assert(_panel.open_panel())
	assert(_panel.visible)
	_panel.close_panel()
	assert(not _panel.visible)
	print("[PASS] Financial analytics panel opens and closes safely")

	# Product summaries are cumulative and the transaction list is bounded.
	var repeated_key: String = "analytics-test:%d:3" % Time.get_ticks_usec()
	assert(GameState.record_product_sale(10000, 4000, repeated_key, "sate_lilit", "Sate Lilit"))
	snapshot = _panel.get_financial_snapshot()
	assert(int(snapshot["product_totals"]["sate_lilit"]["completed_orders"]) == 2)
	assert(int(snapshot["product_totals"]["sate_lilit"]["gross_revenue"]) == 35000)
	assert(_panel.get_recent_transaction_count() == 5)
	print("[PASS] Product profitability accumulates across multiple orders")

	assert(GameState.restore_economy_progress(original))
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All FinancialAnalyticsPanel tests passed!")

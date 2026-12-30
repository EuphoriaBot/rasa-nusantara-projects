extends Node

const SalesSystem = preload(
	"res://scripts/systems/sales_system.gd"
)
const OrderStatus = preload(
	"res://scripts/core/order_status.gd"
)

const TEST_SALE_PRICE: int = 12500


func _ready() -> void:
	var original_snapshot: Dictionary = (
		GameState.capture_economy_progress(
			SaveData.create_default()
		)
	)
	assert(not original_snapshot.is_empty())

	_set_test_economy(10000, 1)
	var initial_money: int = GameState.get_money()
	var initial_earnings: int = GameState.get_total_earnings()

	var completed_order: Dictionary = _make_order(
		"sales-test-%d" % Time.get_ticks_usec(),
		1,
		OrderStatus.COMPLETED
	)

	# Incomplete lifecycle states must never be eligible for payment.
	var invalid_lifecycle_states: Array[String] = [
		OrderStatus.WAITING,
		OrderStatus.QUEUED,
		OrderStatus.PREPARING
	]

	for status in invalid_lifecycle_states:
		var incomplete_order: Dictionary = completed_order.duplicate(true)
		incomplete_order["status"] = status
		assert(not SalesSystem.can_sell_product_order(incomplete_order))
		assert(SalesSystem.sell_product_order(incomplete_order) == 0)

	assert(GameState.get_money() == initial_money)
	assert(GameState.get_total_earnings() == initial_earnings)
	print("[PASS] Incomplete order states cannot be sold")

	# A valid completed order is payable using its immutable price snapshot.
	assert(SalesSystem.can_sell_product_order(completed_order))
	assert(SalesSystem.sell_product_order(completed_order) == TEST_SALE_PRICE)
	assert(
		GameState.get_money()
		== initial_money + TEST_SALE_PRICE
	)
	assert(
		GameState.get_total_earnings()
		== initial_earnings + TEST_SALE_PRICE
	)
	print("[PASS] Completed order is paid using snapshot price")

	# Replaying the exact same transaction must not add money again.
	assert(not SalesSystem.can_sell_product_order(completed_order))
	assert(SalesSystem.sell_product_order(completed_order) == 0)
	assert(
		GameState.get_money()
		== initial_money + TEST_SALE_PRICE
	)
	assert(
		GameState.get_total_earnings()
		== initial_earnings + TEST_SALE_PRICE
	)
	print("[PASS] Duplicate transaction is rejected")

	# Order IDs are scoped by session ID; a different session is distinct.
	var next_session_order: Dictionary = _make_order(
		"sales-test-%d-next" % Time.get_ticks_usec(),
		1,
		OrderStatus.COMPLETED
	)
	assert(SalesSystem.can_sell_product_order(next_session_order))
	assert(SalesSystem.sell_product_order(next_session_order) == TEST_SALE_PRICE)
	print("[PASS] Transaction identity includes session ID")

	# New orders record gross revenue while crediting only the amount after
	# ingredient costs. Legacy snapshots without the field remain compatible.
	var accounting_order: Dictionary = _make_order(
		"sales-test-%d-accounting" % Time.get_ticks_usec(),
		1,
		OrderStatus.COMPLETED
	)
	accounting_order["ingredient_cost"] = 5000
	accounting_order["ingredient_cost_ratio"] = 0.4
	var mismatched_cost_order: Dictionary = accounting_order.duplicate(true)
	mismatched_cost_order["ingredient_cost_ratio"] = 0.3
	assert(not SalesSystem.can_sell_product_order(mismatched_cost_order))
	var invalid_cost_ratio_order: Dictionary = accounting_order.duplicate(true)
	invalid_cost_ratio_order["ingredient_cost_ratio"] = 1.0
	assert(not SalesSystem.can_sell_product_order(invalid_cost_ratio_order))
	var accounting_money_before: int = GameState.get_money()
	var accounting_earnings_before: int = GameState.get_total_earnings()
	var accounting_before: Dictionary = GameState.get_financial_accounting()
	assert(SalesSystem.sell_product_order(accounting_order) == TEST_SALE_PRICE - 5000)
	assert(GameState.get_money() == accounting_money_before + TEST_SALE_PRICE - 5000)
	assert(GameState.get_total_earnings() == accounting_earnings_before + TEST_SALE_PRICE)
	var accounting_after: Dictionary = GameState.get_financial_accounting()
	assert(int(accounting_after["gross_revenue"]) == int(accounting_before["gross_revenue"]) + TEST_SALE_PRICE)
	assert(int(accounting_after["ingredient_expenses"]) == int(accounting_before["ingredient_expenses"]) + 5000)
	assert(int(accounting_after["completed_orders"]) == int(accounting_before["completed_orders"]) + 1)
	assert(not SalesSystem.can_sell_product_order(accounting_order))
	print("[PASS] Product sale records gross revenue and nets ingredient expenses exactly once")

	# Malformed snapshots cannot pass transaction validation.
	var malformed_order: Dictionary = completed_order.duplicate(true)
	malformed_order["session_id"] = ""
	assert(not SalesSystem.can_sell_product_order(malformed_order))

	malformed_order = completed_order.duplicate(true)
	malformed_order["sale_price"] = 0
	assert(not SalesSystem.can_sell_product_order(malformed_order))

	malformed_order = completed_order.duplicate(true)
	malformed_order["order_id"] = -1
	assert(not SalesSystem.can_sell_product_order(malformed_order))
	print("[PASS] Malformed transaction snapshots are rejected")

	assert(
		GameState.restore_economy_progress(original_snapshot)
	)
	print("[PASS] Original economy state restored")
	print("[SUCCESS] All SalesTransaction tests passed!")


func _make_order(
	session_id: String,
	order_id: int,
	status: String
) -> Dictionary:
	return {
		"session_id": session_id,
		"order_id": order_id,
		"customer_id": 1001,
		"product_id": "test_product",
		"product_name": "Test Product",
		"sale_price": TEST_SALE_PRICE,
		"cooking_duration": 3.0,
		"production_station_id": "drink_counter",
		"status": status
	}


func _set_test_economy(money: int, business_level: int) -> void:
	var snapshot: Dictionary = SaveData.create_default()
	snapshot["economy"]["money"] = money
	snapshot["economy"]["total_earnings"] = 0
	snapshot["business"]["level"] = business_level
	assert(GameState.restore_economy_progress(snapshot))

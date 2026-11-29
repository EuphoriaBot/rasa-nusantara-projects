extends Node

func _ready() -> void:
	assert(GameState.get_money() == 0)
	assert(GameState.get_warung_level() == 1)
	assert(GameState.get_total_earnings() == 0)
	print("[PASS] Initial state")

	GameState.add_money(100)
	assert(GameState.get_money() == 100)
	assert(GameState.get_total_earnings() == 100)
	print("[PASS] Add money")

	var purchase_success: bool = GameState.spend_money(30)
	assert(purchase_success)
	assert(GameState.get_money() == 70)
	assert(GameState.get_total_earnings() == 100)
	print("[PASS] Spend money")

	var insufficient_funds: bool = GameState.spend_money(1000)
	assert(not insufficient_funds)
	assert(GameState.get_money() == 70)
	print("[PASS] Insufficient funds")

	GameState.add_money(-50)
	assert(GameState.get_money() == 70)

	var invalid_purchase: bool = GameState.spend_money(-50)
	assert(not invalid_purchase)
	assert(GameState.get_money() == 70)
	print("[PASS] Invalid transaction")

	print("[SUCCESS] All GameState tests passed!")

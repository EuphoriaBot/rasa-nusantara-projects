
extends Node

const CATALOG_DATA = preload(
	"res://data/products/product_catalog.tres"
)

var _unlock_signal_count: int = 0
var _rejection_signal_count: int = 0

var _last_unlocked_id: String = ""
var _last_remaining_balance: int = -1
var _last_rejection_reason: String = ""


func _ready() -> void:
	# Preserve the actual runtime economy.
	var original_snapshot: Dictionary = (
		GameState.capture_economy_progress(
			SaveData.create_default()
		)
	)

	assert(not original_snapshot.is_empty())

	# Create an isolated test catalog.
	var test_catalog: ProductCatalog = (
		CATALOG_DATA.duplicate(true) as ProductCatalog
	)

	# Add a free product for testing.
	test_catalog.products.append(
		_create_free_product()
	)

	assert(test_catalog.is_valid())

	var system := ProductUnlockSystem.new()
	add_child(system)

	system.product_unlocked.connect(
		_on_product_unlocked
	)

	system.unlock_rejected.connect(
		_on_unlock_rejected
	)

	# Test 1: Initial system state.
	assert(not system.is_initialized())

	print("[PASS] Initial unlock system state")

	# Test 2: System initialization.
	assert(system.setup(test_catalog))
	assert(system.is_initialized())

	print("[PASS] Product unlock system initialization")

	# Test 3: Repeated initialization protection.
	assert(not system.setup(test_catalog))

	print("[PASS] Repeated initialization protection")

	# Test 4: Starting product unlock.
	assert(system.is_unlocked("es_teh"))
	assert(system.get_unlocked_count() == 1)

	print("[PASS] Starting product auto unlock")

	# Test 5: Initial locked product state.
	assert(not system.is_unlocked("es_jeruk"))
	assert(system.get_locked_count() == 60)

	print("[PASS] Initial locked product state")

	# Test 6: Unknown product rejection.
	assert(not system.is_unlocked("unknown"))
	assert(
		not system.can_unlock_product("unknown")
	)

	print("[PASS] Unknown product rejection")

	# Test 7: Insufficient balance preview.
	_set_test_economy(10000, 1)

	var preview: Dictionary = (
		system.get_unlock_preview("es_jeruk")
	)

	assert(not preview["can_unlock"])

	assert(
		preview["reason"]
		== ProductUnlockSystem.REASON_INSUFFICIENT_FUNDS
	)

	print("[PASS] Insufficient balance validation")

	# Test 8: Failed purchase protection.
	var previous_balance: int = GameState.get_money()

	assert(not system.unlock_product("es_jeruk"))
	assert(GameState.get_money() == previous_balance)
	assert(not system.is_unlocked("es_jeruk"))

	print("[PASS] Failed purchase money protection")

	# Test 9: Successful product unlock.
	_set_test_economy(50000, 1)

	assert(system.can_unlock_product("es_jeruk"))
	assert(system.unlock_product("es_jeruk"))

	assert(system.is_unlocked("es_jeruk"))
	assert(GameState.get_money() == 25000)

	print("[PASS] Successful product unlock")

	# Test 10: Purchase signal.
	assert(_unlock_signal_count == 1)
	assert(_last_unlocked_id == "es_jeruk")
	assert(_last_remaining_balance == 25000)

	print("[PASS] Product unlock notification")

	# Test 11: Duplicate purchase prevention.
	previous_balance = GameState.get_money()

	assert(not system.unlock_product("es_jeruk"))

	assert(
		GameState.get_money() == previous_balance
	)

	assert(
		_last_rejection_reason
		== ProductUnlockSystem.REASON_ALREADY_UNLOCKED
	)

	print("[PASS] Duplicate purchase prevention")

	# Test 12: Business level requirement.
	_set_test_economy(500000, 1)

	assert(
		not system.can_unlock_product("pisang_goreng")
	)

	assert(not system.unlock_product("pisang_goreng"))

	assert(GameState.get_money() == 500000)

	assert(
		_last_rejection_reason
		== ProductUnlockSystem.REASON_BUSINESS_LEVEL
	)

	print("[PASS] Business level requirement")

	# Test 13: Insufficient balance at the Level 5 unlock gate.
	_set_test_economy(50000, 5)

	assert(
		not system.can_unlock_product("pisang_goreng")
	)

	assert(not system.unlock_product("pisang_goreng"))

	assert(GameState.get_money() == 50000)

	print("[PASS] Unlock cost requirement")

	# Test 14: Successful Level 5 product unlock.
	_set_test_economy(100000, 5)

	assert(system.unlock_product("pisang_goreng"))
	assert(system.is_unlocked("pisang_goreng"))

	assert(GameState.get_money() == 25000)

	print("[PASS] Level 5 Pisang Goreng unlock")

	# Test 15: Successful Nasi Goreng unlock.
	_set_test_economy(200000, 5)

	assert(system.unlock_product("nasi_goreng"))
	assert(system.is_unlocked("nasi_goreng"))

	assert(GameState.get_money() == 50000)

	print("[PASS] Nasi Goreng unlock")

	# Test 16: Bakso requires business Level 7.
	_set_test_economy(500000, 5)

	assert(not system.unlock_product("bakso"))
	assert(GameState.get_money() == 500000)

	print("[PASS] Level 7 product protection")

	# Test 17: Successful Bakso unlock.
	_set_test_economy(300000, 7)

	assert(system.unlock_product("bakso"))
	assert(system.is_unlocked("bakso"))

	assert(GameState.get_money() == 50000)

	print("[PASS] Level 7 product unlock")

	# Test 18: Kopi Tubruk unlock.
	_set_test_economy(50000, 1)

	assert(system.unlock_product("kopi_tubruk"))
	assert(GameState.get_money() == 5000)

	print("[PASS] Kopi Tubruk unlock")

	# Test 19: Free product unlock.
	var balance_before_free_unlock: int = (
		GameState.get_money()
	)

	assert(system.unlock_product("air_putih"))
	assert(system.is_unlocked("air_putih"))

	assert(
		GameState.get_money()
		== balance_before_free_unlock
	)

	print("[PASS] Free product unlock")

	# Test 20: Unlocked product list.
	assert(system.get_unlocked_count() == 7)
	assert(system.get_locked_count() == 54)

	assert(
		system.get_unlocked_product_ids().has(
			"es_teh"
		)
	)

	print("[PASS] Unlocked product collection")

	# Test 21: Unlocked product resources.
	var unlocked: Array[ProductData] = (
		system.get_unlocked_products()
	)

	assert(unlocked.size() == 7)

	print("[PASS] Unlocked product resource retrieval")

	# Test 22: Locked product resources.
	var locked_products: Array[ProductData] = system.get_locked_products()
	assert(locked_products.size() == 54)

	print("[PASS] Locked product resource retrieval")

	# Test 23: Runtime data isolation.
	var exported_products: Array[ProductData] = (
		system.get_unlocked_products()
	)

	for product in exported_products:
		if product.product_id == "es_teh":
			product.sale_price = 1

	var original_product: ProductData = (
		test_catalog.get_product("es_teh")
	)

	assert(original_product.sale_price == 5000)

	print("[PASS] Product runtime isolation")

	# Test 24: Economy transaction integrity.
	assert(GameState.get_total_earnings() == 12345)

	assert(_unlock_signal_count == 6)

	print("[PASS] Economy transaction integrity")

	# Restore actual economy before finishing.
	assert(
		GameState.restore_economy_progress(
			original_snapshot
		)
	)

	system.queue_free()

	print("[PASS] Original economy restoration")

	print(
		"[SUCCESS] All ProductUnlock tests passed!"
	)


# Test economy setup.
func _set_test_economy(
	money: int,
	business_level: int
) -> void:

	var snapshot: Dictionary = (
		SaveData.create_default()
	)

	snapshot["economy"]["money"] = money

	snapshot["economy"]["total_earnings"] = 12345

	snapshot["business"]["level"] = (
		business_level
	)

	assert(SaveData.is_valid(snapshot))

	assert(
		GameState.restore_economy_progress(
			snapshot
		)
	)


# Generate an independent free product.
func _create_free_product() -> ProductData:
	var product := ProductData.new()

	product.product_id = "air_putih"
	product.display_name = "Air Putih"
	product.category = "drink"
	product.dish_type = "drink"
	product.region = "Nasional"

	product.description = (
		"Air putih sebagai minuman sederhana."
	)

	product.sale_price = 2000
	product.base_cooking_duration = 1.0

	product.production_station_id = (
		"drink_counter"
	)

	product.starts_unlocked = false
	product.unlock_cost = 0
	product.required_business_level = 1

	return product


# Signal handlers.
func _on_product_unlocked(
	product_id: String,
	remaining_balance: int
) -> void:

	_unlock_signal_count += 1
	_last_unlocked_id = product_id

	_last_remaining_balance = remaining_balance


func _on_unlock_rejected(
	_product_id: String,
	reason: String
) -> void:

	_rejection_signal_count += 1
	_last_rejection_reason = reason

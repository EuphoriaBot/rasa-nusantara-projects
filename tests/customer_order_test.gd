
extends Node

const CATALOG_DATA = preload(
	"res://data/products/product_catalog.tres"
)

var _generated_count: int = 0
var _failed_count: int = 0
var _last_failure_reason: String = ""


func _ready() -> void:
	# Preserve player economy.
	var original_snapshot: Dictionary = (
		GameState.capture_economy_progress(
			SaveData.create_default()
		)
	)

	assert(not original_snapshot.is_empty())

	_set_test_economy(500000, 5)

	# Create unlock system.
	var unlock_system := ProductUnlockSystem.new()
	add_child(unlock_system)

	assert(unlock_system.setup(CATALOG_DATA))

	# Unlock test products.
	assert(unlock_system.unlock_product("es_jeruk"))
	assert(unlock_system.unlock_product("kopi_tubruk"))
	assert(unlock_system.unlock_product("nasi_goreng"))

	# Simulate acquired production facilities.
	var menu_system := ProductMenuSystem.new()
	add_child(menu_system)

	assert(
		menu_system.setup(
			CATALOG_DATA,
			unlock_system,
			[
				"drink_counter",
				"stove"
			],
			4
		)
	)

	# Activate additional products.
	assert(menu_system.set_product_active("es_jeruk"))
	assert(menu_system.set_product_active("kopi_tubruk"))
	assert(menu_system.set_product_active("nasi_goreng"))

	# Initialize order generator.
	var order_system := CustomerOrderSystem.new()
	add_child(order_system)

	assert(
		order_system.setup(
			menu_system,
			123456
		)
	)

	order_system.order_generated.connect(
		_on_order_generated
	)

	order_system.order_generation_failed.connect(
		_on_order_generation_failed
	)

	# Test 1: Initial system state.
	assert(order_system.is_initialized())

	print("[PASS] Customer order system initialization")

	# Test 2: Order availability.
	assert(order_system.can_generate_order())

	print("[PASS] Order availability validation")

	# Test 3: Active product pool.
	var available_ids: Array[String] = (
		order_system.get_available_product_ids()
	)

	assert(available_ids.size() == 4)

	assert(available_ids.has("es_teh"))
	assert(available_ids.has("es_jeruk"))
	assert(available_ids.has("kopi_tubruk"))
	assert(available_ids.has("nasi_goreng"))

	print("[PASS] Active product pool validation")

	# Test 4: Locked product exclusion.
	assert(
		not available_ids.has("bakso")
	)

	assert(
		not menu_system.set_product_active("bakso")
	)

	print("[PASS] Locked product exclusion")

	# Test 5: Generate first order.
	var first_order: Dictionary = (
		order_system.generate_order(1001)
	)

	assert(not first_order.is_empty())
	assert(first_order["order_id"] == 1)
	assert(first_order["customer_id"] == 1001)

	print("[PASS] First customer order generation")

	var first_order_icon: Texture2D = first_order.get("product_icon") as Texture2D
	assert(first_order_icon != null)
	assert(first_order_icon.get_width() == 64)

	print("[PASS] Customer order snapshot includes the selected food icon")


	# Test 6: Product ID validity.
	assert(
		available_ids.has(
			str(first_order["product_id"])
		)
	)

	print("[PASS] Generated product eligibility")

	# Test 7: Product information snapshot.
	var ordered_product: ProductData = (
		CATALOG_DATA.get_product(
			str(first_order["product_id"])
		)
	)

	assert(ordered_product != null)

	assert(
		first_order["product_name"]
		== ordered_product.display_name
	)

	assert(
		first_order["sale_price"]
		== ordered_product.sale_price
	)
	assert(first_order["ingredient_cost"] == ordered_product.get_ingredient_cost())
	assert(is_equal_approx(float(first_order["ingredient_cost_ratio"]), ordered_product.ingredient_cost_ratio))

	assert(
		is_equal_approx(
			float(first_order["cooking_duration"]),
			ordered_product.base_cooking_duration
		)
	)

	assert(
		first_order["production_station_id"]
		== ordered_product.production_station_id
	)

	print("[PASS] Order product data snapshot")

	# Test 8: Waiting order state.
	assert(
		first_order["status"] == "waiting"
	)

	print("[PASS] Initial order state")

	# Test 9: Multiple order generation.
	var previous_order_id: int = 1

	for index in range(30):
		var order: Dictionary = (
			order_system.generate_order(2000 + index)
		)

		assert(not order.is_empty())

		assert(
			order["order_id"]
			== previous_order_id + 1
		)

		assert(
			available_ids.has(
				str(order["product_id"])
			)
		)

		previous_order_id = int(order["order_id"])

	assert(order_system.get_next_order_id() == 32)

	print("[PASS] Multiple order generation")

	# Test 10: Unique sequential order IDs.
	assert(_generated_count == 31)

	print("[PASS] Unique order ID sequence")

	# Test 11: Customer ID preservation.
	var customer_order: Dictionary = (
		order_system.generate_order(98765)
	)

	assert(
		customer_order["customer_id"] == 98765
	)

	print("[PASS] Customer ID preservation")

	# Test: a 100% food preference must choose an eligible food product.
	var unrestricted_stations: Array[String] = []
	var food_preference: Dictionary = {
		"customer_behavior_id": "food_enthusiast",
		"preferred_categories": ["food"],
		"preferred_dish_types": ["main_course", "soup", "snack"],
		"preferred_regions": [],
		"preference_strength": 1.0
	}
	var preferred_order: Dictionary = order_system.generate_order(
		5555,
		unrestricted_stations,
		food_preference
	)
	assert(not preferred_order.is_empty())
	assert(str(preferred_order["product_id"]) == "nasi_goreng")
	assert(bool(preferred_order["preference_applied"]))
	assert(bool(preferred_order["preference_match_available"]))
	assert(str(preferred_order["customer_behavior_id"]) == "food_enthusiast")
	print("[PASS] Food preference selects a matching active menu product")

	# An unmatched preference must safely fall back to the eligible menu.
	var unmatched_preference: Dictionary = {
		"preferred_categories": ["food"],
		"preferred_dish_types": ["snack"],
		"preferred_regions": ["Region-That-Does-Not-Exist"],
		"preference_strength": 1.0
	}
	var fallback_order: Dictionary = order_system.generate_order(
		5556,
		unrestricted_stations,
		unmatched_preference
	)
	assert(not fallback_order.is_empty())
	assert(available_ids.has(str(fallback_order["product_id"])))
	assert(not bool(fallback_order["preference_applied"]))
	assert(not bool(fallback_order["preference_match_available"]))
	print("[PASS] Unmatched food preferences fall back to the active menu")

	# Test 12: Deactivated product exclusion.
	assert(menu_system.deactivate_product("es_jeruk"))

	assert(
		not order_system.get_available_product_ids().has(
			"es_jeruk"
		)
	)

	print("[PASS] Deactivated product exclusion")

	# Test 13: Production station exclusion.
	assert(
		menu_system.set_station_available(
			"stove",
			false
		)
	)

	var current_ids: Array[String] = (
		order_system.get_available_product_ids()
	)

	assert(not current_ids.has("nasi_goreng"))

	assert(current_ids.has("kopi_tubruk"))
	assert(current_ids.has("es_teh"))

	print("[PASS] Unavailable station product exclusion")

	# Test 14: Random orders use current eligible products.
	for index in range(20):
		var order: Dictionary = (
			order_system.generate_order(3000 + index)
		)

		assert(not order.is_empty())

		assert(
			current_ids.has(
				str(order["product_id"])
			)
		)

	print("[PASS] Current menu order filtering")

	# Test 15: No available products protection.
	assert(
		menu_system.set_station_available(
			"drink_counter",
			false
		)
	)

	assert(not order_system.can_generate_order())

	var next_id_before_failure: int = (
		order_system.get_next_order_id()
	)

	var failed_order: Dictionary = (
		order_system.generate_order(9999)
	)

	assert(failed_order.is_empty())

	assert(
		order_system.get_next_order_id()
		== next_id_before_failure
	)

	assert(_failed_count == 1)

	assert(
		_last_failure_reason
		== CustomerOrderSystem.REASON_NO_AVAILABLE_PRODUCTS
	)

	print("[PASS] Empty order pool protection")

	# Test 16: New facility availability.
	assert(
		menu_system.set_station_available(
			"drink_counter",
			true
		)
	)

	assert(order_system.can_generate_order())

	var recovered_order: Dictionary = (
		order_system.generate_order(4001)
	)

	assert(not recovered_order.is_empty())

	assert(
		recovered_order["product_id"]
		== "es_teh"
		or recovered_order["product_id"]
		== "kopi_tubruk"
	)

	print("[PASS] Production station recovery")

	# Test 17: Original economy restoration.
	assert(
		GameState.restore_economy_progress(
			original_snapshot
		)
	)

	print("[PASS] Original economy restoration")

	print(
		"[SUCCESS] All CustomerOrder tests passed!"
	)


func _set_test_economy(
	money: int,
	business_level: int
) -> void:

	var snapshot: Dictionary = SaveData.create_default()

	snapshot["economy"]["money"] = money
	snapshot["economy"]["total_earnings"] = 12345

	snapshot["business"]["level"] = business_level

	assert(SaveData.is_valid(snapshot))

	assert(
		GameState.restore_economy_progress(
			snapshot
		)
	)


func _on_order_generated(
	_order: Dictionary
) -> void:

	_generated_count += 1


func _on_order_generation_failed(
	reason: String
) -> void:

	_failed_count += 1
	_last_failure_reason = reason

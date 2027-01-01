extends Node

const ES_TEH: ProductData = preload("res://data/products/es_teh.tres")
const BASE_TIMESTAMP: int = 1796450000
const OFFLINE_SECONDS: int = 3600

var _committed_snapshot: Dictionary = {}


func _ready() -> void:
	var menu: Array[ProductData] = [ES_TEH]
	var result: Dictionary

	# Test 1: One active product uses its sale price and ingredient ratio.
	result = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, menu, 1, 1.0, 3.0
	)
	assert(result["error"] == OK)
	assert(result["completed_orders"] == 60)
	assert(result["gross_revenue"] == 300000)
	assert(result["ingredient_cost"] == 120000)
	assert(result["net_profit"] == 180000)
	assert(result["earnings"] == result["net_profit"])
	print("[PASS] Active product offline revenue separates gross, ingredient cost, and net profit")

	# Test 2: No automation employee means no offline sales.
	result = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, menu, 0, 1.0, 3.0
	)
	assert(result["error"] == OK)
	assert(result["completed_orders"] == 0)
	assert(result["net_profit"] == 0)
	print("[PASS] Offline sales require an automation employee")

	# Test 3: Empty active menu does not fabricate revenue.
	var empty_menu: Array[ProductData] = []
	result = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, empty_menu, 2, 1.0, 3.0
	)
	assert(result["error"] == OK)
	assert(result["completed_orders"] == 0)
	assert(result["gross_revenue"] == 0)
	print("[PASS] Empty active menu produces no offline sales")

	# Test 4: A slower recipe limits offline throughput.
	var slow_product: ProductData = _make_product("slow_menu_item", "Menu Lambat", 10000, 6.0, "fryer")
	var slow_menu: Array[ProductData] = [slow_product]
	var slow_result: Dictionary = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, slow_menu, 1, 1.0, 3.0
	)
	assert(slow_result["completed_orders"] == 30)
	var upgraded_result: Dictionary = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, slow_menu, 1, 2.0, 3.0
	)
	assert(upgraded_result["completed_orders"] == 60)
	assert(upgraded_result["net_profit"] > slow_result["net_profit"])
	print("[PASS] Production upgrade multiplier increases offline output within demand limits")

	# Each production lane can provide its own offline speed multiplier. The
	# legacy scalar remains the fallback for callers that do not provide a map.
	var fryer_only_multipliers: Dictionary = {"fryer": 2.0}
	var grill_only_multipliers: Dictionary = {"grill": 2.0}
	var fryer_specific: Dictionary = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, slow_menu, 1, 1.0, 3.0,
		OfflineEarningsCalculator.DEFAULT_EFFICIENCY,
		fryer_only_multipliers
	)
	var grill_specific_product: ProductData = _make_product(
		"grill_specific_item", "Menu Grill", 10000, 6.0, "grill"
	)
	var grill_specific_menu: Array[ProductData] = [grill_specific_product]
	var grill_specific: Dictionary = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, grill_specific_menu, 1, 1.0, 3.0,
		OfflineEarningsCalculator.DEFAULT_EFFICIENCY,
		grill_only_multipliers
	)
	assert(fryer_specific["error"] == OK)
	assert(grill_specific["error"] == OK)
	assert(fryer_specific["completed_orders"] == 60)
	assert(grill_specific["completed_orders"] == 60)
	print("[PASS] Offline production uses the multiplier assigned to each product's station")

	# Test 5: More active stations require adequate staff coverage.
	var second_product: ProductData = _make_product("second_station_item", "Menu Stasiun Dua", 10000, 6.0, "grill")
	var multi_station_menu: Array[ProductData] = [slow_product, second_product]
	var understaffed: Dictionary = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, multi_station_menu, 1, 1.0, 3.0
	)
	var fully_staffed: Dictionary = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, multi_station_menu, 2, 1.0, 3.0
	)
	assert(understaffed["active_station_count"] == 2)
	assert(understaffed["staffed_station_count"] == 1)
	assert(understaffed["completed_orders"] == 30)
	assert(fully_staffed["staffed_station_count"] == 2)
	assert(fully_staffed["completed_orders"] == 60)
	print("[PASS] Active station count and automation staffing constrain throughput")

	# Test 6: Mixed menu distribution reconciles the full product breakdown.
	var same_station_product: ProductData = _make_product("second_drink_item", "Minuman Kedua", 10000, 6.0, "drink_counter")
	var mixed_menu: Array[ProductData] = [ES_TEH, same_station_product]
	var mixed: Dictionary = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, mixed_menu, 1, 1.0, 3.0
	)
	assert(mixed["error"] == OK)
	assert(mixed["completed_orders"] == 40)
	assert(mixed["product_breakdown"].size() == 2)
	for item in mixed["product_breakdown"]:
		assert(item.has("production_station_id"))
		assert(str(item["production_station_id"]) in SaveData.PRODUCTION_STATION_UPGRADE_IDS)
	var breakdown_orders: int = 0
	var breakdown_gross: int = 0
	var breakdown_cost: int = 0
	for item in mixed["product_breakdown"]:
		breakdown_orders += int(item["completed_orders"])
		breakdown_gross += int(item["gross_revenue"])
		breakdown_cost += int(item["ingredient_cost"])
	assert(breakdown_orders == mixed["completed_orders"])
	assert(breakdown_gross == mixed["gross_revenue"])
	assert(breakdown_cost == mixed["ingredient_cost"])
	print("[PASS] Mixed active menu distributes orders and reconciles product-level totals")

	# Test 7: Offline duration remains capped at eight hours.
	result = OfflineEarningsCalculator.calculate_for_active_products(
		43200, menu, 1, 1.0, 3.0
	)
	assert(result["capped_seconds"] == OfflineEarningsCalculator.MAX_OFFLINE_SECONDS)
	assert(result["completed_orders"] == 480)
	print("[PASS] Gameplay-based offline calculation preserves the eight-hour cap")

	# Test 8: Invalid duplicate product IDs and multipliers are rejected.
	var duplicate_menu: Array[ProductData] = [ES_TEH, ES_TEH]
	result = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, duplicate_menu, 1, 1.0, 3.0
	)
	assert(result["error"] == ERR_INVALID_DATA)
	result = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, menu, 1, 0.0, 3.0
	)
	assert(result["error"] == ERR_INVALID_PARAMETER)
	print("[PASS] Invalid menu identities and production multipliers are rejected")

	# Test 9: Stage offline sales and validate the persisted JSON snapshot.
	var estimate: Dictionary = OfflineEarningsCalculator.calculate_for_active_products(
		OFFLINE_SECONDS, menu, 1, 1.0, 3.0
	)
	estimate["error"] = OK
	estimate["elapsed_seconds"] = OFFLINE_SECONDS
	estimate["accounting_mode"] = OfflineRewardPersistence.ACCOUNTING_MODE_OFFLINE_SALES
	var original: Dictionary = SaveData.create_default()
	original["economy"]["money"] = 100000
	original["economy"]["total_earnings"] = 125000
	var staged: Dictionary = OfflineRewardPersistence.stage_reward(
		original,
		BASE_TIMESTAMP,
		BASE_TIMESTAMP + OFFLINE_SECONDS,
		estimate
	)
	assert(staged["error"] == OK)
	var serialized: String = JSON.stringify(staged["snapshot"])
	var decoded: Variant = JSON.parse_string(serialized)
	assert(typeof(decoded) == TYPE_DICTIONARY)
	var restored_snapshot: Dictionary = decoded
	var persisted: Dictionary = OfflineRewardPersistence.read(restored_snapshot)
	assert(persisted["error"] == OK)
	assert(persisted["pending"]["accounting_mode"] == OfflineRewardPersistence.ACCOUNTING_MODE_OFFLINE_SALES)
	assert(persisted["pending"]["gross_revenue"] == 300000)
	assert(persisted["pending"]["ingredient_cost"] == 120000)
	assert(persisted["pending"]["net_profit"] == 180000)
	for item in persisted["pending"]["product_breakdown"]:
		assert(item.has("production_station_id"))
		for field in ["completed_orders", "sale_price", "ingredient_cost_per_order", "gross_revenue", "ingredient_cost", "net_profit"]:
			assert(typeof(item[field]) == TYPE_INT)
	print("[PASS] Offline sales breakdown normalizes JSON integers before claim validation")
	print("[PASS] Offline sales reward persists and validates after JSON round trip")

	# Test 10: Claim credits net cash but gross lifetime revenue and accounting.
	var prepared: Dictionary = OfflineRewardPersistence.prepare_claim(restored_snapshot)
	assert(prepared["error"] == OK)
	var claim := OfflineRewardClaim.new()
	assert(claim.configure(prepared["estimate"]) == OK)
	var claim_result: Dictionary = claim.try_claim(
		prepared["snapshot"],
		Callable(self, "_commit_mock")
	)
	assert(claim_result["error"] == OK)
	assert(_committed_snapshot["economy"]["money"] == 280000)
	assert(_committed_snapshot["economy"]["total_earnings"] == 425000)
	var financial: Dictionary = _committed_snapshot["financial_accounting"]
	assert(financial["gross_revenue"] == 300000)
	assert(financial["ingredient_expenses"] == 120000)
	assert(financial["other_income"] == 0)
	assert(financial["completed_orders"] == 60)
	assert(financial["product_totals"]["es_teh"]["completed_orders"] == 60)
	assert(financial["processed_order_keys"].size() == 1)
	assert(financial["recent_transactions"][0]["type"] == "sale")
	assert(financial["recent_transactions"][0]["cash_delta"] == 180000)
	assert(OfflineRewardPersistence.read(_committed_snapshot)["pending"].is_empty())
	print("[PASS] Offline claim credits net cash and records gross sales, ingredients, and product totals")

	# Test 11: A second claim cannot credit the same staged period twice.
	var duplicate_claim: Dictionary = claim.try_claim(
		_committed_snapshot,
		Callable(self, "_commit_mock")
	)
	assert(duplicate_claim["error"] == ERR_ALREADY_IN_USE)
	print("[PASS] Offline sales claim cannot be credited twice")

	print("[SUCCESS] All OfflineGameplayEconomy tests passed!")


func _make_product(
	product_id: String,
	product_name: String,
	price: int,
	duration: float,
	station_id: String
) -> ProductData:
	var product: ProductData = ES_TEH.duplicate(true) as ProductData
	product.product_id = product_id
	product.display_name = product_name
	product.sale_price = price
	product.base_cooking_duration = duration
	product.production_station_id = station_id
	product.ingredient_cost_ratio = 0.4
	return product


func _commit_mock(candidate: Dictionary) -> Error:
	_committed_snapshot = candidate.duplicate(true)
	return OK

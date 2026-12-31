extends Node

const BUSINESS_CATALOG: BusinessLevelCatalog = preload(
	"res://data/business_levels/business_level_catalog.tres"
)
const PRODUCT_CATALOG: ProductCatalog = preload(
	"res://data/products/product_catalog.tres"
)
const ES_TEH: ProductData = preload("res://data/products/es_teh.tres")
const SATE_LILIT: ProductData = preload("res://data/products/sate_lilit.tres")

const ARRIVAL_INTERVAL_SECONDS: float = 3.0
const ONE_HOUR_SECONDS: float = 3600.0
const EIGHT_HOURS_SECONDS: float = 8.0 * 60.0 * 60.0


func _ready() -> void:
	assert(BUSINESS_CATALOG != null and BUSINESS_CATALOG.is_valid())
	assert(PRODUCT_CATALOG != null and PRODUCT_CATALOG.is_valid())
	assert(PRODUCT_CATALOG.get_product_count() == 60)
	print("[PASS] Simulator loads the actual 50-level business and 60-product catalogs")

	var all_products: Array[ProductData] = PRODUCT_CATALOG.get_products()
	var analyzed_count: int = 0
	var total_sale_price: int = 0
	for product in all_products:
		var metrics: Dictionary = EconomyBalanceSimulator.analyze_product(product)
		assert(not metrics.is_empty())
		assert(int(metrics["ingredient_cost"]) == product.get_ingredient_cost())
		assert(int(metrics["net_contribution"]) == product.sale_price - product.get_ingredient_cost())
		assert(float(metrics["net_per_base_second"]) > 0.0)
		total_sale_price += product.sale_price
		analyzed_count += 1
	assert(analyzed_count == 60)
	assert(total_sale_price > 0)
	print("[PASS] Product profitability metrics reconcile across all catalog products")

	var starter_menu: Array[ProductData] = [ES_TEH]
	var online_result: Dictionary = EconomyBalanceSimulator.simulate_menu_period(
		starter_menu,
		1,
		1.0,
		ARRIVAL_INTERVAL_SECONDS,
		ONE_HOUR_SECONDS,
		1.0
	)
	assert(int(online_result["error"]) == OK)
	assert(int(online_result["completed_orders"]) == 1200)
	assert(int(online_result["gross_revenue"]) == 6000000)
	assert(int(online_result["ingredient_cost"]) == 2400000)
	assert(int(online_result["contribution_after_ingredients"]) == 3600000)
	assert(str(online_result["bottleneck"]) == "customer_arrival")
	print("[PASS] Starter online scenario matches the three-second customer arrival ceiling")

	var offline_result: Dictionary = EconomyBalanceSimulator.simulate_menu_period(
		starter_menu,
		1,
		1.0,
		ARRIVAL_INTERVAL_SECONDS,
		EIGHT_HOURS_SECONDS,
		0.05
	)
	assert(int(offline_result["error"]) == OK)
	assert(int(offline_result["completed_orders"]) == 480)
	assert(int(offline_result["gross_revenue"]) == 2400000)
	assert(int(offline_result["ingredient_cost"]) == 960000)
	assert(int(offline_result["contribution_after_ingredients"]) == 1440000)
	print("[PASS] Eight-hour offline scenario matches the configured five-percent efficiency model")

	var mixed_menu: Array[ProductData] = [ES_TEH, SATE_LILIT]
	var understaffed: Dictionary = EconomyBalanceSimulator.simulate_menu_period(
		mixed_menu,
		1,
		1.0,
		ARRIVAL_INTERVAL_SECONDS,
		ONE_HOUR_SECONDS,
		1.0
	)
	var fully_staffed: Dictionary = EconomyBalanceSimulator.simulate_menu_period(
		mixed_menu,
		2,
		1.0,
		ARRIVAL_INTERVAL_SECONDS,
		ONE_HOUR_SECONDS,
		1.0
	)
	assert(int(understaffed["completed_orders"]) == 450)
	assert(int(understaffed["staffed_station_count"]) == 1)
	assert(is_equal_approx(float(understaffed["production_interval_seconds"]), 8.0))
	assert(int(fully_staffed["completed_orders"]) == 900)
	assert(int(fully_staffed["staffed_station_count"]) == 2)
	print("[PASS] Multi-station throughput correctly reflects staffing bottlenecks")

	var progression: Dictionary = EconomyBalanceSimulator.simulate_business_progression(
		BUSINESS_CATALOG,
		6000000.0,
		3600000.0
	)
	assert(
		int(progression["error"]) == OK,
		"Progression simulator failed with error code %s" % str(progression["error"])
	)
	assert(int(progression["final_level"]) == 50)
	assert(progression["transitions"].size() == 49)
	assert(int(progression["cumulative_business_upgrade_spend"]) == 470705000)
	assert(int(progression["final_lifetime_earnings_requirement"]) == 820000000)
	assert(str(progression["dominant_gate"]) == "lifetime_earnings")
	assert(is_equal_approx(float(progression["total_hours"]), 136.6666666667))
	assert(is_equal_approx(float(progression["final_cash"]), 21295000.0))
	assert(float(progression["hours_to_final_lifetime_earnings_gate"]) > float(progression["hours_to_fund_business_upgrades_only"]))
	print("[PASS] Balanced Level 1-50 progression reconciles Rp470.705M spend, Rp820M earnings gate, and 136.67-hour scenario")

	var invalid_menu: Array[ProductData] = [ES_TEH, ES_TEH]
	var invalid_result: Dictionary = EconomyBalanceSimulator.simulate_menu_period(
		invalid_menu,
		1,
		1.0,
		ARRIVAL_INTERVAL_SECONDS,
		ONE_HOUR_SECONDS
	)
	assert(int(invalid_result["error"]) == ERR_INVALID_DATA)
	var invalid_progression: Dictionary = EconomyBalanceSimulator.simulate_business_progression(
		BUSINESS_CATALOG,
		0.0,
		0.0
	)
	assert(not invalid_progression.is_empty())
	assert(int(invalid_progression.get("error", OK)) == ERR_INVALID_PARAMETER)
	print("[PASS] Invalid menus and invalid economy rates are rejected safely")

	print("[SUCCESS] All EconomyBalanceSimulation tests passed!")

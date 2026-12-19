extends Node

const CATALOG: ProductCatalog = preload("res://data/products/product_catalog.tres")
const EXPECTED_EXISTING_IDS: Array[String] = [
	"es_teh", "es_jeruk", "kopi_tubruk", "pisang_goreng", "nasi_goreng", "bakso"
]
const CURRENT_STATIONS: Array[String] = ["drink_counter", "fryer", "stove", "boiling_pot"]


func _ready() -> void:
	assert(CATALOG != null)
	assert(CATALOG.is_valid())
	assert(CATALOG.get_product_count() == 36)
	print("[PASS] Food Catalog v1 contains 36 valid product resources")

	var ids: Array[String] = CATALOG.get_product_ids()
	for product_id in EXPECTED_EXISTING_IDS:
		assert(ids.has(product_id))
	print("[PASS] All six existing product IDs remain stable for old saves")

	var seen: Dictionary = {}
	for product in CATALOG.get_products():
		assert(product != null and product.is_valid())
		assert(not seen.has(product.product_id))
		seen[product.product_id] = true
		assert(product.icon != null)
		assert(product.detail_icon != null)
		assert(product.icon.get_width() == 64)
		assert(product.icon.get_height() == 64)
		assert(product.detail_icon.get_width() == 128)
		assert(product.detail_icon.get_height() == 128)
	print("[PASS] All 36 products have 64px card and 128px detail icons")

	assert(CATALOG.get_products("drink").size() == 5)
	assert(CATALOG.get_products("food").size() == 31)
	print("[PASS] Food and drink category totals are correct")

	var dish_counts := {"main_course": 0, "soup": 0, "snack": 0, "drink": 0}
	for product in CATALOG.get_products():
		dish_counts[product.dish_type] += 1
	assert(dish_counts["main_course"] == 19)
	assert(dish_counts["soup"] == 7)
	assert(dish_counts["snack"] == 5)
	assert(dish_counts["drink"] == 5)
	print("[PASS] Dish-type classification totals are correct")

	var starting := CATALOG.get_starting_products()
	assert(starting.size() == 1)
	assert(starting[0].product_id == "es_teh")
	var orange_tea: ProductData = CATALOG.get_product("es_jeruk")
	var black_coffee: ProductData = CATALOG.get_product("kopi_tubruk")
	assert(not orange_tea.starts_unlocked and orange_tea.required_business_level == 1)
	assert(not black_coffee.starts_unlocked and black_coffee.required_business_level == 1)
	print("[PASS] Existing Level 1 starting and purchasable drink progression is preserved")

	var station_total: int = 0
	for station_id in CURRENT_STATIONS:
		station_total += CATALOG.get_products("", station_id).size()
	assert(station_total == 36)
	print("[PASS] All products map only to the four production stations currently implemented")

	var papeda: ProductData = CATALOG.get_product("papeda_ikan_kuah_kuning")
	assert(papeda.region == "Maluku/Papua")
	assert(papeda.dish_type == "main_course")
	var gudeg: ProductData = CATALOG.get_product("gudeg")
	assert(gudeg.region == "Yogyakarta")
	print("[PASS] Regional identity metadata is preserved")

	var by_name := CATALOG.search_products("lontong sayur")
	assert(by_name.size() == 1 and by_name[0].product_id == "lontong_sayur")
	var by_id := CATALOG.get_product("es_teh")
	assert(by_id.display_name == "Es Teh Manis")
	print("[PASS] Search and legacy Es Teh ID mapping work")

	assert(CATALOG.get_products("", "grill").is_empty())
	assert(CATALOG.get_products("", "steamer").is_empty())
	print("[PASS] Future production facilities are not referenced prematurely")

	print("[SUCCESS] All FoodCatalogIntegration tests passed! (10 checks)")

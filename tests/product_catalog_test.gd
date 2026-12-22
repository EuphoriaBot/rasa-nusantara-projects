
extends Node

const CATALOG_DATA = preload(
	"res://data/products/product_catalog.tres"
)


func _ready() -> void:
	var catalog: ProductCatalog = CATALOG_DATA

	# Test 1: Catalog initialization.
	assert(catalog != null)
	assert(catalog.is_valid())

	print("[PASS] Product catalog initialization")

	# Test 2: Product count.
	assert(catalog.get_product_count() == 60)

	print("[PASS] Catalog product count")

	# Test 3: All product resources are valid.
	for product in catalog.get_products():
		assert(product.is_valid())

	print("[PASS] Product resource validation")

	# Test 4: Product lookup by ID.
	var product: ProductData = (
		catalog.get_product("es_teh")
	)

	assert(product != null)
	assert(product.display_name == "Es Teh Manis")
	assert(product.sale_price == 5000)

	print("[PASS] Product ID lookup")

	# Test 5: Product existence validation.
	assert(catalog.has_product("nasi_goreng"))
	assert(not catalog.has_product("unknown"))

	print("[PASS] Product existence validation")

	# Test 6: Unknown product lookup.
	assert(catalog.get_product("unknown") == null)

	print("[PASS] Unknown product rejection")

	# Test 7: Drink category filtering.
	var drinks: Array[ProductData] = (
		catalog.get_products("drink")
	)

	assert(drinks.size() == 9)

	for drink in drinks:
		assert(drink.category == "drink")

	print("[PASS] Drink category filtering")

	# Test 8: Food category filtering.
	var foods: Array[ProductData] = (
		catalog.get_products("food")
	)

	assert(foods.size() == 51)

	for food in foods:
		assert(food.category == "food")

	print("[PASS] Food category filtering")

	# Test 9: Production station filtering.
	var station_products: Array[ProductData] = (
		catalog.get_products("", "drink_counter")
	)

	assert(station_products.size() == 9)

	station_products = catalog.get_products(
		"",
		"stove"
	)

	assert(station_products.size() == 16)
	var found_nasi_goreng: bool = false
	for station_product in station_products:
		if station_product.product_id == "nasi_goreng":
			found_nasi_goreng = true
	assert(found_nasi_goreng)

	print("[PASS] Production station filtering")

	# Test 10: Combined category and station filtering.
	var filtered: Array[ProductData] = (
		catalog.get_products("food", "stove")
	)

	assert(filtered.size() == 16)

	assert(
		catalog.get_products(
			"drink",
			"stove"
		).is_empty()
	)

	print("[PASS] Combined product filtering")

	# Test 11: Starting product configuration.
	var starting: Array[ProductData] = (
		catalog.get_starting_products()
	)

	assert(starting.size() == 1)
	assert(starting[0].product_id == "es_teh")
	assert(starting[0].starts_unlocked)

	print("[PASS] Starting product configuration")

	# Test 12: Stable product IDs.
	var ids: Array[String] = (
		catalog.get_product_ids()
	)

	assert(ids.size() == 60)
	assert(ids.has("es_teh"))
	assert(ids.has("bakso"))

	var unique_ids: Dictionary = {}

	for product_id in ids:
		assert(not unique_ids.has(product_id))
		unique_ids[product_id] = true

	print("[PASS] Unique stable product IDs")

	assert(catalog.get_products("", "fryer").size() == 9)
	assert(catalog.get_products("", "boiling_pot").size() == 24)
	assert(catalog.get_products("", "stove").size() == 16)
	assert(catalog.get_products("", "grill").size() == 2)

	var regional_product: ProductData = catalog.get_product("papeda_ikan_kuah_kuning")
	assert(regional_product != null)
	assert(regional_product.region == "Maluku/Papua")
	assert(regional_product.dish_type == "main_course")

	print("[PASS] Food station distribution and regional metadata")

	# Test 13: Regional group options and normalization.
	var region_options: Array[Dictionary] = (
		ProductCatalog.get_region_group_options()
	)
	assert(region_options.size() == 9)
	assert(region_options[0]["id"] == "all")
	assert(region_options[1]["id"] == "sumatra")
	assert(
		ProductCatalog.get_region_group_for_region("  JAWA TIMUR  ")
		== "jawa"
	)
	assert(
		ProductCatalog.get_region_group_for_region("Kalimantan Selatan")
		== "kalimantan"
	)
	assert(
		ProductCatalog.get_region_group_for_region("Kepulauan Seribu")
		== "other"
	)
	assert(ProductCatalog.is_valid_region_group("all"))
	assert(ProductCatalog.is_valid_region_group("bali_nusa_tenggara"))
	assert(not ProductCatalog.is_valid_region_group("unknown"))

	print("[PASS] Regional group options, normalization, and fallback")

	# Test 14: Broad regional product filtering.
	assert(catalog.get_products_by_region_group("all").size() == 60)
	assert(catalog.get_products_by_region_group("sumatra").size() == 9)
	assert(catalog.get_products_by_region_group("jawa").size() == 20)
	assert(catalog.get_products_by_region_group("kalimantan").size() == 7)
	assert(catalog.get_products_by_region_group("sulawesi").size() == 8)
	assert(catalog.get_products_by_region_group("bali_nusa_tenggara").size() == 6)
	assert(catalog.get_products_by_region_group("maluku_papua").size() == 5)
	assert(catalog.get_products_by_region_group("national").size() == 5)
	assert(catalog.get_products_by_region_group("other").is_empty())
	assert(catalog.get_products_by_region_group("unknown").is_empty())

	print("[PASS] Regional filtering covers all current culinary groups")

	# Test 15: Region-aware search.
	var results: Array[ProductData] = (
		catalog.search_products("sumatra barat")
	)
	assert(results.size() == 3)
	results = catalog.search_products("Bali")
	assert(results.size() == 6)
	results = catalog.search_products("soto", "jawa")
	assert(results.size() == 2)
	assert(catalog.search_products("soto", "sumatra").is_empty())

	print("[PASS] Region names and groups are searchable with optional group filtering")

	# Test 16: Unknown regional metadata stays discoverable.
	var unknown_region_product: ProductData = catalog.get_product("bakso")
	unknown_region_product.region = "Kepulauan Seribu"
	assert(
		ProductCatalog.get_region_group_for_product(unknown_region_product)
		== "other"
	)
	assert(
		ProductCatalog.get_region_group_for_region("Kepulauan Riau")
		== "sumatra"
	)

	print("[PASS] New and unmapped regions have deterministic group handling")

	# Test 17: Regional query results are isolated copies.
	var sumatra_products: Array[ProductData] = (
		catalog.get_products_by_region_group("sumatra")
	)
	sumatra_products[0].region = "Modified Region"
	assert(
		catalog.get_products_by_region_group("sumatra")[0].region
		!= "Modified Region"
	)

	print("[PASS] Regional query results are isolated copies")

	# Test 18: Product name search.
	results = catalog.search_products("goreng")

	assert(results.size() == 3)

	results = catalog.search_products("  BAKSO  ")

	assert(results.size() == 1)
	assert(results[0].product_id == "bakso")

	print("[PASS] Product name search")

	# Test 19: Product ID search.
	results = catalog.search_products(
		"kopi_tubruk"
	)

	assert(results.size() == 1)

	assert(
		results[0].product_id
		== "kopi_tubruk"
	)

	print("[PASS] Product ID search")

	# Test 20: Empty and unknown search.
	assert(
		catalog.search_products("").size() == 60
	)

	assert(
		catalog.search_products(
			"unknown_product"
		).is_empty()
	)

	print("[PASS] Empty and unknown search handling")

	# Test 21: Empty catalog rejection.
	var candidate := ProductCatalog.new()

	assert(not candidate.is_valid())

	print("[PASS] Empty catalog rejection")

	# Test 22: Missing resource rejection.
	candidate.products.append(null)

	assert(not candidate.is_valid())

	print("[PASS] Missing product resource rejection")

	# Test 23: Invalid product resource rejection.
	candidate = ProductCatalog.new()

	var invalid_product: ProductData = (
		catalog.get_product("es_teh")
	)

	invalid_product.sale_price = 0

	candidate.products.append(invalid_product)

	assert(not candidate.is_valid())

	print("[PASS] Invalid product resource rejection")

	# Test 24: Duplicate product ID rejection.
	candidate = ProductCatalog.new()

	candidate.products.append(
		catalog.get_product("es_teh")
	)

	candidate.products.append(
		catalog.get_product("es_teh")
	)

	assert(not candidate.is_valid())

	assert(
		candidate.validate().begins_with(
			"Duplicate product ID:"
		)
	)

	print("[PASS] Duplicate product ID rejection")

	# Test 25: Missing starting product rejection.
	candidate = ProductCatalog.new()

	candidate.products.append(
		catalog.get_product("bakso")
	)

	assert(not candidate.is_valid())

	print("[PASS] Missing starting product rejection")

	# Test 26: Product data isolation.
	product = catalog.get_product("es_teh")

	product.sale_price = 999999
	product.display_name = "Modified Product"

	var original: ProductData = (
		catalog.get_product("es_teh")
	)

	assert(original.sale_price == 5000)
	assert(original.display_name == "Es Teh Manis")

	print("[PASS] Product lookup isolation")

	# Test 27: Filtered product isolation.
	var copies: Array[ProductData] = (
		catalog.get_products("drink")
	)

	copies[0].sale_price = 1

	assert(
		catalog.get_product(
			copies[0].product_id
		).sale_price != 1
	)

	print("[PASS] Filtered product isolation")

	# Test 28: Large catalog compatibility.
	var large_catalog := ProductCatalog.new()

	large_catalog.products.append(
		catalog.get_product("es_teh")
	)

	for index in range(299):
		var new_product: ProductData = (
			catalog.get_product("bakso")
		)

		new_product.product_id = (
			"test_product_%03d" % index
		)

		new_product.display_name = (
			"Test Product %03d" % index
		)

		large_catalog.products.append(
			new_product
		)

	assert(large_catalog.is_valid())
	assert(large_catalog.get_product_count() == 300)

	assert(
		large_catalog.has_product(
			"test_product_298"
		)
	)

	assert(
		large_catalog.search_products(
			"test product"
		).size() == 299
	)

	print("[PASS] Large catalog compatibility (300 products)")

	# Test 29: Original catalog integrity.
	assert(catalog.is_valid())
	assert(catalog.get_product_count() == 60)

	assert(
		catalog.get_product(
			"es_teh"
		).sale_price == 5000
	)

	print("[PASS] Original catalog integrity")

	print(
		"[SUCCESS] All ProductCatalog tests passed!"
	)

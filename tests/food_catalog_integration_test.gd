extends Node

const CATALOG: ProductCatalog = preload("res://data/products/product_catalog.tres")
const EXPECTED_EXISTING_IDS: Array[String] = [
	"es_teh", "es_jeruk", "kopi_tubruk", "pisang_goreng", "nasi_goreng", "bakso"
]
const EXPECTED_BATCH3_IDS: Array[String] = [
	"arsik_ikan_mas",
	"gulai_ikan_patin",
	"mie_gomak",
	"teh_talua",
	"lumpia_semarang",
	"nasi_liwet_solo",
	"tahu_tek_surabaya",
	"wedang_uwuh",
	"bubur_pedas_sambas",
	"es_lidah_buaya",
	"juhu_umbut_rotan",
	"mandai_goreng",
	"nasi_bekepor",
	"kapurung",
	"panada",
	"sarabba",
	"sop_konro",
	"ayam_rarang",
	"bebalung",
	"jaje_laklak",
	"ikan_kuah_pala_banda",
	"kohu_kohu",
	"nasi_lapola",
	"udang_selingkuh"
]
const CURRENT_STATIONS: Array[String] = ["drink_counter", "fryer", "stove", "boiling_pot", "grill"]


func _ready() -> void:
	assert(CATALOG != null)
	assert(CATALOG.is_valid())
	assert(CATALOG.get_product_count() == 60)
	print("[PASS] Food Catalog Batch 3 contains 60 valid product resources")

	var ids: Array[String] = CATALOG.get_product_ids()
	for product_id in EXPECTED_EXISTING_IDS:
		assert(ids.has(product_id))
	for product_id in EXPECTED_BATCH3_IDS:
		assert(ids.has(product_id))
	print("[PASS] Existing product IDs remain stable and all 24 Batch 3 IDs are registered")

	var seen: Dictionary = {}
	for product in CATALOG.get_products():
		assert(product != null and product.is_valid())
		assert(not seen.has(product.product_id))
		seen[product.product_id] = true
		assert(product.icon != null and product.detail_icon != null)
		assert(product.icon.get_width() == 64 and product.icon.get_height() == 64)
		assert(product.detail_icon.get_width() == 128 and product.detail_icon.get_height() == 128)
	print("[PASS] All 60 products have valid 64px and 128px icons")

	assert(CATALOG.get_products("drink").size() == 9)
	assert(CATALOG.get_products("food").size() == 51)
	print("[PASS] Food and drink category totals are correct")

	var dish_counts := {"main_course": 0, "soup": 0, "snack": 0, "drink": 0}
	for product in CATALOG.get_products():
		dish_counts[product.dish_type] += 1
	assert(dish_counts["main_course"] == 29)
	assert(dish_counts["soup"] == 13)
	assert(dish_counts["snack"] == 9)
	assert(dish_counts["drink"] == 9)
	print("[PASS] Dish-type classification totals are correct")

	var starting := CATALOG.get_starting_products()
	assert(starting.size() == 1 and starting[0].product_id == "es_teh")
	var orange_tea: ProductData = CATALOG.get_product("es_jeruk")
	var black_coffee: ProductData = CATALOG.get_product("kopi_tubruk")
	assert(not orange_tea.starts_unlocked and orange_tea.required_business_level == 1)
	assert(not black_coffee.starts_unlocked and black_coffee.required_business_level == 1)
	print("[PASS] Existing Level 1 starting and purchasable drink progression is preserved")

	var level_counts := {2: 0, 3: 0, 4: 0}
	for product_id in EXPECTED_BATCH3_IDS:
		var product: ProductData = CATALOG.get_product(product_id)
		assert(not product.starts_unlocked)
		assert(product.required_business_level >= 2 and product.required_business_level <= 4)
		level_counts[product.required_business_level] += 1
	assert(level_counts[2] == 7 and level_counts[3] == 10 and level_counts[4] == 7)
	print("[PASS] All Batch 3 products remain locked and follow Level 2–4 progression")

	var station_counts := {
		"drink_counter": CATALOG.get_products("", "drink_counter").size(),
		"fryer": CATALOG.get_products("", "fryer").size(),
		"stove": CATALOG.get_products("", "stove").size(),
		"boiling_pot": CATALOG.get_products("", "boiling_pot").size(),
		"grill": CATALOG.get_products("", "grill").size()
	}
	assert(station_counts["drink_counter"] == 9)
	assert(station_counts["fryer"] == 9)
	assert(station_counts["stove"] == 16)
	assert(station_counts["boiling_pot"] == 24)
	assert(station_counts["grill"] == 2)
	var station_total: int = 0
	for station_id in CURRENT_STATIONS:
		station_total += CATALOG.get_products("", station_id).size()
	assert(station_total == 60)
	assert(CATALOG.get_product("sate_lilit").production_station_id == "grill")
	assert(CATALOG.get_product("ayam_taliwang").production_station_id == "grill")
	assert(CATALOG.get_product("sate_ayam").production_station_id == "stove")
	print("[PASS] All products map only to the five implemented production stations")

	var expected_region_groups := {
		"sumatra": 9,
		"jawa": 20,
		"kalimantan": 7,
		"sulawesi": 8,
		"bali_nusa_tenggara": 6,
		"maluku_papua": 5,
		"national": 5,
		"other": 0
	}
	for group_id in expected_region_groups:
		assert(CATALOG.get_products_by_region_group(group_id).size() == expected_region_groups[group_id])
	print("[PASS] All 60 products are assigned to the expected regional catalog groups")

	var papeda: ProductData = CATALOG.get_product("papeda_ikan_kuah_kuning")
	assert(papeda.region == "Maluku/Papua")
	var arsik: ProductData = CATALOG.get_product("arsik_ikan_mas")
	assert(arsik.region == "Sumatra Utara")
	var mandai: ProductData = CATALOG.get_product("mandai_goreng")
	assert(mandai.region == "Kalimantan Selatan")
	var udang: ProductData = CATALOG.get_product("udang_selingkuh")
	assert(udang.region == "Papua Pegunungan")
	print("[PASS] Existing and Batch 3 regional identities are preserved")

	assert(CATALOG.search_products("lontong sayur").size() == 1)
	assert(CATALOG.search_products("es lidah buaya").size() == 1)
	assert(CATALOG.search_products("sumatra barat").size() == 3)
	assert(CATALOG.get_product("es_teh").display_name == "Es Teh Manis")
	print("[PASS] Product and regional search preserve legacy Es Teh ID mapping")

	assert(CATALOG.get_products("", "steamer").is_empty())
	print("[PASS] Future production facilities are not referenced prematurely")

	print("[SUCCESS] All FoodCatalogIntegration tests passed! (11 checks)")

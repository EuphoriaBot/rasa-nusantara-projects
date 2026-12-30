
extends Node

const ES_TEH_DATA = preload(
	"res://data/products/es_teh.tres"
)


func _ready() -> void:
	var product: ProductData = ES_TEH_DATA

	# Test 1: Product resource initialization.
	assert(product != null)
	assert(product.is_valid())

	print("[PASS] Product resource initialization")

	# Test 2: Product identity.
	assert(product.product_id == "es_teh")
	assert(product.display_name == "Es Teh Manis")
	assert(product.category == "drink")
	assert(product.dish_type == "drink")
	assert(product.region == "Nasional")
	assert(product.icon != null)
	assert(product.detail_icon != null)

	print("[PASS] Product identity and visual metadata configuration")

	# Test 3: Product economy.
	assert(product.sale_price == 5000)
	assert(is_equal_approx(product.ingredient_cost_ratio, ProductData.DEFAULT_INGREDIENT_COST_RATIO))
	assert(product.get_ingredient_cost() == 2000)

	assert(
		is_equal_approx(
			product.base_cooking_duration,
			3.0
		)
	)

	print("[PASS] Product economy and ingredient cost configuration")

	# Test 4: Production requirements.
	assert(
		product.production_station_id
		== "drink_counter"
	)

	print("[PASS] Production station configuration")

	# Test 5: Starting product configuration.
	assert(product.starts_unlocked)
	assert(product.unlock_cost == 0)
	assert(product.required_business_level == 1)

	print("[PASS] Starting product configuration")

	# Test 6: Invalid product identity.
	var candidate: ProductData = _make_candidate()

	candidate.product_id = ""
	assert(not candidate.is_valid())

	candidate.product_id = "Es Teh"
	assert(not candidate.is_valid())

	candidate.product_id = "ES_TEH"
	assert(not candidate.is_valid())

	print("[PASS] Invalid product ID rejection")

	# Test 7: Empty product name.
	candidate = _make_candidate()

	candidate.display_name = "   "

	assert(not candidate.is_valid())

	print("[PASS] Empty product name rejection")

	# Test 8: Invalid product category.
	candidate = _make_candidate()

	candidate.category = "unknown"
	assert(not candidate.is_valid())

	candidate = _make_candidate()
	candidate.dish_type = "unknown"
	assert(not candidate.is_valid())

	candidate = _make_candidate()
	candidate.category = "food"
	candidate.dish_type = "drink"
	assert(not candidate.is_valid())

	candidate = _make_candidate()
	candidate.region = "   "
	assert(not candidate.is_valid())

	print("[PASS] Invalid category, dish type, and region rejection")

	# Test 9: Invalid sale price.
	candidate = _make_candidate()

	candidate.sale_price = 0
	assert(not candidate.is_valid())

	candidate.sale_price = -5000
	assert(not candidate.is_valid())

	candidate.sale_price = (
		ProductData.MAX_CURRENCY_AMOUNT + 1
	)

	assert(not candidate.is_valid())

	print("[PASS] Invalid sale price rejection")

	# Test 10: Invalid cooking duration.
	candidate = _make_candidate()

	candidate.base_cooking_duration = 0.0
	assert(not candidate.is_valid())

	candidate.base_cooking_duration = -1.0
	assert(not candidate.is_valid())

	candidate.base_cooking_duration = INF
	assert(not candidate.is_valid())

	candidate.base_cooking_duration = NAN
	assert(not candidate.is_valid())

	print("[PASS] Invalid cooking duration rejection")

	candidate = _make_candidate()
	candidate.ingredient_cost_ratio = -0.01
	assert(not candidate.is_valid())
	candidate.ingredient_cost_ratio = 0.96
	assert(not candidate.is_valid())
	candidate.ingredient_cost_ratio = NAN
	assert(not candidate.is_valid())
	candidate.ingredient_cost_ratio = 0.4
	assert(candidate.is_valid())
	assert(candidate.get_ingredient_cost() == roundi(candidate.sale_price * 0.4))
	print("[PASS] Ingredient cost ratio validation and calculation")

	# Test 11: Invalid production station.
	candidate = _make_candidate()

	candidate.production_station_id = ""
	assert(not candidate.is_valid())

	candidate.production_station_id = "Invalid Station"
	assert(not candidate.is_valid())

	print("[PASS] Invalid production station rejection")

	# Test 12: Invalid unlock cost.
	candidate = _make_candidate()

	candidate.unlock_cost = -1000

	assert(not candidate.is_valid())

	print("[PASS] Invalid unlock cost rejection")

	# Test 13: Invalid business level.
	candidate = _make_candidate()

	candidate.required_business_level = 0

	assert(not candidate.is_valid())

	print("[PASS] Invalid business level rejection")

	# Test 14: Starting product restrictions.
	candidate = _make_candidate()

	candidate.unlock_cost = 10000
	assert(not candidate.is_valid())

	candidate.unlock_cost = 0
	candidate.required_business_level = 2

	assert(not candidate.is_valid())

	print("[PASS] Starting product unlock protection")

	# Test 15: Future locked product compatibility.
	candidate = ProductData.new()

	candidate.product_id = "nasi_goreng"
	candidate.display_name = "Nasi Goreng"
	candidate.category = "food"
	candidate.dish_type = "main_course"
	candidate.region = "Nasional"
	candidate.sale_price = 18000
	candidate.base_cooking_duration = 7.0
	candidate.production_station_id = "stove"
	candidate.starts_unlocked = false
	candidate.unlock_cost = 50000
	candidate.required_business_level = 2

	assert(candidate.is_valid())
	assert(not candidate.starts_unlocked)

	print("[PASS] Future locked product compatibility")

	# Test 16: Optional visual resources.
	candidate.icon = null
	candidate.detail_icon = null

	assert(candidate.is_valid())

	print("[PASS] Optional product visual compatibility")

	# Test 17: Resource isolation.
	assert(product.product_id == "es_teh")
	assert(product.sale_price == 5000)
	assert(is_equal_approx(product.ingredient_cost_ratio, ProductData.DEFAULT_INGREDIENT_COST_RATIO))
	assert(product.get_ingredient_cost() == 2000)
	assert(product.starts_unlocked)
	assert(product.is_valid())

	print("[PASS] Original product resource isolation")

	print(
		"[SUCCESS] All ProductData tests passed!"
	)


# Create an independent resource for validation tests.
func _make_candidate() -> ProductData:
	return ES_TEH_DATA.duplicate(true) as ProductData

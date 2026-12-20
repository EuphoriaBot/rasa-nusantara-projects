
class_name ProductCatalog
extends Resource

# Regional grouping is intentionally separate from ProductData.region.
# ProductData.region keeps the original culinary identity (for example,
# "Betawi" or "Kalimantan Selatan"), while these groups support broad UI filters.
const REGION_GROUP_ORDER = [
	"sumatra",
	"jawa",
	"kalimantan",
	"sulawesi",
	"bali_nusa_tenggara",
	"maluku_papua",
	"national",
	"other"
]

const REGION_GROUP_LABELS = {
	"sumatra": "Sumatra",
	"jawa": "Jawa",
	"kalimantan": "Kalimantan",
	"sulawesi": "Sulawesi",
	"bali_nusa_tenggara": "Bali & Nusa Tenggara",
	"maluku_papua": "Maluku & Papua",
	"national": "Nasional",
	"other": "Wilayah Lainnya"
}

const REGION_TO_GROUP = {
	# Sumatra and surrounding provinces.
	"aceh": "sumatra",
	"sumatra": "sumatra",
	"sumatra barat": "sumatra",
	"sumatra selatan": "sumatra",
	"sumatra utara": "sumatra",
	"sumatera barat": "sumatra",
	"sumatera selatan": "sumatra",
	"sumatera utara": "sumatra",
	"riau": "sumatra",
	"kepulauan riau": "sumatra",
	"jambi": "sumatra",
	"bengkulu": "sumatra",
	"lampung": "sumatra",
	"bangka belitung": "sumatra",
	"kepulauan bangka belitung": "sumatra",
	# Java, Madura, and culinary subregions.
	"jawa": "jawa",
	"jawa/madura": "jawa",
	"jawa barat": "jawa",
	"jawa tengah": "jawa",
	"jawa timur": "jawa",
	"yogyakarta": "jawa",
	"banyumas": "jawa",
	"betawi": "jawa",
	"sunda": "jawa",
	"banten": "jawa",
	"jakarta": "jawa",
	"dki jakarta": "jawa",
	"madura": "jawa",
	"solo": "jawa",
	"surabaya": "jawa",
	"cirebon": "jawa",
	# Kalimantan.
	"kalimantan": "kalimantan",
	"kalimantan barat": "kalimantan",
	"kalimantan selatan": "kalimantan",
	"kalimantan tengah": "kalimantan",
	"kalimantan timur": "kalimantan",
	"kalimantan utara": "kalimantan",
	# Sulawesi and nearby island groups commonly used in catalog metadata.
	"sulawesi": "sulawesi",
	"sulawesi selatan": "sulawesi",
	"sulawesi utara": "sulawesi",
	"sulawesi tengah": "sulawesi",
	"sulawesi tenggara": "sulawesi",
	"sulawesi barat": "sulawesi",
	"gorontalo": "sulawesi",
	# Bali and Nusa Tenggara.
	"bali": "bali_nusa_tenggara",
	"lombok": "bali_nusa_tenggara",
	"nusa tenggara barat": "bali_nusa_tenggara",
	"nusa tenggara timur": "bali_nusa_tenggara",
	"ntb": "bali_nusa_tenggara",
	"ntt": "bali_nusa_tenggara",
	# Maluku and Papua.
	"maluku/papua": "maluku_papua",
	"maluku": "maluku_papua",
	"maluku utara": "maluku_papua",
	"papua": "maluku_papua",
	"papua barat": "maluku_papua",
	"papua tengah": "maluku_papua",
	"papua selatan": "maluku_papua",
	"papua pegunungan": "maluku_papua",
	"papua barat daya": "maluku_papua",
	# Nationally popular products that are not assigned to one region.
	"nasional": "national"
}

# Catalog configuration
@export var products: Array[ProductData] = []


# Public validation
func is_valid() -> bool:
	return validate().is_empty()


func validate() -> String:
	if products.is_empty():
		return "Product catalog cannot be empty."

	var registered_ids: Dictionary = {}
	var starting_count: int = 0

	for product in products:
		if product == null:
			return "Missing product resource."

		var product_error: String = product.validate()

		if not product_error.is_empty():
			return (
				"Invalid product: "
				+ product.product_id
				+ " - "
				+ product_error
			)

		if registered_ids.has(product.product_id):
			return (
				"Duplicate product ID: "
				+ product.product_id
			)

		registered_ids[product.product_id] = true

		if product.starts_unlocked:
			starting_count += 1

	if starting_count == 0:
		return "At least one starting product is required."

	return ""


# Catalog queries
func get_product_count() -> int:
	return products.size()


func has_product(product_id: String) -> bool:
	for product in products:
		if product == null:
			continue

		if product.product_id == product_id:
			return true

	return false


func get_product(product_id: String) -> ProductData:
	for product in products:
		if product == null:
			continue

		if product.product_id == product_id:
			return product.duplicate() as ProductData

	return null


# Return independent copies of matching product data.
func get_products(
	category: String = "",
	station_id: String = ""
) -> Array[ProductData]:

	var result: Array[ProductData] = []

	for product in products:
		if product == null:
			continue

		if (
			not category.is_empty()
			and product.category != category
		):
			continue

		if (
			not station_id.is_empty()
			and product.production_station_id != station_id
		):
			continue

		result.append(
			product.duplicate() as ProductData
		)

	return result


# Return products available at the beginning of a game.
func get_starting_products() -> Array[ProductData]:
	var result: Array[ProductData] = []

	for product in products:
		if product == null:
			continue

		if product.starts_unlocked:
			result.append(
				product.duplicate() as ProductData
			)

	return result


# Return stable product IDs.
func get_product_ids() -> Array[String]:
	var result: Array[String] = []

	for product in products:
		if product == null:
			continue

		result.append(product.product_id)

	return result


# Regional group mapping and query helpers.
static func is_valid_region_group(group_id: String) -> bool:
	return group_id == "all" or REGION_GROUP_LABELS.has(group_id)


static func get_region_group_options() -> Array[Dictionary]:
	var result: Array[Dictionary] = [
		{"id": "all", "label": "Semua Wilayah"}
	]

	for group_id in REGION_GROUP_ORDER:
		result.append({
			"id": group_id,
			"label": REGION_GROUP_LABELS[group_id]
		})

	return result


static func get_region_group_for_region(region: String) -> String:
	var normalized_region: String = region.strip_edges().to_lower()

	if normalized_region.is_empty():
		return "other"

	return str(REGION_TO_GROUP.get(normalized_region, "other"))


static func get_region_group_for_product(product: ProductData) -> String:
	if product == null:
		return "other"

	return get_region_group_for_region(product.region)


func get_products_by_region_group(group_id: String) -> Array[ProductData]:
	if not ProductCatalog.is_valid_region_group(group_id):
		return []

	var result: Array[ProductData] = []

	for product in products:
		if product == null:
			continue

		if (
			group_id != "all"
			and ProductCatalog.get_region_group_for_product(product) != group_id
		):
			continue

		result.append(product.duplicate() as ProductData)

	return result


# Search products by display name, internal ID, region, or broad region group.
func search_products(
	query: String,
	region_group: String = "all"
) -> Array[ProductData]:
	if not ProductCatalog.is_valid_region_group(region_group):
		return []

	var keyword: String = query.strip_edges().to_lower()
	var result: Array[ProductData] = []

	for product in products:
		if product == null:
			continue

		var product_region_group: String = (
			ProductCatalog.get_region_group_for_product(product)
		)

		if (
			region_group != "all"
			and product_region_group != region_group
		):
			continue

		var product_name: String = product.display_name.to_lower()
		var product_id: String = product.product_id.to_lower()
		var product_region: String = product.region.to_lower()
		var group_label: String = str(
			REGION_GROUP_LABELS.get(
				product_region_group,
				REGION_GROUP_LABELS["other"]
			)
		).to_lower()

		if (
			keyword.is_empty()
			or keyword in product_name
			or keyword in product_id
			or keyword in product_region
			or keyword in group_label
		):
			result.append(product.duplicate() as ProductData)

	return result


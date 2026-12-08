
class_name ProductCatalog
extends Resource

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


# Search products by display name or internal ID.
func search_products(query: String) -> Array[ProductData]:
	var keyword: String = (
		query.strip_edges().to_lower()
	)

	if keyword.is_empty():
		return get_products()

	var result: Array[ProductData] = []

	for product in products:
		if product == null:
			continue

		var product_name: String = (
			product.display_name.to_lower()
		)

		if (
			keyword in product_name
			or keyword in product.product_id
		):
			result.append(
				product.duplicate() as ProductData
			)

	return result

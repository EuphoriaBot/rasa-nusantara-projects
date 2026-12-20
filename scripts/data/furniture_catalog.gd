class_name FurnitureCatalog
extends Resource

@export var furniture_items: Array[FurnitureData] = []


func is_valid() -> bool:
	return validate().is_empty()


func validate() -> String:
	if furniture_items.is_empty():
		return "Furniture catalog cannot be empty."

	var registered_ids: Dictionary = {}

	for index in range(furniture_items.size()):
		var item: FurnitureData = furniture_items[index]
		if item == null:
			return "Furniture catalog contains a missing item at index %d." % index

		var item_error: String = item.validate()
		if not item_error.is_empty():
			return "Invalid furniture at index %d (%s): %s" % [
				index,
				item.furniture_id,
				item_error
			]

		if registered_ids.has(item.furniture_id):
			return "Duplicate furniture ID: %s" % item.furniture_id

		registered_ids[item.furniture_id] = true

	return ""


func get_furniture_count() -> int:
	return furniture_items.size()


func has_furniture(furniture_id: String) -> bool:
	if furniture_id.strip_edges() != furniture_id or furniture_id.is_empty():
		return false

	for item in furniture_items:
		if item != null and item.furniture_id == furniture_id:
			return true

	return false


func get_furniture(furniture_id: String) -> FurnitureData:
	if furniture_id.strip_edges() != furniture_id or furniture_id.is_empty():
		return null

	for item in furniture_items:
		if item == null or item.furniture_id != furniture_id:
			continue
		return item.duplicate(true) as FurnitureData

	return null


func get_furniture_ids() -> Array[String]:
	var result: Array[String] = []
	for item in _get_sorted_source_items():
		result.append(item.furniture_id)
	return result


func get_categories() -> Array[String]:
	var registered: Dictionary = {}
	var result: Array[String] = []

	for item in furniture_items:
		if item == null or registered.has(item.category):
			continue
		registered[item.category] = true
		result.append(item.category)

	result.sort()
	return result


func get_all_furniture(category: String = "") -> Array[FurnitureData]:
	if not _is_valid_category_filter(category):
		return []

	return _collect_items(category, 0, false)


func get_available_furniture(
	business_level: int,
	category: String = ""
) -> Array[FurnitureData]:
	if business_level < 1 or not _is_valid_category_filter(category):
		return []

	return _collect_items(category, business_level, true)


func get_furniture_by_style_tag(
	style_tag: String,
	business_level: int = 0
) -> Array[FurnitureData]:
	if (
		style_tag.is_empty()
		or style_tag.strip_edges() != style_tag
		or not style_tag.is_valid_identifier()
		or style_tag != style_tag.to_lower()
		or business_level < 0
	):
		return []

	var result: Array[FurnitureData] = []
	for item in _get_sorted_source_items():
		if not item.style_tags.has(style_tag):
			continue
		if business_level > 0 and not item.is_available_at_business_level(business_level):
			continue
		result.append(item.duplicate(true) as FurnitureData)

	return result


func search_furniture(
	query: String,
	business_level: int = 0,
	available_only: bool = false
) -> Array[FurnitureData]:
	if business_level < 0:
		return []

	var keyword: String = query.strip_edges().to_lower()
	var result: Array[FurnitureData] = []

	for item in _get_sorted_source_items():
		if available_only:
			if business_level < 1:
				return []
			if not item.is_available_at_business_level(business_level):
				continue
		elif business_level > 0 and not item.is_available_at_business_level(business_level):
			continue

		if keyword.is_empty():
			result.append(item.duplicate(true) as FurnitureData)
			continue

		var name_match: bool = keyword in item.display_name.to_lower()
		var id_match: bool = keyword in item.furniture_id
		var description_match: bool = keyword in item.description.to_lower()
		if name_match or id_match or description_match:
			result.append(item.duplicate(true) as FurnitureData)

	return result


func _collect_items(
	category: String,
	business_level: int,
	available_only: bool
) -> Array[FurnitureData]:
	var result: Array[FurnitureData] = []

	for item in _get_sorted_source_items():
		if not category.is_empty() and item.category != category:
			continue
		if available_only and not item.is_available_at_business_level(business_level):
			continue
		result.append(item.duplicate(true) as FurnitureData)

	return result


func _get_sorted_source_items() -> Array[FurnitureData]:
	var result: Array[FurnitureData] = []
	for item in furniture_items:
		if item == null:
			continue
		result.append(item)

	result.sort_custom(_sort_furniture_items)
	return result


func _sort_furniture_items(a: FurnitureData, b: FurnitureData) -> bool:
	if a.display_order == b.display_order:
		return a.furniture_id < b.furniture_id
	return a.display_order < b.display_order


func _is_valid_category_filter(category: String) -> bool:
	return category.is_empty() or category in FurnitureData.VALID_CATEGORIES

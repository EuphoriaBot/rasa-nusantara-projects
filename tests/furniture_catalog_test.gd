extends Node

const CATALOG_PATH: String = "res://data/furniture/furniture_catalog.tres"

var _catalog: FurnitureCatalog
var _passed: int = 0


func _ready() -> void:
	_catalog = ResourceLoader.load(CATALOG_PATH) as FurnitureCatalog
	assert(_catalog != null)

	_test_catalog_initialization()
	_test_display_order_and_ids()
	_test_categories()
	_test_identity_lookup()
	_test_unknown_lookup()
	_test_category_filtering()
	_test_business_level_availability()
	_test_style_tag_filtering()
	_test_search_by_name_id_and_description()
	_test_search_level_filtering()
	_test_resource_copy_isolation()
	_test_invalid_category_filter()
	_test_invalid_business_levels()
	_test_invalid_style_tags()
	_test_empty_catalog_rejection()
	_test_missing_resource_rejection()
	_test_invalid_item_rejection()
	_test_duplicate_id_rejection()
	_test_duplicate_copy_does_not_mutate_catalog()
	_test_empty_search_returns_ordered_catalog()

	print("[SUCCESS] All FurnitureCatalog tests passed! (%d checks)" % _passed)


func _test_catalog_initialization() -> void:
	assert(_catalog.is_valid())
	assert(_catalog.get_furniture_count() == 5)
	_pass("Furniture catalog loads five valid sample resources")


func _test_display_order_and_ids() -> void:
	var expected: Array[String] = [
		"wooden_dining_table",
		"small_dining_table",
		"wooden_chair",
		"potted_plant",
		"floor_lamp"
	]
	assert(_catalog.get_furniture_ids() == expected)
	_pass("Furniture IDs follow stable catalog display order")


func _test_categories() -> void:
	var expected: Array[String] = [
		"chair",
		"decoration",
		"dining_table",
		"lighting"
	]
	assert(_catalog.get_categories() == expected)
	_pass("Catalog exposes unique sorted furniture categories")


func _test_identity_lookup() -> void:
	assert(_catalog.has_furniture("wooden_dining_table"))
	var item: FurnitureData = _catalog.get_furniture("wooden_dining_table")
	assert(item != null)
	assert(_property_equals(item, "display_name", "Meja Kayu Empat Orang"))
	_pass("Furniture lookup resolves the correct item by ID")


func _test_unknown_lookup() -> void:
	assert(not _catalog.has_furniture("unknown_item"))
	assert(_catalog.get_furniture("unknown_item") == null)
	assert(_catalog.get_furniture("") == null)
	assert(_catalog.get_furniture(" wooden_chair ") == null)
	_pass("Unknown, empty, and padded furniture IDs are safely rejected")


func _test_category_filtering() -> void:
	var tables: Array[FurnitureData] = _catalog.get_all_furniture("dining_table")
	assert(tables.size() == 2)
	assert(_property_equals(tables[0], "furniture_id", "wooden_dining_table"))
	assert(_property_equals(tables[1], "furniture_id", "small_dining_table"))
	assert(_catalog.get_all_furniture("chair").size() == 1)
	assert(_catalog.get_all_furniture().size() == 5)
	_pass("Category filtering returns matching furniture in display order")


func _test_business_level_availability() -> void:
	assert(_catalog.get_available_furniture(1).is_empty())
	assert(_catalog.get_available_furniture(2).size() == 5)
	assert(_catalog.get_available_furniture(3, "dining_table").size() == 2)
	assert(_catalog.get_available_furniture(0).is_empty())
	assert(_catalog.get_available_furniture(-1).is_empty())
	_pass("Availability filtering respects business level requirements")


func _test_style_tag_filtering() -> void:
	var nusantara_items: Array[FurnitureData] = (
		_catalog.get_furniture_by_style_tag("nusantara", 2)
	)
	assert(nusantara_items.size() == 3)
	assert(_catalog.get_furniture_by_style_tag("greenery", 2).size() == 1)
	assert(_catalog.get_furniture_by_style_tag("unknown_style", 2).is_empty())
	_pass("Style-tag filtering returns matching available furniture")


func _test_search_by_name_id_and_description() -> void:
	assert(_catalog.search_furniture("meja kayu").size() == 1)
	assert(_catalog.search_furniture("wooden_chair").size() == 1)
	assert(_catalog.search_furniture("pencahayaan").size() == 1)
	_pass("Furniture search matches display names, IDs, and descriptions")


func _test_search_level_filtering() -> void:
	assert(_catalog.search_furniture("", 1, true).is_empty())
	assert(_catalog.search_furniture("meja", 2, true).size() == 2)
	assert(_catalog.search_furniture("lampu", 2, true).size() == 1)
	assert(_catalog.search_furniture("meja", 1, false).is_empty())
	_pass("Furniture search respects available-only and business-level filters")


func _test_resource_copy_isolation() -> void:
	var copy: FurnitureData = _catalog.get_furniture("wooden_dining_table")
	assert(copy != null)
	copy.display_name = "Temporary Table"
	copy.footprint_cells = Vector2i.ONE
	copy.style_tags.append("temporary")

	var original: FurnitureData = _catalog.get_furniture("wooden_dining_table")
	assert(_property_equals(original, "display_name", "Meja Kayu Empat Orang"))
	assert(_property_equals(original, "footprint_cells", Vector2i(2, 2)))
	assert(not original.style_tags.has("temporary"))
	_pass("Catalog lookups return deep-isolated FurnitureData copies")


func _test_invalid_category_filter() -> void:
	assert(_catalog.get_all_furniture("vehicle").is_empty())
	assert(_catalog.get_available_furniture(2, "vehicle").is_empty())
	_pass("Unknown category filters return no furniture")


func _test_invalid_business_levels() -> void:
	assert(_catalog.get_available_furniture(0).is_empty())
	assert(_catalog.get_available_furniture(-5).is_empty())
	assert(_catalog.get_furniture_by_style_tag("wood", -1).is_empty())
	assert(_catalog.search_furniture("table", -1).is_empty())
	_pass("Invalid business levels are rejected by availability queries")


func _test_invalid_style_tags() -> void:
	assert(_catalog.get_furniture_by_style_tag("").is_empty())
	assert(_catalog.get_furniture_by_style_tag(" Nusantara ").is_empty())
	assert(_catalog.get_furniture_by_style_tag("NUSANTARA").is_empty())
	_pass("Empty, padded, and uppercase style tags are rejected")


func _test_empty_catalog_rejection() -> void:
	var candidate := FurnitureCatalog.new()
	assert(not candidate.is_valid())
	assert(not candidate.validate().is_empty())
	_pass("Empty furniture catalogs are rejected")


func _test_missing_resource_rejection() -> void:
	var candidate := FurnitureCatalog.new()
	candidate.furniture_items = [null]
	assert(not candidate.is_valid())
	_pass("Missing furniture resources are rejected")


func _test_invalid_item_rejection() -> void:
	var candidate := FurnitureCatalog.new()
	var invalid_item: FurnitureData = _catalog.get_furniture("wooden_chair")
	invalid_item.purchase_cost = -1
	candidate.furniture_items = [invalid_item]
	assert(not candidate.is_valid())
	_pass("Catalog rejects an item with invalid FurnitureData configuration")


func _test_duplicate_id_rejection() -> void:
	var candidate := FurnitureCatalog.new()
	var first_copy: FurnitureData = _catalog.get_furniture("wooden_chair")
	var second_copy: FurnitureData = first_copy.duplicate(true) as FurnitureData
	candidate.furniture_items = [first_copy, second_copy]
	assert(not candidate.is_valid())
	_pass("Duplicate furniture IDs are rejected")


func _test_duplicate_copy_does_not_mutate_catalog() -> void:
	var candidate := FurnitureCatalog.new()
	var first_copy: FurnitureData = _catalog.get_furniture("wooden_chair")
	var second_copy: FurnitureData = _catalog.get_furniture("wooden_dining_table")
	candidate.furniture_items = [first_copy, second_copy]
	assert(candidate.is_valid())
	assert(_catalog.get_furniture_count() == 5)
	assert(_catalog.is_valid())
	_pass("Temporary catalog validation does not mutate the source catalog")


func _test_empty_search_returns_ordered_catalog() -> void:
	var results: Array[FurnitureData] = _catalog.search_furniture(" ")
	assert(results.size() == 5)
	assert(_property_equals(results[0], "furniture_id", "wooden_dining_table"))
	assert(_property_equals(results[4], "furniture_id", "floor_lamp"))
	_pass("Empty search returns the complete catalog in display order")


func _property_equals(
	resource: Resource,
	property_name: String,
	expected: Variant
) -> bool:
	if resource == null:
		return false
	var actual: Variant = resource.get(property_name)
	if typeof(actual) != typeof(expected):
		return false
	return actual == expected


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

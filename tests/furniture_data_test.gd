extends Node

const WOODEN_TABLE: FurnitureData = preload(
	"res://data/furniture/wooden_dining_table.tres"
)
const SMALL_TABLE: FurnitureData = preload(
	"res://data/furniture/small_dining_table.tres"
)
const WOODEN_CHAIR: FurnitureData = preload(
	"res://data/furniture/wooden_chair.tres"
)
const POTTED_PLANT: FurnitureData = preload(
	"res://data/furniture/potted_plant.tres"
)
const FLOOR_LAMP: FurnitureData = preload(
	"res://data/furniture/floor_lamp.tres"
)

var _passed: int = 0


func _ready() -> void:
	_test_sample_resources()
	_test_identity_and_categories()
	_test_placement_dimensions()
	_test_rotation_footprints()
	_test_business_level_availability()
	_test_economy_validation()
	_test_seating_capacity_rules()
	_test_ownership_and_display_limits()
	_test_style_tags()
	_test_optional_presentation()
	_test_resource_isolation()
	_test_invalid_identity()
	_test_invalid_category_and_description()
	_test_invalid_footprint()
	_test_invalid_business_level()
	_test_invalid_rotation()
	_test_invalid_style_tags()

	print("[SUCCESS] All FurnitureData tests passed! (%d checks)" % _passed)


func _test_sample_resources() -> void:
	var items: Array[FurnitureData] = [
		WOODEN_TABLE,
		SMALL_TABLE,
		WOODEN_CHAIR,
		POTTED_PLANT,
		FLOOR_LAMP
	]
	var registered_ids: Dictionary = {}

	for item in items:
		assert(item != null)
		assert(item.is_valid())
		assert(not registered_ids.has(item.furniture_id))
		registered_ids[item.furniture_id] = true

	assert(items.size() == 5)
	_pass("All sample furniture resources are valid and have unique IDs")


func _test_identity_and_categories() -> void:
	assert(_property_equals(WOODEN_TABLE, "furniture_id", "wooden_dining_table"))
	assert(_category_equals(WOODEN_TABLE, "dining_table"))
	assert(_category_equals(SMALL_TABLE, "dining_table"))
	assert(_category_equals(WOODEN_CHAIR, "chair"))
	assert(_category_equals(POTTED_PLANT, "decoration"))
	assert(_category_equals(FLOOR_LAMP, "lighting"))
	_pass("Furniture identity and category configuration")


func _test_placement_dimensions() -> void:
	assert(_footprint_equals(WOODEN_TABLE, Vector2i(2, 2)))
	assert(_footprint_equals(SMALL_TABLE, Vector2i(2, 1)))
	assert(_footprint_equals(WOODEN_CHAIR, Vector2i.ONE))
	assert(_footprint_equals(POTTED_PLANT, Vector2i.ONE))
	_pass("Furniture footprint dimensions are defined in grid cells")


func _test_rotation_footprints() -> void:
	assert(SMALL_TABLE.get_footprint_for_rotation(0) == Vector2i(2, 1))
	assert(SMALL_TABLE.get_footprint_for_rotation(90) == Vector2i(1, 2))
	assert(SMALL_TABLE.get_footprint_for_rotation(270) == Vector2i(1, 2))
	assert(SMALL_TABLE.get_footprint_for_rotation(180) == Vector2i(2, 1))
	assert(POTTED_PLANT.get_footprint_for_rotation(90) == Vector2i.ZERO)
	assert(SMALL_TABLE.get_footprint_for_rotation(45) == Vector2i.ZERO)
	_pass("Rotation returns correct footprints and rejects unsupported angles")


func _test_business_level_availability() -> void:
	assert(_property_equals(WOODEN_TABLE, "required_business_level", 5))
	assert(not WOODEN_TABLE.is_available_at_business_level(1))
	assert(not WOODEN_TABLE.is_available_at_business_level(2))
	assert(WOODEN_TABLE.is_available_at_business_level(5))
	assert(not WOODEN_TABLE.is_available_at_business_level(0))
	_pass("Furniture progression starts at Level 5 and respects required business level")


func _test_economy_validation() -> void:
	assert(_property_equals(WOODEN_TABLE, "purchase_cost", 45000))
	assert(_property_equals(WOODEN_TABLE, "resale_value", 22500))
	assert(_property_number_less_equal(WOODEN_TABLE, "resale_value", "purchase_cost"))
	_pass("Purchase and resale values are valid")


func _test_seating_capacity_rules() -> void:
	assert(_property_equals(WOODEN_TABLE, "seating_capacity", 4))
	assert(_property_equals(SMALL_TABLE, "seating_capacity", 2))
	assert(_property_equals(WOODEN_CHAIR, "seating_capacity", 1))
	assert(_property_equals(POTTED_PLANT, "seating_capacity", 0))
	assert(_property_equals(FLOOR_LAMP, "seating_capacity", 0))
	_pass("Seating capacity follows furniture category rules")


func _test_ownership_and_display_limits() -> void:
	assert(_property_equals(WOODEN_TABLE, "max_owned_count", 8))
	assert(_property_equals(WOODEN_TABLE, "display_order", 10))
	assert(_property_number_greater_than(FLOOR_LAMP, "max_owned_count", 0.0))
	assert(FurnitureData.new().has_unlimited_owned_count())
	_pass("Ownership limits and catalog display order are supported")


func _test_style_tags() -> void:
	assert(WOODEN_TABLE.style_tags.has("nusantara"))
	assert(POTTED_PLANT.style_tags.has("greenery"))
	assert(FLOOR_LAMP.style_tags.has("lighting"))
	_pass("Furniture style tags support themed catalog filtering")


func _test_optional_presentation() -> void:
	var candidate: FurnitureData = _make_candidate()
	candidate.icon = null
	candidate.visual_scene = null
	assert(candidate.is_valid())
	_pass("Icon and visual scene remain optional before visual implementation")


func _test_resource_isolation() -> void:
	var copy: FurnitureData = WOODEN_TABLE.duplicate(true) as FurnitureData
	copy.display_name = "Temporary Table"
	copy.footprint_cells = Vector2i(1, 1)
	copy.style_tags.append("temporary")

	assert(_property_equals(WOODEN_TABLE, "display_name", "Meja Kayu Empat Orang"))
	assert(_footprint_equals(WOODEN_TABLE, Vector2i(2, 2)))
	assert(not WOODEN_TABLE.style_tags.has("temporary"))
	assert(WOODEN_TABLE.is_valid())
	_pass("Furniture Resource copies are isolated from source data")


func _test_invalid_identity() -> void:
	var candidate: FurnitureData = _make_candidate()
	candidate.furniture_id = ""
	assert(not candidate.is_valid())

	candidate.furniture_id = "Wooden Table"
	assert(not candidate.is_valid())

	candidate.furniture_id = "WOODEN_TABLE"
	assert(not candidate.is_valid())

	candidate.furniture_id = " wooden_table "
	assert(not candidate.is_valid())
	_pass("Empty, malformed, uppercase, and padded furniture IDs are rejected")


func _test_invalid_category_and_description() -> void:
	var candidate: FurnitureData = _make_candidate()
	candidate.category = "vehicle"
	assert(not candidate.is_valid())

	candidate = _make_candidate()
	candidate.description = "   "
	assert(not candidate.is_valid())
	_pass("Unknown categories and empty descriptions are rejected")


func _test_invalid_footprint() -> void:
	var candidate: FurnitureData = _make_candidate()
	candidate.footprint_cells = Vector2i.ZERO
	assert(not candidate.is_valid())

	candidate.footprint_cells = Vector2i(-1, 2)
	assert(not candidate.is_valid())

	candidate.footprint_cells = Vector2i(17, 16)
	assert(not candidate.is_valid())
	_pass("Zero, negative, and oversized furniture footprints are rejected")


func _test_invalid_business_level() -> void:
	var candidate: FurnitureData = _make_candidate()
	candidate.required_business_level = 4
	assert(not candidate.is_valid())

	candidate.required_business_level = 1
	assert(not candidate.is_valid())

	candidate.required_business_level = 0
	assert(not candidate.is_valid())
	_pass("Furniture cannot be configured before business Level 5")


func _test_invalid_rotation() -> void:
	var candidate: FurnitureData = _make_candidate()
	candidate.can_rotate = false
	assert(candidate.get_footprint_for_rotation(90) == Vector2i.ZERO)
	assert(candidate.get_footprint_for_rotation(0) == candidate.footprint_cells)
	_pass("Non-rotatable furniture rejects quarter-turn rotation")


func _test_invalid_style_tags() -> void:
	var candidate: FurnitureData = _make_candidate()
	candidate.style_tags = ["nusantara", "Nusantara"]
	assert(not candidate.is_valid())

	candidate.style_tags = ["nusantara", "nusantara"]
	assert(not candidate.is_valid())
	_pass("Malformed and duplicate style tags are rejected")


func _make_candidate() -> FurnitureData:
	return WOODEN_TABLE.duplicate(true) as FurnitureData


func _property_equals(
	resource: Resource,
	property_name: String,
	expected: Variant
) -> bool:
	# Resource .tres properties referenced through preload() can be constant-folded
	# by the GDScript analyzer. Dynamic get() keeps these runtime data checks real.
	if resource == null:
		return false

	var actual: Variant = resource.get(property_name)
	if typeof(actual) != typeof(expected):
		return false
	return actual == expected


func _property_number_less_equal(
	resource: Resource,
	left_property: String,
	right_property: String
) -> bool:
	if resource == null:
		return false

	var left_value: Variant = resource.get(left_property)
	var right_value: Variant = resource.get(right_property)
	if not _is_number(left_value) or not _is_number(right_value):
		return false
	return float(left_value) <= float(right_value)


func _property_number_greater_than(
	resource: Resource,
	property_name: String,
	minimum: float
) -> bool:
	if resource == null:
		return false

	var actual: Variant = resource.get(property_name)
	if not _is_number(actual):
		return false
	return float(actual) > minimum


func _is_number(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT]


func _category_equals(item: FurnitureData, expected: String) -> bool:
	return _property_equals(item, "category", expected)


func _footprint_equals(item: FurnitureData, expected: Vector2i) -> bool:
	return _property_equals(item, "footprint_cells", expected)


func _pass(message: String) -> void:
	_passed += 1
	print("[PASS] ", message)

class_name FurnitureData
extends Resource

const MAX_CURRENCY_AMOUNT: int = 9007199254740991
const MAX_FOOTPRINT_CELLS: int = 256
const MAX_OWNED_COUNT: int = 1000
const VALID_CATEGORIES: Array[String] = [
	"dining_table",
	"chair",
	"decoration",
	"lighting"
]
const VALID_ROTATIONS: Array[int] = [0, 90, 180, 270]

@export_group("Identity")
@export var furniture_id: String = ""
@export var display_name: String = ""
@export_enum("dining_table", "chair", "decoration", "lighting")
var category: String = "decoration"
@export_multiline var description: String = ""

@export_group("Economy")
@export var purchase_cost: int = 0
@export var resale_value: int = 0

@export_group("Placement")
@export var footprint_cells: Vector2i = Vector2i.ONE
@export var can_rotate: bool = true
@export var required_business_level: int = 2
# Zero means unlimited. A positive value limits the number owned/placed.
@export_range(0, MAX_OWNED_COUNT, 1) var max_owned_count: int = 0
@export var display_order: int = 0
@export var seating_capacity: int = 0

@export_group("Presentation")
@export var style_tags: Array[String] = []
@export var icon: Texture2D
@export var visual_scene: PackedScene


func is_valid() -> bool:
	return validate().is_empty()


func validate() -> String:
	if not _is_valid_id(furniture_id):
		return "Invalid furniture ID."

	if display_name.strip_edges().is_empty():
		return "Furniture display name cannot be empty."

	if category not in VALID_CATEGORIES:
		return "Invalid furniture category."

	if description.strip_edges().is_empty():
		return "Furniture description cannot be empty."

	if purchase_cost < 0 or purchase_cost > MAX_CURRENCY_AMOUNT:
		return "Invalid furniture purchase cost."

	if resale_value < 0 or resale_value > purchase_cost:
		return "Furniture resale value must be between zero and its purchase cost."

	if (
		footprint_cells.x <= 0
		or footprint_cells.y <= 0
		or footprint_cells.x * footprint_cells.y > MAX_FOOTPRINT_CELLS
	):
		return "Invalid furniture footprint."

	if required_business_level < 2:
		return "Furniture must require business level 2 or higher."

	if max_owned_count < 0 or max_owned_count > MAX_OWNED_COUNT:
		return "Invalid maximum owned count."

	if display_order < 0:
		return "Furniture display order cannot be negative."

	if category in ["dining_table", "chair"]:
		if seating_capacity <= 0:
			return "Dining tables and chairs must provide seating capacity."
	else:
		if seating_capacity != 0:
			return "Decorations and lighting cannot provide seating capacity."

	var registered_tags: Dictionary = {}
	for tag in style_tags:
		if not _is_valid_id(tag):
			return "Invalid furniture style tag."
		if registered_tags.has(tag):
			return "Duplicate furniture style tag."
		registered_tags[tag] = true

	return ""


func get_footprint_for_rotation(rotation_degrees: int) -> Vector2i:
	var normalized_rotation: int = posmod(rotation_degrees, 360)
	if normalized_rotation not in VALID_ROTATIONS:
		return Vector2i.ZERO

	if not can_rotate and normalized_rotation != 0:
		return Vector2i.ZERO

	if normalized_rotation in [90, 270]:
		return Vector2i(footprint_cells.y, footprint_cells.x)

	return footprint_cells


func is_available_at_business_level(business_level: int) -> bool:
	return (
		is_valid()
		and business_level >= required_business_level
	)


func has_unlimited_owned_count() -> bool:
	return max_owned_count == 0


func _is_valid_id(value: String) -> bool:
	return (
		not value.is_empty()
		and value == value.strip_edges()
		and value.is_valid_identifier()
		and value == value.to_lower()
	)

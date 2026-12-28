class_name RestaurantExpansionBuildingData
extends Resource

const MAX_CURRENCY_AMOUNT: int = 9007199254740991
const MAX_FOOTPRINT_CELLS: int = 196
const VALID_ROTATIONS: Array[int] = [0, 90, 180, 270]
const VALID_LAND_TYPES: Array[String] = [
	"dining_area",
	"kitchen",
	"regional_pavilion",
	"garden",
	"warehouse",
	"parking",
	"service_area",
	"decorative_area"
]

@export_group("Identity")
@export var building_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""

@export_group("Compatibility")
@export_enum(
	"dining_area",
	"kitchen",
	"regional_pavilion",
	"garden",
	"warehouse",
	"parking",
	"service_area",
	"decorative_area"
)
var required_land_type: String = "dining_area"
@export_range(1, 50, 1) var required_business_level: int = 5

@export_group("Economy")
@export var purchase_cost: int = 0

@export_group("Placement")
@export var footprint_cells: Vector2i = Vector2i(8, 8)
@export var can_rotate: bool = true
@export var display_order: int = 0

@export_group("Presentation")
@export var visual_color: Color = Color(0.48, 0.35, 0.24, 1.0)


func is_valid() -> bool:
	return validate().is_empty()


func validate() -> String:
	if not _is_valid_id(building_id):
		return "Invalid expansion building ID."
	if display_name.strip_edges().is_empty():
		return "Expansion building display name cannot be empty."
	if description.strip_edges().is_empty():
		return "Expansion building description cannot be empty."
	if required_land_type not in VALID_LAND_TYPES:
		return "Expansion building requires an unsupported land type."
	if required_business_level < 1 or required_business_level > 50:
		return "Expansion building business-level requirement is invalid."
	if purchase_cost <= 0 or purchase_cost > MAX_CURRENCY_AMOUNT:
		return "Expansion building purchase cost is invalid."
	if (
		footprint_cells.x <= 0
		or footprint_cells.y <= 0
		or footprint_cells.x * footprint_cells.y > MAX_FOOTPRINT_CELLS
		or footprint_cells.x > 16
		or footprint_cells.y > 16
	):
		return "Expansion building footprint must fit inside one 16x16-cell chunk."
	if display_order < 0:
		return "Expansion building display order cannot be negative."
	if (
		not is_finite(visual_color.r)
		or not is_finite(visual_color.g)
		or not is_finite(visual_color.b)
		or not is_finite(visual_color.a)
	):
		return "Expansion building visual color must be finite."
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
	return is_valid() and business_level >= required_business_level


func _is_valid_id(value: String) -> bool:
	return (
		not value.is_empty()
		and value == value.strip_edges()
		and value.is_valid_identifier()
		and value == value.to_lower()
	)

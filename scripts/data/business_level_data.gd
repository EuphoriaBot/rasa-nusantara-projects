class_name BusinessLevelData
extends Resource

const MAX_CURRENCY_AMOUNT: int = 9007199254740991
const MAX_CAPACITY: int = 1000
const MAX_BUSINESS_LEVEL: int = 50

@export_group("Identity")
@export var level: int = 1
@export_enum(
	"cart",
	"motor_cart",
	"street_food_stall",
	"food_kiosk",
	"street_warung",
	"food_truck_hub",
	"permanent_eatery",
	"restaurant",
	"family_restaurant",
	"premium_restaurant"
)
var business_type: String = "cart"
@export var visual_stage_id: String = "cart"
@export var display_name: String = ""
@export_multiline var description: String = ""

@export_group("Progression Requirements")
@export var upgrade_cost: int = 0
@export var required_total_earnings: int = 0

@export_group("Business Capacity")
@export var max_customer_capacity: int = 5
@export var max_employee_capacity: int = 1
@export var max_active_menu_slots: int = 3

@export_group("Unlocked Features")
@export var unlocked_feature_ids: Array[String] = []


func is_valid() -> bool:
	return validate().is_empty()


func validate() -> String:
	if level < 1 or level > MAX_BUSINESS_LEVEL:
		return "Business level must be between 1 and 50."

	if business_type not in [
		"cart",
		"motor_cart",
		"street_food_stall",
		"food_kiosk",
		"street_warung",
		"food_truck_hub",
		"permanent_eatery",
		"restaurant",
		"family_restaurant",
		"premium_restaurant"
	]:
		return "Invalid business type."

	if not _is_valid_id(visual_stage_id):
		return "Invalid business visual stage ID."

	if display_name.strip_edges().is_empty():
		return "Business display name cannot be empty."

	if (
		upgrade_cost < 0
		or upgrade_cost > MAX_CURRENCY_AMOUNT
	):
		return "Invalid business upgrade cost."

	if (
		required_total_earnings < 0
		or required_total_earnings > MAX_CURRENCY_AMOUNT
	):
		return "Invalid required total earnings."

	if (
		max_customer_capacity < 1
		or max_customer_capacity > MAX_CAPACITY
	):
		return "Invalid customer capacity."

	if (
		max_employee_capacity < 1
		or max_employee_capacity > MAX_CAPACITY
	):
		return "Invalid employee capacity."

	if (
		max_active_menu_slots < 1
		or max_active_menu_slots > MAX_CAPACITY
	):
		return "Invalid active menu capacity."

	if level == 1:
		if business_type != "cart":
			return "The starting business type must be cart."
		if visual_stage_id != "cart":
			return "The starting visual stage must be cart."
		if upgrade_cost != 0 or required_total_earnings != 0:
			return "The starting business level must be free."
	else:
		if upgrade_cost <= 0:
			return "Upgraded business levels must have a positive cost."
		if required_total_earnings <= 0:
			return "Upgraded business levels must require total earnings."

	# Level 1-10 transform the business identity. Level 11-50 expand the
	# existing Nusantara restaurant, so they must reuse its identity and stage.
	if level > 10:
		if business_type != "premium_restaurant":
			return "Business levels above 10 must retain the premium restaurant identity."
		if visual_stage_id != "premium_restaurant":
			return "Business levels above 10 must reuse the premium restaurant visual stage."

	var registered_features: Dictionary = {}
	for feature_id in unlocked_feature_ids:
		if not _is_valid_id(feature_id):
			return "Invalid unlocked feature ID."
		if registered_features.has(feature_id):
			return "Duplicate unlocked feature ID."
		registered_features[feature_id] = true

	return ""


func _is_valid_id(value: String) -> bool:
	return (
		not value.is_empty()
		and value.is_valid_identifier()
		and value == value.to_lower()
	)

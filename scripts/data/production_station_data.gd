class_name ProductionStationData
extends Resource

# Keep currency values within the safe integer range.
const MAX_CURRENCY_AMOUNT: int = 9007199254740991

# Station identity and presentation.
@export_group("Identity")
@export var station_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""

# Station progression.
@export_group("Progression")
@export var starts_unlocked: bool = false
@export var unlock_cost: int = 0
@export var required_business_level: int = 1

# Optional presentation resource.
@export_group("Visual")
@export var icon: Texture2D


# Public validation.
func is_valid() -> bool:
	return validate().is_empty()


func validate() -> String:
	# Validate stable station identity.
	if not _is_valid_id(station_id):
		return "Invalid production station ID."

	if display_name.strip_edges().is_empty():
		return "Production station name cannot be empty."

	# Validate progression requirements.
	if (
		unlock_cost < 0
		or unlock_cost > MAX_CURRENCY_AMOUNT
	):
		return "Invalid production station unlock cost."

	if required_business_level < 1:
		return "Invalid required business level."

	# Starting stations must be available immediately.
	if starts_unlocked:
		if unlock_cost != 0:
			return "Starting production stations must be free."

		if required_business_level != 1:
			return "Starting production stations must require level 1."

	return ""


# Validate stable internal identifiers.
func _is_valid_id(value: String) -> bool:
	return (
		not value.is_empty()
		and value.is_valid_identifier()
		and value == value.to_lower()
	)

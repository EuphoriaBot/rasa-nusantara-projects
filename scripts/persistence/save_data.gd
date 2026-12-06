
class_name SaveData
extends RefCounted

# Save configuration
const SCHEMA_VERSION: int = 1

# Maximum safe integer for JSON serialization
const MAX_SAFE_INTEGER: int = 9007199254740991


# Create a new game save structure
static func create_default() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"saved_at_unix": 0,

		"economy": {
			"money": 0,
			"total_earnings": 0
		},

		"business": {
			"level": 1
		},

		"upgrades": {
			"production_equipment": 1
		},

		"employees": {
			"hired_ids": []
		}
	}


# Public validation
static func is_valid(data: Variant) -> bool:
	return validate(data).is_empty()


static func validate(data: Variant) -> String:
	if typeof(data) != TYPE_DICTIONARY:
		return "Save data must be a Dictionary."

	var snapshot: Dictionary = data

	# Validate schema version
	var version: Variant = snapshot.get(
		"schema_version"
	)

	if not _is_valid_integer(version, 1):
		return "Invalid schema version."

	if int(version) != SCHEMA_VERSION:
		return "Unsupported schema version."

	# Validate save timestamp
	if not _is_valid_integer(
		snapshot.get("saved_at_unix"), 0
	):
		return "Invalid save timestamp."

	# Validate economy
	var economy: Variant = snapshot.get("economy")

	if typeof(economy) != TYPE_DICTIONARY:
		return "Missing or invalid economy data."

	if not _is_valid_integer(
		economy.get("money"), 0
	):
		return "Invalid money value."

	if not _is_valid_integer(
		economy.get("total_earnings"), 0
	):
		return "Invalid total earnings."

	# Validate business
	var business: Variant = snapshot.get("business")

	if typeof(business) != TYPE_DICTIONARY:
		return "Missing or invalid business data."

	if not _is_valid_integer(
		business.get("level"), 1
	):
		return "Invalid business level."

	# Validate upgrades
	var upgrades: Variant = snapshot.get("upgrades")

	if typeof(upgrades) != TYPE_DICTIONARY:
		return "Missing or invalid upgrade data."

	if not _is_valid_integer(
		upgrades.get("production_equipment"), 1
	):
		return "Invalid production equipment level."

	# Validate employees
	var employees: Variant = snapshot.get("employees")

	if typeof(employees) != TYPE_DICTIONARY:
		return "Missing or invalid employee data."

	var hired_ids: Variant = employees.get(
		"hired_ids"
	)

	if typeof(hired_ids) != TYPE_ARRAY:
		return "Invalid hired employee list."

	var registered_ids: Dictionary = {}

	for employee_id in hired_ids:
		if typeof(employee_id) != TYPE_STRING:
			return "Invalid employee ID type."

		var id: String = employee_id

		if id.strip_edges().is_empty():
			return "Employee ID cannot be empty."

		if registered_ids.has(id):
			return "Duplicate employee ID."

		registered_ids[id] = true

	return ""


# JSON-compatible integer validation
static func _is_valid_integer(
	value: Variant,
	minimum: int
) -> bool:

	if typeof(value) == TYPE_INT:
		return (
			value >= minimum
			and value <= MAX_SAFE_INTEGER
		)

	if typeof(value) == TYPE_FLOAT:
		var number: float = value

		return (
			is_finite(number)
			and number >= float(minimum)
			and number <= float(MAX_SAFE_INTEGER)
			and floorf(number) == number
		)

	return false
